import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/data/app_state.dart';
import 'package:habit_builder/logic/habit_log.dart';
import 'package:habit_builder/models/models.dart';
import 'package:habit_builder/screens/habit_create_screen.dart';
import 'package:habit_builder/screens/habit_day_sheet.dart';
import 'package:habit_builder/screens/habit_detail_screen.dart';
import 'package:habit_builder/screens/habit_edit_screen.dart';
import 'package:habit_builder/screens/home_shell.dart';
import 'package:habit_builder/ui/common.dart';
import 'package:habit_builder/ui/habit_controls.dart';
import 'package:habit_builder/utils/dates.dart';

import 'fake_state.dart';

Finder _tab(String name) => find.bySemanticsLabel(RegExp('^$name\nTab'));

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// The create flow on top of an empty page, so it can close.
Future<AppState> _create(WidgetTester tester) async {
  final s = emptyState();
  await showScreen(tester, s, const Scaffold(body: SizedBox.expand()));
  Navigator.push(
    tester.element(find.byType(Scaffold)),
    MaterialPageRoute<Habit>(builder: (_) => const HabitCreateScreen()),
  );
  await tester.pumpAndSettle();
  return s;
}

/// Reminders are updated a moment after each change. Wait for that, or the
/// test ends with a timer still running.
void _test(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
      await body(tester);
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpAndSettle();
    });

void main() {
  setUpAll(loadPhoneFonts);

  final now = DateTime.now();

  group('new habit', () {
    _test('build, several times a day, with a category', (tester) async {
      final s = await _create(tester);
      await _tap(tester, find.text('Continue'));
      await tester.enterText(find.byType(TextField), ' Stretch ');
      await _tap(tester, find.text('Continue'));
      await _tap(tester, find.text('Several times a day'));
      await _tap(tester, find.byTooltip('More times'));
      expect(find.text('4 times a day'), findsOneWidget);
      await _tap(tester, find.text('Health'));
      await _tap(tester, find.text('Continue'));
      await _tap(tester, find.text('Save habit'));
      final h = s.habits.single;
      expect((h.name, h.type, h.timesPerDay, h.reminderTime), ('Stretch', HabitType.build, 4, null));
      expect(s.categoryOf(h)?.name, 'Health');
      expect(find.byType(HabitCreateScreen), findsNothing);
    });

    _test('quit explains itself and is saved from the second page', (tester) async {
      final s = await _create(tester);
      await _tap(tester, find.text('Quit'));
      expect(find.textContaining('A relapse starts the streak again'), findsOneWidget);
      await _tap(tester, find.text('Continue'));
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Save')).onPressed, isNull);
      await tester.enterText(find.byType(TextField), 'No sugar');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Save'));
      final h = s.habits.single;
      expect((h.name, h.type, h.icon, h.categoryId), ('No sugar', HabitType.quit, 'block', null));
    });

    _test('measurable, with a weekly goal in its own unit', (tester) async {
      final s = await _create(tester);
      await _tap(tester, find.text('Measurable'));
      expect(find.text('Build'), findsNothing);
      await _tap(tester, find.text('Continue'));
      await tester.enterText(find.byType(TextField), 'Swim');
      await _tap(tester, find.text('Continue'));
      await _tap(tester, find.text('Custom'));
      await tester.enterText(find.byType(TextField).last, 'laps');
      await _tap(tester, find.text('Use'));
      await _tap(tester, find.text('Per week'));
      await _tap(tester, find.text('Continue'));
      expect(find.textContaining('Enter an amount, or choose'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '120');
      await _tap(tester, find.text('Continue'));
      await _tap(tester, find.text('Continue'));
      await _tap(tester, find.text('Save habit'));
      final h = s.habits.single;
      expect((h.unit, h.target, h.targetPeriod, h.step), ('laps', 120, TargetPeriod.week, null));
    });

    _test('the name is required, and back keeps every answer', (tester) async {
      final s = await _create(tester);
      await _tap(tester, find.text('Continue'));
      await _tap(tester, find.text('Continue'));
      expect(find.text('Give your habit a name'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Walk');
      await _tap(tester, find.text('Continue'));
      await _tap(tester, find.byTooltip('Back'));
      expect(find.text('Walk'), findsOneWidget);
      await _tap(tester, find.byTooltip('Back'));
      await _tap(tester, find.byTooltip('Close'));
      expect(find.text('Discard this habit?'), findsOneWidget);
      await _tap(tester, find.text('Discard'));
      expect(s.habits, isEmpty);
      expect(find.byType(HabitCreateScreen), findsNothing);
    });
  });

  group('edit', () {
    _test('the kind is fixed once a day is marked; a goal can change', (tester) async {
      final s = await busyState();
      await showScreen(tester, s, HabitEditScreen(habit: s.habitById(6)!));
      expect(find.text('Kind: Measurable'), findsOneWidget);
      expect(find.text('Build'), findsNothing);
      await tester.enterText(find.widgetWithText(TextField, 'Amount per day'), '10');
      await tester.enterText(find.widgetWithText(TextField, 'Quick amount'), '5');
      await _tap(tester, find.text('Save changes'));
      final h = s.habitById(6)!;
      expect((h.target, h.step), (10, 5));
      expect(s.isHabitDoneOn(h, now), isTrue, reason: 'the 15 minutes from today reach the new goal');
      final last = addDays(now, -2);
      expect(s.isHabitDoneOn(h, last), isFalse, reason: 'earlier days keep what they earned');
    });

    _test('leaving without saving changes nothing', (tester) async {
      final s = await busyState();
      await showScreen(tester, s, HabitEditScreen(habit: s.habitById(1)!));
      await tester.enterText(find.widgetWithText(TextField, 'Name'), 'Other');
      await _tap(tester, find.text('X days a week'));
      expect((s.habitById(1)!.name, s.habitById(1)!.countsWeeks), ('Drink 8 glasses of water', false));
    });
  });

  group('logging on Today', () {
    _test('plus asks how much to add, and Undo takes it back', (tester) async {
      final s = await busyState();
      await showScreen(tester, s, const HomeShell());
      final add = find.bySemanticsLabel(RegExp('^Add to Reading'));
      await _tap(tester, add);
      expect(s.amountOn(s.habitById(6)!, now), 15, reason: 'nothing is added before the answer');
      await tester.enterText(find.widgetWithText(TextField, 'How much?'), '7,5');
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Add 7.5 min'));
      expect(s.amountOn(s.habitById(6)!, now), 22.5);
      await _tap(tester, add);
      await _tap(tester, find.text('+ 15 min'));
      expect(s.amountOn(s.habitById(6)!, now), 37.5);
      expect(find.byType(BottomSheet), findsNothing);
      await tester.tap(find.text('Undo').last);
      await tester.pumpAndSettle();
      expect(s.amountOn(s.habitById(6)!, now), 22.5);
    });

    _test('an amount can be edited and reset where it is added', (tester) async {
      final s = await busyState();
      final h = s.habitById(6)!;
      await showScreen(tester, s, const HomeShell());
      final add = find.bySemanticsLabel(RegExp('^Add to Reading'));
      await _tap(tester, add);
      expect(find.text('Today so far: 15 min'), findsOneWidget);
      await _tap(tester, find.text('Edit'));
      await tester.enterText(find.widgetWithText(TextField, 'Total for the day'), '5');
      await _tap(tester, find.text('Save'));
      expect(s.amountOn(h, now), 5);
      await _tap(tester, add);
      await _tap(tester, find.text('Reset to 0'));
      expect(s.entryOn(h, now).isEmpty, isTrue);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.amountOn(h, now), 5);
      // Nothing to edit or reset yet: only the question.
      await s.setDay(h, now, DayEntry.none);
      await _tap(tester, add);
      expect(find.text('Reset to 0'), findsNothing);
      expect(find.text('Edit'), findsNothing);
    });

    _test('the habit page has Add, Edit and Reset', (tester) async {
      final s = await busyState();
      final h = s.habitById(6)!;
      await showScreen(tester, s, HabitDetailScreen(habitId: h.id!));
      await _tap(tester, find.text('Add amount'));
      await _tap(tester, find.text('+ 30 min'));
      expect(s.amountOn(h, now), 45);
      await _tap(tester, find.text('Edit amount'));
      await tester.enterText(find.widgetWithText(TextField, 'Total for the day'), '20');
      await _tap(tester, find.text('Save'));
      expect(s.amountOn(h, now), 20);
      await _tap(tester, find.text('Reset'));
      expect(s.amountOn(h, now), 0);
      expect(find.text('Edit amount'), findsNothing);
    });

    _test('a day reaches its goal through the question', (tester) async {
      final s = await busyState();
      await showScreen(tester, s, const HomeShell());
      await _tap(tester, find.bySemanticsLabel(RegExp('^Add to Reading')));
      await _tap(tester, find.text('+ 15 min'));
      expect(s.amountOn(s.habitById(6)!, now), 30);
      expect(s.isHabitDoneOn(s.habitById(6)!, now), isTrue);
      expect(find.text('30 of 30 min'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.amountOn(s.habitById(6)!, now), 15);
      expect(s.isHabitDoneOn(s.habitById(6)!, now), isFalse);
    });

    _test('a relapse ends the streak in kind words', (tester) async {
      final s = await busyState();
      final h = s.habitById(5)!;
      expect(s.streakFor(h).current, 8);
      await showScreen(tester, s, const HomeShell());
      await _tap(tester, find.bySemanticsLabel('Relapsed: No phone in bed'));
      expect(s.entryOn(h, now).mark, DayMark.slip);
      expect((s.streakFor(h).current, s.streakFor(h).best), (0, 20));
      expect(find.text('Marked as relapsed. Your best of 20 days still stands.'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.streakFor(h).current, 8);
    });

    _test('survived and relapsed replace each other, and a second tap clears', (tester) async {
      final s = await busyState();
      final h = s.habitById(5)!;
      await showScreen(tester, s, const HomeShell());
      for (final tab in ['Today', 'Habits']) {
        await _tap(tester, _tab(tab));
        final survived = find.bySemanticsLabel('Survived: No phone in bed');
        final relapsed = find.bySemanticsLabel('Relapsed: No phone in bed');
        await _tap(tester, survived);
        expect((s.entryOn(h, now).done, s.entryOn(h, now).mark), (true, null), reason: tab);
        await _tap(tester, relapsed);
        expect((s.entryOn(h, now).done, s.entryOn(h, now).mark), (false, DayMark.slip), reason: tab);
        await _tap(tester, survived);
        expect((s.entryOn(h, now).done, s.entryOn(h, now).mark), (true, null), reason: tab);
        await _tap(tester, survived);
        expect(s.entryOn(h, now).isEmpty, isTrue, reason: tab);
      }
    });

    _test('several times a day counts up, then back by one', (tester) async {
      final s = await busyState();
      final h = s.habitById(8)!;
      await showScreen(tester, s, const HomeShell());
      final button = find.bySemanticsLabel(RegExp(r'^Stretch, \d of 3 times'));
      await _tap(tester, button);
      expect(find.text('2 of 3 times'), findsOneWidget);
      await _tap(tester, button);
      expect(s.isHabitDoneOn(h, now), isTrue);
      await _tap(tester, button);
      expect((s.amountOn(h, now), s.isHabitDoneOn(h, now)), (2, false));
    });

    _test('no confetti when a rest day is all that was left', (tester) async {
      final s = await busyState();
      s.tasks = [];
      s.choreLists = [];
      s.habits = [s.habitById(3)!];
      await showScreen(tester, s, const HomeShell());
      await s.setMark(s.habits.single, now, DayMark.rest);
      await tester.pumpAndSettle();
      expect(find.text('All done for today!'), findsNothing);
      expect(find.text("That's everything for today"), findsOneWidget);
      await s.toggleHabit(s.habits.single, now);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('All done for today!'), findsOneWidget);
      await tester.pumpAndSettle(const Duration(milliseconds: 100), EnginePhase.sendSemanticsUpdate, const Duration(seconds: 20));
    });
  });

  group('day sheet', () {
    Future<AppState> open(WidgetTester tester, int id) async {
      final s = await busyState();
      await showScreen(tester, s, const Scaffold(body: SizedBox.expand()));
      showHabitDay(tester.element(find.byType(Scaffold)), s.habitById(id)!, now);
      await tester.pumpAndSettle();
      return s;
    }

    _test('an exact amount', (tester) async {
      final s = await open(tester, 6);
      await tester.enterText(find.byType(TextField), '22,5');
      await _tap(tester, find.byTooltip('Add 15 min'));
      await _tap(tester, find.text('Save'));
      expect(s.amountOn(s.habitById(6)!, now), 37.5);
      expect(find.byType(BottomSheet), findsNothing);
    });

    _test('a rest day keeps the amount', (tester) async {
      final s = await open(tester, 6);
      await _tap(tester, find.text('Rest day'));
      final e = s.entryOn(s.habitById(6)!, now);
      expect((e.mark, e.amount, e.done), (DayMark.rest, 15, false));
    });

    _test('clearing a day can be undone', (tester) async {
      final s = await open(tester, 6);
      await _tap(tester, find.text('Reset to 0'));
      expect(s.entryOn(s.habitById(6)!, now).isEmpty, isTrue);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.amountOn(s.habitById(6)!, now), 15);
    });

    _test('a quit habit has survived and relapsed, and no rest day', (tester) async {
      final s = await open(tester, 5);
      expect(find.text('Rest day'), findsNothing);
      await _tap(tester, find.text('Relapsed'));
      expect(s.entryOn(s.habitById(5)!, now).mark, DayMark.slip);
      expect(find.byType(BottomSheet), findsNothing);
    });
  });

  group('Habits tab', () {
    _test('opens on Weekly and remembers the view', (tester) async {
      final s = await busyState();
      await showScreen(tester, s, const HomeShell());
      await _tap(tester, _tab('Habits'));
      expect(s.habitsView, HabitsView.weekly);
      expect(find.byType(DayRow), findsWidgets);
      await _tap(tester, find.text('Measure'));
      expect(s.habitsView, HabitsView.measure);
      expect(find.text('Reading').hitTestable(), findsOneWidget);
      expect(find.text('Run').hitTestable(), findsNothing);
    });

    _test('a tap in the week ticks; days ahead do nothing', (tester) async {
      final s = await busyState();
      s.habits = [s.habitById(3)!];
      await showScreen(tester, s, const HomeShell());
      await _tap(tester, _tab('Habits'));
      final first = weekStartOf(now, s.weekStartDay);
      for (var i = 0; i < 7; i++) {
        final day = addDays(first, i);
        await tester.tap(find.byType(DayCircle).at(i));
        await tester.pump(const Duration(seconds: 6));
        await tester.pumpAndSettle();
        expect(s.isHabitDoneOn(s.habits.single, day), !day.isAfter(dateOnly(now)), reason: '$day');
      }
    });

    _test('a category narrows the list', (tester) async {
      final s = await busyState();
      await showScreen(tester, s, const HomeShell());
      await _tap(tester, _tab('Habits'));
      await tester.tap(find.bySemanticsLabel('Evening').hitTestable());
      await tester.pumpAndSettle();
      expect(find.text('No phone in bed').hitTestable(), findsOneWidget);
      expect(find.text('Run').hitTestable(), findsNothing);
      await _tap(tester, find.text('Measure'));
      expect(find.text('Nothing here').hitTestable(), findsOneWidget);
      await _tap(tester, find.text('Show all habits').hitTestable());
      expect(find.text('Reading').hitTestable(), findsOneWidget);
    });

    _test('a new habit is on screen after saving', (tester) async {
      final s = await busyState();
      await s.setHabitsView(HabitsView.tick);
      await showScreen(tester, s, const HomeShell());
      await _tap(tester, _tab('Habits'));
      await tester.tap(find.bySemanticsLabel('Evening').hitTestable());
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('New habit'));
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Measurable'));
      await _tap(tester, find.text('Continue'));
      await tester.enterText(find.byType(TextField), 'Pushups');
      await tester.pumpAndSettle();
      await _tap(tester, find.widgetWithText(TextButton, 'Save'));
      expect(s.habitsView, HabitsView.measure);
      await tester.scrollUntilVisible(find.text('Pushups'), 200,
          scrollable: find.ancestor(of: find.text('Reading'), matching: find.byType(Scrollable)).first);
      expect(find.text('Pushups'), findsOneWidget);
    });

    _test('from Measure, a new habit starts as Measurable', (tester) async {
      final s = await busyState();
      s.habits.removeWhere((h) => h.isMeasure);
      await s.setHabitsView(HabitsView.measure);
      await showScreen(tester, s, const HomeShell());
      await _tap(tester, _tab('Habits'));
      await _tap(tester, find.text('Add a habit').hitTestable());
      await _tap(tester, find.text('Continue'));
      expect(find.text('What do you want to measure?'), findsOneWidget);
    });

    _test('days without an amount show a dash, not a date', (tester) async {
      final s = await busyState();
      s.habits = [s.habitById(8)!];
      await showScreen(tester, s, const HomeShell());
      await _tap(tester, _tab('Habits'));
      expect(find.descendant(of: find.byType(DayCircle), matching: find.text('–')), findsWidgets);
      s.habits = [s.habitById(8)!..target = null];
      await showScreen(tester, s, const HomeShell());
      await _tap(tester, _tab('Habits'));
      expect(find.descendant(of: find.byType(DayCircle), matching: find.text('–')), findsNothing);
    });

    _test('tab names stay the same size on a small phone with large text', (tester) async {
      final s = await busyState();
      await showScreen(tester, s, const HomeShell(), size: smallPhone, textScale: 2);
      await _tap(tester, _tab('Habits'));
      final heights = {
        for (final name in ['Weekly', 'Tick', 'Measure'])
          tester.getRect(find.descendant(of: find.byType(TabBar), matching: find.text(name))).height.round(),
      };
      expect(heights, hasLength(1));
    });

    _test('day circles are big enough to hit', (tester) async {
      for (final scale in [1.0, 2.0]) {
        final s = await busyState();
        await showScreen(tester, s, const HomeShell(), size: smallPhone, textScale: scale);
        await _tap(tester, _tab('Habits'));
        final r = tester.getRect(find.byType(DayCircle).first);
        expect(r.height, greaterThanOrEqualTo(48), reason: '$r');
        expect(r.width, greaterThanOrEqualTo(36), reason: 'seven share 320 px: $r');
      }
    });
  });

  _test('buttons for one habit are at least 48', (tester) async {
    await showScreen(tester, await busyState(), const HomeShell(), size: smallPhone, textScale: 2);
    for (final e in find.byType(TickButton).evaluate()) {
      final r = tester.getRect(find.byWidget(e.widget));
      expect(r.width >= 48 && r.height >= 48, isTrue, reason: '$r');
    }
  });

  // A slow page here is a stuttering page on a phone. The limit is far above
  // what it takes, to stay reliable on a busy computer.
  _test('20 habits with a year of history build quickly', (tester) async {
    final s = await busyState();
    String day(int i) => dateKey(addDays(now, -i));
    s.habits = [
      for (var i = 0; i < 20; i++)
        Habit(
          id: 100 + i,
          name: 'Habit $i',
          icon: 'star',
          color: 0xFF75B1FF,
          createdAt: day(400),
          type: i.isEven ? HabitType.measure : HabitType.build,
          unit: i.isEven ? 'min' : null,
          target: i.isEven ? 30 : null,
        ),
    ];
    for (final h in s.habits) {
      s.logs[h.id!] = HabitLog(
        done: {for (var i = 0; i < 365; i++) if (i % 5 != 0) day(i)},
        amounts: h.isMeasure ? {for (var i = 0; i < 365; i++) day(i): i % 5 == 0 ? 10 : 35} : null,
      );
    }
    await showScreen(tester, s, const HomeShell());
    await _tap(tester, _tab('Habits'));
    // The first round only warms up.
    for (final view in [...HabitsView.values, ...HabitsView.values]) {
      await s.setHabitsView(view);
      await tester.pumpAndSettle();
      final list = find.byType(ListView).hitTestable().last;
      const frames = 40;
      final watch = Stopwatch()..start();
      for (var i = 0; i < frames; i++) {
        await tester.drag(list, Offset(0, i < frames / 2 ? -80 : 80));
        await tester.pump();
      }
      final ms = watch.elapsedMilliseconds / frames;
      debugPrint('${view.name}: ${ms.toStringAsFixed(1)} ms a frame');
      expect(ms, lessThan(250));
      await tester.pumpAndSettle();
    }
  });
}
