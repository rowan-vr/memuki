import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/domain/stats.dart';
import 'package:memuki/scheduler/schedulers.dart';
import 'package:memuki/services/review_service.dart';
import 'package:memuki/storage/database.dart';
import 'package:memuki/storage/repositories/stats_repository.dart';

import '../../helpers/test_database.dart';

void main() {
  late MemukiDatabase db;
  late Repositories repos;
  late SeededCollection seeded;
  var clock = DateTime.utc(2026, 3, 10, 12);

  ReviewService service() => ReviewService(
    db: repos.db,
    collections: repos.collections,
    presets: repos.presets,
    cards: repos.cards,
    notes: repos.notes,
    tags: repos.tags,
    reviews: repos.reviews,
    schedulers: allSchedulers,
    now: () => (at: clock, utcOffset: Duration.zero),
  );

  Future<Stats> stats() =>
      StatsRepository(db).stats(seeded.collection, now: clock);

  setUp(() async {
    db = openTestDatabase();
    repos = Repositories(db);
    seeded = await repos.seedCollection();
    clock = DateTime.utc(2026, 3, 10, 12);
  });

  test(
    'counts reviews in effect by study day, leaving out deleted cards',
    () async {
      final (_, a) = await seeded.addNote('a');
      final (_, b) = await seeded.addNote('b');
      final (deleted, c) = await seeded.addNote('c');
      await seeded.addNote('d');
      final reviews = service();

      clock = DateTime.utc(2026, 3, 8, 12);
      await reviews.review(
        a.id,
        Grade.good,
        responseTime: const Duration(seconds: 4),
      );
      clock = DateTime.utc(2026, 3, 9, 12);
      await reviews.review(b.id, Grade.again);
      await reviews.undo(b.id);
      await reviews.review(c.id, Grade.easy);
      clock = DateTime.utc(2026, 3, 10, 2); // before the 03:00 day start
      await reviews.review(b.id, Grade.hard);
      await reviews.undo(b.id);
      await reviews.redo(b.id);
      await repos.notes.deleteNote(deleted.id);
      clock = DateTime.utc(2026, 3, 10, 12);

      final s = await stats();
      expect(s.today, DateTime.utc(2026, 3, 10));
      expect(
        [for (final d in s.days) d.date],
        [DateTime.utc(2026, 3, 8), DateTime.utc(2026, 3, 9)],
      );
      expect(s.days[0].grades, {Grade.good: 1});
      expect(s.days[0].time, const Duration(seconds: 4));
      expect(s.days[1].grades, {
        Grade.hard: 1,
      }, reason: 'undone; redone; deleted');
      expect(s.cards.newCards, 1);
      expect(s.cards.learning, 2);
      expect(s.cards.due, 2);
      expect(s.currentStreak, 2);
    },
  );

  test(
    'retention, burned and suspended cards, streaks, and deck filter',
    () async {
      final (_, a) = await seeded.addNote('a');
      final (_, b) = await seeded.addNote('b');
      final (_, c) = await seeded.addNote('c');
      final reviews = service();

      // Graduate a to the review state, then review it once more each way.
      clock = DateTime.utc(2026, 3, 1, 12);
      await reviews.review(a.id, Grade.easy);
      clock = DateTime.utc(2026, 3, 5, 12);
      final state = await reviews.review(a.id, Grade.good);
      expect(state.state, StudyCardState.review, reason: 'test setup');
      clock = DateTime.utc(2026, 3, 6, 12);
      await reviews.review(a.id, Grade.again);
      await reviews.burn(b.id);
      await repos.cards.setSuspended([c.id], true);
      clock = DateTime.utc(2026, 3, 10, 12);

      final s = await stats();
      final ofReview = [for (final d in s.days) d.ofReviewCards];
      expect(ofReview, [0, 1, 1], reason: 'only reviews of review cards');
      expect(retention(s.days), 0.5);
      expect(retention(s.since(DateTime.utc(2026, 3, 6))), 0);
      expect(s.cards.burned, 1);
      expect(s.cards.suspended, 1);
      expect(s.cards.total, 3);
      expect(s.longestStreak, 2, reason: 'March 5 and 6');
      expect(s.currentStreak, 0);

      final other = await repos.seedCollection(name: 'Other');
      final elsewhere = await StatsRepository(db)
          .stats(seeded.collection, deckIds: {other.deck.id}, now: clock);
      expect(elsewhere.days, isEmpty);
      expect(elsewhere.cards.total, 0);
    },
  );

  test('counts today\'s reviews in effect as the stats do', () async {
    final (_, a) = await seeded.addNote('a');
    final (_, b) = await seeded.addNote('b');
    final reviews = service();
    clock = DateTime.utc(2026, 3, 8, 23);
    await reviews.review(a.id, Grade.good);
    clock = DateTime.utc(2026, 3, 9, 9);
    await reviews.review(a.id, Grade.again);
    await reviews.review(b.id, Grade.good);
    await reviews.review(b.id, Grade.good);
    await reviews.undo(b.id);

    final today = await StatsRepository(db)
        .watchReviewedToday(seeded.collection, now: () => clock)
        .first;
    expect(today, 2, reason: 'yesterday\'s and the undone review are out');
    final stats = await StatsRepository(db)
        .stats(seeded.collection, now: clock);
    expect(today, stats.todays!.reviews);
  });

  test('groups recent reviews into sessions, newest first', () async {
    final other = await seeded.addDeck('Other');
    final (_, a) = await seeded.addNote('a');
    final (_, b) = await seeded.addNote('b');
    final (_, c) = await seeded.addNote('c', deckId: other.id);
    final (_, old) = await seeded.addNote('old');
    final reviews = service();

    clock = DateTime.utc(2026, 1, 1, 9);
    await reviews.review(old.id, Grade.good);
    clock = DateTime.utc(2026, 3, 9, 9);
    await reviews.review(
      a.id,
      Grade.again,
      responseTime: const Duration(seconds: 3),
    );
    clock = clock.add(const Duration(minutes: 5));
    await reviews.review(
      b.id,
      Grade.good,
      responseTime: const Duration(seconds: 2),
    );
    clock = clock.add(const Duration(minutes: 1));
    await reviews.review(b.id, Grade.good);
    await reviews.undo(b.id);
    // Over half an hour later: a session of its own.
    clock = clock.add(const Duration(minutes: 45));
    await reviews.review(c.id, Grade.easy);

    final sessions = await StatsRepository(db)
        .sessions(seeded.collection.id, limit: 6, since: DateTime.utc(2026, 3));
    expect(sessions, hasLength(2), reason: 'the January review is too old');
    final [latest, first] = sessions;
    expect(latest.deckIds, {other.id});
    expect(latest.reviews, 1);
    expect(first.start, DateTime.utc(2026, 3, 9, 9));
    expect(first.deckIds, {seeded.deck.id});
    expect(first.reviews, 2, reason: 'the undone review is left out');
    expect(first.recalled, 1);
    expect(first.time, const Duration(seconds: 5));
    expect(first.burned, isFalse);

    final limited = await StatsRepository(db)
        .sessions(seeded.collection.id, limit: 1, since: DateTime.utc(2026, 3));
    expect(limited.single.deckIds, {other.id});
  });
}
