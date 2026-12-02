import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../ui/common.dart';
import '../utils/dates.dart';

/// STAT-1..3.
class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  int _days = 7;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final now = DateTime.now();
    final weekStart = weekStartOf(now, state.weekStartDay);
    final monthStart = DateTime(now.year, now.month, 1);

    final habitWeek = state.habitCompletionPct(weekStart, now);
    final habitMonth = state.habitCompletionPct(monthStart, now);
    final choreWeek = state.choreCompletionThisWeek();
    final choreMonth = state.choreCompletionThisMonth();

    final focusDays = [
      for (var i = _days - 1; i >= 0; i--) addDays(dateOnly(now), -i),
    ];
    final focusValues = [for (final d in focusDays) state.focusMinutesOn(d)];
    final focusTotal = focusValues.fold(0, (a, b) => a + b);

    final ranked = [...state.activeHabits]
      ..sort((a, b) => state.streakFor(b).best.compareTo(state.streakFor(a).best));
    final top = ranked.take(5).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Stats')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 32),
        children: [
          const SectionHeader('Completion'),
          Row(children: [
            _PctCard(title: 'Habits', subtitle: 'This week', value: habitWeek),
            const SizedBox(width: 8),
            _PctCard(title: 'Habits', subtitle: 'This month', value: habitMonth),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            _PctCard(title: 'Chores', subtitle: 'This week', value: choreWeek),
            const SizedBox(width: 8),
            _PctCard(title: 'Chores', subtitle: 'This month', value: choreMonth),
          ]),
          SectionHeader(
            'Focus minutes',
            trailing: SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 7, label: Text('7 days')),
                ButtonSegment(value: 30, label: Text('30 days')),
              ],
              selected: {_days},
              showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => _days = v.first),
            ),
          ),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$focusTotal min total · ${(focusTotal / _days).round()} min/day average',
                      style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 180,
                    child: BarChart(days: focusDays, values: focusValues),
                  ),
                ],
              ),
            ),
          ),
          const SectionHeader('Best streaks'),
          if (top.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Add habits to see your best streaks.'),
            ),
          for (var i = 0; i < top.length; i++)
            Builder(builder: (context) {
              final h = top[i];
              final s = state.streakFor(h);
              return ListTile(
                leading: CircleAvatar(child: Text('${i + 1}')),
                title: Text(h.name),
                subtitle: Text('Current ${s.current}${s.unit}'),
                trailing: Text('${s.best}${s.unit}',
                    style: Theme.of(context).textTheme.titleLarge, semanticsLabel: 'Best ${s.best}'),
              );
            }),
        ],
      ),
    );
  }
}

class _PctCard extends StatelessWidget {
  const _PctCard({required this.title, required this.subtitle, required this.value});

  final String title;
  final String subtitle;
  final double? value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final text = value == null ? '–' : '${(value! * 100).round()}%';
    return Expanded(
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Semantics(
            label: '$title $subtitle: ${value == null ? 'no data' : text}',
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$title · $subtitle', style: t.textTheme.labelLarge),
                const SizedBox(height: 8),
                Text(text, style: t.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: value ?? 0, minHeight: 6, borderRadius: BorderRadius.circular(3)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Simple bar chart drawn with widgets (no chart library needed).
class BarChart extends StatelessWidget {
  const BarChart({super.key, required this.days, required this.values});

  final List<DateTime> days;
  final List<int> values;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final maxV = values.fold(0, (a, b) => a > b ? a : b);
    final dense = days.length > 10;
    return LayoutBuilder(builder: (context, c) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < days.length; i++)
            Expanded(
              child: Semantics(
                label: '${DateFormat('EEEE d MMMM').format(days[i])}: ${values[i]} minutes',
                excludeSemantics: true,
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: dense ? 1 : 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (!dense && values[i] > 0)
                        Text('${values[i]}', style: Theme.of(context).textTheme.labelSmall),
                      Flexible(
                        child: FractionallySizedBox(
                          heightFactor: maxV == 0 ? 0.0 : (values[i] / maxV).clamp(0.02, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              color: values[i] == 0 ? scheme.surfaceContainerHighest : scheme.primary,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        dense
                            ? (i % 5 == 0 || i == days.length - 1 ? '${days[i].day}' : '')
                            : weekdayLetter[days[i].weekday - 1],
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      );
    });
  }
}
