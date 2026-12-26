import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/app_state.dart';
import '../models/models.dart';
import '../ui/common.dart';
import '../utils/dates.dart';

/// First launch only: three swipe cards and optional starter habits.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _Starter {
  const _Starter(this.name, this.icon, this.color);
  final String name;
  final String icon;
  final int color;
}

const _starters = [
  _Starter('Drink 8 glasses of water', 'water', 0xFF1E88E5),
  _Starter('Read 10 pages', 'book', 0xFF5E35B1),
  _Starter('Exercise 20 minutes', 'fitness', 0xFFF4511E),
  _Starter('Meditate 5 minutes', 'meditate', 0xFF00897B),
  _Starter('Sleep by 11 pm', 'sleep', 0xFF546E7A),
  _Starter('Study 1 hour', 'study', 0xFF43A047),
];

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _page = PageController();
  int _index = 0;
  final Set<int> _picked = {};
  bool _choreList = true;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final state = context.read<AppState>();
    for (final i in _picked) {
      final s = _starters[i];
      await state.saveHabit(Habit(name: s.name, icon: s.icon, color: s.color, createdAt: todayKey()));
    }
    if (_choreList) {
      final list = await state.saveChoreList(ChoreList(
        name: 'Weekend chores',
        weekdays: weekendMask,
        reminderTime: state.choreReminderDefault,
      ));
      for (final c in ['Laundry', 'Change bedsheets', 'Dusting', 'Groceries', 'Clean bathroom']) {
        await state.addChore(list, c);
      }
    }
    await state.setOnboarded();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final pages = [
      _InfoPage(
        icon: Icons.repeat,
        title: 'Build habits that stick',
        text: 'Tick a habit with one tap and watch your streak grow. '
            'Days off in your schedule never break a streak.',
      ),
      _InfoPage(
        icon: Icons.cleaning_services_outlined,
        title: 'Chores that reset every week',
        text: 'Make a weekend chore list once. Ticks clear automatically each week, '
            'and you can see how you did last week.',
      ),
      _InfoPage(
        icon: Icons.timer_outlined,
        title: 'Focus, then rest',
        text: 'Start a Pomodoro, a countdown or a stopwatch. It keeps running '
            'in the background and logs your focus minutes.',
      ),
      ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Get started',
              style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
            _picked.isEmpty
                ? 'Pick a few starter habits (optional). You can change them any time.'
                : '${_picked.length} selected. You can change them any time.',
            style: t.textTheme.bodyMedium?.copyWith(color: t.colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < _starters.length; i++)
            _StarterTile(
              starter: _starters[i],
              selected: _picked.contains(i),
              onChanged: (v) => setState(() => v ? _picked.add(i) : _picked.remove(i)),
            ),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: CheckboxListTile(
              value: _choreList,
              onChanged: (v) => setState(() => _choreList = v!),
              secondary: const Icon(Icons.cleaning_services_outlined),
              title: const Text('Add a "Weekend chores" list'),
              subtitle: const Text('Saturday and Sunday, with 5 common chores'),
            ),
          ),
        ],
      ),
    ];
    final last = _index == pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 48,
              child: Align(
                alignment: Alignment.centerRight,
                child: last
                    ? null
                    : TextButton(
                        onPressed: () => _page.animateToPage(
                          pages.length - 1,
                          duration: const Duration(milliseconds: 300),
                          curve: Curves.easeOut,
                        ),
                        child: const Text('Skip'),
                      ),
              ),
            ),
            Expanded(
              child: PageView(
                controller: _page,
                onPageChanged: (i) => setState(() => _index = i),
                children: pages,
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Semantics(
                    label: 'Page ${_index + 1} of ${pages.length}',
                    excludeSemantics: true,
                    child: Row(
                      children: [
                        for (var i = 0; i < pages.length; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.all(3),
                            width: i == _index ? 20 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: i == _index ? t.colorScheme.primary : t.colorScheme.outlineVariant,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: last
                        ? _finish
                        : () => _page.nextPage(
                            duration: const Duration(milliseconds: 250), curve: Curves.easeOut),
                    child: Text(last
                        ? (_picked.isEmpty ? 'Start empty' : 'Start with ${_picked.length}')
                        : 'Next'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoPage extends StatelessWidget {
  const _InfoPage({required this.icon, required this.title, required this.text});

  final IconData icon;
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final compact = MediaQuery.sizeOf(context).height < 640;
    final art = compact ? 112.0 : 168.0;
    return SingleChildScrollView(
      padding: EdgeInsets.all(compact ? 24 : 32),
      child: Column(
        children: [
          SizedBox(height: compact ? 8 : 32),
          Container(
            width: art,
            height: art,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [t.colorScheme.primaryContainer, t.colorScheme.surfaceContainerLow],
              ),
            ),
            child: Icon(icon, size: art * 0.5, color: t.colorScheme.onPrimaryContainer),
          ),
          SizedBox(height: compact ? 20 : 32),
          Semantics(
            header: true,
            child: Text(title,
                style: t.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
                textAlign: TextAlign.center),
          ),
          const SizedBox(height: 12),
          Text(text,
              style: t.textTheme.bodyLarge?.copyWith(color: t.colorScheme.onSurfaceVariant),
              textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

/// Selectable starter-habit card: coloured icon tile, name and a check.
class _StarterTile extends StatelessWidget {
  const _StarterTile({required this.starter, required this.selected, required this.onChanged});

  final _Starter starter;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = habitColor(context, starter.color);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        button: true,
        selected: selected,
        label: starter.name,
        excludeSemantics: true,
        child: Material(
          color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            onTap: () => onChanged(!selected),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(habitIcon(starter.icon), color: color),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(starter.name,
                          style: const TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    Icon(
                      selected ? Icons.check_circle : Icons.circle_outlined,
                      color: selected ? scheme.primary : scheme.outline,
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
