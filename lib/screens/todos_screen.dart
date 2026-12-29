import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../ui/common.dart';
import '../ui/pill_nav.dart';
import '../utils/dates.dart';
import 'task_sheet.dart';
import 'timer_screen.dart';

enum _Show { today, upcoming, completed }

/// TODO-2: Today, Upcoming and Completed lists.
class TodosView extends StatefulWidget {
  const TodosView({super.key});

  @override
  State<TodosView> createState() => _TodosViewState();
}

class _TodosViewState extends State<TodosView> with AutomaticKeepAliveClientMixin {
  _Show _show = _Show.today;

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final state = context.watch<AppState>();
    final today = [...state.overdueTasks, ...state.todayOpenTasks];
    final upcoming = state.upcomingTasks;
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Row(
            children: [
              for (final (show, label) in [
                (_Show.today, 'Today · ${today.length}'),
                (_Show.upcoming, 'Upcoming · ${upcoming.length}'),
                (_Show.completed, 'Done'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(label),
                    showCheckmark: false,
                    selected: _show == show,
                    onSelected: (_) => setState(() => _show = show),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: switch (_show) {
            _Show.today => _TaskList(
                key: const ValueKey(_Show.today),
                tasks: today,
                empty: const EmptyState(
                  icon: Icons.task_alt,
                  title: 'Nothing for today',
                  message: 'Add a task. Tasks without a date show up here.',
                ),
              ),
            _Show.upcoming => _TaskList(
                key: const ValueKey(_Show.upcoming),
                tasks: upcoming,
                groupByDate: true,
                empty: const EmptyState(
                  icon: Icons.event_available,
                  title: 'Nothing coming up',
                  message: 'Tasks with a future due date appear here.',
                ),
              ),
            _Show.completed => _TaskList(
                key: const ValueKey(_Show.completed),
                tasks: state.completedTasks,
                empty: const EmptyState(
                  icon: Icons.celebration_outlined,
                  title: 'No completed tasks yet',
                  message: 'Swipe a task right to complete it.',
                ),
              ),
          },
        ),
      ],
    );
  }
}

class _TaskList extends StatelessWidget {
  const _TaskList({super.key, required this.tasks, required this.empty, this.groupByDate = false});

  final List<TaskItem> tasks;
  final Widget empty;
  final bool groupByDate;

  @override
  Widget build(BuildContext context) {
    if (tasks.isEmpty) {
      return Center(child: SingleChildScrollView(padding: barPadding(context), child: empty));
    }
    final children = <Widget>[];
    String? lastDate;
    for (final t in tasks) {
      if (groupByDate && t.dueDate != lastDate) {
        lastDate = t.dueDate;
        children.add(SectionHeader(friendlyDate(t.dueDate!)));
      }
      children.add(TaskTile(task: t, key: ValueKey('task-${t.id}')));
    }
    return ListView(padding: barPadding(context), children: children);
  }
}

/// TODO-4: swipe right completes; swipe left deletes with a 5-second Undo.
class TaskTile extends StatelessWidget {
  const TaskTile({super.key, required this.task, this.swipeable = true});

  final TaskItem task;
  final bool swipeable;

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    final scheme = Theme.of(context).colorScheme;
    final overdue = !task.isDone && task.dueDate != null && task.dueDate!.compareTo(todayKey()) < 0;

    final details = <String>[
      if (task.dueDate != null) (overdue ? 'Overdue · ' : '') + friendlyDate(task.dueDate!),
      if (task.dueTime != null) formatMinutes(task.dueTime!),
      if (task.isDone) 'Done ${DateFormat('d MMM, h:mm a').format(DateTime.parse(task.completedAt!))}',
    ];

    final tile = ListTile(
      contentPadding: const EdgeInsets.only(left: 4, right: 8),
      leading: TickButton(
        done: task.isDone,
        color: overdue ? scheme.error : null,
        label: task.isDone ? '${task.title}, done. Tap to reopen' : 'Complete ${task.title}',
        onTap: () => state.setTaskDone(task, !task.isDone),
      ),
      title: Text(
        task.title,
        style: TextStyle(
          decoration: task.isDone ? TextDecoration.lineThrough : null,
          color: overdue ? scheme.error : (task.isDone ? scheme.onSurfaceVariant : null),
        ),
      ),
      subtitle: details.isEmpty
          ? null
          : Text(details.join(' · '), style: TextStyle(color: overdue ? scheme.error : null)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (task.reminderTime != null && !task.isDone)
            Icon(
              task.rings ? Icons.alarm : Icons.notifications_outlined,
              size: 18,
              semanticLabel: task.rings ? 'Has alarm' : 'Has reminder',
              color: scheme.onSurfaceVariant,
            ),
          _PriorityBadge(priority: task.priority),
        ],
      ),
      onTap: () => showTaskSheet(context, task: task),
      onLongPress: task.isDone
          ? null
          : () => openTimer(context, linkedType: LinkedType.task, linkedId: task.id, linkedTitle: task.title),
    );

    if (!swipeable) return tile;
    return Dismissible(
      key: ValueKey('dismiss-${task.id}-${task.isDone}'),
      background: Container(
        color: Colors.green.shade600,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.only(left: 24),
        child: Icon(task.isDone ? Icons.undo : Icons.check, color: Colors.white),
      ),
      secondaryBackground: Container(
        color: scheme.error,
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        child: Icon(Icons.delete_outline, color: scheme.onError),
      ),
      confirmDismiss: (dir) async {
        if (dir == DismissDirection.startToEnd) {
          await state.setTaskDone(task, !task.isDone);
          return false;
        }
        return true;
      },
      onDismissed: (_) {
        final messenger = ScaffoldMessenger.of(context);
        state.deleteTask(task);
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(
            content: Text('Deleted "${task.title}"'),
            duration: const Duration(seconds: 5),
            persist: false,
            action: SnackBarAction(label: 'Undo', onPressed: () => state.restoreTask(task)),
          ));
      },
      child: tile,
    );
  }
}

class _PriorityBadge extends StatelessWidget {
  const _PriorityBadge({required this.priority});

  final Priority priority;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (String label, Color bg, Color fg) = switch (priority) {
      Priority.high => ('High', scheme.errorContainer, scheme.onErrorContainer),
      Priority.medium => ('Med', scheme.secondaryContainer, scheme.onSecondaryContainer),
      Priority.low => ('Low', scheme.surfaceContainerHighest, scheme.onSurfaceVariant),
    };
    return Container(
      margin: const EdgeInsets.only(left: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Text(label,
          style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
          semanticsLabel: '$label priority'),
    );
  }
}
