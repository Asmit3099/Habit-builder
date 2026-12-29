import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../logic/feedback.dart';
import '../logic/units.dart';
import '../services/focus_timer.dart';
import '../services/native_bridge.dart';
import '../ui/celebration.dart';
import '../ui/common.dart';
import '../ui/habit_controls.dart';
import '../ui/pill_nav.dart';
import 'chores_screen.dart';
import 'habit_day_sheet.dart';
import 'habits_screen.dart';
import 'task_sheet.dart';
import 'tasks_screen.dart';
import 'today_screen.dart';

/// Today, Habits and Tasks behind a floating tab bar, plus the messages and
/// celebrations that can appear on any of them.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late int _index;
  late final FocusTimerController _timer;
  late final AppState _app;

  /// How many things were done today, and whether that was all of them.
  late (int, bool) _before;

  late final ValueNotifier<bool> _choresOpen;
  final _category = ValueNotifier<int?>(null);
  final _addKey = GlobalKey();
  bool _addMenuOpen = false;
  late final _pages = [
    const TodayScreen(),
    HabitsScreen(category: _category),
    TasksScreen(choresOpen: _choresOpen),
  ];

  static const _tabs = [
    PillTab('Today', Icons.wb_sunny_outlined, Icons.wb_sunny),
    PillTab('Habits', Icons.repeat_rounded, Icons.repeat_rounded),
    PillTab('Tasks', Icons.task_alt_outlined, Icons.task_alt),
  ];

  @override
  void initState() {
    super.initState();
    _timer = context.read<FocusTimerController>();
    _timer.addListener(_onTimer);
    _app = context.read<AppState>();
    final start = _app.startPage;
    _index = start.tab;
    _choresOpen = ValueNotifier(start == StartPage.chores);
    // Not announced: nothing has been drawn yet.
    if (start.view != null) _app.setMeta('habitsView', start.view!.name, notify: false);
    _before = _today();
    _app.addListener(_onApp);
    WidgetsBinding.instance.addPostFrameCallback((_) => _onTimer());
  }

  @override
  void dispose() {
    _timer.removeListener(_onTimer);
    _app.removeListener(_onApp);
    _choresOpen.dispose();
    _category.dispose();
    super.dispose();
  }

  (int, bool) _today() {
    final (done, total) = _app.todayProgress;
    return (done, total > 0 && done == total);
  }

  /// Celebrates streak milestones and finishing everything for today.
  void _onApp() {
    if (!mounted) return;
    final m = _app.takeMilestone();
    final (done, allDone) = _today();
    // A rest day or a slip can also leave nothing open. No confetti for that.
    final (wasDone, wasAllDone) = _before;
    final justFinished = allDone && !wasAllDone && done > wasDone;
    _before = (done, allDone);
    if (m != null) {
      final unit = m.weeks ? 'week' : 'day';
      showCelebration(
        context,
        icon: Icons.local_fire_department_rounded,
        confetti: _app.confetti,
        title: '${m.count}-$unit streak!',
        message: 'You showed up for "${m.habit}" ${m.count} ${unit}s in a row. Keep it going.',
      );
    } else if (justFinished) {
      showCelebration(
        context,
        icon: Icons.emoji_events_rounded,
        confetti: _app.confetti,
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
    final now = DateTime.now();
    if (habit != null && habit.isMeasure) {
      // Time was added to the habit already. Pages or km only the user knows.
      if (focusAmount(1, habit.unit) != null) {
        showSnack(context, 'Focus time added to ${habit.name}: ${dayText(app, habit, now)}');
      } else {
        showHabitDay(context, habit, now);
      }
      return;
    }
    if (habit != null && app.isHabitDoneOn(habit, now)) return;
    if (task != null && task.isDone) return;
    showDialog(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.celebration_outlined),
        title: const Text('Focus session complete'),
        content: Text(habit != null && habit.isCounted
            ? 'Add one to "${habit.name}"? ${dayText(app, habit, now)} so far.'
            : 'Mark "${habit?.name ?? task!.title}" as done?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Not yet')),
          FilledButton(
            onPressed: () {
              if (habit != null) app.markHabitDone(habit, now);
              if (task != null) app.setTaskDone(task, true);
              Navigator.pop(ctx);
            },
            child: Text(habit != null && habit.isCounted ? 'Add one' : 'Mark done'),
          ),
        ],
      ),
    );
  }

  Future<void> _openAddMenu() async {
    setState(() => _addMenuOpen = true);
    await showAddMenu(context, _addKey);
    if (mounted) setState(() => _addMenuOpen = false);
  }

  /// What the add button does on the open tab.
  (IconData, String, VoidCallback) _add(bool choresOpen) => switch (_index) {
        0 => (_addMenuOpen ? Icons.close_rounded : Icons.add_rounded, 'Add', _openAddMenu),
        1 => (
            Icons.add_circle_outline_rounded,
            'New habit',
            () => createHabit(context, _category),
          ),
        _ when choresOpen => (Icons.playlist_add_rounded, 'New chore list', () => showChoreListEditor(context)),
        _ => (Icons.add_task_rounded, 'Add task', () => showTaskSheet(context)),
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      body: FadingTabs(index: _index, children: _pages),
      bottomNavigationBar: ValueListenableBuilder(
        valueListenable: _choresOpen,
        builder: (context, choresOpen, _) {
          final (icon, label, onAdd) = _add(choresOpen);
          return PillNavBar(
            tabs: _tabs,
            index: _index,
            onSelect: (i) => setState(() => _index = i),
            addKey: _addKey,
            addIcon: icon,
            addLabel: label,
            onAdd: onAdd,
          );
        },
      ),
    );
  }
}
