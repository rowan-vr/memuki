import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/note.dart';
import 'package:memuki/domain/note_type.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/storage/repositories/repository_exceptions.dart';

import '../../helpers/test_database.dart';

void main() {
  late Repositories repos;
  late SeededCollection japanese;
  late FieldDefinitionId front;
  late FieldDefinitionId back;

  setUp(() async {
    repos = Repositories(openTestDatabase());
    japanese = await repos.seedCollection();
    front = japanese.noteType.fields[0].id;
    back = japanese.noteType.fields[1].id;
  });

  Note newNote(Map<FieldDefinitionId, String> fields) => Note(
    id: NoteId.generate(),
    collectionId: japanese.id,
    noteTypeId: japanese.noteType.id,
    fields: fields,
    source: SourceAttribution(
      kind: SourceKind.dictionary,
      reference: 'jmdict:1',
    ),
  );

  test('round-trips fields and source', () async {
    final note = newNote({front: '猫', back: 'cat'});
    await repos.notes.createNote(note);
    expect(await repos.notes.note(note.id), note);
  });

  test('updating replaces fields and drops missing ones', () async {
    final note = newNote({front: '猫', back: 'cat'});
    await repos.notes.createNote(note);
    final updated = note.copyWith(fields: {front: 'ねこ'}, source: null);
    await repos.notes.updateNote(updated);
    expect(await repos.notes.note(note.id), updated);
  });

  test('rejects fields of another note type', () async {
    await expectLater(
      repos.notes.createNote(newNote({FieldDefinitionId.generate(): 'x'})),
      throwsA(isA<NoteTypeMismatchException>()),
    );
  });

  test('cannot change its note type', () async {
    final note = newNote({front: '猫'});
    await repos.notes.createNote(note);
    final other = NoteType(
      id: NoteTypeId.generate(),
      collectionId: japanese.id,
      name: 'Other',
      fields: [FieldDefinition(id: front, name: 'Front')],
      templates: [
        StudyCardTemplate(id: StudyCardTemplateId.generate(), name: 'Card'),
      ],
    );
    await expectLater(
      repos.notes.updateNote(note.copyWith(noteTypeId: other.id)),
      throwsA(isA<NoteTypeMismatchException>()),
    );
  });

  test('cannot use a note type of another collection', () async {
    final korean = await repos.seedCollection(name: 'Korean');
    await expectLater(
      repos.notes.createNote(
        newNote({}).copyWith(noteTypeId: korean.noteType.id),
      ),
      throwsA(isA<CrossCollectionException>()),
    );
  });

  test('deleting one removes its cards and keeps their history', () async {
    final (note, card) = await japanese.addNote('猫');
    await repos.reviews.append(
      ReviewEvent(
        id: ReviewEventId.generate(),
        studyCardId: card.id,
        kind: ReviewEventKind.review,
        at: DateTime.utc(2026, 10, 29),
        utcOffset: Duration.zero,
        stateBefore: StudyCardState.newCard,
        grade: Grade.good,
        schedulerId: 'sm2',
        schedulerVersion: 1,
        presetVersionId: japanese.preset.version.id,
      ),
    );
    await repos.notes.deleteNote(note.id);
    expect(await repos.cards.card(card.id), isNull);
    expect(await repos.notes.note(note.id), isNull);
    expect(await repos.reviews.history(card.id), hasLength(1));
  });

  test('deletes several notes, or none if one is missing', () async {
    final (cat, _) = await japanese.addNote('猫');
    final (dog, _) = await japanese.addNote('犬');
    await expectLater(
      repos.notes.deleteNotes([cat.id, NoteId.generate()]),
      throwsA(isA<EntityNotFoundException>()),
    );
    expect(await repos.notes.note(cat.id), isNotNull);

    await repos.notes.deleteNotes([cat.id, dog.id]);
    expect(await repos.notes.note(cat.id), isNull);
    expect(await repos.notes.note(dog.id), isNull);
  });

  group('tags', () {
    test('are attached once and can be removed', () async {
      final (note, _) = await japanese.addNote('猫');
      final tag = await japanese.addTag('animals');
      await repos.notes.addTag(note.id, tag.id);
      await repos.notes.addTag(note.id, tag.id);
      expect(await repos.notes.tagIds(note.id), {tag.id});
      await repos.notes.removeTag(note.id, tag.id);
      expect(await repos.notes.tagIds(note.id), isEmpty);
    });

    test('must be in the note\'s collection', () async {
      final korean = await repos.seedCollection(name: 'Korean');
      final (note, _) = await japanese.addNote('猫');
      final foreign = await korean.addTag('animals');
      await expectLater(
        repos.notes.addTag(note.id, foreign.id),
        throwsA(isA<CrossCollectionException>()),
      );
    });

    test('are added to and removed from several notes at once', () async {
      final (cat, _) = await japanese.addNote('猫');
      final (dog, _) = await japanese.addNote('犬');
      final (bird, _) = await japanese.addNote('鳥');
      final tag = await japanese.addTag('animals');
      await repos.notes.addTag(cat.id, tag.id);

      await repos.notes.addTagToNotes([cat.id, dog.id], tag.id);
      expect(await repos.notes.tagIds(cat.id), {tag.id});
      expect(await repos.notes.tagIds(dog.id), {tag.id});
      expect(await repos.notes.tagsOfNotes([dog.id, bird.id]), {
        dog.id: {tag.id},
      });
      expect(await repos.notes.tagsOfNotes([bird.id]), isEmpty);

      await repos.notes.removeTagFromNotes([cat.id, dog.id, bird.id], tag.id);
      expect(await repos.notes.tagsOfNotes([cat.id, dog.id]), isEmpty);
    });

    test('added to several notes changes none if one is missing', () async {
      final (cat, _) = await japanese.addNote('猫');
      final tag = await japanese.addTag('animals');
      await expectLater(
        repos.notes.addTagToNotes([cat.id, NoteId.generate()], tag.id),
        throwsA(isA<EntityNotFoundException>()),
      );
      expect(await repos.notes.tagIds(cat.id), isEmpty);
    });

    test('notesWithTag includes tags below it', () async {
      final grammar = await japanese.addTag('grammar');
      final particles = await japanese.addTag(
        'particles',
        parentId: grammar.id,
      );
      final (tagged, _) = await japanese.addNote('は');
      await japanese.addNote('untagged');
      await repos.notes.addTag(tagged.id, particles.id);

      expect(await repos.notes.notesWithTag(grammar.id), [tagged]);
    });
  });

  test('watching emits when a note is hidden by deleting its deck', () async {
    final (note, _) = await japanese.addNote('猫');
    final notes = repos.notes.watchNotes(japanese.id);
    expect(
      notes,
      emitsInOrder([
        [note],
        isEmpty,
      ]),
    );
    await pumpEventQueue();
    await repos.collections.deleteDeck(japanese.deck.id);
  });

  test('watching emits when a field changes', () async {
    final note = newNote({front: '猫'});
    await repos.notes.createNote(note);
    final fronts = repos.notes
        .watchNotes(japanese.id)
        .map((ns) => ns.single.fields[front]);
    expect(fronts, emitsThrough('ねこ'));
    await repos.notes.updateNote(note.copyWith(fields: {front: 'ねこ'}));
  });

  group('createNotes', () {
    Note note(String value, {NoteTypeId? type, SourceAttribution? source}) =>
        Note(
          id: NoteId.generate(),
          collectionId: japanese.id,
          noteTypeId: type ?? japanese.noteType.id,
          fields: {front: value},
          source: source,
        );

    test('creates notes with their fields as one change', () async {
      final notes = [note('猫'), note('犬')];
      await repos.notes.createNotes(notes);
      for (final n in notes) {
        expect(await repos.notes.note(n.id), n);
      }
    });

    test('creates none when any is invalid', () async {
      final good = note('猫');
      await expectLater(
        repos.notes.createNotes([good, note('犬', type: NoteTypeId.generate())]),
        throwsA(isA<EntityNotFoundException>()),
      );
      expect(await repos.notes.note(good.id), isNull);
    });

    test('notesBySource finds notes by reference prefix', () async {
      final anki = note(
        '猫',
        source: SourceAttribution(
          kind: SourceKind.import,
          reference: 'anki:abc',
        ),
      );
      await repos.notes.createNotes([anki, note('犬')]);
      final found = await repos.notes.notesBySource(japanese.id, 'anki:');
      expect(found.keys, ['anki:abc']);
      expect(found['anki:abc']!.note, anki);
      expect(found['anki:abc']!.changed.millisecondsSinceEpoch, greaterThan(0));
      expect(await repos.notes.notesBySource(japanese.id, 'other:'), isEmpty);
    });
  });
}
