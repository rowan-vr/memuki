import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:fixnum/fixnum.dart';
import 'package:logging/logging.dart';
import 'package:sqlite3/sqlite3.dart' show SqliteException;

import '../../domain/ids.dart';
import '../../sync/proto/memuki/sync/v1/rows.pb.dart' as pb;
import '../converters.dart';
import '../database.dart';
import 'change_recorder.dart';
import 'hlc.dart';

final _log = Logger('sync.store');

/// SQL matching an entity's row (as `src`) to the outbox key [key]. Composite
/// keys are split into their columns, 16-byte IDs first, so the primary key
/// index is used; matching the concatenation would scan the whole table.
String _match(String table, String key) => switch (table) {
  'note_fields' =>
    'src.note_id = substr($key, 1, 16) AND src.field_id = substr($key, 17)',
  'note_tags' =>
    'src.note_id = substr($key, 1, 16) AND src.tag_id = substr($key, 17)',
  'media_assets' =>
    'src.collection_id = substr($key, 1, 16) '
        'AND src.hash = substr($key, 17)',
  _ => '${syncedTables[table]!.key} = $key',
};

/// Reads local changes as sync rows, and applies rows from other devices.
class SyncStore {
  SyncStore(this._db) : _changes = ChangeRecorder(_db);

  final MemukiDatabase _db;
  final ChangeRecorder _changes;

  late final _primaryKeys = {
    for (final t in _db.allTables)
      if (syncedTables.containsKey(t.actualTableName))
        t.actualTableName: [for (final c in t.$primaryKey) c.name],
  };

  late final _columns = {
    for (final t in _db.allTables)
      if (syncedTables.containsKey(t.actualTableName))
        t.actualTableName: {for (final c in t.$columns) c.name},
  };

  /// Every local collection, deleted ones included so their tombstones sync.
  Future<List<CollectionId>> collections() =>
      _db.select(_db.collections).map((c) => c.id).get();

  /// How far [collection] is synced; null if it never was.
  Future<SyncStateRow?> state(CollectionId collection) => (_db.select(
    _db.syncState,
  )..where((s) => s.collectionId.equalsValue(collection))).getSingleOrNull();

  /// Records the batch being pushed for [collection], or clears it.
  Future<void> setPending(
    CollectionId collection,
    String? id,
    Uint8List? data,
  ) => _db
      .into(_db.syncState)
      .insert(
        SyncStateCompanion.insert(
          collectionId: collection,
          pendingBatchId: Value(id),
          pendingData: Value(data),
        ),
        onConflict: DoUpdate(
          (_) => SyncStateCompanion(
            pendingBatchId: Value(id),
            pendingData: Value(data),
          ),
        ),
      );

  /// Records that [collection] is synced up to [seq] when it was synced up
  /// to the batch before, such as after pushing batch [seq] itself.
  Future<void> advance(CollectionId collection, int seq) => _db.customUpdate(
    'UPDATE sync_state SET last_seq = ?1 '
    'WHERE collection_id = ?2 AND last_seq = ?1 - 1',
    variables: [
      Variable.withInt(seq),
      Variable.withBlob(collectionIdConverter.toSql(collection)),
    ],
    updates: {_db.syncState},
  );

  /// Records the server collection's [epoch] for [collection].
  Future<void> setEpoch(CollectionId collection, int epoch) => _db
      .into(_db.syncState)
      .insert(
        SyncStateCompanion.insert(
          collectionId: collection,
          epoch: Value(epoch),
        ),
        onConflict: DoUpdate((_) => SyncStateCompanion(epoch: Value(epoch))),
      );

  /// Starts [collection] over for a server that lost it, such as after it
  /// was deleted from the server: forgets how far it was synced and queues
  /// every row, tombstones included, for pushing.
  Future<void> reset(CollectionId collection) => _db.transaction(() async {
    final id = collectionIdConverter.toSql(collection);
    await _db.customStatement(
      'DELETE FROM sync_state WHERE collection_id = ?1',
      [id],
    );
    for (final MapEntry(key: table, value: sql) in syncedTables.entries) {
      await _db.customStatement(
        'INSERT INTO outbox (collection_id, entity_table, entity_key, hlc) '
        "SELECT ?1, '$table', ${sql.key}, src.hlc FROM $table src "
        'WHERE ${sql.collection} = ?1 '
        'ON CONFLICT (entity_table, entity_key) DO NOTHING',
        [id],
      );
    }
    _db.notifyUpdates({
      TableUpdate.onTable(_db.outbox),
      TableUpdate.onTable(_db.syncState),
    });
  });

  /// The current rows of [collection]'s outbox entries, parents first.
  /// One query per table: each query is a round trip to the database
  /// isolate.
  Future<List<pb.Row>> outboxRows(CollectionId collection) => _rows(
    collection,
    // An entry whose row is gone (a dropped collection) joins nothing.
    (table) =>
        'SELECT o.entity_key AS sync_key, src.* FROM outbox o '
        'JOIN $table src ON ${_match(table, 'o.entity_key')} '
        "WHERE o.collection_id = ?1 AND o.entity_table = '$table'",
  );

  /// Every row of [collection], tombstones included, parents first: a
  /// snapshot.
  Future<List<pb.Row>> allRows(CollectionId collection) =>
      _rows(collection, (table) {
        final sql = syncedTables[table]!;
        return 'SELECT ${sql.key} AS sync_key, src.* FROM $table src '
            'WHERE ${sql.collection} = ?1';
      });

  /// The rows [query] selects from each synced table, with the row's sync
  /// key as `sync_key` and [collection] as ?1.
  Future<List<pb.Row>> _rows(
    CollectionId collection,
    String Function(String table) query,
  ) async {
    final rows = <pb.Row>[];
    for (final table in syncedTables.keys) {
      final found = await _db
          .customSelect(
            query(table),
            variables: [
              Variable.withBlob(collectionIdConverter.toSql(collection)),
            ],
          )
          .get();
      for (final data in found) {
        rows.add(
          pb.Row(
            table: table,
            key: data.read<Uint8List>('sync_key'),
            hlc: data.read<String>('hlc'),
            // Append-only tables have no deleted column.
            deleted: data.data['deleted'] == 1,
            columns: {
              for (final MapEntry(:key, :value) in data.data.entries)
                if (key != 'sync_key' && key != 'hlc' && key != 'deleted')
                  key: _value(value),
            }.entries,
          ),
        );
      }
    }
    return rows;
  }

  /// Removes the outbox entries [rows] pushed, unless they changed since.
  Future<void> clearPushed(List<pb.Row> rows) async {
    await _db.batch((b) {
      for (final row in rows) {
        b.customStatement(
          'DELETE FROM outbox '
          'WHERE entity_table = ?1 AND entity_key = ?2 AND hlc = ?3',
          [row.table, Uint8List.fromList(row.key), row.hlc],
        );
      }
    });
    // Raw statements don't tell drift what they changed.
    _db.notifyUpdates({TableUpdate.onTable(_db.outbox)});
  }

  /// Applies [rows] from another device in one transaction and records that
  /// [collection] is synced up to [seq]. A row replaces the local one only
  /// when its hlc is newer. Keeps the search index current, and removes the
  /// scheduling state of cards whose rows or reviews changed, so
  /// [cardsWithoutState] lists them for rebuilding even after a restart.
  Future<void> apply(
    CollectionId collection,
    int seq,
    List<pb.Row> rows,
  ) => _db.transaction(() async {
    // Rows of one batch may arrive child before parent.
    await _db.customStatement('PRAGMA defer_foreign_keys = ON');
    final newest = rows
        .map((r) => r.hlc)
        .fold<String?>(null, (a, b) => a == null || b.compareTo(a) > 0 ? b : a);
    if (newest != null) await _changes.receive(Hlc.parse(newest));
    // Parents first, one table at a time.
    for (final table in syncedTables.keys) {
      final winners = await _newer([
        for (final row in rows)
          if (row.table == table) row,
      ]);
      if (winners.isEmpty) continue;
      try {
        await _db.batch((b) {
          for (final row in winners) {
            final (sql, args) = _upsert(row);
            b.customStatement(sql, args);
            b.customStatement(_beatenSql, [
              table,
              Uint8List.fromList(row.key),
              row.hlc,
            ]);
          }
        });
      } on SqliteException catch (e) {
        _log.warning('batch of $table rows failed, applying one by one: $e');
        winners.clear();
        // Rows applied before the failure now fail the same-hlc trigger
        // and are skipped; they are already in.
        for (final row in rows.where((r) => r.table == table)) {
          if (await _applyOne(row)) winners.add(row);
        }
      }
      await _db.batch((b) {
        for (final row in winners) {
          _afterApply(b, row);
        }
      });
    }
    await _db
        .into(_db.syncState)
        .insert(
          SyncStateCompanion.insert(
            collectionId: collection,
            lastSeq: Value(seq),
          ),
          onConflict: DoUpdate((_) => SyncStateCompanion(lastSeq: Value(seq))),
        );
    _db.notifyUpdates({for (final t in _db.allTables) TableUpdate.onTable(t)});
  });

  /// Keeps what is derived from an applied [row] current: a field's search
  /// index entry, and the scheduling state of a changed card.
  void _afterApply(Batch b, pb.Row row) {
    final key = Uint8List.fromList(row.key);
    switch (row.table) {
      case 'note_fields':
        const field =
            '(SELECT rowid FROM note_fields '
            'WHERE note_id = substr(?1, 1, 16) AND field_id = substr(?1, 17))';
        b.customStatement('DELETE FROM note_search WHERE rowid = $field', [
          key,
        ]);
        if (!row.deleted) {
          b.customStatement(
            'INSERT INTO note_search (rowid, plain_text) SELECT $field, ?2',
            [key, plainTextOf(_sql(row.columns['value']!) as String? ?? '')],
          );
        }
      case 'study_cards':
        b.customStatement(
          'DELETE FROM scheduling_states WHERE study_card_id = ?1',
          [key],
        );
      case 'review_events':
        if (row.columns['study_card_id'] case final card? when card.hasBlob()) {
          b.customStatement(
            'DELETE FROM scheduling_states WHERE study_card_id = ?1',
            [Uint8List.fromList(card.blob)],
          );
        }
    }
  }

  /// Live cards without a scheduling state, by collection: those whose rows
  /// or reviews came from another device since their state was built.
  Future<Map<CollectionId, List<StudyCardId>>> cardsWithoutState() async {
    final rows = await _db
        .customSelect(
          'SELECT c.id, c.collection_id FROM study_cards c '
          'JOIN notes n ON n.id = c.note_id '
          'WHERE c.deleted = 0 AND n.deleted = 0 AND NOT EXISTS '
          '(SELECT 1 FROM scheduling_states s WHERE s.study_card_id = c.id)',
        )
        .get();
    final cards = <CollectionId, List<StudyCardId>>{};
    for (final r in rows) {
      (cards[collectionIdConverter.fromSql(r.read('collection_id'))] ??= [])
          .add(studyCardIdConverter.fromSql(r.read('id')));
    }
    return cards;
  }

  /// The rows of one table in [rows] that are newer than the local ones,
  /// found with one query.
  Future<List<pb.Row>> _newer(List<pb.Row> rows) async {
    if (rows.isEmpty) return rows;
    final table = rows.first.table;
    final local = {
      for (final r
          in await _db
              .customSelect(
                'SELECT j.value AS k, src.hlc FROM json_each(?1) j '
                'JOIN $table src ON ${_match(table, 'unhex(j.value)')}',
                variables: [
                  Variable.withString(
                    jsonEncode([for (final r in rows) _hex(r.key)]),
                  ),
                ],
              )
              .get())
        r.read<String>('k').toLowerCase(): r.read<String>('hlc'),
    };
    return [
      for (final row in rows)
        if (local[_hex(row.key)] case final hlc
            when hlc == null || hlc.compareTo(row.hlc) < 0)
          row,
    ];
  }

  /// Deletes a local change a newer remote row beat: it no longer needs
  /// pushing.
  static const _beatenSql =
      'DELETE FROM outbox '
      'WHERE entity_table = ?1 AND entity_key = ?2 AND hlc < ?3';

  /// The statement writing [row] over the local one, by primary key. A clash
  /// on another unique key leaves the local row.
  (String, List<Object?>) _upsert(pb.Row row) {
    final table = row.table;
    final known = _columns[table]!;
    final values = <String, Object?>{
      for (final MapEntry(key: name, :value) in row.columns.entries)
        if (known.contains(name) && name != 'hlc' && name != 'deleted')
          name: _sql(value),
      'hlc': row.hlc,
      if (known.contains('deleted')) 'deleted': row.deleted ? 1 : 0,
    };
    final names = values.keys.map((n) => '"$n"').toList();
    final conflict = appendOnlyTables.contains(table)
        ? 'ON CONFLICT DO NOTHING'
        : 'ON CONFLICT (${_primaryKeys[table]!.map((n) => '"$n"').join(', ')}) '
              'DO UPDATE SET ${names.map((n) => '$n = excluded.$n').join(', ')} '
              'ON CONFLICT DO NOTHING';
    return (
      'INSERT INTO $table (${names.join(', ')}) '
          'VALUES (${List.filled(names.length, '?').join(', ')}) $conflict',
      values.values.toList(),
    );
  }

  /// Applies one row on its own; false when it is not newer or can't be
  /// applied.
  Future<bool> _applyOne(pb.Row row) async {
    if ((await _newer([row])).isEmpty) return false;
    final (sql, args) = _upsert(row);
    try {
      await _db.customStatement(sql, args);
    } on SqliteException catch (e) {
      // shortcut: a row that breaks a constraint is skipped so sync can't get
      // stuck; look into such rows if they show up in practice.
      _log.warning('skipped ${row.table} row: $e');
      return false;
    }
    await _db.customStatement(_beatenSql, [
      row.table,
      Uint8List.fromList(row.key),
      row.hlc,
    ]);
    return true;
  }

  /// [collection]'s media files, deleted ones included, for syncing their
  /// bytes.
  Future<List<MediaAssetRow>> media(CollectionId collection) => (_db.select(
    _db.mediaAssets,
  )..where((m) => m.collectionId.equalsValue(collection))).get();

  /// The names of local collections that aren't deleted.
  Future<Map<CollectionId, String>> collectionNames() async => {
    for (final c in await (_db.select(
      _db.collections,
    )..where((c) => c.deleted.not())).get())
      c.id: c.name,
  };

  /// Whether [collection] has any notes, deleted or not.
  Future<bool> hasNotes(CollectionId collection) async =>
      await (_db.select(_db.notes)
            ..where((n) => n.collectionId.equalsValue(collection))
            ..limit(1))
          .getSingleOrNull() !=
      null;

  /// Removes [collection] and everything in it from this device only: for a
  /// collection that was never synced, without leaving tombstones.
  Future<void> drop(CollectionId collection) => _db.transaction(() async {
    await _db.customStatement('PRAGMA defer_foreign_keys = ON');
    final id = collectionIdConverter.toSql(collection);
    for (final MapEntry(key: table, value: sql)
        in syncedTables.entries.toList().reversed) {
      await _db.customStatement(
        'DELETE FROM $table WHERE rowid IN '
        '(SELECT src.rowid FROM $table src WHERE ${sql.collection} = ?1)',
        [id],
      );
    }
    await _db.customStatement('DELETE FROM outbox WHERE collection_id = ?1', [
      id,
    ]);
    _db.notifyUpdates({for (final t in _db.allTables) TableUpdate.onTable(t)});
  });

  /// Which notes may now make other cards, after [rows] were applied to
  /// [collection]: every note of a type whose own row, fields or templates
  /// changed (null), otherwise the notes that changed, by note type. With
  /// [all], every note of the collection.
  Future<Map<NoteTypeId, Set<NoteId>?>> notesToRecard(
    CollectionId collection,
    Iterable<pb.Row> rows, {
    bool all = false,
  }) async {
    final work = <NoteTypeId, Set<NoteId>?>{};
    if (all) {
      for (final r
          in await _db
              .customSelect(
                'SELECT id FROM note_types WHERE collection_id = ?1',
                variables: [
                  Variable.withBlob(collectionIdConverter.toSql(collection)),
                ],
              )
              .get()) {
        work[noteTypeIdConverter.fromSql(r.read<Uint8List>('id'))] = null;
      }
      return work;
    }
    final notes = <String>{};
    for (final row in rows) {
      final key = Uint8List.fromList(row.key);
      switch (row.table) {
        case 'note_types':
          work[noteTypeIdConverter.fromSql(key)] = null;
        case 'field_definitions' || 'study_card_templates':
          final type = await _db
              .customSelect(
                'SELECT note_type_id FROM ${row.table} WHERE id = ?1',
                variables: [Variable.withBlob(key)],
              )
              .getSingleOrNull();
          if (type != null) {
            work[noteTypeIdConverter.fromSql(
                  type.read<Uint8List>('note_type_id'),
                )] =
                null;
          }
        case 'notes':
          notes.add(_hex(key));
        case 'note_fields':
          notes.add(_hex(key.sublist(0, 16)));
      }
    }
    final list = notes.toList();
    for (var i = 0; i < list.length; i += 500) {
      final chunk = list.skip(i).take(500).toList();
      final found = await _db
          .customSelect(
            'SELECT id, note_type_id FROM notes WHERE hex(id) IN '
            '(${List.filled(chunk.length, '?').join(', ')})',
            variables: [
              for (final h in chunk) Variable.withString(h.toUpperCase()),
            ],
          )
          .get();
      for (final r in found) {
        final type = noteTypeIdConverter.fromSql(
          r.read<Uint8List>('note_type_id'),
        );
        if (work.containsKey(type) && work[type] == null) continue;
        (work[type] ??= {}).add(
          noteIdConverter.fromSql(r.read<Uint8List>('id')),
        );
      }
    }
    return work;
  }
}

pb.Value _value(Object? v) => switch (v) {
  null => pb.Value(nullValue: true),
  int() => pb.Value(integer: Int64(v)),
  double() => pb.Value(real: v),
  String() => pb.Value(text: v),
  Uint8List() => pb.Value(blob: v),
  _ => throw ArgumentError('unsupported column value $v'),
};

Object? _sql(pb.Value v) => switch (v.whichKind()) {
  pb.Value_Kind.integer => v.integer.toInt(),
  pb.Value_Kind.real => v.real,
  pb.Value_Kind.text => v.text,
  pb.Value_Kind.blob => Uint8List.fromList(v.blob),
  pb.Value_Kind.nullValue || pb.Value_Kind.notSet => null,
};

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
