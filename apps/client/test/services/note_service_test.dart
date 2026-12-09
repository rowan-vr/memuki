import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/collection.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/note.dart';
import 'package:memuki/domain/note_type.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/l10n/generated/app_localizations_en.dart';
import 'package:memuki/scheduler/schedulers.dart';
import 'package:memuki/services/built_in_note_types.dart';
import 'package:memuki/services/note_service.dart';
import 'package:memuki/services/review_service.dart';

import '../helpers/test_database.dart';

void main() {
  late Repositories repos;
  late NoteService service;
  late Collection collection;
  late Deck deck;
  late NoteType noteType;
  late FieldDefinition word;
  late FieldDefinition meaning;
  late StudyCardTemplate recognition;
  late StudyCardTemplate recall;

  setUp(() async {
    final db = openTestDatabase();
    repos = Repositories(db);
    service = NoteService(
      db: db,
      collections: repos.collections,
      noteTypes: repos.noteTypes,
      notes: repos.notes,
      cards: repos.cards,
    );
    collection = Collection(id: CollectionId.generate(), name: 'Japanese');
    deck = Deck(
      id: DeckId.generate(),
      collectionId: collection.id,
      name: 'Vocab',
    );
    word = FieldDefinition(id: FieldDefinitionId.generate(), name: 'Word');
    meaning = FieldDefinition(
      id: FieldDefinitionId.generate(),
      name: 'Meaning',
    );
    recognition = StudyCardTemplate(
      id: StudyCardTemplateId.generate(),
      name: 'Recognition',
      source: '{front | {field Word}}\n{back | {field Meaning}}',
    );
    recall = StudyCardTemplate(
      id: StudyCardTemplateId.generate(),
      name: 'Recall',
      source: '{front | {field Meaning}}\n{back | {field Word}}',
    );
    noteType = NoteType(
      id: NoteTypeId.generate(),
      collectionId: collection.id,
      name: 'Words',
      fields: [word, meaning],
      templates: [recognition, recall],
      duplicateCheck: word.id,
    );
    await repos.collections.createCollection(collection);
    await repos.collections.createDeck(deck);
    await repos.noteTypes.createNoteType(noteType);
  });

  Note note(Map<FieldDefinitionId, String> fields, {NoteId? id}) => Note(
    id: id ?? NoteId.generate(),
    collectionId: collection.id,
    noteTypeId: noteType.id,
    fields: fields,
  );

  Future<Set<StudyCardTemplateId>> templatesOf(NoteId id) async => {
    for (final c in await repos.cards.cardsOfNote(id)) c.templateId,
  };

  test('a collection is made with the note types given', () async {
    final other = Collection(id: CollectionId.generate(), name: 'Korean');
    await service.createCollection(
      other,
      builtInNoteTypes(AppLocalizationsEn()),
    );
    final types = await repos.noteTypes.noteTypes(other.id);
    expect(types.map((t) => t.name), [
      'Basic',
      'Basic + reverse',
      'Cloze',
      'Typed answer',
      'Vocabulary',
    ]);
  });

  test('a new note gets the cards it makes, in the given deck', () async {
    final n = note({word.id: '猫'});
    await service.createNote(n, deck.id);
    final cards = await repos.cards.cardsOfNote(n.id);
    expect(cards.map((c) => c.templateId), [recognition.id]);
    expect(cards.single.deckId, deck.id);
  });

  test('an edit adds and removes cards, keeping history', () async {
    final n = note({word.id: '猫'});
    await service.createNote(n, deck.id);
    await service.updateNote(
      n.copyWith(fields: {word.id: '猫', meaning.id: 'cat'}),
    );
    expect(await templatesOf(n.id), {recognition.id, recall.id});

    final recallCard = StudyCardId.derive(n.id, recall.id);
    final reviews = ReviewService(
      db: repos.db,
      collections: repos.collections,
      presets: repos.presets,
      cards: repos.cards,
      notes: repos.notes,
      tags: repos.tags,
      reviews: repos.reviews,
      schedulers: allSchedulers,
    );
    await reviews.review(recallCard, Grade.good);

    await service.updateNote(n.copyWith(fields: {meaning.id: 'cat'}));
    expect(await templatesOf(n.id), {recall.id});
    await service.updateNote(
      n.copyWith(fields: {word.id: '犬', meaning.id: 'cat'}),
    );
    expect(await templatesOf(n.id), {recognition.id, recall.id});
    expect(await repos.reviews.history(recallCard), hasLength(1));
  });

  test('a cloze note has a card per number, following edits', () async {
    final cloze = builtInNoteTypes(AppLocalizationsEn())
        .firstWhere((t) => t.name == 'Cloze')
        .build(collection.id);
    await repos.noteTypes.createNoteType(cloze);
    final text = cloze.fields.first.id;
    final made = Note(
      id: NoteId.generate(),
      collectionId: collection.id,
      noteTypeId: cloze.id,
      fields: {text: '{cloze 1 | a} {cloze 2 | b}'},
    );
    Future<Set<int>> numbers() async => {
      for (final c in await repos.cards.cardsOfNote(made.id)) c.cloze,
    };

    await service.createNote(made, deck.id);
    expect(await numbers(), {1, 2});
    final first = (await repos.cards.cardsOfNote(made.id))
        .firstWhere((c) => c.cloze == 1)
        .id;

    await service.updateNote(
      made.copyWith(fields: {text: '{cloze 1 | a} b {cloze 3 | c}'}),
    );
    expect(await numbers(), {1, 3});
    expect(
      (await repos.cards.cardsOfNote(made.id)).map((c) => c.id),
      contains(first),
    );
  });

  test('a note that would make no cards keeps the ones it has', () async {
    final n = note({word.id: '猫'});
    await service.createNote(n, deck.id);
    await service.updateNote(n.copyWith(fields: {}));
    expect(await templatesOf(n.id), {recognition.id});
    expect(await repos.notes.note(n.id), isNotNull);
  });

  test('removing a template hides its cards; others keep their progress, '
      'and its cards come back with their history', () async {
    final n = note({word.id: '猫', meaning.id: 'cat'});
    await service.createNote(n, deck.id);
    final reviews = ReviewService(
      db: repos.db,
      collections: repos.collections,
      presets: repos.presets,
      cards: repos.cards,
      notes: repos.notes,
      tags: repos.tags,
      reviews: repos.reviews,
      schedulers: allSchedulers,
    );
    final recognitionCard = StudyCardId.derive(n.id, recognition.id);
    final recallCard = StudyCardId.derive(n.id, recall.id);
    await reviews.review(recognitionCard, Grade.good);
    await reviews.review(recallCard, Grade.good);
    final kept = await repos.cards.schedulingState(recognitionCard);

    await service.saveNoteType(noteType.copyWith(templates: [recognition]));
    expect(await templatesOf(n.id), {recognition.id});
    expect(await repos.cards.schedulingState(recognitionCard), kept);

    await service.saveNoteType(noteType);
    expect(await templatesOf(n.id), {recognition.id, recall.id});
    expect(await repos.reviews.history(recallCard), hasLength(1));
    expect(await repos.reviews.history(recognitionCard), hasLength(1));
  });

  test('saving a note type gives its notes the cards it now makes', () async {
    final n = note({word.id: '猫'});
    await service.createNote(n, deck.id);
    final reading = StudyCardTemplate(
      id: StudyCardTemplateId.generate(),
      name: 'Reading',
      source: '{front | Read: {field Word}}\n{back |}',
    );
    final changed = noteType.copyWith(templates: [reading, recall]);

    expect(await service.cardsRemovedBy(changed), 1);
    await service.saveNoteType(changed);
    final cards = await repos.cards.cardsOfNote(n.id);
    expect(cards.map((c) => c.templateId), [reading.id]);
    expect(cards.single.deckId, deck.id);
    expect(await repos.notes.note(n.id), isNotNull);
  });

  test('cardsRemovedBy counts cards a changed rule no longer makes', () async {
    final n = note({word.id: '猫'});
    await service.createNote(n, deck.id);
    final requiring = recognition.copyWith(
      source: '${recognition.source}\n{requires Meaning}',
    );
    expect(
      await service.cardsRemovedBy(
        noteType.copyWith(templates: [requiring, recall]),
      ),
      0,
      reason: 'a note that would make no cards keeps them',
    );
    await service.updateNote(
      n.copyWith(fields: {word.id: '猫', meaning.id: 'cat'}),
    );
    final words = noteType.copyWith(
      templates: [
        recognition,
        recall.copyWith(source: '{front |}{back |}'),
      ],
    );
    expect(await service.cardsRemovedBy(words), 1);
  });

  test('duplicates are found by text in the duplicate-check field', () async {
    final first = note({word.id: '{em | 猫}'});
    await service.createNote(first, deck.id);

    expect(await service.isDuplicate(note({word.id: ' 猫 '}), noteType), isTrue);
    expect(await service.isDuplicate(first, noteType), isFalse);
    expect(await service.isDuplicate(note({word.id: '犬'}), noteType), isFalse);
    expect(await service.isDuplicate(note({}), noteType), isFalse);
    expect(
      await service.isDuplicate(
        note({word.id: '猫'}),
        noteType.copyWith(duplicateCheck: null),
      ),
      isFalse,
    );
  });

  test('defaultDeck is the first deck, or a new one', () async {
    expect(await service.defaultDeck(collection.id, 'Default'), deck.id);
    final empty = Collection(id: CollectionId.generate(), name: 'Empty');
    await repos.collections.createCollection(empty);
    final made = await service.defaultDeck(empty.id, 'Default');
    expect((await repos.collections.deck(made))!.name, 'Default');
    expect(await service.defaultDeck(empty.id, 'Default'), made);
  });

  test('recent notes are the most recently changed first', () async {
    final a = note({word.id: 'a'});
    final b = note({word.id: 'b'});
    await service.createNote(a, deck.id);
    await service.createNote(b, deck.id);
    expect(
      (await repos.notes.watchRecentNotes(collection.id, 5).first).map(
        (n) => n.id,
      ),
      [b.id, a.id],
    );
    await service.updateNote(a.copyWith(fields: {word.id: 'a2'}));
    expect(
      (await repos.notes.watchRecentNotes(collection.id, 1).first).map(
        (n) => n.id,
      ),
      [a.id],
    );
  });

  test('syncing cards gives notes the cards a pulled template makes, and '
      'removes those of a pulled removal', () async {
    final pair = note({word.id: '猫', meaning.id: 'cat'});
    await service.createNote(pair, deck.id);
    // Pulled: another device removed Recall and added Reading; applying rows
    // changes the note type without its cards.
    final reading = StudyCardTemplate(
      id: StudyCardTemplateId.generate(),
      name: 'Reading',
      source: '{front | {field Word}}\n{back |}',
    );
    await repos.noteTypes.updateNoteType(
      noteType.copyWith(templates: [recognition, reading]),
    );

    await service.syncCards({noteType.id: null});

    final cards = await repos.cards.cardsOfNote(pair.id);
    expect(
      cards.map((c) => c.templateId),
      unorderedEquals([recognition.id, reading.id]),
    );
    expect(cards.map((c) => c.deckId).toSet(), {deck.id});
  });

  test('syncing cards only touches the notes listed', () async {
    final first = note({word.id: '猫', meaning.id: 'cat'});
    final second = note({word.id: '犬', meaning.id: 'dog'});
    await service.createNote(first, deck.id);
    await service.createNote(second, deck.id);
    final reading = StudyCardTemplate(
      id: StudyCardTemplateId.generate(),
      name: 'Reading',
      source: '{front | {field Word}}\n{back |}',
    );
    await repos.noteTypes.updateNoteType(
      noteType.copyWith(templates: [recognition, recall, reading]),
    );

    await service.syncCards({
      noteType.id: {first.id},
    });

    expect(await repos.cards.cardsOfNote(first.id), hasLength(3));
    expect(await repos.cards.cardsOfNote(second.id), hasLength(2));
  });
}
