import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_state.dart';
import '../../models/models.dart';
import '../../ui/common.dart';
import '../../ui/settings_ui.dart';
import '../habit_detail_screen.dart';

/// Habits put away with their history: look back, restore or delete.
class ArchivedHabitsScreen extends StatelessWidget {
  const ArchivedHabitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final habits = state.archivedHabits;
    return Scaffold(
      appBar: AppBar(title: const Text('Archived habits')),
      body: habits.isEmpty
          ? const Center(
              child: SingleChildScrollView(
                child: EmptyState(
                  icon: Icons.archive_outlined,
                  title: 'Nothing archived',
                  message: 'To put a habit away and keep its history, open it and choose Archive in the menu.',
                ),
              ),
            )
          : ListView(
              padding: settingsPadding(context),
              children: [
                SettingsGroup(children: [for (final h in habits) _row(context, state, h)]),
                const SettingsNote('Archived habits keep their history. They have no reminders and are not on your '
                    'Today page or widgets.'),
              ],
            ),
    );
  }

  Widget _row(BuildContext context, AppState state, Habit h) {
    final best = state.streakFor(h);
    return ListTile(
      contentPadding: const EdgeInsets.only(left: 16, right: 4),
      leading: Icon(habitIcon(h.icon), color: habitColor(context, h.color)),
      title: Text(h.name),
      subtitle: Text(best.best == 0
          ? h.scheduleLabel(state.weekStartDay)
          : 'Best streak: ${best.best} ${best.inWeeks ? 'week' : 'day'}${best.best == 1 ? '' : 's'}'),
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => HabitDetailScreen(habitId: h.id!))),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: 'Restore ${h.name}',
            icon: const Icon(Icons.unarchive_outlined),
            onPressed: () async {
              await state.setHabitArchived(h, false);
              if (context.mounted) {
                showSnack(context, '${h.name} is back', undo: () => state.setHabitArchived(h, true));
              }
            },
          ),
          IconButton(
            tooltip: 'Delete ${h.name}',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final ok = await confirm(
                context,
                title: 'Delete habit?',
                message: 'This permanently deletes "${h.name}" and all its history.',
              );
              if (ok) await state.deleteHabit(h);
            },
          ),
        ],
      ),
    );
  }
}
