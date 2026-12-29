import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../ui/common.dart';
import '../ui/habit_controls.dart';
import 'habit_day_sheet.dart';
import 'habit_detail_screen.dart';

/// A habit on one day: its button, where the day stands and its streak.
class HabitRow extends StatelessWidget {
  const HabitRow({super.key, required this.habit, required this.day, required this.enabled});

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
        // Nothing to start on a day that can't be changed.
        (s.current > 0 || !enabled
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
        decoration: habitDayCard(context, habit, e),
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
