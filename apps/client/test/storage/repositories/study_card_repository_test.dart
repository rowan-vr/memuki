import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/note.dart';
import 'package:memuki/domain/note_type.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/domain/study_card.dart';
import 'package:memuki/storage/repositories/repository_exceptions.dart';

import '../../helpers/test_database.dart';

void main() {
  late Repositories repos;
  late SeededCollection japanese;

  setUp(() async {
    repos = Repositories(openTestDatabase());
    japanese = await repos.seedCollection();
  });

  final now = DateTime.utc(2026, 10, 29, 12);
  final cutoff = DateTime.utc(2026, 10, 29, 18);

  Future<List<(StudyCard, SchedulingState?)>> candidates(DeckId deckId) =>
      repos.cards.queueCandidates(deckId, now: now, dueBefore: cutoff);

  test('new cards start in the new state', () async {
    final (_, card) = await japanese.addNote('猫');
    expect(await repos.cards.card(card.id), card);
    final state = await repos.cards.schedulingState(card.id);
    expect(state!.state, StudyCardState.newCard);
  });

  test('rejects a template of another note type', () async {
    final korean = await repos.seedCollection(name: 'Korean');
    final (note, _) = await japanese.addNote('猫');
    await expectLater(
      repos.cards.createCard(
        StudyCard(
          noteId: note.id,
          templateId: korean.noteType.templates.single.id,
          deckId: japanese.deck.id,
        ),
      ),
      throwsA(isA<NoteTypeMismatchException>()),
    );
  });

  test('cannot move to a deck of another collection', () async {
    final korean = await repos.seedCollection(name: 'Korean');
    final (_, card) = await japanese.addNote('猫');
    await expectLater(
      repos.cards.moveCard(card.id, korean.deck.id),
      throwsA(isA<CrossCollectionException>()),
    );
  });

  test('moves several cards, or none if one is missing', () async {
    final other = await japanese.addDeck('Other');
    final (_, cat) = await japanese.addNote('猫');
    final (_, dog) = await japanese.addNote('犬');
    final (_, gone) = await japanese.addNote('鳥');
    await repos.cards.deleteCard(gone.id);
    await expectLater(
      repos.cards.moveCards([cat.id, gone.id], other.id),
      throwsA(isA<EntityNotFoundException>()),
    );
    expect((await repos.cards.card(cat.id))!.deckId, japanese.deck.id);

    await repos.cards.moveCards([cat.id, dog.id], other.id);
    expect((await repos.cards.card(cat.id))!.deckId, other.id);
    expect((await repos.cards.card(dog.id))!.deckId, other.id);
  });

  test('cardsOfNotes lists the cards of the notes', () async {
    final (cat, catCard) = await japanese.addNote('猫');
    final (dog, dogCard) = await japanese.addNote('犬');
    await japanese.addNote('鳥');
    expect(
      await repos.cards.cardsOfNotes([cat.id, dog.id]),
      unorderedEquals([catCard, dogCard]),
    );
  });

  test('burnedCards lists burned cards below a deck, reviewed longest ago '
      'first, but not suspended or buried ones', () async {
    final child = await japanese.addDeck('Child', parentId: japanese.deck.id);
    final (_, older) = await japanese.addNote('older', deckId: child.id);
    final (_, newer) = await japanese.addNote('newer');
    final (_, suspended) = await japanese.addNote('suspended');
    final (_, buried) = await japanese.addNote('buried');
    await japanese.addNote('not burned');
    var event = 0;
    for (final card in [older, newer, suspended, buried]) {
      final state = (await repos.cards.schedulingState(card.id))!;
      final id = ReviewEventId.generate();
      await repos.reviews.append(
        ReviewEvent(
          id: id,
          studyCardId: card.id,
          kind: ReviewEventKind.burn,
          at: now.add(Duration(minutes: event++)),
          utcOffset: Duration.zero,
          stateBefore: StudyCardState.newCard,
          schedulerId: 'sm2',
          schedulerVersion: 1,
          presetVersionId: japanese.preset.version.id,
        ),
      );
      await repos.cards.saveSchedulingState(
        state.copyWith(state: StudyCardState.burned, lastEventId: id),
      );
    }
    await repos.cards.setSuspended([suspended.id], true);
    await repos.cards.setBuriedUntil([
      buried.id,
    ], now.add(const Duration(days: 1)));

    expect(await repos.cards.burnedCards(japanese.deck.id, now: now), [
      older.id,
      newer.id,
    ]);
    expect(await repos.cards.burnedCards(child.id, now: now), [older.id]);
  });

  test('cardsInDeck can include subdecks', () async {
    final child = await japanese.addDeck('Child', parentId: japanese.deck.id);
    final (_, top) = await japanese.addNote('top');
    final (_, nested) = await japanese.addNote('nested', deckId: child.id);

    expect(await repos.cards.cardsInDeck(japanese.deck.id), [top]);
    expect(
      await repos.cards.cardsInDeck(japanese.deck.id, includeSubdecks: true),
      unorderedEquals([top, nested]),
    );
  });

  test(
    'queueCandidates lists cards with their state in creation order',
    () async {
      final second = StudyCardTemplate(
        id: StudyCardTemplateId.generate(),
        name: 'Card 2',
      );
      // Listed before the first template, so position decides the order.
      await repos.noteTypes.updateNoteType(
        japanese.noteType.copyWith(
          templates: [second, ...japanese.noteType.templates],
        ),
      );
      final child = await japanese.addDeck('Child', parentId: japanese.deck.id);
      final (older, olderCard) = await japanese.addNote('猫', deckId: child.id);
      final (_, newerCard) = await japanese.addNote('犬');
      final secondCard = StudyCard(
        noteId: older.id,
        templateId: second.id,
        deckId: japanese.deck.id,
      );
      await repos.cards.createCard(secondCard);
      final state = SchedulingState(
        studyCardId: newerCard.id,
        state: StudyCardState.review,
        due: DateTime.utc(2026, 10, 29),
        interval: const Duration(days: 3),
        ease: 2.5,
      );
      await repos.cards.saveSchedulingState(state);

      final listed = await candidates(japanese.deck.id);
      expect(listed.map((e) => e.$1), [secondCard, olderCard, newerCard]);
      expect(listed.last.$2, state);
      expect(listed.first.$2!.state, StudyCardState.newCard);
      expect(await candidates(child.id), hasLength(1));
    },
  );

  test('queueCandidates lists only new cards and cards due before a '
      'time', () async {
    Future<StudyCard> withState(StudyCardState state, {DateTime? due}) async {
      final (_, card) = await japanese.addNote('${state.name} $due');
      await repos.cards.saveSchedulingState(
        SchedulingState(studyCardId: card.id, state: state, due: due),
      );
      return card;
    }

    final newCard = await withState(StudyCardState.newCard);
    final dueReview = await withState(
      StudyCardState.review,
      due: cutoff.subtract(const Duration(days: 1)),
    );
    final dueLearning = await withState(
      StudyCardState.learning,
      due: cutoff.subtract(const Duration(minutes: 1)),
    );
    await withState(StudyCardState.review, due: cutoff);
    await withState(StudyCardState.burned);

    final listed = await candidates(japanese.deck.id);
    expect(listed.map((e) => e.$1), [newCard, dueReview, dueLearning]);
  });

  test('queueCandidates leaves out suspended cards and cards buried '
      'until later', () async {
    final (_, suspended) = await japanese.addNote('猫');
    final (_, buried) = await japanese.addNote('犬');
    final (_, unburied) = await japanese.addNote('鳥');
    await repos.cards.setSuspended([suspended.id], true);
    await repos.cards.setBuriedUntil([
      buried.id,
    ], now.add(const Duration(minutes: 1)));
    await repos.cards.setBuriedUntil([unburied.id], now);

    final listed = await candidates(japanese.deck.id);
    expect(listed.map((e) => e.$1.id), [unburied.id]);
  });

  group('status', () {
    test('suspending and burying are stored and undone', () async {
      final (_, card) = await japanese.addNote('猫');
      final until = DateTime.utc(2026, 10, 30, 18);
      await repos.cards.setSuspended([card.id], true);
      await repos.cards.setBuriedUntil([card.id], until);
      expect(
        await repos.cards.card(card.id),
        card.copyWith(suspended: true, buriedUntil: until),
      );

      await repos.cards.setSuspended([card.id], false);
      await repos.cards.setBuriedUntil([card.id], null);
      expect(await repos.cards.card(card.id), card);
    });

    test('changes are timestamped for sync', () async {
      final (_, card) = await japanese.addNote('猫');
      final before =
          (await repos.db.select(repos.db.studyCards).getSingle()).hlc;
      await repos.cards.setSuspended([card.id], true);
      final after =
          (await repos.db.select(repos.db.studyCards).getSingle()).hlc;
      expect(after.compareTo(before), greaterThan(0));
    });

    test('a missing card changes none of them', () async {
      final (_, card) = await japanese.addNote('猫');
      final missing = StudyCardId.derive(
        NoteId.generate(),
        StudyCardTemplateId.generate(),
      );
      await expectLater(
        repos.cards.setSuspended([card.id, missing], true),
        throwsA(isA<EntityNotFoundException>()),
      );
      expect((await repos.cards.card(card.id))!.suspended, isFalse);
    });

    test('a recreated card takes the given status', () async {
      final second = StudyCardTemplate(
        id: StudyCardTemplateId.generate(),
        name: 'Card 2',
      );
      await repos.noteTypes.updateNoteType(
        japanese.noteType.copyWith(
          templates: [...japanese.noteType.templates, second],
        ),
      );
      final (note, _) = await japanese.addNote('猫');
      final card = StudyCard(
        noteId: note.id,
        templateId: second.id,
        deckId: japanese.deck.id,
      );
      await repos.cards.createCard(card);
      await repos.cards.setSuspended([card.id], true);
      await repos.cards.deleteCard(card.id);
      await repos.cards.createCard(card);
      expect((await repos.cards.card(card.id))!.suspended, isFalse);
    });
  });

  test('watching a deck emits when a deck above it is deleted', () async {
    final child = await japanese.addDeck('Child', parentId: japanese.deck.id);
    final (_, card) = await japanese.addNote('猫', deckId: child.id);
    final cards = repos.cards.watchCardsInDeck(child.id);
    expect(
      cards,
      emitsInOrder([
        [card],
        isEmpty,
      ]),
    );
    await pumpEventQueue();
    await repos.collections.deleteDeck(japanese.deck.id);
  });

  test('scheduling state is saved and replaced', () async {
    final (_, card) = await japanese.addNote('猫');
    final event = ReviewEvent(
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
    );
    await repos.reviews.append(event);
    final state = SchedulingState(
      studyCardId: card.id,
      state: StudyCardState.learning,
      due: DateTime.utc(2026, 10, 29, 0, 10),
      interval: const Duration(minutes: 10),
      step: 1,
      reviewCount: 1,
      lastEventId: event.id,
    );
    await repos.cards.saveSchedulingState(state);
    expect(await repos.cards.schedulingState(card.id), state);

    await repos.cards.deleteCard(card.id);
    expect(await repos.cards.card(card.id), isNull);
  });

  group('createCards', () {
    Future<Note> note(String front) async {
      final note = Note(
        id: NoteId.generate(),
        collectionId: japanese.id,
        noteTypeId: japanese.noteType.id,
        fields: {japanese.noteType.fields.first.id: front},
      );
      await repos.notes.createNote(note);
      return note;
    }

    StudyCard card(Note note, {DeckId? deck, StudyCardTemplateId? template}) =>
        StudyCard(
          noteId: note.id,
          templateId: template ?? japanese.noteType.templates.single.id,
          deckId: deck ?? japanese.deck.id,
        );

    test('creates cards with new states as one change', () async {
      final cards = [card(await note('猫')), card(await note('犬'))];
      await repos.cards.createCards(cards);
      for (final c in cards) {
        expect(await repos.cards.card(c.id), c);
        expect(
          (await repos.cards.schedulingState(c.id))?.state,
          StudyCardState.newCard,
        );
      }
    });

    test('creates none when any is invalid', () async {
      final good = card(await note('猫'));
      final other = await repos.seedCollection(name: 'Other');
      for (final (bad, error) in [
        (
          StudyCard(
            noteId: NoteId.generate(),
            templateId: japanese.noteType.templates.single.id,
            deckId: japanese.deck.id,
          ),
          isA<EntityNotFoundException>(),
        ),
        (
          card(await note('犬'), template: StudyCardTemplateId.generate()),
          isA<EntityNotFoundException>(),
        ),
        (
          card(await note('鳥'), template: other.noteType.templates.single.id),
          isA<NoteTypeMismatchException>(),
        ),
        (
          card(await note('魚'), deck: DeckId.generate()),
          isA<EntityNotFoundException>(),
        ),
        (
          card(await note('虫'), deck: other.deck.id),
          isA<CrossCollectionException>(),
        ),
        (good, isA<DuplicateEntityException>()),
      ]) {
        await expectLater(repos.cards.createCards([good, bad]), throwsA(error));
      }
      expect(await repos.cards.card(good.id), isNull);
    });
  });

  test(
    'saveSchedulingStates saves several, or none for a missing card',
    () async {
      final (_, cat) = await japanese.addNote('猫');
      final (_, dog) = await japanese.addNote('犬');
      final states = [
        for (final c in [cat, dog])
          SchedulingState(
            studyCardId: c.id,
            state: StudyCardState.review,
            interval: const Duration(days: 3),
          ),
      ];
      await repos.cards.saveSchedulingStates(states);
      expect(await repos.cards.schedulingState(dog.id), states.last);
      await expectLater(
        repos.cards.saveSchedulingStates([
          states.first.copyWith(interval: const Duration(days: 9)),
          SchedulingState(
            studyCardId: StudyCardId.derive(
              NoteId.generate(),
              StudyCardTemplateId.generate(),
            ),
            state: StudyCardState.review,
          ),
        ]),
        throwsA(isA<EntityNotFoundException>()),
      );
      expect(await repos.cards.schedulingState(cat.id), states.first);
    },
  );
}
