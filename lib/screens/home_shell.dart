import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../services/ads.dart';
import '../services/focus_timer.dart';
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
    WidgetsBinding.instance.addPostFrameCallback((_) => _onTimer());
  }

  @override
  void dispose() {
    _timer.removeListener(_onTimer);
    super.dispose();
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
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const BannerAdSlot(),
          NavigationBar(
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
        ],
      ),
    );
  }
}
