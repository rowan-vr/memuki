import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/stats.dart';

void main() {
  final japanese = DeckId.generate();
  final german = DeckId.generate();
  final start = DateTime.utc(2026, 5, 1, 9);

  SessionReview at(
    int minutes, {
    DeckId? deck,
    bool recalled = true,
    bool burned = false,
    int seconds = 2,
  }) => (
    at: start.add(Duration(minutes: minutes)),
    deckId: deck ?? japanese,
    recalled: recalled,
    time: Duration(seconds: seconds),
    burned: burned,
  );

  test('nothing reviewed makes no sessions', () {
    expect(StudySession.group(const []), isEmpty);
  });

  test('reviews close together make one session, newest first', () {
    final [later, first] = StudySession.group([
      at(0),
      at(10, recalled: false),
      at(40, deck: german, seconds: 5),
      // More than half an hour after the last one.
      at(71),
    ]);
    expect(first.start, start);
    expect(first.end, start.add(const Duration(minutes: 40)));
    expect(first.deckIds, {japanese, german});
    expect(first.reviews, 3);
    expect(first.recalled, 2);
    expect(first.time, const Duration(seconds: 9));
    expect(later.reviews, 1);
    expect(later.start, start.add(const Duration(minutes: 71)));
  });

  test('switching between burned and other cards starts a session', () {
    final sessions = StudySession.group([
      at(0),
      at(1, burned: true),
      at(2, burned: true),
      at(3),
    ]);
    expect(
      [for (final s in sessions) (s.burned, s.reviews)],
      [(false, 1), (true, 2), (false, 1)],
    );
  });

  test('the gap is configurable', () {
    expect(
      StudySession.group([at(0), at(10)], gap: const Duration(minutes: 5)),
      hasLength(2),
    );
  });
}
