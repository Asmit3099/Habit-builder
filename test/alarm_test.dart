import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/data/app_state.dart';
import 'package:habit_builder/models/models.dart';
import 'package:habit_builder/screens/habit_edit_screen.dart';
import 'package:habit_builder/screens/settings/reminders_screen.dart';
import 'package:habit_builder/screens/task_sheet.dart';
import 'package:habit_builder/services/notifications.dart';
import 'package:habit_builder/ui/alarm_switch.dart';
import 'package:habit_builder/utils/dates.dart';

import 'fake_state.dart';

/// Every change to a habit starts a short timer for the reminders: let it run.
void _test(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
      await body(tester);
      await tester.pump(const Duration(seconds: 6));
    });

/// What Android allows, and what the app asked it for.
class _Android {
  _Android(WidgetTester tester) {
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    const plugin = MethodChannel('dexterous.com/flutter/local_notifications');
    const native = MethodChannel('habit_builder/native');
    const zone = MethodChannel('flutter_timezone');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(plugin, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'canScheduleExactNotifications':
          return exact;
        case 'requestExactAlarmsPermission':
          return exact = grants;
        case 'getNotificationChannels':
          return <Object>[];
        case 'pendingNotificationRequests':
          return <Object>[];
        case 'zonedSchedule':
          scheduled.add((call.arguments as Map)['title'] as String);
          return null;
        default:
          return true;
      }
    });
    messenger.setMockMethodCallHandler(native, (call) async {
      calls.add(call.method);
      return call.method == 'canFillLockScreen' ? fullScreen : null;
    });
    messenger.setMockMethodCallHandler(zone, (_) async => null);
    addTearDown(() {
      for (final c in [plugin, native, zone]) {
        messenger.setMockMethodCallHandler(c, null);
      }
    });
  }

  final calls = <String>[];
  final scheduled = <String>[];
  bool exact = true;
  bool fullScreen = true;

  /// What the user answers on Android's page.
  bool grants = true;
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _switch() => find.widgetWithText(SwitchListTile, ringLabel);
bool _isOn(WidgetTester tester) => tester.widget<SwitchListTile>(_switch()).value;

Future<AppState> _showEdit(WidgetTester tester) async {
  final s = await busyState();
  s.habitById(3)!.reminderTime = 7 * 60;
  await showScreen(tester, s, HabitEditScreen(habit: s.habitById(3)!));
  return s;
}

void main() {
  setUpAll(loadPhoneFonts);

  _test('a habit rings only when it has a reminder', (tester) async {
    _Android(tester);
    final s = await _showEdit(tester);
    await _tap(tester, _switch());
    await _tap(tester, find.text('Save changes'));
    expect(s.habitById(3)!.rings, isTrue);

    // Saving closed the page.
    await tester.pumpWidget(const SizedBox());
    await showScreen(tester, s, HabitEditScreen(habit: s.habitById(3)!));
    expect(_isOn(tester), isTrue);
    await _tap(tester, find.widgetWithText(SwitchListTile, 'Reminder'));
    expect(_switch(), findsNothing);
    await _tap(tester, find.text('Save changes'));
    expect(s.habitById(3)!.rings, isFalse);
  });

  _test('without the exact time there is no alarm', (tester) async {
    final android = _Android(tester)..exact = false;
    await _showEdit(tester);
    await _tap(tester, _switch());
    expect(find.text('Let alarms ring'), findsOneWidget);
    await _tap(tester, find.text('Not now'));
    expect(_isOn(tester), isFalse);
    expect(find.textContaining("can't ring"), findsOneWidget);
    expect(android.calls, isNot(contains('requestExactAlarmsPermission')));

    // Opened Android's page and came back without allowing it.
    android.grants = false;
    await _tap(tester, _switch());
    await _tap(tester, find.text('Allow'));
    expect(_isOn(tester), isFalse);

    android.grants = true;
    await _tap(tester, _switch());
    await _tap(tester, find.text('Allow'));
    expect(_isOn(tester), isTrue);
  });

  _test('the lock screen is asked for once, and is not needed', (tester) async {
    final android = _Android(tester)..fullScreen = false;
    await _showEdit(tester);
    await _tap(tester, _switch());
    await _tap(tester, find.text('Not now'));
    expect(_isOn(tester), isTrue);
    await _tap(tester, _switch());
    await _tap(tester, _switch());
    expect(_isOn(tester), isTrue);
    expect(find.text('Show alarms on the lock screen'), findsNothing);
    expect(android.calls, isNot(contains('requestFullScreenIntentPermission')));
  });

  _test('an alarm on a new task asks for its time first', (tester) async {
    _Android(tester);
    final s = await busyState();
    await showScreen(tester, s, const Scaffold(body: TaskSheet(defaultDue: '2099-01-01')));
    await tester.enterText(find.byType(TextField), 'Catch the train');
    await _tap(tester, find.widgetWithText(FilterChip, ringLabel));
    await _tap(tester, find.text('Cancel'));
    expect(tester.widget<FilterChip>(find.byType(FilterChip)).selected, isFalse);

    await _tap(tester, find.widgetWithText(FilterChip, ringLabel));
    await _tap(tester, find.text('OK'));
    expect(tester.widget<FilterChip>(find.byType(FilterChip)).selected, isTrue);
    await _tap(tester, find.text('Add task'));
    final t = s.tasks.singleWhere((t) => t.title == 'Catch the train');
    expect((t.reminderTime, t.rings), (s.defaultReminderTime, true));
  });

  _test('a task says when its reminder time is over', (tester) async {
    _Android(tester);
    final s = await busyState();
    final t = TaskItem(id: 9, title: 'Papers', dueDate: dateKey(addDays(DateTime.now(), -1)), reminderTime: 600, createdAt: todayKey());
    await showScreen(tester, s, Scaffold(body: TaskSheet(task: t)));
    expect(find.textContaining('already passed'), findsOneWidget);
    await _tap(tester, find.text('Tomorrow'));
    expect(find.textContaining('already passed'), findsNothing);
  });

  _test('all reminders: between ringing and a notification', (tester) async {
    final android = _Android(tester);
    final s = await busyState();
    s.habitById(3)!.reminderTime = 7 * 60;
    s.choreLists.single.reminderTime = 600;
    s.tasks = [
      TaskItem(id: 1, title: 'Later', dueDate: dateKey(addDays(DateTime.now(), 2)), reminderTime: 600, createdAt: todayKey()),
    ];
    await showScreen(tester, s, const RemindersScreen(), size: const Size(412, 2000));
    // Not for chores.
    expect(find.byIcon(Icons.alarm_add_outlined), findsNWidgets(2));

    await _tap(tester, find.byTooltip('Ring like an alarm for Run'));
    await _tap(tester, find.byTooltip('Ring like an alarm for Later'));
    expect((s.habitById(3)!.rings, s.tasks.single.rings), (true, true));
    await _tap(tester, find.byTooltip('Use a notification for Run'));
    expect(s.habitById(3)!.rings, isFalse);

    // Taken away in Android's settings later on.
    android.exact = false;
    await showScreen(tester, s, RemindersScreen(key: UniqueKey()), size: const Size(412, 2000));
    expect(find.textContaining('your alarms come as notifications'), findsOneWidget);
    await _tap(tester, find.text('Turn on'));
    await _tap(tester, find.text('Allow'));
    expect(find.textContaining('your alarms come as notifications'), findsNothing);
  });

  _test('what rings gets no notification as well, unless it cannot ring', (tester) async {
    final android = _Android(tester);
    final s = await busyState();
    s.choreLists = [];
    s.habitById(1)!.reminderTime = 480;
    s.habitById(3)!
      ..reminderTime = 480
      ..alarm = true;
    s.tasks = [
      TaskItem(id: 1, title: 'Later', dueDate: '2099-01-01', reminderTime: 600, alarm: true, createdAt: todayKey()),
    ];
    await NotificationService.init();
    await NotificationService.syncAll(s);
    expect(android.scheduled, ['Drink 8 glasses of water']);

    android
      ..scheduled.clear()
      ..exact = false;
    await NotificationService.syncAll(s);
    expect(android.scheduled, ['Drink 8 glasses of water', 'Run', 'Later']);
  });
}
