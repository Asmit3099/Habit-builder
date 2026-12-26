import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../ui/common.dart';
import '../ui/habit_controls.dart';
import '../ui/palettes.dart';
import '../ui/pill_nav.dart';
import '../utils/dates.dart';
import 'chores_screen.dart';
import 'habit_create_screen.dart';
import 'habit_day_sheet.dart';
import 'habit_detail_screen.dart';
import 'home_actions.dart';
import 'settings_screen.dart';
import 'task_sheet.dart';
import 'timer_screen.dart';
import 'todos_screen.dart';

/// HOME-1..4: everything due today on one screen, with a week strip to look
/// back at (and back-fill) earlier days of this week.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  DateTime? _selected; // null = today

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final now = DateTime.now();
    final today = dateOnly(now);
    final day = _selected ?? today;
    final isToday = day == today;

    final habits = state.habitsDueOn(day);
    final overdue = isToday ? state.overdueTasks : const <TaskItem>[];
    final todayTasks = isToday ? state.todayOpenTasks : const <TaskItem>[];
    final doneTasks = isToday ? state.todayCompletedTasks : const <TaskItem>[];
    final choreLists = isToday ? state.choreListsToday : const <ChoreList>[];
    final (done, total) = isToday ? state.todayProgress : state.habitProgressOn(day);
    final canEdit = canChangeDay(day, today);

    final children = <Widget>[
      _Header(done: done, total: total, day: day, isToday: isToday),
      _WeekStrip(
        selected: day,
        onSelect: (d) => setState(() => _selected = d == today ? null : d),
      ),
      if (!isToday)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Viewing ${DateFormat('EEEE d MMM').format(day)}. Tap a circle to fix a missed tick.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              ActionChip(
                avatar: const Icon(Icons.today, size: 18),
                label: const Text('Today'),
                onPressed: () => setState(() => _selected = null),
              ),
            ],
          ),
        ),
      if (isToday && state.offerNewLook) const _NewLookCard(),
      if (isToday) const _BackupNudge(),
    ];

    if (state.isEmpty) {
      children.add(EmptyState(
        icon: Icons.wb_sunny_outlined,
        title: 'Plan your day',
        message: 'Add a habit to build, a task to finish, or a weekly chore list that resets itself.',
        actions: [
          FilledButton.tonalIcon(
            icon: const Icon(Icons.repeat),
            label: const Text('Add a habit'),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HabitCreateScreen())),
          ),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.task_alt),
            label: const Text('Add a task'),
            onPressed: () => showTaskSheet(context),
          ),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.cleaning_services_outlined),
            label: const Text('Add a chore list'),
            onPressed: () => showChoreListEditor(context),
          ),
        ],
      ));
    } else {
      if (habits.isNotEmpty) {
        children.add(const SectionHeader('Habits'));
        for (final h in habits) {
          children.add(_HabitRow(habit: h, day: day, enabled: canEdit));
        }
      }
      if (overdue.isNotEmpty || todayTasks.isNotEmpty || doneTasks.isNotEmpty) {
        children.add(SectionHeader(
          'Tasks',
          trailing: IconButton(
            tooltip: 'Add task for today',
            icon: const Icon(Icons.add),
            onPressed: () => showTaskSheet(context),
          ),
        ));
        for (final t in overdue) {
          children.add(TaskTile(task: t, key: ValueKey('t-${t.id}')));
        }
        for (final t in todayTasks) {
          children.add(TaskTile(task: t, key: ValueKey('t-${t.id}')));
        }
        for (final t in doneTasks) {
          children.add(TaskTile(task: t, key: ValueKey('t-${t.id}'), swipeable: false));
        }
      }
      for (final l in choreLists) {
        final items = state.choresOf(l);
        if (items.isEmpty) continue;
        final doneCount = items.where((c) => c.doneThisWeek).length;
        children.add(SectionHeader(
          'Chores · ${l.name}',
          trailing: Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Text('$doneCount/${items.length}', style: Theme.of(context).textTheme.labelLarge),
          ),
        ));
        for (final c in items) {
          children.add(ChoreTile(chore: c));
        }
      }
      final nothing = habits.isEmpty &&
          overdue.isEmpty &&
          todayTasks.isEmpty &&
          doneTasks.isEmpty &&
          choreLists.every((l) => state.choresOf(l).isEmpty);
      if (nothing) {
        children.add(EmptyState(
          icon: isToday ? Icons.beach_access_outlined : Icons.event_busy_outlined,
          title: isToday ? 'Nothing due today' : 'No habits on this day',
          message: isToday
              ? 'Enjoy the free time, or add something with the + button.'
              : 'None of your habits were scheduled for this day.',
        ));
      }
    }

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_greeting(now), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
            Text(DateFormat('EEEE, d MMMM').format(now), style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: homeActions(context),
      ),
      body: ListView(padding: barPadding(context), children: children),
    );
  }

  String _greeting(DateTime now) {
    final h = now.hour;
    if (h < 5) return 'Good night';
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }
}

/// The add button on Today: a task, a habit or a chore list.
void showAddMenu(BuildContext context) {
  showModalBottomSheet(
    context: context,
    showDragHandle: true,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Row(
          children: [
            _AddOption(
              icon: Icons.task_alt,
              label: 'Task',
              onTap: () {
                Navigator.pop(ctx);
                showTaskSheet(context);
              },
            ),
            const SizedBox(width: 12),
            _AddOption(
              icon: Icons.repeat,
              label: 'Habit',
              onTap: () {
                Navigator.pop(ctx);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const HabitCreateScreen()));
              },
            ),
            const SizedBox(width: 12),
            _AddOption(
              icon: Icons.cleaning_services_outlined,
              label: 'Chore list',
              onTap: () {
                Navigator.pop(ctx);
                showChoreListEditor(context);
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _AddOption extends StatelessWidget {
  const _AddOption({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Expanded(
      child: Material(
        color: scheme.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              children: [
                Icon(icon, size: 30, color: scheme.onSecondaryContainer),
                const SizedBox(height: 8),
                Text(label, style: TextStyle(color: scheme.onSecondaryContainer, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HabitRow extends StatelessWidget {
  const _HabitRow({required this.habit, required this.day, required this.enabled});

  final Habit habit;
  final DateTime day;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final e = state.entryOn(habit, day);
    final done = e.done;
    final s = state.streakFor(habit);
    final quit = habit.isQuit;
    final color = habitColor(context, habit.color);
    final t = Theme.of(context);
    final scheme = t.colorScheme;
    final text = dayText(state, habit, day) ??
        (s.current > 0
            ? null
            : s.best > 0
                ? 'Best ${s.best}${s.unit}. Start a new run today'
                : 'Start your streak today');
    final onOpen = enabled ? () => showHabitDay(context, habit, day) : null;
    final icon = Padding(
      padding: const EdgeInsets.all(12),
      child: Icon(habitIcon(habit.icon), color: color),
    );
    // Once there is an amount it can be changed or taken back here.
    final trailing = enabled && habit.isMeasure && (e.amount ?? 0) > 0
        ? IconButton(
            tooltip: 'Edit or reset ${habit.name}',
            icon: Icon(Icons.edit_outlined, color: color),
            onPressed: onOpen,
          )
        : quit
            ? const SizedBox(width: 8)
            : icon;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: AnimatedContainer(
        duration: motion(context, 250),
        decoration: habitCard(context, color, done: done),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => HabitDetailScreen(habitId: habit.id!)),
            ),
            onLongPress: onOpen,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(4, 6, 4, 6),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        if (quit)
                          icon
                        else
                          HabitButton(habit: habit, day: day, enabled: enabled, onLongPress: onOpen),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(habit.name,
                                  style: t.textTheme.bodyLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: done ? scheme.onSurfaceVariant : null,
                                  )),
                              if (text != null)
                                Text(text, style: t.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant)),
                            ],
                          ),
                        ),
                        if (s.current > 0) ...[
                          const SizedBox(width: 8),
                          StreakChip(count: s.current, unit: s.unit),
                        ],
                        trailing,
                      ],
                    ),
                    if (quit)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(8, 2, 8, 6),
                        child: QuitButtons(habit: habit, day: day, enabled: enabled),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Seven days of the current week; each shows a mini ring of habit progress.
class _WeekStrip extends StatelessWidget {
  const _WeekStrip({required this.selected, required this.onSelect});

  final DateTime selected;
  final ValueChanged<DateTime> onSelect;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final today = dateOnly(DateTime.now());
    final start = weekStartOf(today, state.weekStartDay);
    final scheme = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
      child: Row(
        children: [
          for (var i = 0; i < 7; i++)
            Builder(builder: (context) {
              final d = addDays(start, i);
              final future = d.isAfter(today);
              final isSel = d == selected;
              final isToday = d == today;
              final (done, total) = state.habitProgressOn(d);
              return Expanded(
                child: Semantics(
                  button: !future,
                  selected: isSel,
                  label: '${DateFormat('EEEE d MMMM').format(d)}'
                      '${future ? '' : ', $done of $total habits done'}',
                  excludeSemantics: true,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: future ? null : () => onSelect(d),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 2),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      decoration: BoxDecoration(
                        color: isSel ? scheme.primaryContainer : null,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: isSel
                              ? scheme.primary.withValues(alpha: 0.5)
                              : isToday
                                  ? scheme.outlineVariant
                                  : Colors.transparent,
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(weekdayShort[d.weekday - 1].substring(0, 2),
                              style: t.labelSmall?.copyWith(
                                color: isSel ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                                fontWeight: isToday ? FontWeight.w800 : null,
                              )),
                          const SizedBox(height: 6),
                          SizedBox(
                            width: 30,
                            height: 30,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                CircularProgressIndicator(
                                  value: future || total == 0 ? 0 : done / total,
                                  strokeWidth: 3,
                                  backgroundColor: scheme.surfaceContainerHighest,
                                ),
                                if (!future && total > 0 && done == total)
                                  Icon(Icons.check_rounded, size: 16, color: AppColors.of(context).fill)
                                else
                                  Text('${d.day}',
                                      style: t.labelMedium?.copyWith(
                                        fontWeight: isToday ? FontWeight.w800 : null,
                                        color: future ? scheme.outline : null,
                                      )),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.done, required this.total, required this.day, required this.isToday});

  final int done;
  final int total;
  final DateTime day;
  final bool isToday;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final focus = state.focusMinutesOn(day);
    final t = Theme.of(context);
    final left = total - done;
    // After a rest day or a slip nothing is left, but not all of it is done.
    final marked = isToday && state.habitsDueToday.any((h) => state.entryOn(h, day).mark != null);
    final message = left > 0
        ? '$left left to go'
        : marked
            ? "That's everything for today"
            : total == 0
                ? 'Nothing planned yet'
                : isToday
                    ? 'All done. Great day!'
                    : 'All habits done';
    final pct = total == 0 ? 0 : (done * 100 / total).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 0),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: t.colorScheme.primary.withValues(alpha: 0.22)),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [t.colorScheme.primaryContainer, t.colorScheme.surfaceContainerLow],
          ),
        ),
        padding: const EdgeInsets.all(18),
        child: Row(
          children: [
            ProgressRing(done: done, total: total, size: 92),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: Text(message,
                        key: ValueKey(message),
                        style: t.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: t.colorScheme.onSurface,
                        )),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    total == 0 ? '$focus min focused' : '$pct% complete · $focus min focused',
                    style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  if (isToday)
                    FilledButton.icon(
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Start focus'),
                      onPressed: () => openTimer(context),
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

/// Shown once to people who used the app before palettes existed.
class _NewLookCard extends StatelessWidget {
  const _NewLookCard();

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final t = Theme.of(context);
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.palette_outlined, color: t.colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text('New: Green & Black',
                    style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 6),
            const Text('A calm look that lets your habit colours stand out, in light and dark. '
                'There are more themes in Settings.'),
            const SizedBox(height: 4),
            OverflowBar(
              alignment: MainAxisAlignment.end,
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => state.answerNewLook(accept: false),
                  child: const Text('Keep my look'),
                ),
                FilledButton(
                  onPressed: () {
                    state.answerNewLook(accept: true);
                    showSnack(context, 'You can change it in Settings > Theme.');
                  },
                  child: const Text('Try it'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Monthly reminder to export a backup (risk: lost phone).
class _BackupNudge extends StatelessWidget {
  const _BackupNudge();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    DateTime? parse(String? s) => s == null ? null : DateTime.tryParse(s);
    final last = parse(state.meta('lastBackupAt'));
    final dismissed = parse(state.meta('backupNudgeDismissedAt'));
    final firstUse = parse(state.meta('firstUseAt'));
    final now = DateTime.now();
    bool olderThan30(DateTime? d) => d == null || now.difference(d).inDays >= 30;
    if (firstUse == null || !olderThan30(firstUse)) return const SizedBox.shrink();
    if (!olderThan30(last) || !olderThan30(dismissed)) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: ListTile(
        leading: const Icon(Icons.save_alt),
        title: const Text('Back up your data'),
        subtitle: const Text('Your data lives only on this phone. Save a backup file once a month.'),
        isThreeLine: true,
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
        trailing: IconButton(
          tooltip: 'Dismiss',
          icon: const Icon(Icons.close),
          onPressed: () => state.setMeta('backupNudgeDismissedAt', now.toIso8601String()),
        ),
      ),
    );
  }
}
