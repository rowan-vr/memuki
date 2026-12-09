import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/scheduler/schedulers.dart';
import 'package:memuki/services/review_service.dart';
import 'package:memuki/storage/converters.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/sync/sync_store.dart';
import 'package:memuki/sync/proto/memuki/sync/v1/rows.pb.dart' as pb;

import '../../helpers/test_database.dart';

void main() {
  late Repositories a;
  late Repositories b;
  late SyncStore storeA;
  late SyncStore storeB;
  late SeededCollection seeded;

  setUp(() async {
    a = Repositories(openTestDatabase());
    b = Repositories(openTestDatabase());
    storeA = SyncStore(a.db);
    storeB = SyncStore(b.db);
    seeded = await a.seedCollection();
  });

  /// Moves A's outbox to B, as a push and a pull would.
  Future<List<pb.Row>> sendToB([int seq = 1]) async {
    final rows = await storeA.outboxRows(seeded.id);
    await storeA.clearPushed(rows);
    await storeB.apply(seeded.id, seq, rows);
    return rows;
  }

  Future<int> count(MemukiDatabase db, String sql) async =>
      (await db.customSelect('SELECT count(*) AS c FROM ($sql)').getSingle())
          .read<int>('c');

  ReviewService reviewsOf(Repositories repos) => ReviewService(
    db: repos.db,
    collections: repos.collections,
    presets: repos.presets,
    cards: repos.cards,
    notes: repos.notes,
    tags: repos.tags,
    reviews: repos.reviews,
    schedulers: allSchedulers,
  );

  test('rows from one device recreate its data on another', () async {
    final (note, card) = await seeded.addNote('hello');
    final tag = await seeded.addTag('verbs');
    await a.notes.addTag(note.id, tag.id);

    final rows = await sendToB();

    // Composite keys (note fields, note tags) come along too.
    expect(rows.map((r) => r.table), containsAll(['note_fields', 'note_tags']));
    expect(await b.notes.note(note.id), await a.notes.note(note.id));
    expect((await b.cards.card(card.id))?.noteId, note.id);
    expect(await storeA.outboxRows(seeded.id), isEmpty);
    // Applied rows are not pushed back.
    expect(await storeB.outboxRows(seeded.id), isEmpty);
    expect((await storeB.state(seeded.id))?.lastSeq, 1);
  });

  test('a row replaces the local one only when newer', () async {
    final (note, _) = await seeded.addNote('old');
    final rows = await sendToB();
    await a.notes.updateNote(
      note.copyWith(fields: {seeded.noteType.fields.first.id: 'new'}),
    );
    await sendToB(2);
    expect((await b.notes.note(note.id))!.fields.values, ['new']);

    // The first rows again (older): nothing changes.
    await storeB.apply(seeded.id, 3, rows);
    expect((await b.notes.note(note.id))!.fields.values, ['new']);
  });

  test('a newer remote row drops the local change it beat', () async {
    final (note, _) = await seeded.addNote('a');
    await sendToB();
    await b.notes.updateNote(
      note.copyWith(fields: {seeded.noteType.fields.first.id: 'b'}),
    );
    await a.notes.updateNote(
      note.copyWith(fields: {seeded.noteType.fields.first.id: 'a2'}),
    );
    await sendToB(2);

    expect((await b.notes.note(note.id))!.fields.values, ['a2']);
    expect(
      (await storeB.outboxRows(seeded.id)).where((r) => r.table == 'notes'),
      isEmpty,
    );
  });

  test('unknown tables and columns are ignored', () async {
    final (note, _) = await seeded.addNote('hello');
    final rows = await storeA.outboxRows(seeded.id);
    final noteRow = rows.firstWhere((r) => r.table == 'notes');
    noteRow.columns['added_later'] = pb.Value(text: 'x');
    await storeB.apply(seeded.id, 1, [
      ...rows,
      pb.Row(table: 'added_later', key: [1], hlc: noteRow.hlc),
    ]);
    expect((await b.notes.note(note.id))?.id, note.id);
  });

  test('review events and their cards rebuild from scratch', () async {
    final (_, card) = await seeded.addNote('hello');
    await reviewsOf(a).review(card.id, Grade.good);
    final rows = await sendToB();

    // B has no scheduling state for the card yet: sync builds it.
    expect(await storeB.cardsWithoutState(), {
      seeded.id: [card.id],
    });
    // Review events are never updated: the same events again change nothing.
    await storeB.apply(seeded.id, 2, rows);
    expect(await count(b.db, 'SELECT * FROM review_events'), 1);
  });

  test('keeps the search index in step with field values', () async {
    final (note, _) = await seeded.addNote('tomorrow');
    await sendToB();
    const match =
        "SELECT * FROM note_search WHERE note_search MATCH 'tomorrow'";
    expect(await count(b.db, match), 1);

    await a.notes.updateNote(
      note.copyWith(fields: {seeded.noteType.fields.first.id: 'later'}),
    );
    await sendToB(2);
    expect(await count(b.db, match), 0);
    expect(
      await count(
        b.db,
        "SELECT * FROM note_search WHERE note_search MATCH 'later'",
      ),
      1,
    );
  });

  test('a row that breaks a constraint is skipped, the rest applied', () async {
    final (note, card) = await seeded.addNote('hello');
    final rows = await sendToB();
    // Another card for the same note and template, as if made on A at the
    // same time: B's unique key (note, template, cloze) already has one.
    final newer = a.db.clock.tick().toString();
    final duplicate =
        rows.firstWhere((r) => r.table == 'study_cards').deepCopy()
          ..key = _uuid('${NoteId.generate()}')
          ..hlc = newer;
    duplicate.columns['id'] = pb.Value(blob: duplicate.key);
    final (other, _) = await seeded.addNote('other');
    final otherRows = await storeA.outboxRows(seeded.id);

    await storeB.apply(seeded.id, 2, [duplicate, ...otherRows]);

    expect(await count(b.db, 'SELECT * FROM study_cards'), 2);
    expect((await b.cards.card(card.id))?.noteId, note.id);
    expect((await b.notes.note(other.id))?.id, other.id);
  });

  test('advances past its own batch only when nothing came between', () async {
    await seeded.addNote('hello');
    await storeA.setPending(seeded.id, null, null);
    await storeA.advance(seeded.id, 1);
    expect((await storeA.state(seeded.id))!.lastSeq, 1);
    await storeA.advance(seeded.id, 3);
    expect((await storeA.state(seeded.id))!.lastSeq, 1);
  });

  test('clearing a push keeps entries changed since', () async {
    final (note, _) = await seeded.addNote('one');
    final rows = await storeA.outboxRows(seeded.id);
    await a.notes.updateNote(
      note.copyWith(fields: {seeded.noteType.fields.first.id: 'two'}),
    );
    await storeA.clearPushed(rows);
    final left = await storeA.outboxRows(seeded.id);
    expect(left.map((r) => r.table), ['note_fields']);
  });

  test('a snapshot holds every row, tombstones included, and recreates the '
      'collection on another device', () async {
    final (kept, _) = await seeded.addNote('kept');
    final (gone, _) = await seeded.addNote('gone');
    await a.notes.deleteNote(gone.id);
    await storeA.clearPushed(await storeA.outboxRows(seeded.id));

    final rows = await storeA.allRows(seeded.id);
    expect(
      rows.where((r) => r.table == 'notes').map((r) => r.deleted),
      unorderedEquals([false, true]),
    );
    await storeB.apply(seeded.id, 7, rows);
    expect((await b.notes.note(kept.id))?.fields, kept.fields);
    expect(await count(b.db, 'SELECT * FROM notes WHERE deleted = 1'), 1);
    expect((await storeB.state(seeded.id))!.lastSeq, 7);
  });

  test(
    'starting over queues every row and forgets how far it synced',
    () async {
      await seeded.addNote('hello');
      await sendToB(5);
      await storeA.setPending(seeded.id, null, null);
      await storeA.advance(seeded.id, 1);
      await storeA.setEpoch(seeded.id, 42);
      expect((await storeA.state(seeded.id))!.epoch, 42);
      expect(await storeA.outboxRows(seeded.id), isEmpty);

      await storeA.reset(seeded.id);
      expect(await storeA.state(seeded.id), isNull);
      expect(
        (await storeA.outboxRows(seeded.id)).length,
        (await storeA.allRows(seeded.id)).length,
      );
    },
  );

  test('drops a never-synced collection without tombstones', () async {
    expect(await storeA.hasNotes(seeded.id), isFalse);
    await seeded.addNote('hello');
    expect(await storeA.hasNotes(seeded.id), isTrue);

    await storeA.drop(seeded.id);
    expect(await storeA.collections(), isEmpty);
    expect(await count(a.db, 'SELECT * FROM notes'), 0);
    expect(await count(a.db, 'SELECT * FROM outbox'), 0);
  });

  group('notes to give cards after a pull', () {
    test('a changed template means every note of its type', () async {
      final template = seeded.noteType.templates.first.id;
      final work = await storeA.notesToRecard(seeded.id, [
        pb.Row(
          table: 'study_card_templates',
          key: studyCardTemplateIdConverter.toSql(template),
        ),
      ]);
      expect(work, {seeded.noteType.id: null});
    });

    test('changed notes and field values mean those notes', () async {
      final (first, _) = await seeded.addNote('猫');
      final (second, _) = await seeded.addNote('犬');
      final field = seeded.noteType.fields.first.id;
      final work = await storeA.notesToRecard(seeded.id, [
        pb.Row(table: 'notes', key: noteIdConverter.toSql(first.id)),
        pb.Row(
          table: 'note_fields',
          key: [
            ...noteIdConverter.toSql(second.id),
            ...fieldDefinitionIdConverter.toSql(field),
          ],
        ),
        pb.Row(table: 'decks', key: deckIdConverter.toSql(seeded.deck.id)),
      ]);
      expect(work, {
        seeded.noteType.id: {first.id, second.id},
      });
    });

    test('a restored snapshot means every note', () async {
      expect(await storeA.notesToRecard(seeded.id, const [], all: true), {
        seeded.noteType.id: null,
      });
    });
  });
}

List<int> _uuid(String id) => [
  for (var i = 0; i < 32; i += 2)
    int.parse(id.replaceAll('-', '').substring(i, i + 2), radix: 16),
];
