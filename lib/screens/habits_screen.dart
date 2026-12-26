import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../logic/habit_log.dart';
import '../logic/streaks.dart';
import '../models/models.dart';
import '../ui/common.dart';
import '../ui/habit_controls.dart';
import '../ui/habit_form.dart' show ChoiceBox, categoryIcon;
import '../ui/habit_grids.dart';
import '../ui/pill_nav.dart';
import '../utils/dates.dart';
import 'habit_create_screen.dart';
import 'habit_day_sheet.dart';
import 'habit_detail_screen.dart';
import 'home_actions.dart';

/// Every habit in three views: this week, a grid of ticks, a table of amounts.
class HabitsScreen extends StatefulWidget {
  const HabitsScreen({super.key, required this.category});

  /// The category on show, null for all. Shared with the add button, which
  /// must never hide a habit that was just created.
  final ValueNotifier<int?> category;

  @override
  State<HabitsScreen> createState() => _HabitsScreenState();
}

/// Opens the create flow, then the view that shows the new habit.
Future<void> createHabit(BuildContext context, ValueNotifier<int?> category) async {
  final state = context.read<AppState>();
  final type = state.habitsView == HabitsView.measure ? HabitType.measure : HabitType.build;
  final h = await Navigator.push<Habit>(context, MaterialPageRoute(builder: (_) => HabitCreateScreen(type: type)));
  if (h == null) return;
  if (category.value != h.categoryId) category.value = null;
  if (!state.habitsView.shows(h)) {
    await state.setHabitsView(h.isMeasure ? HabitsView.measure : HabitsView.tick);
  }
}

class _HabitsScreenState extends State<HabitsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  static const _names = {
    HabitsView.weekly: 'Weekly',
    HabitsView.tick: 'Tick',
    HabitsView.measure: 'Measure',
  };

  @override
  void initState() {
    super.initState();
    final state = context.read<AppState>();
    _tabs = TabController(length: HabitsView.values.length, vsync: this, initialIndex: state.habitsView.index)
      ..addListener(() {
        final view = HabitsView.values[_tabs.index];
        if (view != state.habitsView) state.setHabitsView(view);
      });
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    if (_tabs.index != state.habitsView.index) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tabs.animateTo(state.habitsView.index);
      });
    }
    if (state.habits.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Habits'), actions: homeActions(context)),
        body: Center(
          child: SingleChildScrollView(
            padding: barPadding(context),
            child: EmptyState(
              icon: Icons.repeat,
              title: 'No habits yet',
              message: 'Build a streak one day at a time. Start with something small.',
              actions: [_addButton()],
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('Habits'),
        actions: homeActions(context),
        bottom: TabBar(
          controller: _tabs,
          textScaler: tabTextScaler(context),
          tabs: [
            for (final name in _names.values) Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text(name))),
          ],
        ),
      ),
      body: ValueListenableBuilder(
        valueListenable: widget.category,
        builder: (context, _, _) => TabBarView(
          controller: _tabs,
          children: [for (final v in HabitsView.values) _list(state, v)],
        ),
      ),
    );
  }

  Widget _addButton() => FilledButton.icon(
        onPressed: () => createHabit(context, widget.category),
        icon: const Icon(Icons.add),
        label: const Text('Add a habit'),
      );

  Widget _list(AppState state, HabitsView view) {
    final categories = state.activeCategories;
    // The chosen category goes away with its last habit.
    final chosen = categories.any((c) => c.id == widget.category.value) ? widget.category.value : null;
    final habits = [
      for (final h in state.activeHabits)
        if (view.shows(h) && (chosen == null || h.categoryId == chosen)) h,
    ];
    final head = <Widget>[
      if (categories.isNotEmpty)
        _CategoryBar(categories: categories, chosen: chosen, onChanged: (id) => widget.category.value = id),
      if (habits.isEmpty) _nothing(view, filtered: chosen != null),
    ];
    final archived = view == HabitsView.weekly && chosen == null ? state.archivedHabits : const <Habit>[];
    return ListView.builder(
      key: PageStorageKey(view),
      padding: barPadding(context, top: 8),
      itemCount: head.length + habits.length + (archived.isEmpty ? 0 : 1),
      itemBuilder: (context, i) {
        if (i < head.length) return head[i];
        if (i < head.length + habits.length) {
          final h = habits[i - head.length];
          return _HabitCard(key: ValueKey(h.id), habit: h, view: view);
        }
        return _Archived(habits: archived);
      },
    );
  }

  Widget _nothing(HabitsView view, {required bool filtered}) {
    if (filtered) {
      return EmptyState(
        icon: Icons.filter_alt_off_outlined,
        title: 'Nothing here',
        message: 'This category has no habit in this view.',
        actions: [
          OutlinedButton(onPressed: () => widget.category.value = null, child: const Text('Show all habits')),
        ],
      );
    }
    return switch (view) {
      HabitsView.weekly => EmptyState(
          icon: Icons.repeat,
          title: 'No active habits',
          message: 'Your archived habits are below. Start a new one any time.',
          actions: [_addButton()],
        ),
      HabitsView.tick => EmptyState(
          icon: Icons.grid_view_rounded,
          title: 'No tick habits yet',
          message: 'Habits you build or quit show here, with every day as a square.',
          actions: [_addButton()],
        ),
      HabitsView.measure => EmptyState(
          icon: Icons.bar_chart_rounded,
          title: 'Nothing to measure yet',
          message: 'Track minutes, pages, km or your own unit. Choose Measurable when you add a habit.',
          actions: [_addButton()],
        ),
    };
  }
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({required this.categories, required this.chosen, required this.onChanged});

  final List<HabitCategory> categories;
  final int? chosen;
  final ValueChanged<int?> onChanged;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
        child: Row(
          spacing: 8,
          children: [
            ChoiceBox(pill: true, label: 'All', selected: chosen == null, onTap: () => onChanged(null)),
            for (final c in categories)
              ChoiceBox(
                pill: true,
                label: c.name,
                icon: categoryIcon(c.icon),
                selected: chosen == c.id,
                onTap: () => onChanged(chosen == c.id ? null : c.id),
              ),
          ],
        ),
      );
}

class _HabitCard extends StatelessWidget {
  const _HabitCard({super.key, required this.habit, required this.view});

  final Habit habit;
  final HabitsView view;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final now = dateOnly(DateTime.now());
    final h = habit;
    final t = Theme.of(context);
    final color = habitColor(context, h.color);
    final e = state.entryOn(h, now);
    final streak = state.streakFor(h);
    void open() => showHabitDay(context, h, now);

    final avatar = CircleAvatar(
      radius: 20,
      backgroundColor: color.withValues(alpha: 0.18),
      child: Icon(habitIcon(h.icon), size: 22, color: color),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: AnimatedContainer(
        duration: motion(context, 250),
        decoration: habitCard(context, color, done: e.done),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => HabitDetailScreen(habitId: h.id!)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      // The same habit can be in two views while swiping, and a
                      // hero must be unique.
                      if (view == HabitsView.weekly) Hero(tag: 'habit-icon-${h.id}', child: avatar) else avatar,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(h.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: t.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                            const SizedBox(height: 3),
                            Text(_line(state),
                                style: t.textTheme.bodySmall?.copyWith(color: t.colorScheme.onSurfaceVariant)),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      StreakChip(count: streak.current, unit: streak.unit),
                      if (view == HabitsView.tick && h.isQuit && e.mark != DayMark.slip)
                        IconButton(
                          tooltip: 'I slipped today',
                          icon: Icon(Icons.close_rounded, color: t.colorScheme.onSurfaceVariant),
                          onPressed: () => markSlip(context, h, now),
                        ),
                      if (view != HabitsView.weekly || h.isMeasure)
                        HabitButton(habit: h, day: now, onLongPress: open),
                    ],
                  ),
                  const SizedBox(height: 10),
                  switch (view) {
                    HabitsView.weekly => Column(
                        children: [
                          Divider(height: 1, color: color.withValues(alpha: 0.2)),
                          const SizedBox(height: 10),
                          DayRow(
                            habit: h,
                            first: weekStartOf(now, state.weekStartDay),
                            onOpen: (d) => showHabitDay(context, h, d),
                          ),
                        ],
                      ),
                    HabitsView.tick => HeatGrid(habit: h),
                    HabitsView.measure => AmountTable(habit: h),
                  },
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The goal, and how far this week is where that is the goal.
  String _line(AppState state) {
    final h = habit;
    final now = DateTime.now();
    if (view != HabitsView.weekly) {
      final text = dayText(state, h, now);
      if (text != null) return text;
    } else if (h.hasWeeklyAmount) {
      return dayText(state, h, now)!;
    }
    if (h.countsWeeks) {
      return '${doneInWeek(state.logFor(h), now, state.weekStartDay)} of ${h.timesPerWeek} this week';
    }
    return h.scheduleLabel(state.weekStartDay);
  }
}

class _Archived extends StatefulWidget {
  const _Archived({required this.habits});

  final List<Habit> habits;

  @override
  State<_Archived> createState() => _ArchivedState();
}

class _ArchivedState extends State<_Archived> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          ListTile(
            leading: Icon(_open ? Icons.expand_less : Icons.expand_more),
            title: Text('Archived (${widget.habits.length})'),
            onTap: () => setState(() => _open = !_open),
          ),
          if (_open)
            for (final h in widget.habits)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: Icon(habitIcon(h.icon), color: habitColor(context, h.color)),
                title: Text(h.name),
                trailing: const Icon(Icons.archive_outlined, semanticLabel: 'Archived'),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => HabitDetailScreen(habitId: h.id!)),
                ),
              ),
        ],
      );
}
