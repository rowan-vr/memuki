import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/collection.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/media_asset.dart';
import 'package:memuki/domain/note.dart';
import 'package:memuki/domain/note_type.dart';
import 'package:memuki/domain/preset.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/domain/study_card.dart';

void main() {
  final collectionId = CollectionId.generate();

  group('names', () {
    test('must not be blank', () {
      expect(
        () => Collection(id: collectionId, name: ' '),
        throwsArgumentError,
      );
      expect(
        () => Deck(id: DeckId.generate(), collectionId: collectionId, name: ''),
        throwsArgumentError,
      );
    });

    test('are also checked by copyWith', () {
      final collection = Collection(id: collectionId, name: 'Japanese');
      expect(() => collection.copyWith(name: ''), throwsArgumentError);
    });
  });

  group('Deck and Tag', () {
    test('cannot be their own parent', () {
      final deckId = DeckId.generate();
      expect(
        () => Deck(
          id: deckId,
          collectionId: collectionId,
          parentId: deckId,
          name: 'Vocab',
        ),
        throwsArgumentError,
      );
      final tagId = TagId.generate();
      expect(
        () => Tag(
          id: tagId,
          collectionId: collectionId,
          parentId: tagId,
          name: 'grammar',
        ),
        throwsArgumentError,
      );
    });

    test('tag names may contain spaces', () {
      final tag = Tag(
        id: TagId.generate(),
        collectionId: collectionId,
        name: 'JLPT N3',
      );
      expect(tag.name, 'JLPT N3');
    });
  });

  group('NoteType', () {
    FieldDefinition field(String name) =>
        FieldDefinition(id: FieldDefinitionId.generate(), name: name);
    StudyCardTemplate template(String name) =>
        StudyCardTemplate(id: StudyCardTemplateId.generate(), name: name);

    NoteType noteType({
      List<FieldDefinition>? fields,
      List<StudyCardTemplate>? templates,
    }) => NoteType(
      id: NoteTypeId.generate(),
      collectionId: collectionId,
      name: 'Vocab',
      fields: fields ?? [field('Expression'), field('Meaning')],
      templates: templates ?? [template('Recognition')],
    );

    test('needs at least one field and one template', () {
      expect(() => noteType(fields: []), throwsArgumentError);
      expect(() => noteType(templates: []), throwsArgumentError);
    });

    test('rejects duplicate field names and IDs', () {
      expect(
        () => noteType(fields: [field('Expression'), field('Expression')]),
        throwsArgumentError,
      );
      final duplicate = field('Expression');
      expect(
        () => noteType(
          fields: [
            duplicate,
            duplicate.copyWith(name: 'Other'),
          ],
        ),
        throwsArgumentError,
      );
    });

    test('looks up fields by ID', () {
      final meaning = field('Meaning');
      final type = noteType(fields: [field('Expression'), meaning]);
      expect(type.field(meaning.id), meaning);
      expect(type.field(FieldDefinitionId.generate()), isNull);
    });

    test('fields default to text', () {
      expect(field('Expression').type, FieldType.text);
    });
  });

  group('Note', () {
    test('compares field values by content', () {
      final fieldId = FieldDefinitionId.generate();
      Note note() => Note(
        id: NoteId.parse('018f4a2b-1c3d-7e4f-8a5b-6c7d8e9f0a1b'),
        collectionId: collectionId,
        noteTypeId: NoteTypeId.parse('018f4a2b-1c3d-7e4f-8a5b-6c7d8e9f0a1c'),
        fields: {fieldId: '猫'},
      );
      expect(note(), note());
    });

    test('field values cannot be modified in place', () {
      final note = Note(
        id: NoteId.generate(),
        collectionId: collectionId,
        noteTypeId: NoteTypeId.generate(),
        fields: {},
      );
      expect(
        () => note.fields[FieldDefinitionId.generate()] = 'x',
        throwsUnsupportedError,
      );
    });
  });

  group('StudyCard', () {
    test('ID is derived from note and template', () {
      final card = StudyCard(
        noteId: NoteId.generate(),
        templateId: StudyCardTemplateId.generate(),
        deckId: DeckId.generate(),
      );
      expect(card.id, StudyCardId.derive(card.noteId, card.templateId));
      expect(card.copyWith(deckId: DeckId.generate()).id, card.id);
    });

    test('a cloze number makes a card of its own; 0 keeps the old ID', () {
      final card = StudyCard(
        noteId: NoteId.generate(),
        templateId: StudyCardTemplateId.generate(),
        deckId: DeckId.generate(),
      );
      // Pinned, so IDs made before cloze numbers stay the same.
      final note = NoteId.parse('01900000-0000-7000-8000-000000000001');
      final template = StudyCardTemplateId.parse(
        '01900000-0000-7000-8000-000000000002',
      );
      expect(
        StudyCardId.derive(note, template, cloze: 0),
        StudyCardId.derive(note, template),
      );
      final ids = {
        for (final n in [0, 1, 2, 256]) card.copyWith(cloze: n).id,
      };
      expect(ids, hasLength(4));
      expect(() => card.copyWith(cloze: -1), throwsArgumentError);
    });
  });

  group('MediaAsset', () {
    test('rejects negative sizes', () {
      expect(
        () => MediaAsset(
          collectionId: collectionId,
          hash: ContentHash.of([1, 2, 3]),
          mimeType: 'audio/mpeg',
          sizeBytes: -1,
        ),
        throwsArgumentError,
      );
    });
  });

  group('ReviewEvent', () {
    final studyCardId = StudyCardId.derive(
      NoteId.generate(),
      StudyCardTemplateId.generate(),
    );
    final at = DateTime.utc(2026, 10, 29, 9);

    ReviewEvent event({
      ReviewEventKind kind = ReviewEventKind.review,
      Grade? grade = Grade.good,
      DateTime? time,
      ReviewEventId? undoneEventId,
      Duration? responseTime,
      Duration utcOffset = Duration.zero,
    }) => ReviewEvent(
      id: ReviewEventId.generate(),
      studyCardId: studyCardId,
      kind: kind,
      at: time ?? at,
      utcOffset: utcOffset,
      stateBefore: StudyCardState.newCard,
      grade: grade,
      responseTime: responseTime,
      undoneEventId: undoneEventId,
      schedulerId: 'memuki.default',
      schedulerVersion: 1,
      presetVersionId: PresetVersionId.generate(),
    );

    test('accepts a graded review', () {
      expect(event().grade, Grade.good);
    });

    test('requires a UTC offset of whole minutes within 18 hours', () {
      expect(
        event(utcOffset: const Duration(hours: 5, minutes: 30)).utcOffset,
        const Duration(hours: 5, minutes: 30),
      );
      expect(
        event(utcOffset: const Duration(hours: -18)).utcOffset.inHours,
        -18,
      );
      expect(
        () => event(utcOffset: const Duration(hours: 19)),
        throwsArgumentError,
      );
      expect(
        () => event(utcOffset: const Duration(seconds: 30)),
        throwsArgumentError,
      );
    });

    test('requires a grade for reviews only', () {
      expect(() => event(grade: null), throwsArgumentError);
      expect(() => event(kind: ReviewEventKind.burn), throwsArgumentError);
      expect(event(kind: ReviewEventKind.burn, grade: null).grade, isNull);
    });

    test('undo events reference the undone event', () {
      expect(
        () => event(kind: ReviewEventKind.undo, grade: null),
        throwsArgumentError,
      );
      final undo = event(
        kind: ReviewEventKind.undo,
        grade: null,
        undoneEventId: ReviewEventId.generate(),
      );
      expect(undo.undoneEventId, isNotNull);
    });

    test('times must be UTC', () {
      expect(() => event(time: DateTime(2026, 10, 29)), throwsArgumentError);
    });

    test('response time must not be negative', () {
      expect(
        () => event(responseTime: const Duration(seconds: -1)),
        throwsArgumentError,
      );
    });
  });

  group('SchedulingState', () {
    final studyCardId = StudyCardId.derive(
      NoteId.generate(),
      StudyCardTemplateId.generate(),
    );

    test('defaults describe a new card', () {
      final state = SchedulingState(
        studyCardId: studyCardId,
        state: StudyCardState.newCard,
      );
      expect(state.due, isNull);
      expect(state.interval, Duration.zero);
      expect(state.reviewCount, 0);
    });

    test('rejects negative counters and local due times', () {
      expect(
        () => SchedulingState(
          studyCardId: studyCardId,
          state: StudyCardState.review,
          lapses: -1,
        ),
        throwsArgumentError,
      );
      expect(
        () => SchedulingState(
          studyCardId: studyCardId,
          state: StudyCardState.review,
          due: DateTime(2026, 11),
        ),
        throwsArgumentError,
      );
    });
  });

  group('Collection', () {
    test('requires a study day start of whole minutes within a day', () {
      Collection collection(Duration dayStart) => Collection(
        id: CollectionId.generate(),
        name: 'Japanese',
        dayStart: dayStart,
      );
      expect(
        collection(const Duration(hours: 4, minutes: 30)).dayStart,
        const Duration(hours: 4, minutes: 30),
      );
      expect(() => collection(const Duration(days: 1)), throwsArgumentError);
      expect(
        () => collection(const Duration(minutes: -1)),
        throwsArgumentError,
      );
      expect(() => collection(const Duration(seconds: 1)), throwsArgumentError);
    });
  });

  group('Preset', () {
    PresetVersion version({
      Duration? burnThreshold = const Duration(days: 365),
      int? leechThreshold = 8,
      int newCardsPerDay = 50,
    }) => PresetVersion(
      id: PresetVersionId.generate(),
      burnThreshold: burnThreshold,
      leechThreshold: leechThreshold,
      newCardsPerDay: newCardsPerDay,
    );

    test('requires a name', () {
      expect(
        () => Preset(
          id: PresetId.generate(),
          collectionId: CollectionId.generate(),
          name: '',
          version: version(),
        ),
        throwsArgumentError,
      );
    });

    test('allows burning and leeches to be disabled', () {
      final disabled = version(burnThreshold: null, leechThreshold: null);
      expect(disabled.burnThreshold, isNull);
      expect(disabled.leechThreshold, isNull);
    });

    test('rejects invalid thresholds and limits', () {
      expect(() => version(burnThreshold: Duration.zero), throwsArgumentError);
      expect(
        () => version(burnThreshold: const Duration(hours: 36)),
        throwsArgumentError,
      );
      expect(() => version(leechThreshold: 0), throwsArgumentError);
      expect(() => version(newCardsPerDay: -1), throwsArgumentError);
    });
  });
}
