import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/note_type.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/import/anki/anki_import_plan.dart';
import 'package:memuki/import/anki/anki_package.dart';
import 'package:memuki/l10n/generated/app_localizations_en.dart';
import 'package:memuki/scheduler/schedulers.dart';
import 'package:memuki/scheduler/steps_sm2/steps_sm2_config.dart';
import 'package:memuki/services/anki_import_service.dart';
import 'package:memuki/services/built_in_note_types.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/media/io_media_store.dart';
import 'package:memuki/storage/repositories/media_repository.dart';

import '../helpers/fixtures.dart';
import '../helpers/test_database.dart';

/// The modern export described in test/fixtures/anki/README.md: 10 notes,
/// 13 cards, 2 media files, and 4 graded reviews plus a manual change.
const _fixture = 'test/fixtures/anki/anki-export.apkg';

void main() {
  late Repositories repos;
  late AnkiImportService service;
  late AnkiPackage pkg;

  /// Uses [db], which may run a fixed clock.
  Future<void> open(MemukiDatabase db) async {
    repos = Repositories(db);
    final dir = await Directory.systemTemp.createTemp('memuki_anki_import');
    addTearDown(() => dir.delete(recursive: true));
    service = AnkiImportService(
      db: db,
      collections: repos.collections,
      tags: repos.tags,
      noteTypes: repos.noteTypes,
      notes: repos.notes,
      presets: repos.presets,
      cards: repos.cards,
      reviews: repos.reviews,
      media: MediaRepository(db, await IoMediaStore.open(dir)),
      schedulers: allSchedulers,
      now: () => DateTime.utc(2026, 12, 4, 12),
    );
  }

  setUp(() async {
    await open(openTestDatabase());
    pkg = AnkiPackage.open(_fixture);
    addTearDown(pkg.close);
  });

  AnkiImportPlan plan() => AnkiImportPlan(pkg);

  Future<AnkiImportResult> importNew() =>
      service.run(plan(), newCollection: 'Anki');

  /// The Memuki note type an import made for the Anki type [name].
  Future<NoteType> typeNamed(CollectionId collection, String name) async =>
      (await repos.noteTypes.noteTypes(collection))
          .firstWhere((t) => t.name == name);

  group('into a new collection', () {
    test('brings notes, cards, reviews and media', () async {
      final result = await importNew();
      expect(result.notes, 10);
      expect(result.cards, 13);
      expect(result.reviews, 4);
      expect(result.media, 2);
      expect(result.existingNotes, 0);
      final notes = await repos.notes.notes(result.collectionId);
      expect(notes, hasLength(10));
      final decks = await repos.collections.decks(result.collectionId);
      expect(decks.map((d) => d.name), containsAll(['Japanese']));
    });

    test(
      'converts fields, with furigana where the template shows it',
      () async {
        final result = await importNew();
        final type = await typeNamed(result.collectionId, 'Memuki Japanese');
        final reading = type.fields.firstWhere((f) => f.name == 'Reading').id;
        final notes = await repos.notes.notes(result.collectionId);
        expect(notes.map((n) => n.fields[reading]), contains('{ruby た | 食}べる'));
        final yomitan = await typeNamed(result.collectionId, 'Memuki Yomitan');
        final meaning = yomitan.fields
            .firstWhere((f) => f.name == 'Meaning')
            .id;
        expect(
          notes.map((n) => n.fields[meaning] ?? ''),
          contains(contains('{sense | {tag pos adj-i | 形}')),
        );
      },
    );

    test('carries Anki progress: due days and learning steps', () async {
      final result = await importNew();
      final notes = await repos.notes.notes(result.collectionId);
      final cards = await repos.cards.cardsOfNotes(notes.map((n) => n.id));
      final states = [
        for (final c in cards) await repos.cards.schedulingState(c.id),
      ];
      final review = pkg.cards.firstWhere((c) => c.type == 2);
      expect(
        states.map((s) => s?.due),
        contains(pkg.dayStart(review.due).toUtc()),
      );
      final learning = pkg.cards.firstWhere((c) => c.type == 1);
      final steps = StepsSm2Config().learningSteps.length;
      expect(
        states
            .where((s) => s?.state == StudyCardState.learning)
            .map((s) => s!.step),
        contains((steps - learning.left % 1000).clamp(0, steps - 1)),
      );
    });
  });

  group('again into the same collection', () {
    /// A plan mapping every Anki type onto the type the first import made.
    Future<AnkiImportPlan> remap(CollectionId collection) async {
      final again = plan();
      for (final t in again.noteTypes) {
        t.mapping = NoteTypeMapping(
          await typeNamed(collection, t.type.name),
          t.type,
        );
      }
      return again;
    }

    test('previews nothing new and duplicates nothing', () async {
      final first = await importNew();
      Future<int> eventCount() async {
        final notes = await repos.notes.notes(first.collectionId);
        final cards = await repos.cards.cardsOfNotes(notes.map((n) => n.id));
        return (await repos.reviews.eventsOf(cards.map((c) => c.id)))
            .ids
            .length;
      }

      final before = await eventCount();
      final again = await remap(first.collectionId);
      final preview = await service.preview(again, into: first.collectionId);
      expect(preview, (notes: 0, cards: 0, reviews: 0, existingNotes: 10));

      final result = await service.run(again, into: first.collectionId);
      expect(result.existingNotes, 10);
      expect(result.updatedNotes, 0);
      expect(result.cards, 0);
      expect(result.reviews, 0);
      expect(await repos.notes.notes(first.collectionId), hasLength(10));
      expect(await eventCount(), before);
    });

    test('takes Anki fields changed after Memuki changed them', () async {
      // Memuki writes at the fixture clock, before the Anki notes changed.
      final db = openFixtureDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      await open(db);
      final first = await importNew();
      final note = (await repos.notes.notes(first.collectionId)).first;
      final field = note.fields.keys.first;
      await repos.notes.updateNote(
        note.copyWith(fields: {...note.fields, field: 'edited'}),
      );

      final result = await service.run(
        await remap(first.collectionId),
        into: first.collectionId,
      );
      expect(result.updatedNotes, 1);
      expect((await repos.notes.note(note.id))!.fields, note.fields);
    });

    test('a note in another type than the mapping is left alone', () async {
      final first = await importNew();
      // Imported as new types again, so none of the earlier notes match.
      final preview = await service.preview(plan(), into: first.collectionId);
      expect(preview.existingNotes, 10);
      expect(preview.notes, 0);
      final result = await service.run(plan(), into: first.collectionId);
      expect(result.cards, 0);
      expect(await repos.notes.notes(first.collectionId), hasLength(10));
    });

    test('a new collection previews the whole plan', () async {
      final preview = await service.preview(plan());
      expect(preview.existingNotes, 0);
      expect(preview.notes, 10);
      expect(preview.cards, 13);
    });
  });

  test(
    'maps an Anki type onto a built-in, leaving out unmapped cards',
    () async {
      final again = plan();
      final reversed = again.noteTypes.firstWhere(
        (t) => t.type.name == 'Basic (and reversed card)',
      );
      final builtIn = builtInNoteTypes(
        AppLocalizationsEn(),
      )[1].build(CollectionId.generate());
      reversed.mapping = NoteTypeMapping(builtIn, reversed.type, create: true);
      reversed.mapping!.templates[1] = null;
      for (final t in again.noteTypes) {
        if (t != reversed) t.include = false;
      }
      expect(again.totals, (notes: 1, cards: 1, reviews: 1));

      final result = await service.run(again, newCollection: 'Mapped');
      final types = await repos.noteTypes.noteTypes(result.collectionId);
      expect(types.single.id, builtIn.id);
      final notes = await repos.notes.notes(result.collectionId);
      expect(notes.single.noteTypeId, builtIn.id);
      expect(notes.single.fields.values, containsAll(['hello', 'hola']));
      expect(result.cards, 1);
    },
  );
}
