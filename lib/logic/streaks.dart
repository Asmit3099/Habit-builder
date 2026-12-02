import '../models/models.dart';
import '../utils/dates.dart';

class StreakResult {
  const StreakResult(this.current, this.best, {this.inWeeks = false});
  final int current;
  final int best;

  /// True for "X times per week" habits, whose streaks count whole weeks.
  final bool inWeeks;

  String get unit => inWeeks ? 'wk' : 'd';
}

/// Streaks for a habit. Days the habit isn't scheduled never break a streak,
/// and today only counts once it is done (an open today never breaks it).
StreakResult computeStreak(
  Habit habit,
  Set<String> doneDates, {
  required DateTime today,
  required int weekStartDay,
}) {
  final t = dateOnly(today);
  var start = parseDateKey(habit.createdAt);
  for (final k in doneDates) {
    final d = parseDateKey(k);
    if (d.isBefore(start)) start = d;
  }
  if (start.isAfter(t)) start = t;

  if (habit.scheduleType == ScheduleType.timesPerWeek) {
    return _weeklyStreak(habit, doneDates, t, start, weekStartDay);
  }

  // Best streak: walk forward.
  var best = 0;
  var run = 0;
  for (var d = start; !d.isAfter(t); d = addDays(d, 1)) {
    if (!habit.isScheduledOn(d)) continue;
    if (doneDates.contains(dateKey(d))) {
      run++;
      if (run > best) best = run;
    } else if (d != t) {
      run = 0;
    }
  }

  // Current streak: walk backward from today.
  var current = 0;
  for (var d = t; !d.isBefore(start); d = addDays(d, -1)) {
    if (!habit.isScheduledOn(d)) continue;
    if (doneDates.contains(dateKey(d))) {
      current++;
    } else if (d == t) {
      continue;
    } else {
      break;
    }
  }
  return StreakResult(current, best);
}

StreakResult _weeklyStreak(
  Habit habit,
  Set<String> doneDates,
  DateTime today,
  DateTime start,
  int weekStartDay,
) {
  final target = habit.timesPerWeek.clamp(1, 7);
  final thisWeek = weekStartOf(today, weekStartDay);
  final firstWeek = weekStartOf(start, weekStartDay);

  int countIn(DateTime weekStart) {
    var c = 0;
    for (var i = 0; i < 7; i++) {
      if (doneDates.contains(dateKey(addDays(weekStart, i)))) c++;
    }
    return c;
  }

  var best = 0;
  var run = 0;
  for (var w = firstWeek; !w.isAfter(thisWeek); w = addDays(w, 7)) {
    if (countIn(w) >= target) {
      run++;
      if (run > best) best = run;
    } else if (w != thisWeek) {
      run = 0;
    }
  }

  var current = 0;
  for (var w = thisWeek; !w.isBefore(firstWeek); w = addDays(w, -7)) {
    if (countIn(w) >= target) {
      current++;
    } else if (w == thisWeek) {
      continue;
    } else {
      break;
    }
  }
  return StreakResult(current, best, inWeeks: true);
}

/// Number of done ticks in the week containing [day].
int doneInWeek(Set<String> doneDates, DateTime day, int weekStartDay) {
  final ws = weekStartOf(day, weekStartDay);
  var c = 0;
  for (var i = 0; i < 7; i++) {
    if (doneDates.contains(dateKey(addDays(ws, i)))) c++;
  }
  return c;
}

/// Whether a habit belongs on today's list.
bool isDueToday(Habit habit, Set<String> doneDates, DateTime today, int weekStartDay) {
  if (habit.archived) return false;
  if (parseDateKey(habit.createdAt).isAfter(dateOnly(today))) return false;
  switch (habit.scheduleType) {
    case ScheduleType.daily:
      return true;
    case ScheduleType.weekdays:
      return hasWeekday(habit.weekdays, today.weekday);
    case ScheduleType.timesPerWeek:
      if (doneDates.contains(dateKey(today))) return true;
      return doneInWeek(doneDates, today, weekStartDay) < habit.timesPerWeek;
  }
}

enum DayStatus { done, missed, notScheduled, future, pending }

/// Status of one day for the heatmap.
DayStatus dayStatus(
  Habit habit,
  Set<String> doneDates,
  DateTime day,
  DateTime today,
  int weekStartDay,
) {
  final d = dateOnly(day);
  final t = dateOnly(today);
  if (doneDates.contains(dateKey(d))) return DayStatus.done;
  if (d.isAfter(t)) return DayStatus.future;
  if (d.isBefore(parseDateKey(habit.createdAt))) return DayStatus.notScheduled;
  if (habit.scheduleType == ScheduleType.timesPerWeek) {
    final ws = weekStartOf(d, weekStartDay);
    final weekOver = addDays(ws, 7).isBefore(t) || addDays(ws, 7) == t;
    if (!weekOver) return d == t ? DayStatus.pending : DayStatus.notScheduled;
    return doneInWeek(doneDates, d, weekStartDay) >= habit.timesPerWeek
        ? DayStatus.notScheduled
        : DayStatus.missed;
  }
  if (!habit.isScheduledOn(d)) return DayStatus.notScheduled;
  if (d == t) return DayStatus.pending;
  return DayStatus.missed;
}

/// Completion of a habit over [from]..[to] (inclusive), as (done, expected).
(int, int) habitCompletion(
  Habit habit,
  Set<String> doneDates,
  DateTime from,
  DateTime to,
) {
  var start = dateOnly(from);
  final created = parseDateKey(habit.createdAt);
  if (created.isAfter(start)) start = created;
  final end = dateOnly(to);
  if (start.isAfter(end)) return (0, 0);

  if (habit.scheduleType == ScheduleType.timesPerWeek) {
    final days = end.difference(start).inDays + 1;
    final expected = (habit.timesPerWeek * days / 7).ceil();
    var done = 0;
    for (var d = start; !d.isAfter(end); d = addDays(d, 1)) {
      if (doneDates.contains(dateKey(d))) done++;
    }
    return (done > expected ? expected : done, expected);
  }
  var done = 0;
  var expected = 0;
  for (var d = start; !d.isAfter(end); d = addDays(d, 1)) {
    if (!habit.isScheduledOn(d)) continue;
    expected++;
    if (doneDates.contains(dateKey(d))) done++;
  }
  return (done, expected);
}
