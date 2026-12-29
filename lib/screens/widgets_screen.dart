import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config.dart';
import '../data/app_state.dart';
import '../models/models.dart';
import '../services/native_bridge.dart';
import '../ui/common.dart';

/// Shows the home screen widgets and adds them with one tap.
class WidgetsScreen extends StatelessWidget {
  const WidgetsScreen({super.key});

  static const _manualSteps =
      'Touch and hold an empty spot on your home screen, tap Widgets, then find ${AppConfig.appName}.';

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Home screen widgets')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
        children: [
          for (final w in HomeWidget.values)
            Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 200),
                        child: Image.asset(
                          'android/app/src/main/res/drawable-nodpi/widget_preview_${w.name}.png',
                          semanticLabel: 'Preview of the ${w.title} widget',
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(w.title, style: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(w.description,
                        style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      onPressed: () => _add(context, w),
                      icon: const Icon(Icons.add_to_home_screen),
                      label: const Text('Add to home screen'),
                    ),
                  ],
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Text('You can also add them yourself. $_manualSteps', style: t.textTheme.bodySmall),
          ),
        ],
      ),
    );
  }

  Future<void> _add(BuildContext context, HomeWidget widget) async {
    int? habitId;
    if (widget.perHabit) {
      final habits = context.read<AppState>().activeHabits;
      if (habits.isEmpty) {
        showSnack(context, 'Add a habit first, then add this widget.');
        return;
      }
      final habit = await _chooseHabit(context, habits);
      if (habit == null) return;
      habitId = habit.id;
    }
    final ok = await NativeBridge.pinWidget(widget, habitId: habitId);
    if (!ok && context.mounted) showSnack(context, _manualSteps);
  }

  Future<Habit?> _chooseHabit(BuildContext context, List<Habit> habits) => showModalBottomSheet<Habit>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.7),
            child: ListView(
              shrinkWrap: true,
              children: [
                const SectionHeader('Which habit?'),
                for (final h in habits)
                  ListTile(
                    leading: Icon(habitIcon(h.icon), color: habitColor(ctx, h.color)),
                    title: Text(h.name),
                    onTap: () => Navigator.pop(ctx, h),
                  ),
              ],
            ),
          ),
        ),
      );
}
