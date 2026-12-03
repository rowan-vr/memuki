import '../domain/ids.dart';
import '../domain/preset.dart';
import '../domain/review.dart';
import '../domain/review_history.dart';
import '../scheduler/scheduler_registry.dart';
import '../scheduler/scheduling_engine.dart';
import '../scheduler/study_day.dart';
import '../scheduler/study_queue.dart';
import '../storage/database.dart';
import '../storage/repositories/collection_repository.dart';
import '../storage/repositories/preset_repository.dart';
import '../storage/repositories/repository_exceptions.dart';
import '../storage/repositories/review_repository.dart';
import '../storage/repositories/study_card_repository.dart';
import 'review_service.dart' show DeviceNow, deviceNow;

/// Builds the study queue of a deck: what to show next and how much is left
/// today (see [StudyQueue]).
///
/// What was already studied today comes from the review history in effect
/// in the current study day, in the device's UTC offset, so an undo gives a
/// card's slot back. A review counts as a new card if the card was new
/// before it, and against the review limit if the card was in review, as
/// recorded on the event.
class StudyQueueService {
  StudyQueueService({
    required this._db,
    required this._collections,
    required this._presets,
    required this._cards,
    required this._reviews,
    required SchedulerRegistry schedulers,
    this._now = deviceNow,
  }) : _engine = SchedulingEngine(schedulers);

  final MemukiDatabase _db;
  final CollectionRepository _collections;
  final PresetRepository _presets;
  final StudyCardRepository _cards;
  final ReviewRepository _reviews;
  final SchedulingEngine _engine;
  final DeviceNow _now;

  /// The queue of [deckId] and the decks below it, now. Cards in [skip]
  /// are left out, e.g. those buried for the current study session only.
  ///
  /// [sessionStart] is when the current study session started. Studying a
  /// learning card buries its siblings only for that session by default, so
  /// without it such reviews bury nothing.
  Future<StudyQueue> queue(
    DeckId deckId, {
    Set<StudyCardId> skip = const {},
    DateTime? sessionStart,
  }) async {
    final studied = await _collections.deck(deckId);
    if (studied == null) {
      throw EntityNotFoundException('Deck $deckId does not exist');
    }
    return (await load(
      studied.collectionId,
    )).queueOf(deckId, now: _now().at, skip: skip, sessionStart: sessionStart);
  }

  /// The queue and burned card count of every deck of [collectionId], from
  /// one read of the collection.
  Future<Map<DeckId, ({StudyQueue queue, int burned})>> deckQueues(
    CollectionId collectionId,
  ) async {
    final source = await load(collectionId);
    final now = _now().at;
    final burned = await _cards.burnedCounts(
      source.presets.keys.toList(),
      now: now,
    );
    return {
      for (final deckId in source.presets.keys)
        deckId: (
          queue: source.queueOf(deckId, now: now),
          burned: source
              .subtree(deckId)
              .fold(0, (sum, id) => sum + (burned[id] ?? 0)),
        ),
    };
  }

  /// What the queues of [collectionId] are built from, read now.
  Future<QueueSource> load(CollectionId collectionId) =>
      _db.transaction(() async {
        final collection = (await _collections.collection(collectionId))!;
        final now = _now();
        final day = StudyDay(
          utcOffset: now.utcOffset,
          start: collection.dayStart,
        );
        final allDecks = await _collections.decks(collection.id);
        final presets = {
          for (final deck in allDecks)
            deck.id: (await _presets.effectivePreset(deck.id)).version,
        };
        // Learning cards due within the learn-ahead window can be shown even
        // when it reaches into tomorrow.
        final ahead = now.at.add(StudyQueue.learnAhead);
        final tomorrow = day.startAfter(now.at, 1);
        final cards = await _cards.queueCandidatesIn(
          presets.keys.toList(),
          now: now.at,
          dueBefore: ahead.isAfter(tomorrow) ? ahead : tomorrow,
        );
        final source = QueueSource._(
          day: day,
          parents: {for (final deck in allDecks) deck.id: deck.parentId},
          presets: presets,
          cards: [
            for (final (card, state) in cards)
              QueueCard(
                noteId: card.noteId,
                deckId: card.deckId,
                state: state ?? _engine.initial(card.id),
              ),
          ],
        );
        await _readStudiedToday(source, collection.id, day.startOf(now.at));
        return source;
      });

  /// The burned cards of [deckId] and the decks below it for a session of
  /// burned cards, the ones reviewed longest ago first. Daily limits and
  /// sibling burying do not apply to them.
  Future<List<StudyCardId>> burned(DeckId deckId) =>
      _cards.burnedCards(deckId, now: _now().at);

  /// Adds the reviews in effect since [since] to [source]. Only today's
  /// events are read: an undo always comes after the event it cancels, so
  /// whether one of today's events is in effect depends only on later
  /// events.
  Future<void> _readStudiedToday(
    QueueSource source,
    CollectionId collectionId,
    DateTime since,
  ) async {
    final events = await _reviews.eventsSince(collectionId, since);
    final cards = {
      for (final card in await _cards.cards(events.keys)) card.id: card,
    };
    for (final MapEntry(key: cardId, value: history) in events.entries) {
      final card = cards[cardId];
      if (card == null) continue;
      for (final event in ReviewHistory(history).actions) {
        if (event.kind != ReviewEventKind.review) continue;
        source._studied(
          card.id,
          card.noteId,
          card.deckId,
          event.stateBefore,
          event.at,
        );
      }
    }
  }
}

/// What the study queues of a collection are built from: its decks and
/// their presets, the cards a queue can show, and what was studied today.
/// Building a queue from it reads nothing, so one read serves every deck,
/// and a study session keeps it up to date after each answer.
final class QueueSource {
  QueueSource._({
    required this.day,
    required this._parents,
    required this.presets,
    required this._cards,
  }) {
    for (final MapEntry(key: id, value: parent) in _parents.entries) {
      if (parent != null) (_children[parent] ??= []).add(id);
    }
  }

  final StudyDay day;

  /// The effective preset of each deck.
  final Map<DeckId, PresetVersion> presets;

  final Map<DeckId, DeckId?> _parents;
  final _children = <DeckId, List<DeckId>>{};
  final List<QueueCard> _cards;
  final _newDone = <DeckId, int>{};
  final _reviewsDone = <DeckId, int>{};

  /// Today's reviews that may bury siblings, in order.
  final _studiedReviews =
      <({StudyCardId card, NoteId note, StudyCardState before, DateTime at})>[];

  /// [deckId] and the decks below it.
  Iterable<DeckId> subtree(DeckId deckId) sync* {
    final pending = [deckId];
    while (pending.isNotEmpty) {
      final id = pending.removeLast();
      yield id;
      pending.addAll(_children[id] ?? const []);
    }
  }

  void _studied(
    StudyCardId card,
    NoteId note,
    DeckId deck,
    StudyCardState before,
    DateTime at,
  ) {
    _studiedReviews.add((card: card, note: note, before: before, at: at));
    final done = switch (before) {
      StudyCardState.newCard => _newDone,
      StudyCardState.review => _reviewsDone,
      _ => null,
    };
    done?.update(deck, (n) => n + 1, ifAbsent: () => 1);
  }

  /// Records that [state] is the state of a card after it was reviewed at
  /// [at], as the review service saved it, so the next queue follows
  /// without reading again.
  void answered(SchedulingState state, DateTime at) {
    final i = _cards.indexWhere((c) => c.id == state.studyCardId);
    if (i < 0) return;
    final card = _cards[i];
    _studied(card.id, card.noteId, card.deckId, card.state.state, at);
    _cards[i] = QueueCard(
      noteId: card.noteId,
      deckId: card.deckId,
      state: state,
    );
  }

  /// The queue of [deckId] and the decks below it at [now], as
  /// [StudyQueueService.queue] describes.
  StudyQueue queueOf(
    DeckId deckId, {
    required DateTime now,
    Set<StudyCardId> skip = const {},
    DateTime? sessionStart,
  }) {
    final preset = presets[deckId]!;
    final decks = {
      for (final id in subtree(deckId))
        id: QueueDeck(
          id: id,
          parentId: id == deckId ? null : _parents[id],
          newCardsPerDay: presets[id]!.newCardsPerDay,
          reviewsPerDay: presets[id]!.reviewsPerDay,
        ),
    };
    final burying = <StudyCardId, NoteId>{
      for (final r in _studiedReviews)
        if (switch (r.before) {
          StudyCardState.learning ||
          StudyCardState.relearning => switch (preset.buryLearningSiblings) {
            LearningSiblingBury.day => true,
            LearningSiblingBury.session =>
              sessionStart != null && !r.at.isBefore(sessionStart),
            LearningSiblingBury.never => false,
          },
          _ => true,
        })
          r.card: r.note,
    };
    return StudyQueue.build(
      decks: decks,
      cards: _cards,
      newDone: _newDone,
      reviewsDone: _reviewsDone,
      now: now,
      day: day,
      studiedToday: burying,
      skip: skip,
      mix: preset.newCardMix,
      order: preset.newCardOrder,
      buryNewSiblings: preset.buryNewSiblings,
      buryReviewSiblings: preset.buryReviewSiblings,
    );
  }
}
