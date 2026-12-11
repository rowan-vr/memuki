import 'anki_history_scheduler.dart';
import 'scheduler_registry.dart';
import 'steps_sm2/steps_sm2_scheduler.dart';

/// Every scheduler version the app can replay.
final allSchedulers = SchedulerRegistry([
  const StepsSm2Scheduler(),
  const StepsSm2Scheduler(version: 1),
  const AnkiHistoryScheduler(),
]);
