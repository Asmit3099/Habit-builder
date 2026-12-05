import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../ui/common.dart';
import 'habit_detail_screen.dart';
import 'habit_edit_screen.dart';

class HabitsScreen extends StatefulWidget {
  const HabitsScreen({super.key});

  @override
  State<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends State<HabitsScreen> {
  bool _showArchived = false;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final active = state.activeHabits;
    final archived = state.archivedHabits;
    return Scaffold(
      appBar: AppBar(title: const Text('Habits')),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'habits-fab',
        onPressed: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => const HabitEditScreen())),
        icon: const Icon(Icons.add),
        label: const Text('New habit'),
      ),
      body: active.isEmpty && archived.isEmpty
          ? Center(
              child: SingleChildScrollView(
                child: EmptyState(
                  icon: Icons.repeat,
                  title: 'No habits yet',
                  message: 'Build a streak one day at a time. Start with something small.',
                  actions: [
                    FilledButton.icon(
                      onPressed: () => Navigator.push(
                          context, MaterialPageRoute(builder: (_) => const HabitEditScreen())),
                      icon: const Icon(Icons.add),
                      label: const Text('Add a habit'),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(top: 4, bottom: 96),
              children: [
                for (final h in active) HabitTile(habit: h),
                if (archived.isNotEmpty)
                  ListTile(
                    leading: Icon(_showArchived ? Icons.expand_less : Icons.expand_more),
                    title: Text('Archived (${archived.length})'),
                    onTap: () => setState(() => _showArchived = !_showArchived),
                  ),
                if (_showArchived)
                  for (final h in archived) HabitTile(habit: h, showTick: false),
              ],
            ),
    );
  }
}

class HabitTile extends StatelessWidget {
  const HabitTile({super.key, required this.habit, this.showTick = true});

  final Habit habit;
  final bool showTick;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final now = DateTime.now();
    final done = state.isHabitDoneOn(habit, now);
    final streak = state.streakFor(habit);
    final color = Color(habit.color);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: Material(
        color: done ? color.withValues(alpha: 0.12) : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => HabitDetailScreen(habitId: habit.id!)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
            child: Row(
              children: [
                Hero(
                  tag: 'habit-icon-${habit.id}',
                  child: CircleAvatar(
                    radius: 22,
                    backgroundColor: color.withValues(alpha: 0.18),
                    child: Icon(habitIcon(habit.icon), color: color),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(habit.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 2),
                      Text(habit.scheduleLabel(state.weekStartDay),
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          WeekDots(statuses: state.last7(habit), color: color),
                          StreakChip(count: streak.current, unit: streak.unit),
                        ],
                      ),
                    ],
                  ),
                ),
                if (showTick)
                  TickButton(
                    done: done,
                    color: color,
                    label: done ? '${habit.name}, done today. Tap to undo' : 'Mark ${habit.name} done',
                    onTap: () => state.toggleHabit(habit, now),
                  )
                else
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(Icons.archive_outlined, semanticLabel: 'Archived'),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
