import 'package:drift/drift.dart';

import '../../domain/ids.dart';
import '../../domain/note.dart';
import '../converters.dart';
import '../database.dart';
import '../sync/change_recorder.dart';
import '../sync/hlc.dart';
import 'repository_exceptions.dart';
import 'tree_queries.dart';
import 'visibility.dart';
import 'watch_tables.dart';

/// Notes with their field values, and the tags attached to them.
///
/// Field values are synced and merged one by one, so an update only stamps
/// the fields whose value changed.
class NoteRepository {
  NoteRepository(this._db)
    : _changes = ChangeRecorder(_db),
      _tagTree = TreeQueries(_db, _db.tags, tagIdConverter);

  final MemukiDatabase _db;
  final ChangeRecorder _changes;
  final TreeQueries<TagId> _tagTree;

  Future<Note?> note(NoteId id) async =>
      (await _query((n) => n.id.equalsValue(id))).singleOrNull;

  /// All notes of a collection, oldest first.
  Future<List<Note>> notes(CollectionId collectionId) =>
      _query((n) => n.collectionId.equalsValue(collectionId));

  Stream<List<Note>> watchNotes(CollectionId collectionId) => watchTables(_db, [
    _db.visibleNotes,
    _db.visibleNoteFields,
  ], () => notes(collectionId));

  /// The notes of a note type, oldest first.
  Future<List<Note>> notesOfType(NoteTypeId noteTypeId) =>
      _query((n) => n.noteTypeId.equalsValue(noteTypeId));

  /// The [limit] notes of a collection changed most recently, here or on
  /// another device, newest first.
  Stream<List<Note>> watchRecentNotes(CollectionId collectionId, int limit) =>
      watchTables(_db, [
        _db.visibleNotes,
        _db.visibleNoteFields,
      ], () => _recent(collectionId, limit));

  Future<List<Note>> _recent(CollectionId collectionId, int limit) async {
    // A note changes with its own row or with any of its values.
    final rows = await _db
        .customSelect(
          'SELECT n.id FROM notes n '
          'WHERE n.collection_id = ?1 '
          'AND n.id IN (SELECT id FROM visible_notes) '
          'ORDER BY max(n.hlc, coalesce(('
          'SELECT max(f.hlc) FROM note_fields f WHERE f.note_id = n.id'
          "), '')) DESC "
          'LIMIT ?2',
          variables: [
            Variable(collectionIdConverter.toSql(collectionId)),
            Variable.withInt(limit),
          ],
          readsFrom: {_db.notes, _db.noteFields},
        )
        .get();
    final ids = [
      for (final r in rows) noteIdConverter.fromSql(r.read<Uint8List>('id')),
    ];
    final notes = {
      for (final n in await _query((n) => n.id.isInValues(ids))) n.id: n,
    };
    return [for (final id in ids) ?notes[id]];
  }

  /// The values of [fieldId] in the notes that have one, by note.
  Future<Map<NoteId, String>> fieldValues(FieldDefinitionId fieldId) async {
    final rows = await (_db.select(
      _db.visibleNoteFields,
    )..where((f) => f.fieldId.equalsValue(fieldId))).get();
    return {for (final r in rows) r.noteId: r.value};
  }

  /// Notes tagged with [tagId] or a tag below it, oldest first.
  Future<List<Note>> notesWithTag(TagId tagId) async {
    final tagIds = (await _tagTree.subtree(tagId)).toList();
    final tagged = _db.selectOnly(_db.visibleNoteTags)
      ..addColumns([_db.visibleNoteTags.noteId])
      ..where(_db.visibleNoteTags.tagId.isInValues(tagIds));
    return _query((n) => n.id.isInQuery(tagged));
  }

  /// The notes of a collection whose source reference starts with [prefix],
  /// such as `anki:`, by reference, each with when it or one of its field
  /// values last changed.
  Future<Map<String, ({Note note, DateTime changed})>> notesBySource(
    CollectionId collectionId,
    String prefix,
  ) async {
    Expression<bool> filter($NotesTable n) =>
        n.collectionId.equalsValue(collectionId) &
        n.sourceReference.like('${prefix.replaceAll('%', r'\%')}%');
    final notes = await _query(filter);
    if (notes.isEmpty) return const {};
    final changed = <NoteId, int>{};
    void seen(NoteId id, Hlc hlc) {
      if (hlc.millis > (changed[id] ?? 0)) changed[id] = hlc.millis;
    }

    for (final row in await (_db.select(_db.notes)..where(filter)).get()) {
      seen(row.id, row.hlc);
    }
    final fields = _db.select(_db.noteFields).join([
      innerJoin(_db.notes, _db.notes.id.equalsExp(_db.noteFields.noteId)),
    ])..where(filter(_db.notes));
    for (final row
        in await fields.map((r) => r.readTable(_db.noteFields)).get()) {
      seen(row.noteId, row.hlc);
    }
    return {
      for (final note in notes)
        ?note.source?.reference: (
          note: note,
          changed: DateTime.fromMillisecondsSinceEpoch(
            changed[note.id] ?? 0,
            isUtc: true,
          ),
        ),
    };
  }

  /// Creates a note. Its fields must belong to its note type, which must be
  /// in the same collection.
  Future<void> createNote(Note note) => createNotes([note]);

  /// Creates notes as [createNote] does, as one change. Throws if any of
  /// them is invalid, creating none.
  Future<void> createNotes(List<Note> notes) => _changes.write((hlc) async {
    final noteTypes = <NoteTypeId, NoteTypeRow?>{};
    final fieldIds = <NoteTypeId, Set<FieldDefinitionId>>{};
    for (final note in notes) {
      await _requireNoteType(note, noteTypes, fieldIds);
    }
    await _db.batch((b) {
      b.insertAll(_db.notes, [
        for (final note in notes)
          NotesCompanion.insert(
            id: note.id,
            collectionId: note.collectionId,
            noteTypeId: note.noteTypeId,
            sourceKind: Value(note.source?.kind),
            sourceReference: Value(note.source?.reference),
            hlc: hlc,
          ),
      ]);
      for (final note in notes) {
        _addFields(b, note.id, note.fields, hlc);
      }
    });
  });

  /// Saves a note's field values and source. Fields missing from
  /// [Note.fields] lose their value. The note type cannot change.
  Future<void> updateNote(Note note) => _changes.write((hlc) async {
    final current = await _noteRow(note.id);
    if (current == null) throw _notFound(note.id);
    if (current.collectionId != note.collectionId) {
      throw CrossCollectionException(
        'Note ${note.id} cannot move to another collection',
      );
    }
    if (current.noteTypeId != note.noteTypeId) {
      throw NoteTypeMismatchException(
        'Note ${note.id} cannot change its note type',
      );
    }
    await _requireNoteType(note);
    final source = (kind: note.source?.kind, reference: note.source?.reference);
    if (source !=
        (kind: current.sourceKind, reference: current.sourceReference)) {
      await (_db.update(
        _db.notes,
      )..where((n) => n.id.equalsValue(note.id))).write(
        NotesCompanion(
          sourceKind: Value(source.kind),
          sourceReference: Value(source.reference),
          hlc: Value(hlc),
        ),
      );
    }
    final currentFields = await _liveFields(note.id);
    await (_db.update(_db.noteFields)..where(
          (f) =>
              f.noteId.equalsValue(note.id) &
              f.deleted.equals(false) &
              _db.isVisibleFieldDefinition(f.fieldId) &
              f.fieldId.isInValues(note.fields.keys).not(),
        ))
        .write(
          NoteFieldsCompanion(deleted: const Value(true), hlc: Value(hlc)),
        );
    await _writeFields(note.id, {
      for (final MapEntry(:key, :value) in note.fields.entries)
        if (currentFields[key] != value) key: value,
    }, hlc);
  });

  /// Deletes a note. Its cards are hidden with it; their review history is
  /// kept.
  Future<void> deleteNote(NoteId id) => deleteNotes([id]);

  /// Deletes notes as [deleteNote] does. Throws if any of them does not
  /// exist, deleting none.
  Future<void> deleteNotes(Iterable<NoteId> ids) => _changes.write((hlc) async {
    for (final id in ids) {
      if (await _noteRow(id) == null) throw _notFound(id);
      await (_db.update(_db.notes)..where((n) => n.id.equalsValue(id))).write(
        NotesCompanion(deleted: const Value(true), hlc: Value(hlc)),
      );
    }
  });

  // Tags

  Future<Set<TagId>> tagIds(NoteId noteId) async {
    final rows = await (_db.select(
      _db.visibleNoteTags,
    )..where((t) => t.noteId.equalsValue(noteId))).get();
    return {for (final r in rows) r.tagId};
  }

  /// The tags of each of [noteIds] that has any.
  Future<Map<NoteId, Set<TagId>>> tagsOfNotes(Iterable<NoteId> noteIds) async {
    final rows = await (_db.select(
      _db.visibleNoteTags,
    )..where((t) => t.noteId.isInValues(noteIds))).get();
    final tags = <NoteId, Set<TagId>>{};
    for (final r in rows) {
      (tags[r.noteId] ??= {}).add(r.tagId);
    }
    return tags;
  }

  /// Attaches a tag of the note's collection. Does nothing if it is
  /// attached already.
  Future<void> addTag(NoteId noteId, TagId tagId) =>
      addTagToNotes([noteId], tagId);

  /// Attaches a tag to notes of its collection, as [addTag] does. Throws if
  /// any of them does not exist or is in another collection, changing none.
  Future<void> addTagToNotes(Iterable<NoteId> noteIds, TagId tagId) =>
      _changes.write((hlc) async {
        final tag =
            await (_db.select(_db.tags)..where(
                  (t) => t.id.equalsValue(tagId) & _db.isVisibleTag(t.id),
                ))
                .getSingleOrNull();
        if (tag == null) {
          throw EntityNotFoundException('Tag $tagId does not exist');
        }
        final tagged =
            await (_db.select(_db.visibleNoteTags)..where(
                  (t) =>
                      t.tagId.equalsValue(tagId) & t.noteId.isInValues(noteIds),
                ))
                .map((r) => r.noteId)
                .get();
        for (final noteId in noteIds) {
          final note = await _noteRow(noteId);
          if (note == null) throw _notFound(noteId);
          if (tag.collectionId != note.collectionId) {
            throw CrossCollectionException(
              'Tag $tagId is in another collection than note $noteId',
            );
          }
          if (tagged.contains(noteId)) continue;
          // Re-adding a removed tag revives its tombstone.
          await _db
              .into(_db.noteTags)
              .insertOnConflictUpdate(
                NoteTagsCompanion.insert(
                  collectionId: note.collectionId,
                  noteId: noteId,
                  tagId: tagId,
                  hlc: hlc,
                  deleted: const Value(false),
                ),
              );
        }
      });

  Future<void> removeTag(NoteId noteId, TagId tagId) =>
      removeTagFromNotes([noteId], tagId);

  /// Removes a tag from those of [noteIds] that have it.
  Future<void> removeTagFromNotes(Iterable<NoteId> noteIds, TagId tagId) =>
      _changes.write(
        (hlc) =>
            (_db.update(_db.noteTags)..where(
                  (t) =>
                      t.noteId.isInValues(noteIds) &
                      t.tagId.equalsValue(tagId) &
                      t.deleted.equals(false),
                ))
                .write(
                  NoteTagsCompanion(
                    deleted: const Value(true),
                    hlc: Value(hlc),
                  ),
                ),
      );

  Future<NoteRow?> _noteRow(NoteId id) =>
      (_db.select(_db.notes)
            ..where((n) => n.id.equalsValue(id) & _db.isVisibleNote(n.id)))
          .getSingleOrNull();

  /// Checks [note] against its note type. [noteTypes] and [fieldIds] keep
  /// what was read, for checking more notes.
  Future<void> _requireNoteType(
    Note note, [
    Map<NoteTypeId, NoteTypeRow?>? noteTypes,
    Map<NoteTypeId, Set<FieldDefinitionId>>? fieldIds,
  ]) async {
    noteTypes ??= {};
    fieldIds ??= {};
    if (!noteTypes.containsKey(note.noteTypeId)) {
      noteTypes[note.noteTypeId] =
          await (_db.select(_db.noteTypes)..where(
                (t) =>
                    t.id.equalsValue(note.noteTypeId) &
                    _db.isVisibleNoteType(t.id),
              ))
              .getSingleOrNull();
    }
    final noteType = noteTypes[note.noteTypeId];
    if (noteType == null) {
      throw EntityNotFoundException(
        'Note type ${note.noteTypeId} does not exist',
      );
    }
    if (noteType.collectionId != note.collectionId) {
      throw CrossCollectionException(
        'Note type ${note.noteTypeId} is in another collection',
      );
    }
    final known = fieldIds[note.noteTypeId] ??= {
      for (final f
          in await (_db.select(_db.fieldDefinitions)..where(
                (f) =>
                    f.noteTypeId.equalsValue(note.noteTypeId) &
                    _db.isVisibleFieldDefinition(f.id),
              ))
              .get())
        f.id,
    };
    final unknown = note.fields.keys.where((id) => !known.contains(id));
    if (unknown.isNotEmpty) {
      throw NoteTypeMismatchException(
        'Fields ${unknown.join(', ')} are not fields of note type '
        '${note.noteTypeId}',
      );
    }
  }

  Future<Map<FieldDefinitionId, String>> _liveFields(NoteId noteId) async {
    final rows = await (_db.select(
      _db.visibleNoteFields,
    )..where((f) => f.noteId.equalsValue(noteId))).get();
    return {for (final f in rows) f.fieldId: f.value};
  }

  /// Inserts or updates [fields], reviving tombstoned values, and indexes
  /// them for search. Tombstoned values keep their index rows, which search
  /// skips through `note_fields`.
  Future<void> _writeFields(
    NoteId noteId,
    Map<FieldDefinitionId, String> fields,
    Hlc hlc,
  ) => _db.batch((b) => _addFields(b, noteId, fields, hlc));

  void _addFields(
    Batch b,
    NoteId noteId,
    Map<FieldDefinitionId, String> fields,
    Hlc hlc,
  ) {
    b.insertAllOnConflictUpdate(_db.noteFields, [
      for (final MapEntry(:key, :value) in fields.entries)
        NoteFieldsCompanion.insert(
          noteId: noteId,
          fieldId: key,
          value: value,
          hlc: hlc,
          deleted: const Value(false),
        ),
    ]);
    const row =
        '(SELECT rowid FROM note_fields WHERE note_id = ?1 AND field_id = ?2)';
    for (final MapEntry(:key, :value) in fields.entries) {
      final ids = [
        noteIdConverter.toSql(noteId),
        fieldDefinitionIdConverter.toSql(key),
      ];
      b.customStatement('DELETE FROM note_search WHERE rowid = $row', ids);
      b.customStatement(
        'INSERT INTO note_search (rowid, plain_text) SELECT $row, ?3',
        [...ids, plainTextOf(value)],
      );
    }
  }

  /// Loads the notes matching [filter] with their field values.
  Future<List<Note>> _query(
    Expression<bool> Function($NotesTable n) filter,
  ) async {
    final rows =
        await (_db.select(_db.notes)
              ..where((n) => filter(n) & _db.isVisibleNote(n.id))
              ..orderBy([(n) => OrderingTerm(expression: n.id)]))
            .get();
    if (rows.isEmpty) return const [];
    final fieldRows =
        await (_db.select(_db.visibleNoteFields).join([
              innerJoin(
                _db.notes,
                _db.notes.id.equalsExp(_db.visibleNoteFields.noteId),
              ),
            ])..where(filter(_db.notes)))
            .map((r) => r.readTable(_db.visibleNoteFields))
            .get();

    final fields = <NoteId, Map<FieldDefinitionId, String>>{};
    for (final f in fieldRows) {
      (fields[f.noteId] ??= {})[f.fieldId] = f.value;
    }
    return [
      for (final row in rows)
        Note(
          id: row.id,
          collectionId: row.collectionId,
          noteTypeId: row.noteTypeId,
          fields: fields[row.id] ?? const {},
          source: switch (row.sourceKind) {
            null => null,
            final kind => SourceAttribution(
              kind: kind,
              reference: row.sourceReference,
            ),
          },
        ),
    ];
  }
}

EntityNotFoundException _notFound(NoteId id) =>
    EntityNotFoundException('Note $id does not exist');
