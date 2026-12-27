import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/logic/app_lock.dart';
import 'package:habit_builder/logic/habit_log.dart';
import 'package:habit_builder/models/models.dart';
import 'package:habit_builder/screens/settings/app_locks_screen.dart';
import 'package:habit_builder/screens/settings_screen.dart';
import 'package:habit_builder/ui/locked_apps.dart';
import 'package:habit_builder/utils/dates.dart';

import 'fake_state.dart';

const _insta = 'com.instagram.android';
const _tube = 'com.google.android.youtube';

/// Android's answers. Returns the permission pages that were opened.
List<String> _android(WidgetTester tester, {bool Function()? allowed}) {
  const channel = MethodChannel('habit_builder/native');
  final opened = <String>[];
  final messenger = tester.binding.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    final on = allowed?.call() ?? true;
    switch (call.method) {
      case 'lockableApps':
        return {_tube: 'YouTube', _insta: 'Instagram', 'org.example.chess': 'chess'};
      case 'lockPermissions':
        return {'usage': on, 'overlay': on, 'alarm': on};
      case 'openLockSettings':
        opened.add(call.arguments as String);
        return true;
    }
    return null;
  });
  LockedApps.reset();
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  return opened;
}

/// Every change to a habit starts a short timer for the reminders: let it run.
void _test(String name, Future<void> Function(WidgetTester tester) body) => testWidgets(name, (tester) async {
      await body(tester);
      await tester.pump(const Duration(seconds: 6));
    });

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.tap(f);
  await tester.pumpAndSettle();
}

AppLock _lock({int habit = 2, int start = 0, List<String> apps = const [_insta]}) =>
    AppLock(targetType: LinkedType.habit, targetId: habit, packages: apps, startTime: start);

void main() {
  setUpAll(loadPhoneFonts);

  // The same cases as AppLockRulesTest.kt.
  group('rules', () {
    final today = DateTime(2026, 12, 3, 12); // Thursday
    Habit habit({ScheduleType schedule = ScheduleType.daily, int weekdays = 0x7F, int times = 3, HabitType type = HabitType.build}) =>
        Habit(id: 1, name: 'Test', icon: 'check', color: 0, createdAt: '2026-11-01', scheduleType: schedule, weekdays: weekdays, timesPerWeek: times, type: type);
    AppLockState at(Habit? h, {HabitLog? log, AppLock? lock, DateTime? now}) =>
        lockState(lock ?? _lock(), habit: h, log: log, now: now ?? today, weekStartDay: 1);

    test('a habit holds until it is done', () {
      expect(at(habit()), AppLockState.locked);
      expect(at(habit(), log: HabitLog(done: {'2026-12-03'})), AppLockState.done);
      expect(at(habit(), log: HabitLog(done: {'2026-12-02'})), AppLockState.locked);
    });

    test('days off and rest days are free', () {
      expect(at(habit(schedule: ScheduleType.weekdays, weekdays: 0x07)), AppLockState.notToday);
      expect(at(habit(schedule: ScheduleType.weekdays, weekdays: 0x08)), AppLockState.locked);
      expect(at(habit(), log: HabitLog(rest: {'2026-12-03'})), AppLockState.notToday);
    });

    test('a finished week is free', () {
      final twice = habit(schedule: ScheduleType.timesPerWeek, times: 2);
      expect(at(twice, log: HabitLog(done: {'2026-12-02'})), AppLockState.locked);
      expect(at(twice, log: HabitLog(done: {'2026-12-02', '2026-12-01'})), AppLockState.notToday);
    });

    test('a habit to quit, archived or deleted locks nothing', () {
      expect(at(habit(type: HabitType.quit)), AppLockState.noTarget);
      expect(at(habit()..archived = true), AppLockState.noTarget);
      expect(at(null), AppLockState.noTarget);
    });

    test('a to-do holds from its day on until ticked', () {
      final lock = AppLock(targetType: LinkedType.task, targetId: 1, packages: [_insta]);
      AppLockState task({String? due, String? done}) => lockState(lock,
          task: TaskItem(id: 1, title: 'Papers', dueDate: due, completedAt: done, createdAt: '2026-11-01'),
          now: today,
          weekStartDay: 1);
      expect(task(), AppLockState.locked);
      expect(task(due: '2026-11-30'), AppLockState.locked);
      expect(task(due: '2026-12-04'), AppLockState.notToday);
      expect(task(done: '2026-12-03T10:00:00.000'), AppLockState.finished);
    });

    test('starts at its time, and only when switched on', () {
      final seven = _lock(start: 7 * 60);
      expect(at(habit(), lock: seven, now: DateTime(2026, 12, 3, 6, 59)), AppLockState.later);
      expect(at(habit(), lock: seven, now: DateTime(2026, 12, 3, 7)), AppLockState.locked);
      expect(at(habit(), now: DateTime(2026, 12, 3)), AppLockState.locked);
      expect(at(habit(), lock: seven..enabled = false), AppLockState.off);
    });

    test('names of apps', () {
      const names = {_insta: 'Instagram', _tube: 'YouTube', 'c': 'chess'};
      expect(appNames([], names), 'None yet');
      expect(appNames([_tube], names), 'YouTube');
      expect(appNames([_tube, _insta], names), 'Instagram and YouTube');
      expect(appNames([_tube, _insta, 'c'], names), 'chess, Instagram and 1 more');
      expect(appNames([_tube, 'gone'], names), 'YouTube and 1 more');
      expect(appNames(['gone', 'gone too'], names), '2 apps');
    });
  });

  group('locks and their habit', () {
    _test('a deleted habit takes its lock with it, a deleted to-do gives it back on Undo', (tester) async {
      final s = await busyState();
      await s.saveLock(_lock());
      final taskLock = await s.saveLock(AppLock(targetType: LinkedType.task, targetId: 2, packages: [_tube]));
      await s.deleteHabit(s.habitById(2)!);
      expect(s.appLocks.single.id, taskLock.id);

      final task = s.taskById(2)!;
      await s.deleteTask(task);
      expect(s.appLocks, isEmpty);
      await s.restoreTask(task);
      expect(s.appLocks.single.packages, [_tube]);
    });
  });

  group('pages', () {
    _test('from nothing to a working lock', (tester) async {
      var allowed = false;
      final opened = _android(tester, allowed: () => allowed);
      final s = await busyState();
      await showScreen(tester, s, const AppLocksScreen());
      expect(find.text('First the habit, then the app'), findsOneWidget);
      await _tap(tester, find.text('Lock apps'));

      final save = find.widgetWithText(FilledButton, 'Turn on the lock');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);

      await _tap(tester, find.text('Lock these apps'));
      // A to Z, whatever the case.
      expect([for (final e in tester.widgetList<CheckboxListTile>(find.byType(CheckboxListTile))) (e.title! as Text).data],
          ['chess', 'Instagram', 'YouTube']);
      await tester.enterText(find.byType(TextField), 'inst');
      await tester.pumpAndSettle();
      expect(find.byType(CheckboxListTile), findsOneWidget);
      await _tap(tester, find.text('Instagram'));
      await _tap(tester, find.text('Lock 1 app'));
      expect(find.text('Instagram'), findsOneWidget);

      await _tap(tester, find.text('Until this is done'));
      expect(find.text('No phone in bed'), findsNothing, reason: 'a habit to quit');
      expect(find.text('Old habit'), findsNothing, reason: 'archived');
      await _tap(tester, find.text('Read ten pages of a really long book'));

      await _tap(tester, save);
      final lock = s.appLocks.single;
      expect((lock.targetType, lock.targetId, lock.packages.single, lock.startTime, lock.enabled),
          (LinkedType.habit, 2, _insta, 0, true));

      // Android is only asked now, each switch with its reason.
      expect(find.text('Let locks work'), findsOneWidget);
      expect(opened, isEmpty);
      await _tap(tester, find.text('Turn on').first);
      await _tap(tester, find.text('Turn on').last);
      expect(opened, ['usage', 'overlay']);
      allowed = true;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Done'));
      expect(find.text('Locked now'), findsOneWidget);
      expect(find.textContaining('nothing is locked'), findsNothing);
    });

    _test('says so when Android took a permission away', (tester) async {
      _android(tester, allowed: () => false);
      final s = await busyState();
      await s.saveLock(_lock());
      await showScreen(tester, s, const AppLocksScreen());
      expect(find.textContaining('nothing is locked'), findsOneWidget);
      expect(find.text('Locked now'), findsNothing);
      await _tap(tester, find.text('Turn on'));
      expect(find.text('Let locks work'), findsOneWidget);
    });

    _test('switch off, change and delete with Undo', (tester) async {
      _android(tester);
      final s = await busyState();
      await s.saveLock(_lock(apps: [_insta, 'gone.app']));
      await showScreen(tester, s, const AppLocksScreen());
      expect(find.text('Instagram and 1 more'), findsOneWidget);
      await _tap(tester, find.byType(Switch));
      expect((s.appLocks.single.enabled, s.activeLockCount), (false, 0));
      expect(find.text('Off'), findsOneWidget);

      await _tap(tester, find.text('Instagram and 1 more'));
      await _tap(tester, find.text('Lock these apps'));
      await _tap(tester, find.text('YouTube'));
      await _tap(tester, find.text('Lock 3 apps'));
      await _tap(tester, find.text('Save'));
      // An app that isn't on this phone stays, and so does the switch.
      expect(s.appLocks.single.packages, unorderedEquals([_insta, _tube, 'gone.app']));
      expect(s.appLocks.single.enabled, isFalse);

      await _tap(tester, find.text('Instagram, YouTube and 1 more'));
      await _tap(tester, find.byTooltip('Delete this lock'));
      expect(s.appLocks, isEmpty);
      await _tap(tester, find.text('Undo'));
      expect(s.appLocks, hasLength(1));
    });

    _test('Settings counts the locks that are on', (tester) async {
      _android(tester);
      final s = await busyState();
      await showScreen(tester, s, const SettingsScreen(), size: const Size(412, 2400));
      expect(s.activeLockCount, 0);
      await s.saveLock(_lock());
      await s.saveLock(_lock(habit: 1)); // Done today, back tomorrow.
      await s.saveLock(_lock(habit: 5)); // To quit: locks nothing.
      await tester.pumpAndSettle();
      expect(find.text('2 on'), findsOneWidget);
    });

    _test('each lock says where it stands', (tester) async {
      _android(tester);
      final s = await busyState();
      final now = DateTime.now();
      await s.saveLock(_lock(habit: 1));
      await s.saveLock(_lock(start: 23 * 60 + 59));
      await s.saveLock(AppLock(targetType: LinkedType.task, targetId: 3, packages: [_tube]));
      await showScreen(tester, s, const AppLocksScreen(), size: const Size(412, 2000));
      expect(find.text('Done, open for today'), findsOneWidget);
      if (now.hour * 60 + now.minute < 23 * 60 + 59) {
        expect(find.text('Open until ${formatMinutes(23 * 60 + 59)}'), findsOneWidget);
      }
      expect(find.text('Nothing to do today, open'), findsOneWidget);
    });
  });
}
