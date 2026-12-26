import 'dart:math' as math;

import '../models/models.dart';
import '../utils/dates.dart';
import 'habit_log.dart';
import 'units.dart';

/// Rules for what counts, for every kind of habit.
///
/// `WidgetLogic.kt` repeats them for the home screen widgets. Change both
/// sides together: `test/logic_test.dart` and `WidgetLogicTest.kt` cover the
/// same cases.

class StreakResult {
  const StreakResult(this.current, this.best, {this.inWeeks = false});
  final int current;
  final int best;

  /// True for weekly goals, whose streaks count whole weeks.
  final bool inWeeks;

  String get unit => inWeeks ? 'wk' : 'd';
}

/// Whether [amount] is enough for the day to count.
bool amountCounts(Habit habit, double amount) {
  if (habit.isMeasure) {
    if (habit.target == null || habit.hasWeeklyAmount) return amount > 0;
    return amount >= habit.target! - 1e-6;
  }
  return amount >= habit.timesPerDay;
}

/// How many times a habit was done on a day. A plain tick is all of them.
int timesOn(Habit habit, HabitLog log, String key) =>
    log.amounts[key]?.round() ?? (log.done.contains(key) ? habit.timesPerDay : 0);

/// Streaks for a habit. Days it isn't scheduled and rest days never break a
/// streak, and today only counts once it is done (an open today never breaks
/// it). A slip ends the streak at once.
StreakResult computeStreak(
  Habit habit,
  HabitLog log, {
  required DateTime today,
  required int weekStartDay,
}) {
  final t = dateOnly(today);
  final first = log.firstDay;
  final startKey = first != null && first.compareTo(habit.createdAt) < 0 ? first : habit.createdAt;
  var start = parseDateKey(startKey);
  if (start.isAfter(t)) start = t;

  if (habit.countsWeeks) return _weeklyStreak(habit, log, t, start, weekStartDay);

  // True counts, false breaks, null is passed over.
  bool? counts(DateTime d) {
    if (!habit.isScheduledOn(d)) return null;
    final key = dateKey(d);
    if (log.done.contains(key)) return true;
    if (log.slips.contains(key)) return false;
    return d == t || log.rest.contains(key) ? null : false;
  }

  // Best streak: walk forward.
  var best = 0;
  var run = 0;
  for (var d = start; !d.isAfter(t); d = addDays(d, 1)) {
    final c = counts(d);
    if (c == null) continue;
    run = c ? run + 1 : 0;
    best = math.max(best, run);
  }
  // The run that reaches today is the current streak.
  return StreakResult(run, best);
}

StreakResult _weeklyStreak(
  Habit habit,
  HabitLog log,
  DateTime today,
  DateTime start,
  int weekStartDay,
) {
  final thisWeek = weekStartOf(today, weekStartDay);
  var best = 0;
  var run = 0;
  for (var w = weekStartOf(start, weekStartDay); !w.isAfter(thisWeek); w = addDays(w, 7)) {
    final met = weekGoalMet(habit, log, w, weekStartDay);
    if (met == null || (!met && w == thisWeek)) continue;
    run = met ? run + 1 : 0;
    best = math.max(best, run);
  }
  return StreakResult(run, best, inWeeks: true);
}

List<String> _weekKeys(DateTime day, int weekStartDay) {
  final start = weekStartOf(day, weekStartDay);
  return [for (var i = 0; i < 7; i++) dateKey(addDays(start, i))];
}

/// Whether the week containing [day] reached a weekly goal. Null when rest
/// days left no day to reach it.
bool? weekGoalMet(Habit habit, HabitLog log, DateTime day, int weekStartDay) {
  final keys = _weekKeys(day, weekStartDay);
  final open = keys.where((k) => !log.rest.contains(k)).length;
  if (open == 0) return null;
  if (habit.hasWeeklyAmount) return weekAmount(log, day, weekStartDay) >= habit.target! - 1e-6;
  // Five rest days leave two: then two times are enough.
  final need = math.min(habit.timesPerWeek.clamp(1, 7), open);
  return keys.where(log.done.contains).length >= need;
}

/// Number of done ticks in the week containing [day].
int doneInWeek(HabitLog log, DateTime day, int weekStartDay) =>
    _weekKeys(day, weekStartDay).where(log.done.contains).length;

/// Everything logged in the week containing [day].
double weekAmount(HabitLog log, DateTime day, int weekStartDay) =>
    roundAmount(_weekKeys(day, weekStartDay).fold(0, (sum, k) => sum + (log.amounts[k] ?? 0)));

/// Whether a habit belongs on today's list.
bool isDueToday(Habit habit, HabitLog log, DateTime today, int weekStartDay) {
  if (habit.archived) return false;
  if (parseDateKey(habit.createdAt).isAfter(dateOnly(today))) return false;
  if (habit.countsWeeks) {
    return log.has(dateKey(today)) || weekGoalMet(habit, log, today, weekStartDay) == false;
  }
  return habit.isScheduledOn(today);
}

enum DayStatus {
  done,

  /// Something was logged, but less than the goal.
  partly,
  missed,
  rest,
  slip,
  notScheduled,
  future,
  pending,
}

/// Status of one day for grids and day circles.
DayStatus dayStatus(
  Habit habit,
  HabitLog log,
  DateTime day,
  DateTime today,
  int weekStartDay,
) {
  final d = dateOnly(day);
  final t = dateOnly(today);
  final key = dateKey(d);
  if (log.done.contains(key)) return DayStatus.done;
  if (log.slips.contains(key)) return DayStatus.slip;
  if (log.rest.contains(key)) return DayStatus.rest;
  if (d.isAfter(t)) return DayStatus.future;
  if ((log.amounts[key] ?? 0) > 0) return DayStatus.partly;
  if (key.compareTo(habit.createdAt) < 0) return DayStatus.notScheduled;
  if (habit.countsWeeks) {
    final weekOver = !addDays(weekStartOf(d, weekStartDay), 7).isAfter(t);
    if (!weekOver) return d == t ? DayStatus.pending : DayStatus.notScheduled;
    return weekGoalMet(habit, log, d, weekStartDay) == false ? DayStatus.missed : DayStatus.notScheduled;
  }
  if (!habit.isScheduledOn(d)) return DayStatus.notScheduled;
  if (d == t) return DayStatus.pending;
  return DayStatus.missed;
}

/// Completion of a habit over [from]..[to] (inclusive), as (done, expected).
/// Rest days are not expected. A weekly amount is measured against its goal.
(double, double) habitCompletion(
  Habit habit,
  HabitLog log,
  DateTime from,
  DateTime to,
) {
  var start = dateOnly(from);
  final created = parseDateKey(habit.createdAt);
  if (created.isAfter(start)) start = created;
  final end = dateOnly(to);
  if (start.isAfter(end)) return (0, 0);

  var days = 0;
  var scheduled = 0;
  var done = 0;
  var amount = 0.0;
  for (var d = start; !d.isAfter(end); d = addDays(d, 1)) {
    final key = dateKey(d);
    amount += log.amounts[key] ?? 0;
    final isDone = log.done.contains(key);
    if (log.rest.contains(key) && !isDone) continue;
    days++;
    if (!habit.isScheduledOn(d)) continue;
    scheduled++;
    if (isDone) done++;
  }
  if (days == 0) return (0, 0);
  if (habit.hasWeeklyAmount) {
    // In days, so one habit doesn't outweigh the others.
    final part = amount / (habit.target! * days / 7);
    return (math.min(part, 1.0) * days, days.toDouble());
  }
  if (habit.scheduleType == ScheduleType.timesPerWeek) {
    final expected = (habit.timesPerWeek * days / 7).ceil();
    return (math.min(done, expected).toDouble(), expected.toDouble());
  }
  return (done.toDouble(), scheduled.toDouble());
}
