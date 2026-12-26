import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../logic/habit_log.dart';
import '../logic/streaks.dart';
import '../logic/units.dart';
import '../models/models.dart';
import '../screens/habit_day_sheet.dart' show showAddAmount;
import '../utils/dates.dart';
import 'celebration.dart' show Haptics;
import 'common.dart';
import 'palettes.dart';

/// How far the goal of [day] (or its week) is, from 0 to 1. Null when there
/// is nothing to fill: a plain tick, or a habit without a goal.
double? goalProgress(AppState state, Habit h, DateTime day) {
  if (h.isCounted) return timesOn(h, state.logFor(h), dateKey(day)) / h.timesPerDay;
  if (!h.isMeasure || h.target == null) return null;
  final amount = h.hasWeeklyAmount ? state.weekAmountFor(h, day) : state.amountOn(h, day);
  return (amount / h.target!).clamp(0.0, 1.0);
}

/// Where the day stands, such as "15 of 30 min" or "Survived". Null for a
/// plain tick: the check mark already says it.
String? dayText(AppState state, Habit h, DateTime day) {
  final e = state.entryOn(h, day);
  if (e.mark == DayMark.rest) return 'Rest day';
  if (h.isQuit) {
    if (e.mark == DayMark.slip) return 'Relapsed. Tomorrow is a new start';
    return e.done ? 'Survived' : 'Not marked yet';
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

/// Adds [amount] to the day, with Undo.
void addAmount(BuildContext context, Habit h, DateTime day, double amount) {
  final state = context.read<AppState>();
  final before = state.entryOn(h, day);
  Haptics.tick(true);
  state.addAmount(h, day, amount);
  showSnack(
    context,
    '${formatAmount(amount, h.unit)} added to ${h.name}',
    undo: () => state.setDay(h, day, before),
  );
}

/// Takes everything off the day again, with Undo.
void resetDay(BuildContext context, Habit h, DateTime day) {
  final state = context.read<AppState>();
  final before = state.entryOn(h, day);
  Haptics.light();
  state.setDay(h, day, DayEntry.none);
  showSnack(
    context,
    (before.amount ?? 0) > 0 ? '${h.name} is back to 0' : 'Day cleared',
    undo: () => state.setDay(h, day, before),
  );
}

const IconData survivedIcon = Icons.shield_rounded;
const IconData relapsedIcon = Icons.close_rounded;

Color survivedGreen(BuildContext context) => survivedColor(Theme.of(context).brightness);
Color relapsedRed(BuildContext context) => relapsedColor(Theme.of(context).brightness);

/// What a finished day of [h] is filled with.
Color doneColor(BuildContext context, Habit h) =>
    h.isQuit ? survivedGreen(context) : habitColor(context, h.color);

/// Outlines and faint days that say nothing yet. Neutral for a quit habit,
/// where a red or green habit colour would look like an answer.
Color openColor(BuildContext context, Habit h) =>
    h.isQuit ? Theme.of(context).colorScheme.onSurfaceVariant : habitColor(context, h.color);

/// The card of a habit, tinted once [e] is done.
BoxDecoration habitDayCard(BuildContext context, Habit h, DayEntry e) =>
    habitCard(context, e.done ? doneColor(context, h) : habitColor(context, h.color), done: e.done);

/// Marks a relapse on a quit habit. Kind words, no alarm.
void markRelapsed(BuildContext context, Habit h, DateTime day) {
  final state = context.read<AppState>();
  final before = state.entryOn(h, day);
  Haptics.light();
  state.setMark(h, day, DayMark.slip);
  final best = state.streakFor(h).best;
  showSnack(
    context,
    best > 1
        ? 'Marked as relapsed. Your best of $best days still stands.'
        : 'Marked as relapsed. Tomorrow is a new start.',
    undo: () => state.setDay(h, day, before),
  );
}

/// The two answers of a quit habit, side by side. The chosen one is filled;
/// tapping it again takes it back.
class QuitButtons extends StatelessWidget {
  const QuitButtons({super.key, required this.habit, required this.day, this.enabled = true});

  final Habit habit;
  final DateTime day;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final e = state.entryOn(habit, day);
    void clear() {
      Haptics.tick(false);
      state.setDay(habit, day, DayEntry.none);
    }

    return Row(
      children: [
        Expanded(
          child: _Answer(
            name: habit.name,
            label: 'Survived',
            icon: survivedIcon,
            chosen: e.done,
            color: survivedGreen(context),
            onTap: !enabled
                ? null
                : e.done
                    ? clear
                    : () {
                        Haptics.tick(true);
                        state.setDay(habit, day, const DayEntry(done: true));
                      },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _Answer(
            name: habit.name,
            label: 'Relapsed',
            icon: relapsedIcon,
            chosen: e.mark == DayMark.slip,
            color: relapsedRed(context),
            onTap: !enabled
                ? null
                : e.mark == DayMark.slip
                    ? clear
                    : () => markRelapsed(context, habit, day),
          ),
        ),
      ],
    );
  }
}

class _Answer extends StatelessWidget {
  const _Answer({
    required this.name,
    required this.label,
    required this.icon,
    required this.chosen,
    required this.color,
    required this.onTap,
  });

  final String name;
  final String label;
  final IconData icon;
  final bool chosen;

  /// Icon, text and outline, and the whole button once it is chosen.
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final off = onTap == null && !chosen;
    final fg = chosen
        ? onHabitColor(color)
        : off
            ? t.disabledColor
            : color;
    return Semantics(
      container: true,
      button: true,
      enabled: onTap != null,
      selected: chosen,
      label: '$label: $name',
      hint: chosen && onTap != null ? 'Tap to undo' : null,
      onTap: onTap,
      excludeSemantics: true,
      child: AnimatedContainer(
        duration: motion(context, 180),
        decoration: BoxDecoration(
          color: chosen ? color : color.withValues(alpha: 0),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: chosen ? color : fg.withValues(alpha: 0.6), width: 1.5),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        Icon(icon, size: 22, color: fg),
                        const SizedBox(width: 8),
                        Text(label, style: t.textTheme.titleSmall?.copyWith(color: fg, fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The button of a build or measurable habit: tick, one more time, or ask for
/// an amount. A quit habit has [QuitButtons].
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
        asks: true,
        progress: progress,
        icon: Icons.add_rounded,
        color: color,
        enabled: enabled,
        label: 'Add to ${h.name}. ${dayText(state, h, day)}',
        onTap: () => showAddAmount(context, h, day),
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
      icon: e.mark == DayMark.rest ? _restIcon : null,
      color: color,
      enabled: enabled,
      label: switch (e) {
        DayEntry(done: true) => '${h.name}, done. Tap to undo',
        DayEntry(mark: DayMark.rest) => '${h.name}, rest day. Tap to mark it done',
        _ => 'Mark ${h.name} done',
      },
      onTap: () => state.toggleHabit(h, day),
      onLongPress: onLongPress,
    );
  }
}

/// A rest day is a dot everywhere: here, in the day circles and in the grids.
const IconData _restIcon = Icons.fiber_manual_record;

String statusWord(Habit h, DayStatus s) => switch (s) {
      DayStatus.done => h.isQuit ? 'survived' : 'done',
      DayStatus.partly => 'partly done',
      DayStatus.missed => h.isQuit ? 'not marked' : 'missed',
      DayStatus.rest => 'rest day',
      DayStatus.slip => 'relapsed',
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
    final filled = doneColor(context, habit);
    final open = openColor(context, habit);
    final relapsed = relapsedRed(context);
    final future = status == DayStatus.future;
    final inside = onHabitColor(filled);
    // Amounts show their number; the rest shows a mark, or the date. Between
    // amounts a date would look like one.
    final Widget child = switch (status) {
      DayStatus.done when !habit.isMeasure || amount == 0 =>
        Icon(habit.isQuit ? survivedIcon : Icons.check_rounded, size: 20, color: inside),
      DayStatus.done || DayStatus.partly => Text(
          compactAmount(amount),
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: done ? inside : scheme.onSurface),
        ),
      DayStatus.rest => Icon(_restIcon, size: 10, color: color),
      DayStatus.slip => Icon(relapsedIcon, size: 20, color: onHabitColor(relapsed)),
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
                          DayStatus.done => filled,
                          DayStatus.partly => color.withValues(alpha: 0.24),
                          DayStatus.slip => relapsed,
                          _ => null,
                        },
                        border: switch (status) {
                          DayStatus.future || DayStatus.slip || DayStatus.done => null,
                          DayStatus.notScheduled => Border.all(color: scheme.outlineVariant),
                          _ when isToday => Border.all(color: open, width: 2.4),
                          _ => Border.all(color: open.withValues(alpha: 0.45), width: 1.4),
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

/// Seven days side by side. A tap ticks; where there is more to choose from
/// (an amount, survived or relapsed) it opens the day, and so does a long press.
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
                    : habit.isMeasure || habit.isQuit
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
