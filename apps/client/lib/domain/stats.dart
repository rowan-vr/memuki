import 'review.dart';

/// The reviews of one study day.
final class ReviewDay {
  ReviewDay({
    required this.date,
    required this.grades,
    required this.time,
    required this.ofReviewCards,
    required this.recalled,
  });

  /// The study day, as a calendar date in UTC.
  final DateTime date;

  /// How many reviews had each grade.
  final Map<Grade, int> grades;

  /// The response time of the day's reviews, where it was recorded.
  final Duration time;

  /// Reviews of cards in the review state, and how many of them were graded
  /// above Again: what retention is measured on.
  final int ofReviewCards;
  final int recalled;

  int get reviews => grades.values.fold(0, (a, b) => a + b);
}

/// How many of a collection's or deck's cards are in each bucket.
final class CardCounts {
  const CardCounts({
    this.newCards = 0,
    this.learning = 0,
    this.review = 0,
    this.burned = 0,
    this.suspended = 0,
    this.due = 0,
  });

  final int newCards;

  /// Learning and relearning.
  final int learning;
  final int review;
  final int burned;

  /// Suspended cards, which count in none of the states above.
  final int suspended;

  /// Learning and review cards due before the next study day, suspended and
  /// buried cards left out.
  final int due;

  int get total => newCards + learning + review + burned + suspended;
}

/// What the statistics screen shows for a collection or deck.
final class Stats {
  Stats({required this.today, required this.cards, required this.days});

  /// Today's study day, as a calendar date in UTC.
  final DateTime today;
  final CardCounts cards;

  /// Every study day with reviews, oldest first.
  final List<ReviewDay> days;

  /// Today's reviews, if any.
  ReviewDay? get todays =>
      days.isNotEmpty && days.last.date == today ? days.last : null;

  /// The days on or after [from], all of them when null.
  Iterable<ReviewDay> since(DateTime? from) =>
      from == null ? days : days.where((d) => !d.date.isBefore(from));

  /// Study days in a row with reviews, up to today. A streak still runs
  /// through yesterday while today has no reviews yet.
  int get currentStreak {
    var expected = todays == null ? _add(today, -1) : today;
    var streak = 0;
    for (final day in days.reversed) {
      if (day.date != expected) break;
      streak++;
      expected = _add(expected, -1);
    }
    return streak;
  }

  /// The most study days in a row with reviews.
  int get longestStreak {
    var longest = 0;
    var run = 0;
    DateTime? previous;
    for (final day in days) {
      run = previous != null && _add(previous, 1) == day.date ? run + 1 : 1;
      if (run > longest) longest = run;
      previous = day.date;
    }
    return longest;
  }

  static DateTime _add(DateTime date, int days) =>
      DateTime.utc(date.year, date.month, date.day + days);
}

/// The share of [days]' reviews of review cards graded above Again, or null
/// when there were none.
double? retention(Iterable<ReviewDay> days) {
  var of = 0;
  var recalled = 0;
  for (final day in days) {
    of += day.ofReviewCards;
    recalled += day.recalled;
  }
  return of == 0 ? null : recalled / of;
}
