import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/app_state.dart';
import '../../services/focus_timer.dart';
import '../../ui/settings_ui.dart';

/// The lengths the focus timer starts with.
class FocusSettingsScreen extends StatelessWidget {
  const FocusSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final timer = context.read<FocusTimerController>();

    /// The Focus screen shows the new length at once, unless it is running.
    Future<void> set({int? focus, int? short, int? long, int? rounds, int? countdown}) async {
      await state.setTimerDefaults(
          focus: focus, shortBreak: short, longBreak: long, rounds: rounds, countdown: countdown);
      await timer.configure();
    }

    final rounds = state.pomoRoundsBeforeLong;
    final total = rounds * state.pomoFocusMin + (rounds - 1) * state.pomoShortBreakMin;
    return Scaffold(
      appBar: AppBar(title: const Text('Focus timer')),
      body: ListView(
        padding: settingsPadding(context),
        children: [
          SettingsGroup(
            title: 'Pomodoro',
            children: [
              _Stepper(
                icon: Icons.timelapse,
                label: 'Focus',
                value: state.pomoFocusMin,
                max: 180,
                onChanged: (v) => set(focus: v),
              ),
              _Stepper(
                icon: Icons.free_breakfast_outlined,
                label: 'Short break',
                value: state.pomoShortBreakMin,
                max: 60,
                onChanged: (v) => set(short: v),
              ),
              _Stepper(
                icon: Icons.weekend_outlined,
                label: 'Long break',
                value: state.pomoLongBreakMin,
                max: 90,
                onChanged: (v) => set(long: v),
              ),
              _Stepper(
                icon: Icons.repeat,
                label: 'Rounds',
                unit: '',
                value: rounds,
                max: 12,
                onChanged: (v) => set(rounds: v),
              ),
            ],
          ),
          SettingsNote('$rounds ${rounds == 1 ? 'round takes' : 'rounds take'} ${_length(total)}. '
              'Then comes the long break of ${state.pomoLongBreakMin} min.'),
          SettingsGroup(
            title: 'Timer',
            children: [
              _Stepper(
                icon: Icons.hourglass_bottom,
                label: 'Length',
                value: state.countdownMin,
                max: 180,
                onChanged: (v) => set(countdown: v),
              ),
            ],
          ),
          const SettingsNote('Touch and hold plus or minus to go 5 at a time. A session that is running keeps its length.'),
        ],
      ),
    );
  }

  static String _length(int minutes) {
    final h = minutes ~/ 60, m = minutes % 60;
    return [if (h > 0) '$h h', if (m > 0 || h == 0) '$m min'].join(' ');
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({
    required this.icon,
    required this.label,
    required this.value,
    required this.max,
    required this.onChanged,
    this.unit = 'min',
  });

  final IconData icon;
  final String label;
  final String unit;
  final int value;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    Widget button(IconData icon, String tip, int by) => GestureDetector(
          onLongPress: () => onChanged((value + 5 * by).clamp(1, max)),
          child: IconButton(
            // The name goes in the label: a tooltip would take the long press.
            icon: Icon(icon, semanticLabel: '$tip $label'),
            onPressed: (by > 0 ? value < max : value > 1) ? () => onChanged(value + by) : null,
          ),
        );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 3, 4, 3),
      child: Row(
        children: [
          Icon(icon, size: 22, color: t.colorScheme.primary),
          const SizedBox(width: 14),
          Expanded(child: Text(label, style: t.textTheme.bodyLarge)),
          button(Icons.remove_circle_outline, 'Less', -1),
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 52),
            child: Text(
              '$value${unit.isEmpty ? '' : ' $unit'}',
              textAlign: TextAlign.center,
              textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
              style: t.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
          button(Icons.add_circle_outline, 'More', 1),
        ],
      ),
    );
  }
}
