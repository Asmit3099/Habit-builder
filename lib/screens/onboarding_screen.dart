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
          Text('Get started', style: t.textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text('Pick a few starter habits (optional). You can change them any time.',
              style: t.textTheme.bodyMedium),
          const SizedBox(height: 12),
          for (var i = 0; i < _starters.length; i++)
            CheckboxListTile(
              value: _picked.contains(i),
              onChanged: (v) => setState(() => v! ? _picked.add(i) : _picked.remove(i)),
              secondary: Icon(habitIcon(_starters[i].icon), color: Color(_starters[i].color)),
              title: Text(_starters[i].name),
            ),
          const Divider(),
          CheckboxListTile(
            value: _choreList,
            onChanged: (v) => setState(() => _choreList = v!),
            secondary: const Icon(Icons.cleaning_services_outlined),
            title: const Text('Add a "Weekend chores" list'),
            subtitle: const Text('Saturday and Sunday, with 5 common chores'),
          ),
        ],
      ),
    ];
    final last = _index == pages.length - 1;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: last ? null : () => _page.jumpToPage(pages.length - 1),
                child: Text(last ? '' : 'Skip'),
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
                    child: Text(last ? 'Start' : 'Next'),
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
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          const SizedBox(height: 32),
          Container(
            width: 140,
            height: 140,
            decoration: BoxDecoration(color: t.colorScheme.primaryContainer, shape: BoxShape.circle),
            child: Icon(icon, size: 72, color: t.colorScheme.onPrimaryContainer),
          ),
          const SizedBox(height: 32),
          Text(title, style: t.textTheme.headlineSmall, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          Text(text, style: t.textTheme.bodyLarge, textAlign: TextAlign.center),
        ],
      ),
    );
  }
}
