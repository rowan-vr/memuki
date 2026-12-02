import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/storage/repositories/browse_repository.dart';

import '../../helpers/test_database.dart';

void main() {
  final now = DateTime.utc(2026, 12, 1, 12);
  late Repositories repos;
  late BrowseRepository browse;
  late SeededCollection japanese;

  setUp(() async {
    final db = openTestDatabase();
    repos = Repositories(db);
    browse = BrowseRepository(db, now: () => now);
    japanese = await repos.seedCollection();
  });

  BrowseQuery query({
    String text = '',
    DeckId? deckId,
    NoteTypeId? noteTypeId,
    TagId? tagId,
    CardFilter? cardFilter,
  }) => (
    collectionId: japanese.id,
    text: text,
    deckId: deckId,
    noteTypeId: noteTypeId,
    tagId: tagId,
    cardFilter: cardFilter,
  );

  Future<List<String>> found(BrowseQuery q) async => [
    for (final n in await browse.notes(q)) n.sortText,
  ];

  test(
    'lists notes newest first with their first field and card count',
    () async {
      await japanese.addNote('猫');
      await japanese.addNote('犬');
      final notes = await browse.notes(query());
      expect(notes.map((n) => n.sortText), ['犬', '猫']);
      expect(notes.first.cardCount, 1);
      expect(notes.first.cards.single, (
        template: japanese.noteType.templates.single.id,
        deck: japanese.deck.id,
        cloze: 0,
        state: StudyCardState.newCard,
        suspended: false,
        buriedUntil: null,
      ));
      expect(notes.first.noteTypeId, japanese.noteType.id);
    },
  );

  test('matches the plain text of fields, ignoring marks and ASCII case, '
      'with one-character queries', () async {
    await japanese.addNote('{ruby てんき | 天気} is weather');
    await japanese.addNote('猫');
    expect(await found(query(text: '天気')), ['天気 is weather']);
    expect(await found(query(text: 'WEATHER')), ['天気 is weather']);
    expect(await found(query(text: 'ruby')), isEmpty);
    expect(await found(query(text: '猫')), ['猫']);
  });

  test('matches wildcard characters literally', () async {
    await japanese.addNote('100%');
    await japanese.addNote('1000');
    expect(await found(query(text: '0%')), ['100%']);
    expect(await found(query(text: '_')), isEmpty);
  });

  test('follows edits and deletes', () async {
    final (note, _) = await japanese.addNote('猫');
    final front = japanese.noteType.fields.first.id;
    await repos.notes.updateNote(note.copyWith(fields: {front: '犬'}));
    expect(await found(query(text: '猫')), isEmpty);
    expect(await found(query(text: '犬')), ['犬']);

    await repos.notes.updateNote(note.copyWith(fields: {}));
    expect(await found(query(text: '犬')), isEmpty);

    await repos.notes.updateNote(note.copyWith(fields: {front: '鳥'}));
    await repos.notes.deleteNote(note.id);
    expect(await found(query(text: '鳥')), isEmpty);
    expect(await found(query()), isEmpty);
  });

  test('filters by deck and tag, including those below them', () async {
    final parent = await japanese.addDeck('Parent');
    final child = await japanese.addDeck('Child', parentId: parent.id);
    final (inChild, _) = await japanese.addNote('子', deckId: child.id);
    await japanese.addNote('他');
    final verbs = await japanese.addTag('verbs');
    final godan = await japanese.addTag('godan', parentId: verbs.id);
    await repos.notes.addTag(inChild.id, godan.id);

    expect(await found(query(deckId: parent.id)), ['子']);
    expect(await found(query(tagId: verbs.id)), ['子']);
    expect(await found(query(noteTypeId: japanese.noteType.id)), hasLength(2));
    expect(await found(query(noteTypeId: NoteTypeId.generate())), isEmpty);
  });

  test('filters by card state', () async {
    final (_, newCard) = await japanese.addNote('new');
    final (_, reviewCard) = await japanese.addNote('review');
    final (_, suspended) = await japanese.addNote('suspended');
    final (_, buried) = await japanese.addNote('buried');
    await repos.cards.saveSchedulingState(
      SchedulingState(
        studyCardId: reviewCard.id,
        state: StudyCardState.review,
        due: DateTime.utc(2026, 12, 3),
        interval: const Duration(days: 3),
        ease: 2.5,
      ),
    );
    await repos.cards.setSuspended([suspended.id], true);
    await repos.cards.setBuriedUntil([buried.id], DateTime.utc(2026, 12, 2));

    expect(await found(query(cardFilter: CardFilter.review)), ['review']);
    expect(await found(query(cardFilter: CardFilter.suspended)), ['suspended']);
    expect(await found(query(cardFilter: CardFilter.buried)), ['buried']);
    expect(await found(query(cardFilter: CardFilter.newCards)), [
      'buried',
      'suspended',
      'new',
    ]);
    expect(await found(query(cardFilter: CardFilter.burned)), isEmpty);

    final cards = await browse.cards(query(cardFilter: CardFilter.review));
    expect(cards.single.card, reviewCard);
    expect(cards.single.state, StudyCardState.review);
    expect(cards.single.due, DateTime.utc(2026, 12, 3));
    expect(cards.single.sortText, 'review');
    expect((await browse.cards(query())).map((c) => c.card.id), [
      buried.id,
      suspended.id,
      reviewCard.id,
      newCard.id,
    ]);
  });

  test('watching emits again after a change', () async {
    final stream = browse.watchNotes(query(text: '猫'));
    final emitted = expectLater(
      stream.map((notes) => notes.length),
      emitsInOrder([0, 1]),
    );
    await pumpEventQueue();
    await japanese.addNote('猫');
    await emitted;
  });

  test('returns field text only when filtered by note type', () async {
    await japanese.addNote('猫');
    final front = japanese.noteType.fields.first.id;
    expect((await browse.notes(query())).single.fields, isEmpty);
    final byType = query(noteTypeId: japanese.noteType.id);
    expect((await browse.notes(byType)).single.fields, {front: '猫'});
    expect((await browse.cards(byType)).single.fields, {front: '猫'});
  });

  test('previews the first non-empty field after the first', () async {
    final front = japanese.noteType.fields[0].id;
    final back = japanese.noteType.fields[1].id;
    final (note, card) = await japanese.addNote('猫');
    expect((await browse.notes(query())).single.previewText, '');
    expect((await browse.notes(query())).single.cards.single.deck, card.deckId);
    await repos.notes.updateNote(
      note.copyWith(fields: {front: '猫', back: 'cat'}),
    );
    expect((await browse.notes(query())).single.previewText, 'cat');
  });
}
