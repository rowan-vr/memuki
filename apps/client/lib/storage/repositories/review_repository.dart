import 'package:drift/drift.dart';

import '../../domain/ids.dart';
import '../../domain/review.dart';
import '../../domain/review_history.dart';
import '../converters.dart';
import '../database.dart';
import '../sync/change_recorder.dart';
import '../sync/hlc.dart';
import 'repository_exceptions.dart';
import 'visibility.dart';

/// The append-only review history. Events are never changed or removed;
/// an undo is a new event.
class ReviewRepository {
  ReviewRepository(this._db) : _changes = ChangeRecorder(_db);

  final MemukiDatabase _db;
  final ChangeRecorder _changes;

  /// A card's events in the order they happened, including events of a
  /// deleted card.
  Future<List<ReviewEvent>> history(StudyCardId studyCardId) =>
      (_db.select(_db.reviewEvents)
            ..where((e) => e.studyCardId.equalsValue(studyCardId))
            ..orderBy([
              (e) => OrderingTerm(expression: e.at),
              (e) => OrderingTerm(expression: e.id),
            ]))
          .map(_event)
          .get();

  /// The events of every card in a collection, by card, each in the order
  /// they happened. Includes the events of deleted cards.
  Future<Map<StudyCardId, List<ReviewEvent>>> histories(
    CollectionId collectionId,
  ) => _histories(collectionId);

  /// The events at or after [since] of every card in a collection, by card,
  /// each in the order they happened.
  Future<Map<StudyCardId, List<ReviewEvent>>> eventsSince(
    CollectionId collectionId,
    DateTime since,
  ) => _histories(
    collectionId,
    where: _db.reviewEvents.at.isBiggerOrEqualValue(
      const UtcMillisConverter().toSql(since),
    ),
  );

  Future<Map<StudyCardId, List<ReviewEvent>>> _histories(
    CollectionId collectionId, {
    Expression<bool>? where,
  }) async {
    final query =
        _db.select(_db.reviewEvents).join([
            innerJoin(
              _db.studyCards,
              _db.studyCards.id.equalsExp(_db.reviewEvents.studyCardId),
            ),
          ])
          ..where(
            _db.studyCards.collectionId.equalsValue(collectionId) &
                (where ?? const Constant(true)),
          )
          ..orderBy([
            OrderingTerm(expression: _db.reviewEvents.studyCardId),
            OrderingTerm(expression: _db.reviewEvents.at),
            OrderingTerm(expression: _db.reviewEvents.id),
          ]);
    final histories = <StudyCardId, List<ReviewEvent>>{};
    for (final row in await query.get()) {
      final event = _event(row.readTable(_db.reviewEvents));
      (histories[event.studyCardId] ??= []).add(event);
    }
    return histories;
  }

  /// The IDs of [cards]' events, and when each card's latest event
  /// happened.
  Future<({Set<ReviewEventId> ids, Map<StudyCardId, DateTime> latest})>
  eventsOf(Iterable<StudyCardId> cards) async {
    final ids = <ReviewEventId>{};
    final latest = <StudyCardId, DateTime>{};
    final rows = await (_db.select(
      _db.reviewEvents,
    )..where((e) => e.studyCardId.isInValues(cards))).get();
    for (final row in rows) {
      ids.add(row.id);
      if (latest[row.studyCardId] case final at? when !row.at.isAfter(at)) {
        continue;
      }
      latest[row.studyCardId] = row.at;
    }
    return (ids: ids, latest: latest);
  }

  /// Appends an event. An undo event must undo an event of the same card:
  /// either its latest action in effect, or, as a redo, its latest undo that
  /// can be redone (see [ReviewHistory]).
  Future<void> append(ReviewEvent event) => _changes.write((hlc) async {
    final card =
        await (_db.select(_db.studyCards)..where(
              (c) =>
                  c.id.equalsValue(event.studyCardId) & _db.isVisibleCard(c.id),
            ))
            .getSingleOrNull();
    if (card == null) {
      throw EntityNotFoundException('Card ${event.studyCardId} does not exist');
    }
    if (event.undoneEventId case final undoneId?) {
      final undone = await (_db.select(
        _db.reviewEvents,
      )..where((e) => e.id.equalsValue(undoneId))).getSingleOrNull();
      if (undone == null || undone.studyCardId != event.studyCardId) {
        throw EntityNotFoundException(
          'Card ${event.studyCardId} has no event $undoneId to undo',
        );
      }
      final history = ReviewHistory(await this.history(event.studyCardId));
      if (undoneId != history.undoable?.id &&
          undoneId != history.redoable?.id) {
        throw InvalidReviewEventException(
          'Event $undoneId of card ${event.studyCardId} is neither the latest '
          'action nor the latest undo in effect',
        );
      }
    }
    await _db.into(_db.reviewEvents).insert(_companion(event, hlc));
  });

  /// Appends events as [append] does, as one change. Undo events need the
  /// history before them, so they take [append]. Throws if any card does
  /// not exist, appending none.
  Future<void> appendAll(List<ReviewEvent> events) => _changes.write((
    hlc,
  ) async {
    if (events.any((e) => e.undoneEventId != null)) {
      throw ArgumentError.value(events, 'events', 'holds an undo event');
    }
    final ids = {for (final e in events) e.studyCardId};
    final found =
        await (_db.select(_db.studyCards)
              ..where((c) => c.id.isInValues(ids) & _db.isVisibleCard(c.id)))
            .map((c) => c.id)
            .get();
    if (ids.difference(found.toSet()).firstOrNull case final missing?) {
      throw EntityNotFoundException('Card $missing does not exist');
    }
    await _db.batch(
      (b) => b.insertAll(_db.reviewEvents, [
        for (final e in events) _companion(e, hlc),
      ]),
    );
  });
}

ReviewEventsCompanion _companion(ReviewEvent event, Hlc hlc) =>
    ReviewEventsCompanion.insert(
      id: event.id,
      studyCardId: event.studyCardId,
      kind: event.kind,
      at: event.at,
      utcOffset: event.utcOffset,
      stateBefore: event.stateBefore,
      grade: Value(event.grade),
      responseTime: Value(event.responseTime),
      dueBefore: Value(event.dueBefore),
      dueAfter: Value(event.dueAfter),
      undoneEventId: Value(event.undoneEventId),
      stateAfter: Value(event.rescheduledTo?.state),
      intervalAfter: Value(event.rescheduledTo?.interval),
      easeAfter: Value(event.rescheduledTo?.ease),
      stepAfter: Value(event.rescheduledTo?.step),
      lapsesAfter: Value(event.rescheduledTo?.lapses),
      reviewCountAfter: Value(event.rescheduledTo?.reviewCount),
      schedulerId: event.schedulerId,
      schedulerVersion: event.schedulerVersion,
      presetVersionId: event.presetVersionId,
      hlc: hlc,
    );

ReviewEvent _event(ReviewEventRow row) => ReviewEvent(
  id: row.id,
  studyCardId: row.studyCardId,
  kind: row.kind,
  at: row.at,
  utcOffset: row.utcOffset,
  stateBefore: row.stateBefore,
  grade: row.grade,
  responseTime: row.responseTime,
  dueBefore: row.dueBefore,
  dueAfter: row.dueAfter,
  undoneEventId: row.undoneEventId,
  rescheduledTo: switch (row.stateAfter) {
    final state? => RescheduledState(
      state: state,
      interval: row.intervalAfter ?? Duration.zero,
      ease: row.easeAfter,
      step: row.stepAfter ?? 0,
      lapses: row.lapsesAfter ?? 0,
      reviewCount: row.reviewCountAfter ?? 0,
    ),
    null => null,
  },
  schedulerId: row.schedulerId,
  schedulerVersion: row.schedulerVersion,
  presetVersionId: row.presetVersionId,
);
