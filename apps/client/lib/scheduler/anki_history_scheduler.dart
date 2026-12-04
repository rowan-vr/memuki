import '../domain/review.dart';
import 'scheduler.dart';

/// Recorded on reviews imported from Anki. Replaying them changes nothing:
/// Anki's own scheduler decided their outcome, so the card's imported state
/// comes from the reschedule event that follows them. They are kept as
/// history, for statistics and for fitting FSRS later.
class AnkiHistoryScheduler implements Scheduler {
  const AnkiHistoryScheduler();

  @override
  String get id => 'anki';

  @override
  int get version => 1;

  @override
  SchedulerConfig decodeConfig(Map<String, Object?> json) => const _None();

  @override
  ReviewOutcome review(
    SchedulingState state,
    Grade grade,
    ReviewContext context,
  ) => ReviewOutcome(state);
}

class _None implements SchedulerConfig {
  const _None();
}
