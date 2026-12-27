import '../models/models.dart';
import '../utils/dates.dart';
import 'habit_log.dart';
import 'streaks.dart';

/// Where an app lock stands. The apps are closed only while it is [locked].
enum AppLockState {
  /// Switched off.
  off,

  /// Its habit can't unlock anything: archived, deleted or a habit to quit.
  noTarget,

  /// Nothing to do today: a day off, a rest day, a week that is complete, or
  /// a to-do for a later day.
  notToday,

  /// Done for today. Locks again on the habit's next day.
  done,

  /// Its to-do is ticked, so this lock has ended.
  finished,

  /// Starts later today.
  later,
  locked,
}

/// Mirrored in android/.../lock/AppLockRules.kt, which does the locking while
/// the app is closed. Change both together; the tests cover the same cases.
AppLockState lockState(
  AppLock lock, {
  Habit? habit,
  HabitLog? log,
  TaskItem? task,
  required DateTime now,
  required int weekStartDay,
}) {
  if (!lock.enabled) return AppLockState.off;
  if (lock.targetType == LinkedType.task) {
    if (task == null) return AppLockState.noTarget;
    if (task.isDone) return AppLockState.finished;
    if (task.dueDate != null && task.dueDate!.compareTo(dateKey(now)) > 0) return AppLockState.notToday;
  } else {
    if (habit == null || !canUnlock(habit)) return AppLockState.noTarget;
    final days = log ?? HabitLog();
    if (days.done.contains(dateKey(now))) return AppLockState.done;
    if (days.rest.contains(dateKey(now)) || !isDueToday(habit, days, now, weekStartDay)) return AppLockState.notToday;
  }
  return now.hour * 60 + now.minute < lock.startTime ? AppLockState.later : AppLockState.locked;
}

/// A habit to quit is never finished during the day, so it can't unlock.
bool canUnlock(Habit h) => !h.archived && h.type != HabitType.quit;
