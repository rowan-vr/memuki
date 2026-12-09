import 'package:drift/drift.dart';

import '../database.dart';
import 'hlc.dart';

/// For each synced table: SQL for an entity's outbox key and its collection,
/// over the table aliased as `src`. Composite keys concatenate their parts'
/// bytes.
const syncedTables = <String, ({String key, String collection})>{
  'collections': (key: 'src.id', collection: 'src.id'),
  'decks': (key: 'src.id', collection: 'src.collection_id'),
  'tags': (key: 'src.id', collection: 'src.collection_id'),
  'note_types': (key: 'src.id', collection: 'src.collection_id'),
  'field_definitions': (
    key: 'src.id',
    collection: '(SELECT t.collection_id FROM note_types t WHERE t.id = src.note_type_id)',
  ),
  'study_card_templates': (
    key: 'src.id',
    collection: '(SELECT t.collection_id FROM note_types t WHERE t.id = src.note_type_id)',
  ),
  'notes': (key: 'src.id', collection: 'src.collection_id'),
  'note_fields': (
    key: 'unhex(hex(src.note_id) || hex(src.field_id))',
    collection:
        '(SELECT n.collection_id FROM notes n WHERE n.id = src.note_id)',
  ),
  'note_tags': (
    key: 'unhex(hex(src.note_id) || hex(src.tag_id))',
    collection: 'src.collection_id',
  ),
  'study_cards': (key: 'src.id', collection: 'src.collection_id'),
  'media_assets': (
    key: 'unhex(hex(src.collection_id) || hex(src.hash))',
    collection: 'src.collection_id',
  ),
  'presets': (key: 'src.id', collection: 'src.collection_id'),
  'preset_versions': (
    key: 'src.id',
    collection:
        '(SELECT p.collection_id FROM presets p WHERE p.id = src.preset_id)',
  ),
  'review_events': (
    key: 'src.id',
    collection: '(SELECT c.collection_id FROM study_cards c WHERE c.id = src.study_card_id)',
  ),
};

/// Synced tables whose rows are never changed, only added: a pulled row is
/// inserted if missing, and its timestamp never decides between versions.
const appendOnlyTables = {'review_events', 'preset_versions'};

/// Stamps local changes with an HLC timestamp and records them in the outbox.
///
/// Every repository write goes through [write]: the change runs in a
/// transaction with one new timestamp, which it sets as the `hlc` of every row
/// it inserts, updates, or tombstones. Afterwards, every synced row carrying
/// that timestamp is added to the outbox. Triggers reject an update that keeps
/// a row's old timestamp, so a changed row cannot be missed.
class ChangeRecorder {
  ChangeRecorder(this._db);

  /// Adds every synced row stamped with `?1` to the outbox, in one statement.
  static final _recordSql =
      'INSERT INTO outbox (collection_id, entity_table, entity_key, hlc) '
      '${_stampedRows.join(' UNION ALL ')} '
      'ON CONFLICT (entity_table, entity_key) DO UPDATE SET hlc = excluded.hlc';

  static final _stampedRows = [
    for (final MapEntry(key: table, value: sql) in syncedTables.entries)
      "SELECT ${sql.collection}, '$table', ${sql.key}, src.hlc "
          'FROM $table src WHERE src.hlc = ?1',
  ];

  /// The latest timestamp of a synced row that isn't waiting in the outbox:
  /// one that was pushed or pulled.
  static final _settledSql =
      'SELECT max(hlc) AS hlc FROM (${[for (final MapEntry(key: table, value: sql) in syncedTables.entries) 'SELECT src.hlc FROM $table src WHERE NOT EXISTS (SELECT 1 FROM '
            "outbox o WHERE o.entity_table = '$table' "
            'AND o.entity_key = ${sql.key})'].join(' UNION ALL ')})';

  /// Moves rows waiting in the outbox from timestamp `?2` to `?1`, then their
  /// outbox entries. Append-only rows can't change and keep theirs.
  static final _restampSql = [
    for (final MapEntry(key: table, value: sql) in syncedTables.entries)
      if (!appendOnlyTables.contains(table))
        'UPDATE $table AS src SET hlc = ?1 WHERE src.hlc = ?2 AND EXISTS '
            "(SELECT 1 FROM outbox o WHERE o.entity_table = '$table' "
            'AND o.entity_key = ${sql.key} AND o.hlc = ?2)',
    'UPDATE outbox SET hlc = ?1 WHERE hlc = ?2 AND entity_table NOT IN '
        "(${appendOnlyTables.map((t) => "'$t'").join(', ')})",
  ];

  /// The first timestamp of [node] after [hlc].
  static Hlc _after(Hlc hlc, String node) => hlc.counter == Hlc.maxCounter
      ? Hlc(hlc.millis + 1, 0, node)
      : Hlc(hlc.millis, hlc.counter + 1, node);

  final MemukiDatabase _db;

  Future<T> write<T>(Future<T> Function(Hlc hlc) change) =>
      _db.transaction(() async {
        final hlc = _db.clock.tick();
        final result = await change(hlc);
        await _db.customInsert(
          _recordSql,
          variables: [Variable.withString(hlc.toString())],
          updates: {_db.outbox},
        );
        await _storeLast(hlc);
        return result;
      });

  /// Merges a timestamp received from another device into the clock and
  /// stores the result, so it survives a restart.
  Future<void> receive(Hlc remote) async {
    _db.clock.receive(remote);
    await _storeLast(_db.clock.last);
  }

  /// Corrects the clock with [offset], the server's time minus the device's,
  /// and moves the timestamps of changes that haven't left the device by the
  /// same amount, so they order by when they really happened.
  ///
  /// Their order among themselves stays the same, and each stays later than
  /// every timestamp that has left the device or come from another one, so
  /// no device ends up holding an older version than one it was sent.
  Future<void> correctClock(Duration offset) => _db.transaction(() async {
    final clock = _db.clock;
    final delta = (offset - clock.offset).inMilliseconds;
    if (delta == 0) return;
    clock.offset = offset;
    final settled = await _db.customSelect(_settledSql).getSingle();
    var last = switch (settled.read<String?>('hlc')) {
      final hlc? => Hlc.parse(hlc),
      null => Hlc(0, 0, clock.node),
    };
    final stamps = await _db
        .customSelect(
          'SELECT DISTINCT hlc FROM outbox WHERE hlc LIKE ?1 ORDER BY hlc',
          variables: [Variable.withString('%-${clock.node}')],
        )
        .get();
    for (final row in stamps) {
      final old = row.read<String>('hlc');
      final parsed = Hlc.parse(old);
      var moved = Hlc(
        (parsed.millis + delta).clamp(0, Hlc.maxMillis),
        parsed.counter,
        clock.node,
      );
      if (!(moved > last)) moved = _after(last, clock.node);
      for (final sql in _restampSql) {
        await _db.customUpdate(
          sql,
          variables: [
            Variable.withString(moved.toString()),
            Variable.withString(old),
          ],
          updates: {_db.outbox},
        );
      }
      last = moved;
    }
    clock.reset(last);
    await _db.customUpdate(
      'UPDATE device SET last_hlc = ?1, clock_offset = ?2',
      variables: [
        Variable.withString(clock.last.toString()),
        Variable.withInt(offset.inMilliseconds),
      ],
      updates: {_db.device},
    );
  });

  Future<void> _storeLast(Hlc hlc) => _db.customUpdate(
    'UPDATE device SET last_hlc = ?1 '
    'WHERE last_hlc IS NULL OR last_hlc < ?1',
    variables: [Variable.withString(hlc.toString())],
    updates: {_db.device},
  );
}
