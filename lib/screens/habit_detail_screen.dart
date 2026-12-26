import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../logic/streaks.dart';
import '../models/models.dart';
import '../ui/common.dart';
import '../utils/dates.dart';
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
    final done = state.doneDatesFor(habit);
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
                  showSnack(context, habit.archived ? 'Habit archived' : 'Habit restored');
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
                child: Text(habit.archived ? 'Unarchive' : 'Archive'),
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
                          ? ' · reminder ${formatMinutes(habit.reminderTime!)}'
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
              _StatCard(label: 'Total', value: '${done.length}', unit: 'times'),
            ],
          ),
          const SizedBox(height: 12),
          _Encouragement(current: streak.current, best: streak.best, weeks: streak.inWeeks, color: color),
          if (!habit.archived) ...[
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
            child: Text('Tap a day to tick or untick it.',
                style: Theme.of(context).textTheme.bodySmall),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 6; i >= 0; i--)
                Expanded(
                  child: _BackfillDay(
                    day: addDays(dateOnly(now), -i),
                    done: done.contains(dateKey(addDays(now, -i))),
                    color: color,
                    onTap: () => state.toggleHabit(habit, addDays(now, -i)),
                  ),
                ),
            ],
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
            doneDates: done,
            month: _month,
            weekStartDay: state.weekStartDay,
          ),
          const SizedBox(height: 12),
          const _HeatmapLegend(),
        ],
      ),
    );
  }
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
                Text(value, style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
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

class _BackfillDay extends StatelessWidget {
  const _BackfillDay({
    required this.day,
    required this.done,
    required this.color,
    required this.onTap,
  });

  final DateTime day;
  final bool done;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final label = DateFormat('EEEE d MMMM').format(day);
    return Semantics(
      button: true,
      checked: done,
      label: '$label, ${done ? 'done' : 'not done'}',
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Column(
            children: [
              Text(weekdayLetter[day.weekday - 1], style: Theme.of(context).textTheme.labelSmall),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 40),
                child: AspectRatio(
                  aspectRatio: 1,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: done ? color : null,
                      border: Border.all(color: color, width: 2),
                    ),
                    padding: const EdgeInsets.all(4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: done
                          ? Icon(Icons.check, color: onHabitColor(color), size: 20)
                          : Text('${day.day}'),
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

/// Month view. Done / missed / not scheduled differ by colour AND symbol.
class HabitHeatmap extends StatelessWidget {
  const HabitHeatmap({
    super.key,
    required this.habit,
    required this.doneDates,
    required this.month,
    required this.weekStartDay,
  });

  final Habit habit;
  final Set<String> doneDates;
  final DateTime month;
  final int weekStartDay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = habitColor(context, habit.color);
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
      final status = dayStatus(habit, doneDates, day, today, weekStartDay);
      final (Color? bg, Color fg, IconData? icon, String word) = switch (status) {
        DayStatus.done => (color, onHabitColor(color), Icons.check, 'done'),
        DayStatus.missed => (scheme.errorContainer, scheme.onErrorContainer, Icons.close, 'missed'),
        DayStatus.notScheduled => (null, scheme.onSurfaceVariant, null, 'not scheduled'),
        DayStatus.pending => (null, scheme.onSurface, null, 'today, not done yet'),
        DayStatus.future => (null, scheme.outline, null, 'upcoming'),
      };
      cells.add(Semantics(
        label: '${DateFormat('d MMMM').format(day)}: $word',
        excludeSemantics: true,
        child: Container(
          margin: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: status == DayStatus.pending ? Border.all(color: color, width: 2) : null,
          ),
          child: Center(
            child: icon != null
                ? Icon(icon, size: 16, color: fg)
                : Text('$d',
                    style: TextStyle(
                      color: fg,
                      decoration: status == DayStatus.notScheduled ? TextDecoration.none : null,
                    )),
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

class _HeatmapLegend extends StatelessWidget {
  const _HeatmapLegend();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget item(Widget swatch, String label) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [swatch, const SizedBox(width: 6), Text(label)],
        );
    Widget box(Color? c, IconData? i, Color fg) => Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: c,
            borderRadius: BorderRadius.circular(5),
            border: c == null ? Border.all(color: scheme.outlineVariant) : null,
          ),
          child: i != null ? Icon(i, size: 14, color: fg) : null,
        );
    return Wrap(
      spacing: 16,
      runSpacing: 8,
      children: [
        item(box(scheme.primary, Icons.check, scheme.onPrimary), 'Done'),
        item(box(scheme.errorContainer, Icons.close, scheme.onErrorContainer), 'Missed'),
        item(box(null, null, scheme.onSurface), 'Not scheduled'),
      ],
    );
  }
}

/// Positive streak copy: lead with what was achieved, never "you lost".
class _Encouragement extends StatelessWidget {
  const _Encouragement({required this.current, required this.best, required this.weeks, required this.color});

  final int current;
  final int best;
  final bool weeks;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final unit = weeks ? 'week' : 'day';
    String plural(int n) => n == 1 ? unit : '${unit}s';
    final String text;
    final IconData icon;
    if (current == 0 && best == 0) {
      text = 'Every streak starts with one tick. Today is a great day to begin.';
      icon = Icons.rocket_launch_outlined;
    } else if (current == 0) {
      text = 'You once showed up $best ${plural(best)} in a row. One tick starts your next run.';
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
