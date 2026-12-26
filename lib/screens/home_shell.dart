import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../logic/feedback.dart';
import '../services/focus_timer.dart';
import '../services/native_bridge.dart';
import '../ui/celebration.dart';
import '../ui/common.dart';
import 'chores_screen.dart';
import 'habits_screen.dart';
import 'stats_screen.dart';
import 'today_screen.dart';
import 'todos_screen.dart';

/// Five-tab bottom navigation with one adaptive banner above the bar.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _index = 0;
  late final FocusTimerController _timer;
  late final AppState _app;
  bool _wasAllDone = false;

  static const _pages = [
    TodayScreen(),
    HabitsScreen(),
    TodosScreen(),
    ChoresScreen(),
    StatsScreen(),
  ];

  @override
  void initState() {
    super.initState();
    _timer = context.read<FocusTimerController>();
    _timer.addListener(_onTimer);
    _app = context.read<AppState>();
    _wasAllDone = _allDoneToday();
    _app.addListener(_onApp);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onTimer());
  }

  @override
  void dispose() {
    _timer.removeListener(_onTimer);
    _app.removeListener(_onApp);
    super.dispose();
  }

  bool _allDoneToday() {
    final (done, total) = _app.todayProgress;
    return total > 0 && done == total;
  }

  /// Celebrates streak milestones and finishing everything for today.
  void _onApp() {
    if (!mounted) return;
    final m = _app.takeMilestone();
    final allDone = _allDoneToday();
    final justFinished = allDone && !_wasAllDone;
    _wasAllDone = allDone;
    if (m != null) {
      final unit = m.weeks ? 'week' : 'day';
      showCelebration(
        context,
        icon: Icons.local_fire_department_rounded,
        title: '${m.count}-$unit streak!',
        message: 'You showed up for "${m.habit}" ${m.count} ${unit}s in a row. Keep it going.',
      );
    } else if (justFinished) {
      showCelebration(
        context,
        icon: Icons.emoji_events_rounded,
        title: 'All done for today!',
        message: 'Every habit, task and chore for today is ticked off.',
      );
    }
    if (m != null || justFinished) _maybeAskForReview();
  }

  /// Google Play's rating card, once the celebration is over. Play decides
  /// whether to show it, and asks no question of our own first (Play policy).
  Future<void> _maybeAskForReview() async {
    final now = DateTime.now();
    DateTime? at(String key) => DateTime.tryParse(_app.meta(key) ?? '');
    if (!shouldAskForReview(
      now: now,
      firstUse: at('firstUseAt'),
      lastAsked: at('reviewAskedAt'),
      daysWithTicks: _app.daysWithTicks,
    )) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 3600));
    if (!mounted || WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    if (await NativeBridge.requestReview()) {
      await _app.setMeta('reviewAskedAt', now.toIso8601String(), notify: false);
    }
  }

  /// TIME-4 and phase-end messages, shown wherever the user is in the app.
  void _onTimer() {
    if (!mounted) return;
    final msg = _timer.takeMessage();
    if (msg != null) showSnack(context, msg);
    final c = _timer.takeCompletion();
    if (c == null) return;
    final app = context.read<AppState>();
    final habit = c.linkedType == LinkedType.habit ? app.habitById(c.linkedId) : null;
    final task = c.linkedType == LinkedType.task ? app.taskById(c.linkedId) : null;
    if (habit == null && task == null) return;
    if (habit != null && app.isHabitDoneOn(habit, DateTime.now())) return;
    if (task != null && task.isDone) return;
    showDialog(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.celebration_outlined),
        title: const Text('Focus session complete'),
        content: Text('Mark "${habit?.name ?? task!.title}" as done?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Not yet')),
          FilledButton(
            onPressed: () {
              if (habit != null) app.markHabitDone(habit, DateTime.now());
              if (task != null) app.setTaskDone(task, true);
              Navigator.pop(ctx);
            },
            child: const Text('Mark done'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(index: _index, children: _pages),
      bottomNavigationBar: NavigationBar(
            selectedIndex: _index,
            onDestinationSelected: (i) => setState(() => _index = i),
            destinations: const [
              NavigationDestination(icon: Icon(Icons.wb_sunny_outlined), selectedIcon: Icon(Icons.wb_sunny), label: 'Today'),
              NavigationDestination(icon: Icon(Icons.repeat), selectedIcon: Icon(Icons.repeat_on), label: 'Habits'),
              NavigationDestination(icon: Icon(Icons.task_alt_outlined), selectedIcon: Icon(Icons.task_alt), label: 'To-dos'),
              NavigationDestination(icon: Icon(Icons.cleaning_services_outlined), selectedIcon: Icon(Icons.cleaning_services), label: 'Chores'),
              NavigationDestination(icon: Icon(Icons.insights_outlined), selectedIcon: Icon(Icons.insights), label: 'Stats'),
            ],
      ),
    );
  }
}
