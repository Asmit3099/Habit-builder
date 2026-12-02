import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../ui/common.dart';
import 'chores_screen.dart';
import 'habit_detail_screen.dart';
import 'habit_edit_screen.dart';
import 'settings_screen.dart';
import 'task_sheet.dart';
import 'timer_screen.dart';
import 'todos_screen.dart';

/// HOME-1..4: everything due today on one screen.
class TodayScreen extends StatelessWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final now = DateTime.now();
    final habits = state.habitsDueToday;
    final overdue = state.overdueTasks;
    final todayTasks = state.todayOpenTasks;
    final doneTasks = state.todayCompletedTasks;
    final choreLists = state.choreListsToday;
    final (done, total) = state.todayProgress;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Today'),
            Text(DateFormat('EEEE, d MMMM').format(now), style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        heroTag: 'today-fab',
        tooltip: 'Add',
        onPressed: () => _showAddMenu(context),
        child: const Icon(Icons.add),
      ),
      body: state.isEmpty
          ? ListView(children: [
              _Header(done: done, total: total),
              EmptyState(
                icon: Icons.wb_sunny_outlined,
                title: 'Plan your day',
                message: 'Add a habit to build, a task to finish, or a weekly chore list that resets itself.',
                actions: [
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.repeat),
                    label: const Text('Add a habit'),
                    onPressed: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => const HabitEditScreen())),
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
              ),
            ])
          : ListView(
              padding: const EdgeInsets.only(bottom: 96),
              children: [
                _Header(done: done, total: total),
                const _BackupNudge(),
                if (habits.isNotEmpty) ...[
                  const SectionHeader('Habits'),
                  for (final h in habits)
                    ListTile(
                      contentPadding: const EdgeInsets.only(left: 4, right: 16),
                      leading: TickButton(
                        done: state.isHabitDoneOn(h, now),
                        color: Color(h.color),
                        label: state.isHabitDoneOn(h, now)
                            ? '${h.name}, done. Tap to undo'
                            : 'Mark ${h.name} done',
                        onTap: () => state.toggleHabit(h, now),
                      ),
                      title: Text(h.name),
                      subtitle: Builder(builder: (_) {
                        final s = state.streakFor(h);
                        return Text('${s.current}${s.unit} streak');
                      }),
                      trailing: Icon(habitIcon(h.icon), color: Color(h.color)),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => HabitDetailScreen(habitId: h.id!)),
                      ),
                    ),
                ],
                if (overdue.isNotEmpty || todayTasks.isNotEmpty || doneTasks.isNotEmpty) ...[
                  SectionHeader(
                    'Tasks',
                    trailing: IconButton(
                      tooltip: 'Add task for today',
                      icon: const Icon(Icons.add),
                      onPressed: () => showTaskSheet(context),
                    ),
                  ),
                  for (final t in overdue) TaskTile(task: t, key: ValueKey('t-${t.id}')),
                  for (final t in todayTasks) TaskTile(task: t, key: ValueKey('t-${t.id}')),
                  for (final t in doneTasks) TaskTile(task: t, key: ValueKey('t-${t.id}'), swipeable: false),
                ],
                for (final l in choreLists)
                  if (state.choresOf(l).isNotEmpty) ...[
                    SectionHeader('Chores · ${l.name}'),
                    for (final c in state.choresOf(l)) ChoreTile(chore: c),
                  ],
                if (habits.isEmpty && overdue.isEmpty && todayTasks.isEmpty && doneTasks.isEmpty &&
                    choreLists.every((l) => state.choresOf(l).isEmpty))
                  const EmptyState(
                    icon: Icons.beach_access_outlined,
                    title: 'Nothing due today',
                    message: 'Enjoy the free time, or add something with the + button.',
                  ),
              ],
            ),
    );
  }

  void _showAddMenu(BuildContext context) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.task_alt),
              title: const Text('Task'),
              onTap: () {
                Navigator.pop(ctx);
                showTaskSheet(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.repeat),
              title: const Text('Habit'),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const HabitEditScreen()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.cleaning_services_outlined),
              title: const Text('Chore list'),
              onTap: () {
                Navigator.pop(ctx);
                showChoreListEditor(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final focus = state.focusMinutesOn(DateTime.now());
    final t = Theme.of(context);
    final message = total == 0
        ? 'Nothing planned yet'
        : done == total
            ? 'All done. Great day!'
            : '${total - done} left to go';
    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            ProgressRing(done: done, total: total),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message, style: t.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text('$focus min focused today',
                      style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    icon: const Icon(Icons.timer_outlined),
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
