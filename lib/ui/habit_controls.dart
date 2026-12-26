import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../logic/habit_log.dart';
import '../logic/streaks.dart';
import '../logic/units.dart';
import '../models/models.dart';
import '../utils/dates.dart';
import 'celebration.dart' show Haptics;
import 'common.dart';

/// How far the goal of [day] (or its week) is, from 0 to 1. Null when there
/// is nothing to fill: a plain tick, or a habit without a goal.
double? goalProgress(AppState state, Habit h, DateTime day) {
  if (h.isCounted) return timesOn(h, state.logFor(h), dateKey(day)) / h.timesPerDay;
  if (!h.isMeasure || h.target == null) return null;
  final amount = h.hasWeeklyAmount ? state.weekAmountFor(h, day) : state.amountOn(h, day);
  return (amount / h.target!).clamp(0.0, 1.0);
}

/// Where the day stands, such as "15 of 30 min" or "Stayed away". Null for a
/// plain tick: the check mark already says it.
String? dayText(AppState state, Habit h, DateTime day) {
  final e = state.entryOn(h, day);
  if (e.mark == DayMark.rest) return 'Rest day';
  if (h.isQuit) {
    if (e.mark == DayMark.slip) return 'Slipped. Tomorrow is a new start';
    return e.done ? 'Stayed away' : 'Did you stay away?';
  }
  if (h.isCounted) return '${timesOn(h, state.logFor(h), dateKey(day))} of ${h.timesPerDay} times';
  if (!h.isMeasure) return null;
  final amount = e.amount ?? 0;
  if (h.target == null) return amount == 0 ? 'Nothing added yet' : formatAmount(amount, h.unit);
  final reached = h.hasWeeklyAmount ? state.weekAmountFor(h, day) : amount;
  final goal = formatAmount(h.target!, h.unit);
  final text = '${h.unit == moneyUnit ? formatAmount(reached, h.unit) : formatNumber(reached)} of $goal';
  return h.hasWeeklyAmount ? '$text this week' : text;
}

/// Adds the habit's quick amount, with Undo: there is no second tap that
/// takes an amount back.
void quickAdd(BuildContext context, Habit h, DateTime day) {
  final state = context.read<AppState>();
  final before = state.entryOn(h, day);
  state.addAmount(h, day, h.quickAdd);
  showSnack(
    context,
    '${formatAmount(h.quickAdd, h.unit)} added to ${h.name}',
    undo: () => state.setDay(h, day, before),
  );
}

/// Notes a slip on a quit habit. Kind words, no alarm.
void markSlip(BuildContext context, Habit h, DateTime day) {
  final state = context.read<AppState>();
  final before = state.entryOn(h, day);
  Haptics.light();
  state.setMark(h, day, DayMark.slip);
  final best = state.streakFor(h).best;
  showSnack(
    context,
    best > 1 ? 'Slip noted. Your best of $best days still stands.' : 'Slip noted. Tomorrow is a new start.',
    undo: () => state.setDay(h, day, before),
  );
}

/// The one-tap button of a habit: tick, one more time, or add an amount.
class HabitButton extends StatelessWidget {
  const HabitButton({super.key, required this.habit, required this.day, this.enabled = true, this.onLongPress});

  final Habit habit;
  final DateTime day;
  final bool enabled;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final h = habit;
    final e = state.entryOn(h, day);
    final color = habitColor(context, h.color);
    final progress = goalProgress(state, h, day);
    if (h.isMeasure) {
      return TickButton(
        done: h.hasWeeklyAmount ? progress! >= 1 : e.done,
        adds: true,
        progress: progress,
        icon: Icons.add_rounded,
        color: color,
        enabled: enabled,
        label: 'Add ${formatAmount(h.quickAdd, h.unit)} to ${h.name}. ${dayText(state, h, day)}',
        onTap: () => quickAdd(context, h, day),
        onLongPress: onLongPress,
      );
    }
    if (h.isCounted) {
      final n = timesOn(h, state.logFor(h), dateKey(day));
      return TickButton(
        done: e.done,
        progress: progress,
        text: e.done || n == 0 ? null : '$n',
        icon: e.done
            ? null
            : e.mark == DayMark.rest
                ? _restIcon
                : Icons.add_rounded,
        color: color,
        enabled: enabled,
        label: '${h.name}, $n of ${h.timesPerDay} times. Tap to ${e.done ? 'take one back' : 'add one'}',
        onTap: () => state.toggleHabit(h, day),
        onLongPress: onLongPress,
      );
    }
    return TickButton(
      done: e.done,
      icon: switch (e.mark) {
        DayMark.rest => _restIcon,
        DayMark.slip => Icons.close_rounded,
        null => null,
      },
      color: color,
      enabled: enabled,
      label: switch (e) {
        DayEntry(done: true) => '${h.name}, ${h.isQuit ? 'stayed away' : 'done'}. Tap to undo',
        DayEntry(mark: DayMark.slip) => '${h.name}, slipped. Tap to undo',
        DayEntry(mark: DayMark.rest) => '${h.name}, rest day. Tap to mark it done',
        _ => h.isQuit ? 'Mark ${h.name}: stayed away' : 'Mark ${h.name} done',
      },
      onTap: () => state.toggleHabit(h, day),
      onLongPress: onLongPress,
    );
  }
}

/// A rest day is a dot everywhere: here, in the day circles and in the grids.
const IconData _restIcon = Icons.fiber_manual_record;

String statusWord(Habit h, DayStatus s) => switch (s) {
      DayStatus.done => h.isQuit ? 'stayed away' : 'done',
      DayStatus.partly => 'partly done',
      DayStatus.missed => h.isQuit ? 'not marked' : 'missed',
      DayStatus.rest => 'rest day',
      DayStatus.slip => 'slipped',
      DayStatus.notScheduled => 'nothing planned',
      DayStatus.future => 'upcoming',
      DayStatus.pending => 'today, still open',
    };

/// One day of a habit as a circle under its weekday letter.
class DayCircle extends StatelessWidget {
  const DayCircle({super.key, required this.habit, required this.day, this.onTap, this.onLongPress});

  final Habit habit;
  final DateTime day;

  /// Null when the day can't be changed.
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final color = habitColor(context, habit.color);
    final status = state.statusOn(habit, day);
    final key = dateKey(day);
    final isToday = key == todayKey();
    final amount = state.amountOn(habit, day);
    final done = status == DayStatus.done;
    final future = status == DayStatus.future;
    final inside = done ? onHabitColor(color) : color;
    // Amounts show their number; the rest shows a mark, or the date. Between
    // amounts a date would look like one.
    final Widget child = switch (status) {
      DayStatus.done when !habit.isMeasure || amount == 0 => Icon(Icons.check_rounded, size: 20, color: inside),
      DayStatus.done || DayStatus.partly => Text(
          compactAmount(amount),
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: done ? inside : scheme.onSurface),
        ),
      DayStatus.rest => Icon(_restIcon, size: 10, color: color),
      DayStatus.slip => Icon(Icons.close_rounded, size: 20, color: color),
      _ => Text(
          habit.isMeasure || habit.isCounted ? '–' : '${day.day}',
          style: TextStyle(fontSize: 14, color: future ? scheme.outline : scheme.onSurfaceVariant),
        ),
    };
    final label = '${DateFormat('EEEE d MMMM').format(day)}, ${statusWord(habit, status)}'
        '${amount > 0 ? ', ${habit.isMeasure ? formatAmount(amount, habit.unit) : '${formatNumber(amount)} times'}' : ''}';
    final active = onTap != null;
    return Semantics(
      container: true,
      button: active,
      label: label,
      onTap: onTap,
      onLongPress: onLongPress,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FittedBox(
                child: Text(
                  weekdayLetter[day.weekday - 1],
                  style: t.textTheme.labelMedium?.copyWith(
                    color: isToday ? scheme.primary : scheme.onSurfaceVariant,
                    fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 38),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: AnimatedContainer(
                      duration: motion(context, 180),
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: switch (status) {
                          DayStatus.done => color,
                          DayStatus.partly => color.withValues(alpha: 0.24),
                          _ => null,
                        },
                        border: switch (status) {
                          DayStatus.future => null,
                          DayStatus.notScheduled => Border.all(color: scheme.outlineVariant),
                          _ when isToday => Border.all(color: color, width: 2.4),
                          _ => Border.all(color: color.withValues(alpha: 0.45), width: 1.4),
                        },
                      ),
                      child: FittedBox(fit: BoxFit.scaleDown, child: child),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Seven days side by side. A tap ticks; for amounts it opens the day, and so
/// does a long press.
class DayRow extends StatelessWidget {
  const DayRow({super.key, required this.habit, required this.first, required this.onOpen});

  final Habit habit;
  final DateTime first;
  final ValueChanged<DateTime> onOpen;

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final today = dateOnly(DateTime.now());
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Builder(builder: (context) {
              final day = addDays(first, i);
              final open = canChangeDay(day, today) && !habit.archived;
              return DayCircle(
                habit: habit,
                day: day,
                onLongPress: open ? () => onOpen(day) : null,
                onTap: !open
                    ? null
                    : habit.isMeasure
                        ? () => onOpen(day)
                        : () {
                            Haptics.tick(!state.isHabitDoneOn(habit, day));
                            state.toggleHabit(habit, day);
                          },
              );
            }),
          ),
      ],
    );
  }
}

/// Today and the six days before it can be changed (HAB-6).
bool canChangeDay(DateTime day, DateTime today) => !day.isAfter(today) && !day.isBefore(addDays(today, -6));
