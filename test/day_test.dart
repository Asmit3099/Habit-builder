import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/data/app_state.dart';
import 'package:habit_builder/models/models.dart';
import 'package:habit_builder/screens/day_screen.dart';
import 'package:habit_builder/screens/habit_row.dart';
import 'package:habit_builder/screens/home_shell.dart';
import 'package:habit_builder/ui/common.dart';
import 'package:habit_builder/utils/dates.dart';

import 'fake_state.dart';

/// Every change to a habit starts a short timer for the reminders: let it run.
void _test(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
      await body(tester);
      await tester.pump(const Duration(seconds: 6));
    });

String _day(int offset) => dateKey(addDays(DateTime.now(), offset));

const _tall = Size(412, 3000);

/// A day with something at midnight, at one minute to midnight, and without a time.
Future<AppState> _state() async {
  final s = await busyState();
  s.habits = [s.habitById(1)!..reminderTime = 1439, s.habitById(3)!..reminderTime = 0, s.habitById(2)!];
  s.tasks = [
    TaskItem(id: 1, title: 'Late papers', dueDate: _day(-2), dueTime: 600, createdAt: _day(-9)),
    TaskItem(id: 2, title: 'Night train', dueDate: _day(0), dueTime: 1439, reminderTime: 1380, createdAt: _day(-9)),
    TaskItem(id: 3, title: 'Alarm only', dueDate: _day(0), reminderTime: 0, alarm: true, createdAt: _day(-9)),
    TaskItem(id: 4, title: 'Some day', createdAt: _day(-9)),
    TaskItem(id: 5, title: 'Tomorrow', dueDate: _day(1), dueTime: 720, createdAt: _day(-9)),
    TaskItem(id: 6, title: 'Done yesterday', dueDate: _day(-1), completedAt: '${_day(-1)}T10:00:00.000', createdAt: _day(-9)),
  ];
  s.choreLists.single.reminderTime = 0;
  return s;
}

Finder _text(String text) => find.byWidgetPredicate((w) => w is Text && (w.data ?? '').replaceAll('\u202f', ' ') == text);
Finder _now() => find.byWidgetPredicate((w) => w is Text && (w.data ?? '').startsWith('Now, '));

void main() {
  setUpAll(loadPhoneFonts);

  test('today is in time order, with old tasks on their own', () async {
    final plan = dayPlan(await _state(), dateOnly(DateTime.now()));
    expect([for (final t in plan.overdue) t.title], ['Late papers']);
    expect(plan.times.keys, [0, 1439]);
    final first = plan.times[0]!;
    expect(first.habits.single.name, 'Run');
    expect(first.tasks.single.title, 'Alarm only');
    expect(first.chores.single.name, 'Weekend chores');
    // Its own time counts before its reminder.
    expect(plan.times[1439]!.tasks.single.title, 'Night train');
    expect(plan.anyTime.habits.single.id, 2);
    expect(plan.anyTime.tasks.single.title, 'Some day');
  });

  test('other days show what belongs to them', () async {
    final s = await _state();
    final tomorrow = dayPlan(s, addDays(dateOnly(DateTime.now()), 1));
    expect(tomorrow.overdue, isEmpty);
    expect(tomorrow.times[720]!.tasks.single.title, 'Tomorrow');
    expect(tomorrow.anyTime.tasks, isEmpty);
    final yesterday = dayPlan(s, addDays(dateOnly(DateTime.now()), -1));
    expect([for (final x in yesterday.anyTime.tasks) x.title], ['Done yesterday']);
  });

  _test('the page runs from overdue over now to any time', (tester) async {
    final s = await _state();
    await showScreen(tester, s, const DayScreen(), size: _tall);
    final order = [
      find.text('Overdue'), _text('12:00 AM'), _now(), _text('11:59 PM'), find.text('Any time'), //
    ].map((f) => tester.getTopLeft(f).dy).toList();
    expect(order, [...order]..sort());
    final (done, total) = s.todayProgress;
    expect(find.text('Today · $done of $total done'), findsOneWidget);
  });

  _test('things can be ticked here', (tester) async {
    final s = await _state();
    await showScreen(tester, s, const DayScreen(), size: _tall);
    await tester.tap(find.descendant(of: find.widgetWithText(ListTile, 'Alarm only'), matching: find.byType(TickButton)));
    await tester.pumpAndSettle();
    expect(s.taskById(3)!.isDone, isTrue);
    // It keeps its place.
    expect(find.text('Alarm only'), findsOneWidget);
  });

  _test('other days: ahead, back and back to today', (tester) async {
    final s = await _state();
    await showScreen(tester, s, const DayScreen(), size: _tall);
    await tester.tap(find.byTooltip('Next day'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^Tomorrow · \d+ planned')), findsOneWidget);
    expect(find.text('Tomorrow'), findsOneWidget);
    expect(_now(), findsNothing);
    expect(find.text('Overdue'), findsNothing);
    // Nothing to tick or to start yet.
    expect(tester.widgetList<HabitRow>(find.byType(HabitRow)).every((r) => !r.enabled), isTrue);
    expect(find.textContaining('Start'), findsNothing);

    await tester.tap(find.byTooltip('Back to today'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Back to today'), findsNothing);
    await tester.tap(find.byTooltip('Previous day'));
    await tester.pumpAndSettle();
    expect(find.textContaining(RegExp(r'^Yesterday · \d+ of \d+ done')), findsOneWidget);
    expect(find.text('Done yesterday'), findsOneWidget);
    expect(find.byTooltip('Add a task for this day'), findsNothing);
  });

  _test('an empty day says so', (tester) async {
    await showScreen(tester, emptyState(), const DayScreen());
    expect(find.text('Nothing planned'), findsOneWidget);
  });

  _test('opens from Today', (tester) async {
    await showScreen(tester, await _state(), const HomeShell());
    await tester.tap(find.text('Whole day'));
    await tester.pumpAndSettle();
    expect(find.byType(DayScreen), findsOneWidget);
  });
}
