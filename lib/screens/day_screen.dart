import 'dart:async';
import 'dart:collection';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../ui/common.dart';
import '../ui/habit_controls.dart';
import '../utils/dates.dart';
import 'chores_screen.dart';
import 'habit_row.dart';
import 'task_sheet.dart';
import 'todos_screen.dart';

/// Everything at one time of the day.
class DaySlot {
  final habits = <Habit>[];
  final tasks = <TaskItem>[];
  final chores = <ChoreList>[];

  bool get isEmpty => habits.isEmpty && tasks.isEmpty && chores.isEmpty;
}

/// A day in time order. The Today Timeline widget (WidgetUpdater.kt) sorts the
/// same way: a habit at its reminder, a to-do at its own time or its reminder,
/// chores at the reminder of their list.
class DayPlan {
  /// From earlier days, only on today.
  final overdue = <TaskItem>[];

  /// By minutes after midnight.
  final times = SplayTreeMap<int, DaySlot>();
  final anyTime = DaySlot();

  bool get isEmpty => overdue.isEmpty && times.isEmpty && anyTime.isEmpty;

  DaySlot at(int? time) => time == null ? anyTime : times.putIfAbsent(time, DaySlot.new);
}

DayPlan dayPlan(AppState state, DateTime day) {
  final plan = DayPlan();
  final key = dateKey(day);
  final isToday = key == todayKey();
  if (isToday) plan.overdue.addAll(state.overdueTasks);
  for (final h in state.habitsDueOn(day)) {
    plan.at(h.reminderTime).habits.add(h);
  }
  final tasks = isToday
      ? [...state.todayOpenTasks, ...state.todayCompletedTasks]
      // Due that day, or finished on it.
      : state.tasks.where((t) => t.dueDate == key || t.isDone && t.completedAt!.startsWith(key));
  for (final t in tasks) {
    plan.at(t.dueTime ?? t.reminderTime).tasks.add(t);
  }
  for (final l in state.choreLists) {
    if (hasWeekday(l.weekdays, day.weekday) && state.choresOf(l).isNotEmpty) plan.at(l.reminderTime).chores.add(l);
  }
  return plan;
}

/// The whole day from morning to night: habits, to-dos and chores together, in
/// time order. Other days can be looked at too, also ahead.
class DayScreen extends StatefulWidget {
  const DayScreen({super.key, this.day});

  /// Null for today.
  final DateTime? day;

  @override
  State<DayScreen> createState() => _DayScreenState();
}

class _DayScreenState extends State<DayScreen> {
  /// Null follows today, also past midnight.
  late DateTime? _day = widget.day;

  /// Moves the "Now" line.
  late final Timer _clock = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));

  @override
  void initState() {
    super.initState();
    _clock;
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  void _show(DateTime day) => setState(() => _day = day == dateOnly(DateTime.now()) ? null : day);

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final now = DateTime.now();
    final today = dateOnly(now);
    final day = _day ?? today;
    final isToday = day == today;
    final first = DateTime(now.year - 1);
    final last = DateTime(now.year + 1, 12, 31);
    final plan = dayPlan(state, day);
    final summary = _summary(state, plan, day, today);
    final t = Theme.of(context);

    List<Widget> slot(DaySlot s) => [
          for (final h in s.habits) HabitRow(habit: h, day: day, enabled: canChangeDay(day, today)),
          for (final task in s.tasks)
            TaskTile(key: ValueKey('t-${task.id}'), task: task, swipeable: !task.isDone),
          for (final l in s.chores) _Chores(list: l, day: day),
        ];

    final minutes = now.hour * 60 + now.minute;
    // Between what has passed and what is still to come.
    final next = plan.times.keys.where((time) => time > minutes).firstOrNull;
    final nowLine = _TimeLine(label: 'Now, ${formatMinutes(minutes)}', color: t.colorScheme.primary);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Whole day'),
        actions: [
          if (!isToday)
            IconButton(
              tooltip: 'Back to today',
              icon: const Icon(Icons.today),
              onPressed: () => setState(() => _day = null),
            ),
          if (!day.isBefore(today))
            IconButton(
              tooltip: 'Add a task for this day',
              icon: const Icon(Icons.add),
              onPressed: () => showTaskSheet(context, defaultDue: isToday ? null : dateKey(day)),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Previous day',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: day.isAfter(first) ? () => _show(addDays(day, -1)) : null,
                  ),
                  Expanded(
                    child: TextButton(
                      onPressed: () async {
                        final d = await showDatePicker(
                          context: context,
                          initialDate: day,
                          firstDate: first,
                          lastDate: last,
                        );
                        if (d != null && mounted) _show(d);
                      },
                      child: Column(
                        children: [
                          Text(
                            DateFormat(day.year == today.year ? 'EEEE, d MMMM' : 'EEEE, d MMMM yyyy').format(day),
                            textAlign: TextAlign.center,
                            style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                          ),
                          if (summary.isNotEmpty)
                            Text(
                              summary,
                              textAlign: TextAlign.center,
                              style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                            ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next day',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: day.isBefore(last) ? () => _show(addDays(day, 1)) : null,
                  ),
                ],
              ),
            ),
            if (plan.isEmpty)
              EmptyState(
                icon: Icons.event_available_outlined,
                title: day.isBefore(today) ? 'Nothing on this day' : 'Nothing planned',
                message: day.isBefore(today)
                    ? 'No habits, to-dos or chores belonged to this day.'
                    : 'Add a task with the + button at the top.',
              ),
            if (plan.overdue.isNotEmpty) ...[
              const SectionHeader('Overdue'),
              for (final task in plan.overdue) TaskTile(key: ValueKey('t-${task.id}'), task: task),
            ],
            for (final MapEntry(key: time, value: s) in plan.times.entries) ...[
              if (isToday && time == next) nowLine,
              _TimeLine(
                label: formatMinutes(time),
                color: isToday && time <= minutes ? t.colorScheme.onSurfaceVariant : t.colorScheme.onSurface,
              ),
              ...slot(s),
            ],
            if (isToday && next == null && plan.times.isNotEmpty) nowLine,
            if (!plan.anyTime.isEmpty) ...[
              const SectionHeader('Any time'),
              ...slot(plan.anyTime),
            ],
            if (!plan.isEmpty && plan.times.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Text(
                  'Give a habit a reminder or a to-do a time, and it moves to its place in the day.',
                  style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                ),
              ),
          ],
        ),
      ),
    );
  }

  String _summary(AppState state, DayPlan plan, DateTime day, DateTime today) {
    var (done, total) = day == today ? state.todayProgress : state.habitProgressOn(day);
    if (day != today) {
      for (final s in [...plan.times.values, plan.anyTime]) {
        total += s.tasks.length;
        done += s.tasks.where((t) => t.isDone).length;
        // Chores only know whether they were done this week.
        if (day.isAfter(today)) total += s.chores.length;
      }
    }
    final near = day == today || day == addDays(today, 1) || day == addDays(today, -1);
    return [
      if (near) friendlyDate(dateKey(day)),
      if (total > 0) day.isAfter(today) ? '$total planned' : '$done of $total done',
    ].join(' · ');
  }
}

/// The time above everything that belongs to it.
class _TimeLine extends StatelessWidget {
  const _TimeLine({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Row(
          children: [
            Semantics(
              header: true,
              child: Text(
                label,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(color: color, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: Divider(height: 1, color: color.withValues(alpha: 0.3))),
          ],
        ),
      );
}

class _Chores extends StatelessWidget {
  const _Chores({required this.list, required this.day});

  final ChoreList list;
  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final chores = state.choresOf(list);
    final done = chores.where((c) => c.doneThisWeek).length;
    final t = Theme.of(context);
    // Ticks belong to the week that runs now. Another week starts empty.
    final thisWeek = weekStartOf(day, state.weekStartDay) == weekStartOf(DateTime.now(), state.weekStartDay);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          leading: Icon(Icons.cleaning_services_outlined, color: t.colorScheme.primary),
          title: Text('Chores · ${list.name}'),
          trailing: Text(thisWeek ? '$done/${chores.length}' : '${chores.length}', style: t.textTheme.labelLarge),
        ),
        if (thisWeek)
          for (final c in chores) ChoreTile(chore: c),
      ],
    );
  }
}
