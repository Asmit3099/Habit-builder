import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/data/app_state.dart';
import 'package:habit_builder/models/models.dart';
import 'package:habit_builder/screens/habits_screen.dart';
import 'package:habit_builder/screens/home_shell.dart';
import 'package:habit_builder/screens/settings/archived_screen.dart';
import 'package:habit_builder/screens/settings/categories_screen.dart';
import 'package:habit_builder/screens/settings/focus_settings_screen.dart';
import 'package:habit_builder/screens/settings/reminders_screen.dart';
import 'package:habit_builder/screens/settings_screen.dart';
import 'package:habit_builder/services/focus_timer.dart';
import 'package:habit_builder/services/timer_state.dart';
import 'package:habit_builder/ui/celebration.dart';
import 'package:habit_builder/ui/settings_ui.dart';
import 'package:habit_builder/utils/dates.dart';
import 'package:habit_builder/whats_new.dart';
import 'package:provider/provider.dart';

import 'fake_state.dart';

/// Every change to a habit starts a short timer for the reminders: let it run.
void _test(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
      await body(tester);
      await tester.pump(const Duration(seconds: 6));
    });

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

/// Settings is longer than the screen, and rows further down aren't built yet.
Future<void> _row(WidgetTester tester, String label) async {
  await tester.scrollUntilVisible(find.text(label), 150, scrollable: find.byType(Scrollable).first);
  await _tap(tester, find.text(label));
}

/// Android's answers about notifications.
void _phone(WidgetTester tester, {required bool Function() allowed}) {
  AndroidFlutterLocalNotificationsPlugin.registerWith();
  const channel = MethodChannel('dexterous.com/flutter/local_notifications');
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    channel,
    (call) async => call.method == 'canScheduleExactNotifications' ? true : allowed(),
  );
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}

void main() {
  setUpAll(loadPhoneFonts);

  test("What's new starts with this version", () {
    final version = RegExp(r'version: ([\d.]+)\+').firstMatch(File('pubspec.yaml').readAsStringSync())![1];
    expect(whatsNew.first.$1, version);
  });

  _test('every row shows what is chosen now', (tester) async {
    final s = await busyState();
    s.habitById(1)!.reminderTime = 480;
    await showScreen(tester, s, const SettingsScreen(), size: const Size(412, 2400));
    String valueOf(String label) => [
          for (final e in find
              .descendant(
                  of: find.ancestor(of: find.text(label), matching: find.byType(Wrap)).first,
                  matching: find.byType(Text))
              .evaluate())
            (e.widget as Text).data!,
        ].last;
    // The task's reminder counts until 5 PM.
    final tasks = DateTime.now().hour < 17 ? 1 : 0;
    expect(
      {
        for (final l in [
          'Theme', 'Celebrations', 'Open app on', 'Week starts on', 'Focus timer', 'Categories',
          'Archived habits', 'All reminders', 'Default times', 'Evening nudge', 'Backup',
        ])
          l: valueOf(l).replaceAll('\u202f', ' '),
      },
      {
        'Theme': 'System · Green & Black',
        'Celebrations': 'Confetti',
        'Open app on': 'Today',
        'Week starts on': 'Monday',
        'Focus timer': '25 / 5 / 15 min',
        'Categories': '2',
        'Archived habits': '1',
        'All reminders': '${2 + tasks} active',
        'Default times': '8:00 AM, 10:00 AM',
        'Evening nudge': 'Off',
        'Backup': 'Not yet',
      },
    );
  });

  _test('the version is plain text and opens no licenses', (tester) async {
    await showScreen(tester, await busyState(), const SettingsScreen());
    await _row(tester, 'Version');
    expect(find.byType(LicensePage), findsNothing);
    expect(find.byType(SettingsScreen), findsOneWidget);
    final row = find.ancestor(of: find.text('Version'), matching: find.byType(SettingRow));
    expect(find.descendant(of: row, matching: find.byIcon(Icons.chevron_right)), findsNothing);
  });

  _test('sheets change the week, the start page and celebrations', (tester) async {
    final s = await busyState();
    await showScreen(tester, s, const SettingsScreen());
    await _row(tester, 'Week starts on');
    await _tap(tester, find.text('Sunday'));
    expect(s.weekStartDay, 7);
    expect(find.text('Sunday'), findsOneWidget);

    await _row(tester, 'Open app on');
    await _tap(tester, find.text('Habits · Tick'));
    expect(s.startPage, StartPage.tick);

    final played = <String>[];
    Sounds.player = played.add;
    addTearDown(() {
      Sounds.player = null;
      Sounds.enabled = false;
    });
    await tester.scrollUntilVisible(find.text('Celebrations'), -150, scrollable: find.byType(Scrollable).first);
    await _tap(tester, find.text('Celebrations'));
    await _tap(tester, find.text('Confetti').last);
    await _tap(tester, find.text('Sound'));
    expect((s.confetti, s.tickSound), (false, true));
    expect(played, ['tick']);
    Haptics.tick(true);
    Haptics.tick(false);
    expect(played, ['tick', 'tick']);
    await _tap(tester, find.text('Sound').last);
    expect((s.tickSound, played.length), (false, 2));
  });

  _test('the app opens on the chosen page', (tester) async {
    for (final (page, title) in [
      (StartPage.today, 'Start focus'),
      (StartPage.tick, 'Run'),
      (StartPage.measure, 'Reading'),
      (StartPage.todos, 'Call home'),
      (StartPage.chores, 'Laundry'),
    ]) {
      final s = await busyState();
      await s.setStartPage(page);
      await showScreen(tester, s, HomeShell(key: UniqueKey()));
      expect(find.text(title).hitTestable(), findsWidgets, reason: page.name);
      expect(
        find.bySemanticsLabel(page == StartPage.chores ? 'New chore list' : RegExp('Add|Add task|New habit')),
        findsWidgets,
        reason: page.name,
      );
      if (page.view != null) expect(s.habitsView, page.view);
    }
  });

  _test('the focus page changes the timer at once, but not a running one', (tester) async {
    final s = await busyState();
    await showScreen(tester, s, const FocusSettingsScreen());
    final timer = tester.element(find.byType(FocusSettingsScreen)).read<FocusTimerController>();
    await tester.tap(find.bySemanticsLabel('More Focus'));
    await tester.pumpAndSettle();
    expect((s.pomoFocusMin, timer.state.durationSec), (26, 26 * 60));
    await tester.longPress(find.bySemanticsLabel('More Focus'));
    await tester.pumpAndSettle();
    expect((s.pomoFocusMin, timer.state.durationSec), (31, 31 * 60));
    // 4 x 31 and three breaks of 5.
    expect(find.textContaining('4 rounds take 2 h 19 min'), findsOneWidget);

    timer.state = TimerState(mode: TimerMode.pomodoro, durationSec: 1500)..status = TimerStatus.paused;
    await tester.tap(find.bySemanticsLabel('Less Focus'));
    await tester.pumpAndSettle();
    expect((s.pomoFocusMin, timer.state.durationSec), (30, 1500));

    await s.setTimerDefaults(shortBreak: 1);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('Less Short break'), warnIfMissed: false);
    await tester.longPress(find.bySemanticsLabel('Less Short break'));
    await tester.pumpAndSettle();
    expect(s.pomoShortBreakMin, 1);
  });

  _test('a message says when Android blocks the reminders', (tester) async {
    var allowed = false;
    _phone(tester, allowed: () => allowed);
    await showScreen(tester, await busyState(), const RemindersScreen());
    expect(find.textContaining('Notifications are off'), findsOneWidget);
    allowed = true;
    await _tap(tester, find.text('Turn on'));
    expect(find.textContaining('Notifications are off'), findsNothing);
  });

  _test('all reminders: change, turn off with undo, and add', (tester) async {
    _phone(tester, allowed: () => true);
    final s = await busyState();
    s.habitById(3)!.reminderTime = 7 * 60;
    s.habitById(4)!.reminderTime = 9 * 60; // archived: never reminds
    s.tasks = [
      TaskItem(id: 1, title: 'Later', dueDate: dateKey(addDays(DateTime.now(), 2)), reminderTime: 600, createdAt: todayKey()),
      TaskItem(id: 2, title: 'Long gone', dueDate: dateKey(addDays(DateTime.now(), -2)), reminderTime: 600, createdAt: todayKey()),
    ];
    await showScreen(tester, s, const RemindersScreen(), size: const Size(412, 2000));
    expect(s.reminderCount, 3);
    expect(find.text('Later'), findsOneWidget);
    expect(find.text('Long gone'), findsNothing);
    expect(find.text('Old habit'), findsNothing);

    await _tap(tester, find.byTooltip('Turn off the reminder for Run'));
    expect((s.habitById(3)!.reminderTime, s.reminderCount), (null, 2));
    await _tap(tester, find.text('Undo'));
    expect(s.habitById(3)!.reminderTime, 7 * 60);

    await _tap(tester, find.text('Later'));
    await _tap(tester, find.text('OK'));
    expect(s.tasks.first.reminderTime, 600);

    await _tap(tester, find.text('Stretch'));
    await _tap(tester, find.text('OK'));
    expect(s.habitById(8)!.reminderTime, s.defaultReminderTime);

    await _tap(tester, find.byTooltip('Turn off the reminder for Weekend chores'));
    expect(s.choreLists.single.reminderTime, isNull);
  });

  _test('categories: add, rename, delete, and move', (tester) async {
    final s = await busyState();
    await showScreen(tester, s, const CategoriesScreen());
    expect(find.text('1 habit'), findsOneWidget);

    await _tap(tester, find.text('Add'));
    await tester.enterText(find.byType(TextField), 'evening');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(s.categories.length, 2);
    expect(find.textContaining('You already have'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    await _tap(tester, find.text('Add'));
    await tester.enterText(find.byType(TextField), 'health');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect((s.categories.last.name, s.categories.last.icon), ('health', 'health'));

    await _tap(tester, find.text('Evening'));
    expect(find.widgetWithText(TextField, 'Evening'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Night');
    await _tap(tester, find.text('Rename'));
    expect(s.categories.first.name, 'Night');

    final handle = find.byIcon(Icons.drag_handle).first;
    final drag = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 12; i++) {
      await drag.moveBy(const Offset(0, 10));
      await tester.pump(const Duration(milliseconds: 30));
    }
    await drag.up();
    await tester.pumpAndSettle();
    expect(s.categories.first.name, 'Self-improvement');

    await _tap(tester, find.byTooltip('Delete Night'));
    await _tap(tester, find.text('Delete'));
    expect(s.categories.map((c) => c.name), ['Self-improvement', 'health']);
    expect(s.habitById(5)!.categoryId, isNull);
  });

  _test('archived habits are restored and deleted in Settings', (tester) async {
    final s = await busyState();
    await showScreen(tester, s, const ArchivedHabitsScreen());
    await _tap(tester, find.byTooltip('Restore Old habit'));
    expect(s.archivedHabits, isEmpty);
    expect(find.text('Nothing archived'), findsOneWidget);
    await _tap(tester, find.text('Undo'));
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await _tap(tester, find.byTooltip('Delete Old habit'));
    await _tap(tester, find.text('Delete'));
    expect(s.habitById(4), isNull);
  });

  _test('with every habit archived, the Habits tab leads to them', (tester) async {
    final s = await busyState();
    s.habits = [s.habitById(4)!];
    await showScreen(tester, s, HabitsScreen(category: ValueNotifier(null)));
    await _tap(tester, find.text('See archived habits').hitTestable());
    expect(find.byTooltip('Restore Old habit'), findsOneWidget);
  });
}
