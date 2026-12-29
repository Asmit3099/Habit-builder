import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../logic/habit_log.dart';
import '../logic/streaks.dart';
import '../logic/units.dart';
import '../models/models.dart';
import '../ui/common.dart';
import '../ui/habit_controls.dart';
import '../utils/dates.dart';
import 'habit_day_sheet.dart';
import 'habit_edit_screen.dart';
import 'timer_screen.dart';

/// Habit detail: streaks, month heatmap (HAB-4), back-fill (HAB-6),
/// edit / archive / delete (HAB-5).
class HabitDetailScreen extends StatefulWidget {
  const HabitDetailScreen({super.key, required this.habitId});

  final int habitId;

  @override
  State<HabitDetailScreen> createState() => _HabitDetailScreenState();
}

class _HabitDetailScreenState extends State<HabitDetailScreen> {
  late DateTime _month;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final habit = state.habitById(widget.habitId);
    if (habit == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('Habit deleted')));
    }
    final streak = state.streakFor(habit);
    final log = state.logFor(habit);
    final (total, totalUnit) = _total(habit, log);
    final color = habitColor(context, habit.color);
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: Text(habit.name),
        actions: [
          IconButton(
            tooltip: 'Edit',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => HabitEditScreen(habit: habit)),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            onSelected: (v) async {
              if (v == 'archive') {
                await state.setHabitArchived(habit, !habit.archived);
                if (context.mounted) {
                  showSnack(context, habit.archived ? 'Archived. Find it in Settings > Archived habits' : 'Habit restored');
                }
              } else if (v == 'delete') {
                final ok = await confirm(
                  context,
                  title: 'Delete habit?',
                  message: 'This permanently deletes "${habit.name}" and all its history. '
                      'Archive it instead to keep the history.',
                );
                if (ok) {
                  await state.deleteHabit(habit);
                  if (context.mounted) Navigator.pop(context);
                }
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'archive',
                child: Text(habit.archived ? 'Restore' : 'Archive'),
              ),
              const PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Row(
            children: [
              Hero(
                tag: 'habit-icon-${habit.id}',
                child: CircleAvatar(
                  radius: 26,
                  backgroundColor: color.withValues(alpha: 0.16),
                  child: Icon(habitIcon(habit.icon), color: color, size: 28),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  habit.scheduleLabel(state.weekStartDay) +
                      (habit.reminderTime != null
                          ? ' · ${habit.rings ? 'alarm' : 'reminder'} ${formatMinutes(habit.reminderTime!)}'
                          : ''),
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              _StatCard(
                  label: 'Current streak',
                  value: '${streak.current}',
                  unit: streak.inWeeks ? 'weeks' : 'days'),
              const SizedBox(width: 8),
              _StatCard(
                  label: 'Best streak',
                  value: '${streak.best}',
                  unit: streak.inWeeks ? 'weeks' : 'days'),
              const SizedBox(width: 8),
              _StatCard(label: 'Total', value: total, unit: totalUnit),
            ],
          ),
          const SizedBox(height: 12),
          _Encouragement(
            current: streak.current,
            best: streak.best,
            weeks: streak.inWeeks,
            quit: habit.isQuit,
            color: color,
          ),
          if (!habit.archived) ...[
            const SizedBox(height: 12),
            _TodayCard(habit: habit),
          ],
          if (!habit.archived && !habit.isQuit) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              icon: const Icon(Icons.timer_outlined),
              label: const Text('Start focus for this habit'),
              onPressed: () => openTimer(context,
                  linkedType: LinkedType.habit, linkedId: habit.id, linkedTitle: habit.name),
            ),
          ],
          const SectionHeader('Last 7 days'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
                habit.isMeasure
                    ? 'Tap a day to change its amount.'
                    : habit.isQuit
                        ? 'Tap a day to mark it survived or relapsed.'
                        : 'Tap a day to tick or untick it. Hold it for a rest day.',
                style: Theme.of(context).textTheme.bodySmall),
          ),
          const SizedBox(height: 8),
          DayRow(
            habit: habit,
            first: addDays(dateOnly(now), -6),
            onOpen: (d) => showHabitDay(context, habit, d),
          ),
          const SectionHeader('History'),
          Row(
            children: [
              IconButton(
                tooltip: 'Previous month',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
              ),
              Expanded(
                child: Text(
                  DateFormat('MMMM yyyy').format(_month),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Next month',
                icon: const Icon(Icons.chevron_right),
                onPressed: DateTime(_month.year, _month.month + 1).isAfter(now)
                    ? null
                    : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
              ),
            ],
          ),
          HabitHeatmap(
            habit: habit,
            log: log,
            month: _month,
            weekStartDay: state.weekStartDay,
          ),
          const SizedBox(height: 12),
          _HeatmapLegend(habit: habit),
        ],
      ),
    );
  }
}

/// Everything so far: an amount, a number of times, or days.
(String, String) _total(Habit h, HabitLog log) {
  if (h.isMeasure) {
    return h.unit == moneyUnit
        ? ('$currencySign${compactAmount(log.total)}', 'in total')
        : (compactAmount(log.total), unitLabel(h.unit));
  }
  if (h.isQuit) return ('${log.done.length}', 'days');
  final times = {...log.done, ...log.amounts.keys}.fold(0, (n, key) => n + timesOn(h, log, key));
  return ('$times', 'times');
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.unit});

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    // "1 day", not "1 days".
    final unit = value == '1' && this.unit.endsWith('s')
        ? this.unit.substring(0, this.unit.length - 1)
        : this.unit;
    return Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
          child: Semantics(
            label: '$label: $value $unit',
            excludeSemantics: true,
            child: Column(
              children: [
                FittedBox(
                  child: Text(value, style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
                ),
                Text(unit, style: t.textTheme.labelSmall),
                const SizedBox(height: 4),
                Text(label, style: t.textTheme.labelMedium, textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Today's answer for this habit, and the less common ones next to it.
class _TodayCard extends StatelessWidget {
  const _TodayCard({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final t = Theme.of(context);
    final h = habit;
    final now = dateOnly(DateTime.now());
    final e = state.entryOn(h, now);
    final color = habitColor(context, h.color);
    final progress = goalProgress(state, h, now);
    final week = h.isMeasure && !h.hasWeeklyAmount ? state.weekAmountFor(h, now) : 0.0;
    void open() => showHabitDay(context, h, now);
    return AnimatedContainer(
      duration: motion(context, 250),
      padding: const EdgeInsets.fromLTRB(6, 8, 14, 10),
      decoration: habitDayCard(context, h, e),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                if (h.isQuit)
                  const SizedBox(width: 10)
                else ...[
                  HabitButton(habit: h, day: now, onLongPress: open),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Today', style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                      Text(dayText(state, h, now) ?? (e.done ? 'Done' : 'Not done yet'),
                          style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                      if (week > 0)
                        Text('${formatAmount(week, h.unit)} this week',
                            style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                    ],
                  ),
                ),
              ],
            ),
            if (progress != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 0, 4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(3),
                  color: color,
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(left: 10, top: 6),
              child: h.isQuit
                  ? QuitButtons(habit: h, day: now)
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (h.isMeasure)
                          FilledButton.icon(
                            icon: const Icon(Icons.add_rounded),
                            label: const Text('Add amount'),
                            onPressed: () => showAddAmount(context, h, now),
                          ),
                        if ((e.amount ?? 0) > 0) ...[
                          OutlinedButton.icon(
                            icon: const Icon(Icons.edit_outlined),
                            // The pencil at the top edits the habit itself.
                            label: Text(h.isMeasure ? 'Edit amount' : 'Edit count'),
                            onPressed: open,
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.restart_alt),
                            label: const Text('Reset'),
                            onPressed: () => resetDay(context, h, now),
                          ),
                        ],
                        OutlinedButton(
                          onPressed: () => state.setMark(h, now, e.mark == DayMark.rest ? null : DayMark.rest),
                          child: Text(e.mark == DayMark.rest ? 'Not a rest day' : 'Rest day'),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Month view. Every state has its own colour AND symbol; amounts show
/// their number.
class HabitHeatmap extends StatelessWidget {
  const HabitHeatmap({
    super.key,
    required this.habit,
    required this.log,
    required this.month,
    required this.weekStartDay,
  });

  final Habit habit;
  final HabitLog log;
  final DateTime month;
  final int weekStartDay;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(month.year, month.month, 1);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final lead = (first.weekday - weekStartDay + 7) % 7;
    final today = DateTime.now();
    final cells = <Widget>[
      for (final wd in orderedWeekdays(weekStartDay))
        Center(
          child: Text(weekdayLetter[wd - 1],
              style: Theme.of(context).textTheme.labelSmall,
              semanticsLabel: weekdayLong[wd - 1]),
        ),
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
    ];
    for (var d = 1; d <= daysInMonth; d++) {
      final day = DateTime(month.year, month.month, d);
      final status = dayStatus(habit, log, day, today, weekStartDay);
      final amount = log.amounts[dateKey(day)] ?? 0;
      final (bg, fg, icon) = _look(context, habit, status);
      final showAmount = amount > 0 && (habit.isMeasure || status == DayStatus.partly);
      final outlined = status == DayStatus.pending || (status == DayStatus.partly && dateOnly(today) == day);
      cells.add(Semantics(
        label: '${DateFormat('d MMMM').format(day)}: ${statusWord(habit, status)}'
            '${habit.isMeasure && amount > 0 ? ', ${formatAmount(amount, habit.unit)}' : ''}',
        excludeSemantics: true,
        child: Container(
          margin: const EdgeInsets.all(3),
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: outlined ? Border.all(color: openColor(context, habit), width: 2) : null,
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: showAmount
                ? Text(compactAmount(amount), style: TextStyle(color: fg, fontWeight: FontWeight.w700))
                : icon != null
                    ? Icon(icon, size: icon == Icons.fiber_manual_record ? 10 : 16, color: fg)
                    : Text('$d', style: TextStyle(color: fg)),
          ),
        ),
      ));
    }
    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      children: cells,
    );
  }
}

/// Background, mark and icon of a day.
(Color?, Color, IconData?) _look(BuildContext context, Habit habit, DayStatus status) {
  final scheme = Theme.of(context).colorScheme;
  final color = habitColor(context, habit.color);
  return switch (status) {
    DayStatus.done => (doneColor(context, habit), onHabitColor(doneColor(context, habit)), habit.isQuit ? survivedIcon : Icons.check),
    DayStatus.partly => (color.withValues(alpha: 0.26), scheme.onSurface, null),
    DayStatus.missed when habit.isQuit => (scheme.surfaceContainerHighest, scheme.onSurfaceVariant, null),
    DayStatus.missed => (scheme.errorContainer, scheme.onErrorContainer, Icons.close),
    DayStatus.rest => (color.withValues(alpha: 0.1), color, Icons.fiber_manual_record),
    DayStatus.slip => (relapsedRed(context), onHabitColor(relapsedRed(context)), relapsedIcon),
    DayStatus.notScheduled => (null, scheme.onSurfaceVariant, null),
    DayStatus.pending => (null, scheme.onSurface, null),
    DayStatus.future => (null, scheme.outline, null),
  };
}

class _HeatmapLegend extends StatelessWidget {
  const _HeatmapLegend({required this.habit});

  final Habit habit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget item(DayStatus status, String label) {
      final (bg, fg, icon) = _look(context, habit, status);
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 20,
            height: 20,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(5),
              border: bg == null ? Border.all(color: scheme.outlineVariant) : null,
            ),
            child: icon == null ? null : Icon(icon, size: icon == Icons.fiber_manual_record ? 8 : 14, color: fg),
          ),
          const SizedBox(width: 6),
          Text(label),
        ],
      );
    }

    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        if (habit.isQuit) ...[
          item(DayStatus.done, 'Survived'),
          item(DayStatus.slip, 'Relapsed'),
          item(DayStatus.missed, 'Not marked'),
        ] else ...[
          item(DayStatus.done, habit.isMeasure && habit.target != null && !habit.hasWeeklyAmount ? 'Goal reached' : 'Done'),
          if (habit.isCounted || (habit.isMeasure && habit.target != null && !habit.hasWeeklyAmount))
            item(DayStatus.partly, 'Partly'),
          item(DayStatus.missed, 'Missed'),
          item(DayStatus.rest, 'Rest day'),
          if (habit.countsWeeks || habit.scheduleType == ScheduleType.weekdays)
            item(DayStatus.notScheduled, 'Not scheduled'),
        ],
      ],
    );
  }
}

/// Positive streak copy: lead with what was achieved, never "you lost".
class _Encouragement extends StatelessWidget {
  const _Encouragement({
    required this.current,
    required this.best,
    required this.weeks,
    required this.quit,
    required this.color,
  });

  final int current;
  final int best;
  final bool weeks;
  final bool quit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final unit = weeks ? 'week' : 'day';
    String plural(int n) => n == 1 ? unit : '${unit}s';
    final String text;
    final IconData icon;
    if (current == 0 && best == 0) {
      text = quit
          ? 'Mark the first day you survive, and your streak begins.'
          : 'Every streak starts with one tick. Today is a great day to begin.';
      icon = Icons.rocket_launch_outlined;
    } else if (current == 0) {
      text = quit
          ? 'You once survived $best ${plural(best)} in a row. One marked day starts your next run.'
          : 'You once showed up $best ${plural(best)} in a row. One tick starts your next run.';
      icon = Icons.replay_rounded;
    } else if (current >= best) {
      text = 'Personal best! $current ${plural(current)} in a row and counting.';
      icon = Icons.emoji_events_outlined;
    } else {
      final gap = best - current;
      text = '$current ${plural(current)} strong. $gap more to beat your best of $best.';
      icon = Icons.trending_up_rounded;
    }
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
