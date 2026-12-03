import 'package:drift/drift.dart';

import '../../domain/collection.dart';
import '../../domain/ids.dart';
import '../../domain/review.dart';
import '../../domain/stats.dart';
import '../../scheduler/study_day.dart';
import '../converters.dart';
import '../database.dart';
import 'watch_tables.dart';

/// Counts for the statistics screen, made in SQL so they stay quick over a
/// long review history. Only cards that are not deleted count; their reviews
/// are kept but left out.
class StatsRepository {
  StatsRepository(this._db);

  final MemukiDatabase _db;

  /// The statistics of [collection], or of [deckIds] in it when given, again
  /// whenever cards or reviews change. [now] gives today's study day.
  Stream<Stats> watch(
    Collection collection, {
    Set<DeckId>? deckIds,
    DateTime Function() now = DateTime.now,
  }) => watchTables(_db, [
    _db.reviewEvents,
    _db.schedulingStates,
    _db.visibleStudyCards,
  ], () => stats(collection, deckIds: deckIds, now: now()));

  Future<Stats> stats(
    Collection collection, {
    Set<DeckId>? deckIds,
    required DateTime now,
  }) async {
    final day = StudyDay(
      utcOffset: now.timeZoneOffset,
      start: collection.dayStart,
    );
    final utc = now.toUtc();
    final shifted = utc.add(now.timeZoneOffset - collection.dayStart);
    final (cardsSql, cardsVars) = _cards(collection.id, deckIds);
    return Stats(
      today: DateTime.utc(shifted.year, shifted.month, shifted.day),
      cards: await _counts(
        cardsSql,
        cardsVars,
        now: utc,
        end: day.startAfter(utc, 1),
      ),
      days: await _days(cardsSql, cardsVars, collection.dayStart),
    );
  }

  /// How many reviews of [collection] are in effect today, counted as the
  /// days of [stats] count them, again whenever reviews change. Reads only
  /// today's reviews.
  Stream<int> watchReviewedToday(
    Collection collection, {
    DateTime Function() now = DateTime.now,
  }) => watchTables(_db, [_db.reviewEvents, _db.visibleStudyCards], () async {
    final at = now();
    final utc = at.toUtc();
    final day = StudyDay(
      utcOffset: at.timeZoneOffset,
      start: collection.dayStart,
    );
    return (await _reviewsBetween(
      collection.id,
      day.startOf(utc),
      utc.add(const Duration(minutes: 1)),
    )).length;
  });

  /// The [limit] latest study sessions of [collection] (see
  /// [StudySession.group]) from the last [days] days, again whenever reviews
  /// change.
  Stream<List<StudySession>> watchSessions(
    CollectionId collection, {
    int limit = 6,
    int days = 14,
  }) => watchTables(
    _db,
    [_db.reviewEvents, _db.visibleStudyCards],
    () => sessions(
      collection,
      limit: limit,
      since: DateTime.now().toUtc().subtract(Duration(days: days)),
    ),
  );

  /// The [limit] latest study sessions of [collection] since [since].
  Future<List<StudySession>> sessions(
    CollectionId collection, {
    required int limit,
    required DateTime since,
  }) async => StudySession.group(
    await _reviewsBetween(
      collection,
      since,
      DateTime.now().toUtc().add(const Duration(minutes: 1)),
    ),
  ).take(limit).toList();

  /// The reviews in effect of [collection] from [from] until [until],
  /// oldest first.
  Future<List<SessionReview>> _reviewsBetween(
    CollectionId collection,
    DateTime from,
    DateTime until,
  ) async {
    const millis = UtcMillisConverter();
    final (cardsSql, cardsVars) = _cards(collection, null);
    final rows = await _db
        .customSelect(
          // An undo comes after the review it cancels, so only undos from
          // [from] on can cancel one of these.
          'WITH undo AS ('
          '  SELECT id, undone_event_id FROM review_events'
          "  WHERE kind = 'undo' AND at >= ?1),"
          ' cancelled AS ('
          '  SELECT undone_event_id FROM undo'
          '  WHERE id NOT IN (SELECT undone_event_id FROM undo))'
          ' SELECT r.at, c.deck_id, r.grade, r.response_time,'
          "  r.state_before = 'burned' AS burned"
          ' FROM review_events r'
          ' JOIN study_cards c ON c.id = r.study_card_id'
          " WHERE r.kind = 'review' AND r.grade IS NOT NULL"
          '  AND r.at >= ?1 AND r.at < ?2'
          '  AND r.study_card_id IN ($cardsSql)'
          '  AND r.id NOT IN (SELECT undone_event_id FROM cancelled)'
          ' ORDER BY r.at',
          variables: [
            Variable.withInt(millis.toSql(from)),
            Variable.withInt(millis.toSql(until)),
            ...cardsVars,
          ],
        )
        .get();
    return [
      for (final row in rows)
        (
          at: millis.fromSql(row.read<int>('at')),
          deckId: deckIdConverter.fromSql(row.read<Uint8List>('deck_id')),
          recalled: row.read<String>('grade') != Grade.again.name,
          time: Duration(milliseconds: row.read<int?>('response_time') ?? 0),
          burned: row.read<bool>('burned'),
        ),
    ];
  }

  /// Undo events and the reviews they cancel, as SQL `WITH` tables. An undo
  /// cancels the event it names unless it is itself undone (a redo); chains
  /// go no deeper than that (see `ReviewHistory`).
  static const _cancelled =
      'WITH undo AS ('
      "  SELECT id, undone_event_id FROM review_events WHERE kind = 'undo'),"
      ' cancelled AS ('
      '  SELECT undone_event_id FROM undo'
      '  WHERE id NOT IN (SELECT undone_event_id FROM undo))';

  /// The IDs of the visible cards in [collection], or in [deckIds].
  (String, List<Variable<Object>>) _cards(
    CollectionId collection,
    Set<DeckId>? deckIds,
  ) {
    final decks = deckIds?.toList();
    return (
      'SELECT c.id FROM study_cards c'
          ' WHERE c.collection_id = ?'
          '${decks == null ? '' : ' AND c.deck_id IN (${List.filled(decks.length, '?').join(', ')})'}'
          ' AND c.id IN (SELECT id FROM visible_study_cards)',
      [
        Variable.withBlob(collectionIdConverter.toSql(collection)),
        ...?decks?.map((d) => Variable.withBlob(deckIdConverter.toSql(d))),
      ],
    );
  }

  Future<CardCounts> _counts(
    String cards,
    List<Variable<Object>> variables, {
    required DateTime now,
    required DateTime end,
  }) async {
    const millis = UtcMillisConverter();
    final row = await _db
        .customSelect(
          'WITH card AS ('
          ' SELECT c.suspended, c.buried_until,'
          "  coalesce(s.state, 'newCard') AS state, s.due"
          ' FROM study_cards c'
          ' LEFT JOIN scheduling_states s ON s.study_card_id = c.id'
          ' WHERE c.id IN ($cards))'
          ' SELECT'
          "  count(*) FILTER (WHERE NOT suspended AND state = 'newCard') AS new_cards,"
          "  count(*) FILTER (WHERE NOT suspended AND state IN ('learning', 'relearning')) AS learning,"
          "  count(*) FILTER (WHERE NOT suspended AND state = 'review') AS review,"
          "  count(*) FILTER (WHERE NOT suspended AND state = 'burned') AS burned,"
          '  count(*) FILTER (WHERE suspended) AS suspended,'
          '  count(*) FILTER (WHERE NOT suspended'
          "   AND state IN ('learning', 'relearning', 'review')"
          '   AND due < ? AND (buried_until IS NULL OR buried_until <= ?)) AS due'
          ' FROM card',
          variables: [
            ...variables,
            Variable.withInt(millis.toSql(end)),
            Variable.withInt(millis.toSql(now)),
          ],
        )
        .getSingle();
    return CardCounts(
      newCards: row.read('new_cards'),
      learning: row.read('learning'),
      review: row.read('review'),
      burned: row.read('burned'),
      suspended: row.read('suspended'),
      due: row.read('due'),
    );
  }

  /// Reviews in effect by study day. An undo cancels the event it names
  /// unless it is itself undone (a redo); chains go no deeper than that (see
  /// `ReviewHistory`), so two levels of undo settle every review.
  Future<List<ReviewDay>> _days(
    String cards,
    List<Variable<Object>> variables,
    Duration dayStart,
  ) async {
    final rows = await _db
        .customSelect(
          '$_cancelled'
          ' SELECT'
          '  (r.at + r.utc_offset * 60000 - ?) / 86400000 AS day,'
          '  r.grade, r.state_before = \'review\' AS of_review,'
          '  count(*) AS n, coalesce(sum(r.response_time), 0) AS time'
          ' FROM review_events r'
          " WHERE r.kind = 'review' AND r.grade IS NOT NULL"
          '  AND r.study_card_id IN ($cards)'
          '  AND r.id NOT IN (SELECT undone_event_id FROM cancelled)'
          ' GROUP BY day, r.grade, of_review'
          ' ORDER BY day',
          variables: [Variable.withInt(dayStart.inMilliseconds), ...variables],
        )
        .get();
    final days = <int, ReviewDay>{};
    for (final row in rows) {
      final index = row.read<int>('day');
      final grade = Grade.values.byName(row.read<String>('grade'));
      final n = row.read<int>('n');
      final ofReview = row.read<bool>('of_review');
      final old = days[index];
      days[index] = ReviewDay(
        date: DateTime.utc(1970, 1, 1 + index),
        grades: {...?old?.grades, grade: (old?.grades[grade] ?? 0) + n},
        time:
            (old?.time ?? Duration.zero) +
            Duration(milliseconds: row.read<int>('time')),
        ofReviewCards: (old?.ofReviewCards ?? 0) + (ofReview ? n : 0),
        recalled:
            (old?.recalled ?? 0) + (ofReview && grade != Grade.again ? n : 0),
      );
    }
    return days.values.toList();
  }
}
