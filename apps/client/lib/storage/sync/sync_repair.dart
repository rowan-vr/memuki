import 'package:drift/drift.dart';
import 'package:logging/logging.dart';

import '../../domain/content/media_references.dart';
import '../../domain/ids.dart';
import '../converters.dart';
import '../database.dart';
import 'change_recorder.dart';
import 'hlc.dart';

final _log = Logger('sync.repair');

typedef _Item = ({Uint8List id, String name, int position});

/// Fixes what rows from other devices can break when they meet local ones,
/// after a pull. Each device that pulls the same rows makes the same fix, so
/// devices agree whichever of them fixes first.
///
/// - Decks or tags moved under each other on two devices form a cycle, which
///   hides all of them (nothing in it has a visible root). In each cycle the
///   one changed last becomes a root.
/// - Sibling tags with the same name (ignoring case) merge into the one with
///   the oldest ID: its notes and child tags move to it, the others go.
/// - Fields or card templates of a note type with the same name: all but the
///   oldest are renamed "Name (2)", "Name (3)", and so on. Fields with the
///   same position are renumbered in ID order.
/// - Different media files with the same name: all but the one changed
///   first are renamed "name-2.ext", and the notes the device that added
///   each one wrote refer to its new name.
///
/// A row may carry a write's timestamp only once, so each row changes at
/// most once per write.
class SyncRepair {
  SyncRepair(this._db) : _changes = ChangeRecorder(_db);

  final MemukiDatabase _db;
  final ChangeRecorder _changes;

  /// Repairs [collection]. Returns whether anything changed.
  Future<bool> run(CollectionId collection) async {
    final id = collectionIdConverter.toSql(collection);
    if (!await _needed(id)) return false;
    // First, as a tag freed from a cycle may clash with a root's name.
    await _changes.write((hlc) async {
      for (final table in _trees) {
        await _breakCycles(id, table, '$hlc');
      }
    });
    // One merge per write: merging nested tags changes a row more than once.
    // The cap only guards against a bug looping forever.
    for (var i = 0; i < 10000; i++) {
      if (!await _changes.write((hlc) => _mergeTag(id, '$hlc'))) break;
    }
    await _changes.write((hlc) async {
      await _renameFields(id, '$hlc');
      await _renameMedia(id, '$hlc');
    });
    return true;
  }

  Future<bool> _needed(Uint8List id) async {
    for (final table in _trees) {
      if ((await _cycles(id, table)).isNotEmpty) return true;
    }
    if ((await _tagClashes(id)).isNotEmpty) return true;
    final fields = await _db
        .customSelect(
          '$_fieldClashSql LIMIT 1',
          variables: [Variable.withBlob(id)],
        )
        .get();
    if (fields.isNotEmpty) return true;
    return (await _mediaClashes(id)).isNotEmpty;
  }

  // Cycles ----------------------------------------------------------------

  static const _trees = ['decks', 'tags'];

  /// The cycles among [table]'s rows in [collection], deleted rows included,
  /// each as its members' IDs and timestamps.
  Future<List<List<({Uint8List id, String hlc})>>> _cycles(
    Uint8List collection,
    String table,
  ) async {
    final rows = await _db
        .customSelect(
          'SELECT id, parent_id, hlc FROM $table WHERE collection_id = ?1 '
          'AND parent_id IS NOT NULL',
          variables: [Variable.withBlob(collection)],
        )
        .get();
    final parent = <String, String>{};
    final byHex = <String, ({Uint8List id, String hlc})>{};
    for (final r in rows) {
      final id = r.read<Uint8List>('id');
      parent[_hex(id)] = _hex(r.read<Uint8List>('parent_id'));
      byHex[_hex(id)] = (id: id, hlc: r.read<String>('hlc'));
    }
    final done = <String>{};
    final cycles = <List<({Uint8List id, String hlc})>>[];
    for (final start in parent.keys) {
      final path = <String>[];
      final onPath = <String>{};
      String? at = start;
      while (at != null && !done.contains(at) && onPath.add(at)) {
        path.add(at);
        at = parent[at];
      }
      if (at != null && onPath.contains(at)) {
        cycles.add([
          for (final hex in path.sublist(path.indexOf(at))) byHex[hex]!,
        ]);
      }
      done.addAll(path);
    }
    return cycles;
  }

  Future<void> _breakCycles(
    Uint8List collection,
    String table,
    String stamp,
  ) async {
    for (final cycle in await _cycles(collection, table)) {
      // The row's timestamp is its last change, which for a row in a cycle
      // is usually the move that closed it.
      final last = cycle.reduce((a, b) => a.hlc.compareTo(b.hlc) >= 0 ? a : b);
      _log.info('breaking a $table cycle at ${_hex(last.id)}');
      await _run('UPDATE $table SET parent_id = NULL, hlc = ?1 WHERE id = ?2', [
        stamp,
        last.id,
      ]);
    }
  }

  // Tags ------------------------------------------------------------------

  /// Groups of visible sibling tags sharing a name, each sorted by ID.
  /// Compared in Dart because SQLite's NOCASE only folds ASCII.
  Future<List<List<Uint8List>>> _tagClashes(Uint8List collection) async {
    final rows = await _db
        .customSelect(
          'SELECT t.id, t.parent_id, t.name FROM tags t '
          'WHERE t.collection_id = ?1 '
          'AND t.id IN (SELECT id FROM visible_tags)',
          variables: [Variable.withBlob(collection)],
        )
        .get();
    final groups = <String, List<Uint8List>>{};
    for (final r in rows) {
      final parent = r.read<Uint8List?>('parent_id');
      final key =
          '${parent == null ? '' : _hex(parent)}/'
          '${r.read<String>('name').toLowerCase()}';
      groups.putIfAbsent(key, () => []).add(r.read<Uint8List>('id'));
    }
    return [
      for (final ids in groups.values)
        if (ids.length > 1) ids..sort((a, b) => _hex(a).compareTo(_hex(b))),
    ];
  }

  /// Merges one clashing tag into the oldest of its group. Returns false
  /// when no tags clash.
  Future<bool> _mergeTag(Uint8List collection, String stamp) async {
    final clashes = await _tagClashes(collection);
    if (clashes.isEmpty) return false;
    final [keep, other, ...] = clashes.first;
    _log.info('merging tag ${_hex(other)} into ${_hex(keep)}');
    await _run(
      'UPDATE tags SET parent_id = ?1, hlc = ?2 '
      'WHERE parent_id = ?3 AND deleted = 0',
      [keep, stamp, other],
    );
    await _run(
      'INSERT INTO note_tags (collection_id, note_id, tag_id, hlc, deleted) '
      'SELECT collection_id, note_id, ?1, ?2, 0 FROM note_tags '
      'WHERE tag_id = ?3 AND deleted = 0 '
      'ON CONFLICT (note_id, tag_id) DO UPDATE SET deleted = 0, '
      'hlc = excluded.hlc WHERE note_tags.deleted = 1',
      [keep, stamp, other],
    );
    await _run(
      'UPDATE note_tags SET deleted = 1, hlc = ?1 '
      'WHERE tag_id = ?2 AND deleted = 0',
      [stamp, other],
    );
    await _run('UPDATE tags SET deleted = 1, hlc = ?1 WHERE id = ?2', [
      stamp,
      other,
    ]);
    return true;
  }

  // Fields and templates --------------------------------------------------

  /// Note types of the collection with fields or templates sharing a name,
  /// or fields sharing a position.
  static const _fieldClashSql =
      'SELECT t.id FROM note_types t WHERE t.collection_id = ?1 '
      'AND t.id IN (SELECT id FROM visible_note_types) AND ('
      'EXISTS (SELECT 1 FROM field_definitions f '
      'WHERE f.note_type_id = t.id '
      'AND f.id IN (SELECT id FROM visible_field_definitions) '
      'GROUP BY f.name HAVING count(*) > 1) OR '
      'EXISTS (SELECT 1 FROM field_definitions f '
      'WHERE f.note_type_id = t.id '
      'AND f.id IN (SELECT id FROM visible_field_definitions) '
      'GROUP BY f.position HAVING count(*) > 1) OR '
      'EXISTS (SELECT 1 FROM study_card_templates s '
      'WHERE s.note_type_id = t.id '
      'AND s.id IN (SELECT id FROM visible_study_card_templates) '
      'GROUP BY s.name HAVING count(*) > 1))';

  Future<void> _renameFields(Uint8List collection, String stamp) async {
    final types = await _db
        .customSelect(
          _fieldClashSql,
          variables: [Variable.withBlob(collection)],
        )
        .get();
    for (final type in types) {
      final id = type.read<Uint8List>('id');
      final fields = await _items(
        id,
        'field_definitions',
        'visible_field_definitions',
      );
      final names = _renames(fields);
      // The order the fields are shown in; ties in ID order.
      final ordered = [...fields]
        ..sort(
          (a, b) => a.position != b.position
              ? a.position.compareTo(b.position)
              : _hex(a.id).compareTo(_hex(b.id)),
        );
      final tied =
          ordered.map((f) => f.position).toSet().length != ordered.length;
      for (final (i, f) in ordered.indexed) {
        final name = names[_hex(f.id)] ?? f.name;
        final position = tied ? i : f.position;
        if (name == f.name && position == f.position) continue;
        _log.info('field ${_hex(f.id)} is now "$name" at $position');
        await _run(
          'UPDATE field_definitions SET name = ?1, position = ?2, hlc = ?3 '
          'WHERE id = ?4',
          [name, position, stamp, f.id],
        );
      }
      final templates = await _items(
        id,
        'study_card_templates',
        'visible_study_card_templates',
      );
      for (final MapEntry(key: hex, value: name) in _renames(
        templates,
      ).entries) {
        _log.info('template $hex is now "$name"');
        await _run(
          'UPDATE study_card_templates SET name = ?1, hlc = ?2 '
          'WHERE hex(id) = upper(?3)',
          [name, stamp, hex],
        );
      }
    }
  }

  Future<List<_Item>> _items(
    Uint8List noteType,
    String table,
    String view,
  ) async => [
    for (final r
        in await _db
            .customSelect(
              'SELECT id, name, position FROM $table '
              'WHERE note_type_id = ?1 AND id IN (SELECT id FROM $view)',
              variables: [Variable.withBlob(noteType)],
            )
            .get())
      (
        id: r.read<Uint8List>('id'),
        name: r.read<String>('name'),
        position: r.read<int>('position'),
      ),
  ];

  /// New names for [items] that share a name, by hex ID: all but the oldest
  /// get " (2)", " (3)", and so on, skipping names already taken.
  Map<String, String> _renames(List<_Item> items) {
    final taken = {for (final i in items) i.name};
    final byName = <String, List<Uint8List>>{};
    for (final i in items) {
      byName.putIfAbsent(i.name, () => []).add(i.id);
    }
    final out = <String, String>{};
    for (final MapEntry(key: name, value: ids) in byName.entries) {
      if (ids.length < 2) continue;
      ids.sort((a, b) => _hex(a).compareTo(_hex(b)));
      for (final id in ids.skip(1)) {
        var n = 2;
        while (taken.contains('$name ($n)')) {
          n++;
        }
        taken.add(out[_hex(id)] = '$name ($n)');
      }
    }
    return out;
  }

  // Media -----------------------------------------------------------------

  /// Names that more than one visible media file of the collection has.
  Future<List<String>> _mediaClashes(Uint8List collection) async => [
    for (final r
        in await _db
            .customSelect(
              'SELECT original_name FROM visible_media_assets '
              'WHERE collection_id = ?1 AND original_name IS NOT NULL '
              'GROUP BY original_name HAVING count(*) > 1',
              variables: [Variable.withBlob(collection)],
            )
            .get())
      r.read<String>('original_name'),
  ];

  Future<void> _renameMedia(Uint8List collection, String stamp) async {
    final renames = <({String from, String to, String node})>[];
    for (final name in await _mediaClashes(collection)) {
      final files = await _db
          .customSelect(
            'SELECT m.hash, m.hlc FROM media_assets m '
            'JOIN visible_media_assets v '
            'ON v.collection_id = m.collection_id AND v.hash = m.hash '
            'WHERE m.collection_id = ?1 AND m.original_name = ?2 '
            'ORDER BY m.hlc',
            variables: [
              Variable.withBlob(collection),
              Variable.withString(name),
            ],
          )
          .get();
      for (final file in files.skip(1)) {
        final renamed = await _freeName(collection, name);
        _log.info('renaming media "$name" to "$renamed"');
        await _run(
          'UPDATE media_assets SET original_name = ?1, hlc = ?2 '
          'WHERE collection_id = ?3 AND hash = ?4',
          [renamed, stamp, collection, file.read<Uint8List>('hash')],
        );
        renames.add((
          from: name,
          to: renamed,
          node: Hlc.parse(file.read<String>('hlc')).node,
        ));
      }
    }
    if (renames.isNotEmpty) await _renameInNotes(collection, renames, stamp);
  }

  /// A name like [name] that no media file of [collection] has, deleted
  /// ones included, so a deleted file brought back by sync keeps its own.
  Future<String> _freeName(Uint8List collection, String name) async {
    final dot = name.lastIndexOf('.');
    final (stem, ext) = dot > 0
        ? (name.substring(0, dot), name.substring(dot))
        : (name, '');
    for (var n = 2; ; n++) {
      final candidate = '$stem-$n$ext';
      final taken = await _db
          .customSelect(
            'SELECT 1 FROM media_assets '
            'WHERE collection_id = ?1 AND original_name = ?2',
            variables: [
              Variable.withBlob(collection),
              Variable.withString(candidate),
            ],
          )
          .get();
      if (taken.isEmpty) return candidate;
    }
  }

  /// Points the field values that each renamed file's device last wrote at
  /// the file's new name.
  Future<void> _renameInNotes(
    Uint8List collection,
    List<({String from, String to, String node})> renames,
    String stamp,
  ) async {
    final values = await _db
        .customSelect(
          'SELECT v.rowid AS row, v.value, v.hlc FROM note_fields v '
          'JOIN notes n ON n.id = v.note_id '
          'WHERE n.collection_id = ?1 AND v.deleted = 0 '
          "AND instr(v.value, '{') > 0",
          variables: [Variable.withBlob(collection)],
        )
        .get();
    for (final v in values) {
      final before = v.read<String>('value');
      final node = Hlc.parse(v.read<String>('hlc')).node;
      final names = mediaNamesIn(before);
      var after = before;
      for (final r in renames) {
        if (r.node == node && names.contains(r.from)) {
          after = renameMediaReferences(after, r.from, r.to);
        }
      }
      if (after == before) continue;
      final row = v.read<int>('row');
      await _run(
        'UPDATE note_fields SET value = ?1, hlc = ?2 WHERE rowid = ?3',
        [after, stamp, row],
      );
      await _run('DELETE FROM note_search WHERE rowid = ?1', [row]);
      await _run(
        'INSERT INTO note_search (rowid, plain_text) VALUES (?1, ?2)',
        [row, plainTextOf(after)],
      );
    }
  }

  Future<void> _run(String sql, List<Object?> args) =>
      _db.customStatement(sql, args);
}

String _hex(Uint8List bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
