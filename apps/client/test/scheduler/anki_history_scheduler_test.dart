import 'package:flutter_test/flutter_test.dart';
import 'package:memuki/domain/ids.dart';
import 'package:memuki/domain/review.dart';
import 'package:memuki/scheduler/anki_history_scheduler.dart';
import 'package:memuki/scheduler/scheduler.dart';
import 'package:memuki/scheduler/study_day.dart';

void main() {
  test('replaying an imported Anki review keeps the state', () {
    const scheduler = AnkiHistoryScheduler();
    final state = SchedulingState(
      studyCardId: StudyCardId.derive(
        NoteId.generate(),
        StudyCardTemplateId.generate(),
      ),
      state: StudyCardState.review,
      interval: const Duration(days: 4),
    );
    final outcome = scheduler.review(
      state,
      Grade.good,
      ReviewContext(
        now: DateTime.utc(2026, 12, 4),
        day: StudyDay(utcOffset: Duration.zero),
        config: scheduler.decodeConfig(const {}),
      ),
    );
    expect(outcome.state, state);
    expect((scheduler.id, scheduler.version), ('anki', 1));
  });
}
