import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/data/app_state.dart';
import 'package:habit_builder/data/database.dart';
import 'package:habit_builder/logic/habit_log.dart';
import 'package:habit_builder/logic/streaks.dart';
import 'package:habit_builder/models/models.dart';
import 'package:habit_builder/utils/dates.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show createDatabaseFactoryFfi, sqfliteFfiInit;

/// The tables of versions 1.0.0 to 1.2.0, copied here on purpose: a change to
/// the app's own statements must not change what this test upgrades.
const _v1 = [
  'CREATE TABLE habit (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, icon TEXT NOT NULL, '
      'colour INTEGER NOT NULL, scheduleType TEXT NOT NULL, weekdays INTEGER NOT NULL DEFAULT 127, '
      'timesPerWeek INTEGER NOT NULL DEFAULT 3, reminderTime INTEGER, archived INTEGER NOT NULL DEFAULT 0, '
      'createdAt TEXT NOT NULL, sortOrder INTEGER NOT NULL DEFAULT 0)',
  'CREATE TABLE habit_log (habitId INTEGER NOT NULL REFERENCES habit(id) ON DELETE CASCADE, '
      'date TEXT NOT NULL, done INTEGER NOT NULL DEFAULT 1, PRIMARY KEY (habitId, date))',
  'CREATE TABLE task (id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL, dueDate TEXT, dueTime INTEGER, '
      'priority INTEGER NOT NULL DEFAULT 1, reminderTime INTEGER, completedAt TEXT, createdAt TEXT NOT NULL)',
  'CREATE TABLE chore_list (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL, weekdays INTEGER NOT NULL, '
      'reminderTime INTEGER, sortOrder INTEGER NOT NULL DEFAULT 0)',
  'CREATE TABLE chore (id INTEGER PRIMARY KEY AUTOINCREMENT, listId INTEGER NOT NULL REFERENCES chore_list(id) '
      'ON DELETE CASCADE, title TEXT NOT NULL, sortOrder INTEGER NOT NULL DEFAULT 0, '
      'doneThisWeek INTEGER NOT NULL DEFAULT 0)',
  'CREATE TABLE chore_week_summary (listId INTEGER NOT NULL REFERENCES chore_list(id) ON DELETE CASCADE, '
      'weekStartDate TEXT NOT NULL, done INTEGER NOT NULL, total INTEGER NOT NULL, '
      'PRIMARY KEY (listId, weekStartDate))',
  'CREATE TABLE focus_session (id INTEGER PRIMARY KEY AUTOINCREMENT, mode TEXT NOT NULL, startedAt TEXT NOT NULL, '
      "durationMin INTEGER NOT NULL, linkedType TEXT NOT NULL DEFAULT 'none', linkedId INTEGER)",
  'CREATE TABLE meta (key TEXT PRIMARY KEY, value TEXT)',
  'CREATE INDEX idx_habit_log_date ON habit_log(date)',
  'CREATE INDEX idx_focus_started ON focus_session(startedAt)',
];

String _day(int offset) => dateKey(addDays(DateTime.now(), offset));

/// What someone on 1.2.0 has: a daily, a weekday and a weekly habit.
Future<void> _makeOldDatabase() async {
  final db = await openDatabase(
    p.join(await getDatabasesPath(), AppDatabase.fileName),
    version: 1,
    onCreate: (db, _) async {
      for (final s in _v1) {
        await db.execute(s);
      }
    },
  );
  Future<void> habit(int id, String name, String schedule, {int weekdays = 127, int times = 3}) =>
      db.insert('habit', {
        'id': id,
        'name': name,
        'icon': 'book',
        'colour': 0xFFE53935,
        'scheduleType': schedule,
        'weekdays': weekdays,
        'timesPerWeek': times,
        'createdAt': _day(-60),
        'sortOrder': id,
      });
  await habit(1, 'Read', 'daily');
  await habit(2, 'Gym', 'weekdays', weekdays: 0x1F);
  await habit(3, 'Swim', 'timesPerWeek', times: 1);
  for (var i = 1; i <= 21; i++) {
    for (final id in [1, 2, 3]) {
      await db.insert('habit_log', {'habitId': id, 'date': _day(-i), 'done': 1});
    }
  }
  await db.insert('habit_log', {'habitId': 1, 'date': _day(-30), 'done': 1});
  await db.insert('task', {'title': 'Call home', 'createdAt': DateTime.now().toIso8601String()});
  await db.insert('meta', {'key': 'onboarded', 'value': '1'});
  await db.close();
}

Future<AppState> _open() async {
  final s = AppState(await AppDatabase.open());
  addTearDown(() async {
    s.dispose();
    await s.db.close();
  });
  await s.load();
  return s;
}

/// Table definitions as SQLite reports them, without the original spacing.
Future<Map<String, Object?>> _schema(Database db) async => {
      for (final t in [...AppDatabase.tables]..sort())
        t: [
          for (final c in await db.rawQuery('PRAGMA table_info($t)'))
            '${c['name']} ${c['type']} notnull=${c['notnull']} default=${c['dflt_value']} pk=${c['pk']}',
        ],
      'indexes': [
        for (final r in await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'index' ORDER BY name")) r['name'],
      ],
    };

Habit _habit(String name, {HabitType type = HabitType.build, String? unit, double? target, TargetPeriod per = TargetPeriod.day}) =>
    Habit(
      name: name,
      icon: 'check',
      color: 0xFF43A047,
      type: type,
      unit: unit,
      target: target,
      targetPeriod: per,
      createdAt: _day(-30),
    );

void main() {
  late Directory dir;
  final now = DateTime.now();

  setUpAll(() => databaseFactory = createDatabaseFactoryFfi(ffiInit: sqfliteFfiInit, noIsolate: true));
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('habit_builder_test');
    await databaseFactory.setDatabasesPath(dir.path);
  });
  tearDown(() => dir.delete(recursive: true));

  Future<List<Map<String, Object?>>> rows(AppState s, Habit h) =>
      s.db.query('habit_log', where: 'habitId = ?', whereArgs: [h.id], orderBy: 'date');

  group('upgrade', () {
    test('a fresh database has the same tables as an upgraded one', () async {
      final fresh = await _open();
      final freshSchema = await _schema(fresh.db);
      await fresh.db.close();
      await databaseFactory.deleteDatabase(fresh.db.path);

      await _makeOldDatabase();
      expect(await _schema((await _open()).db), freshSchema);
    });

    test('an alarm is stored, and is off for what was there before', () async {
      await _makeOldDatabase();
      final s = await _open();
      expect([...s.habits.map((h) => h.alarm), ...s.tasks.map((t) => t.alarm)], everyElement(isFalse));

      final h = s.habitById(1)!
        ..reminderTime = 420
        ..alarm = true;
      await s.saveHabit(h);
      await s.saveTask(TaskItem(title: 'Wake up', reminderTime: 420, alarm: true, createdAt: _day(0)));
      await s.load();
      expect(s.habitById(1)!.rings, isTrue);
      expect(s.habitById(1)!.copy().alarm, isTrue);
      expect(s.tasks.singleWhere((t) => t.title == 'Wake up').rings, isTrue);
      expect(s.habitById(2)!.rings, isFalse);
    });

    test('1.2.0 data keeps every habit, tick and streak', () async {
      await _makeOldDatabase();
      final s = await _open();
      expect(s.habits.map((h) => (h.name, h.type, h.target, h.categoryId)), [
        ('Read', HabitType.build, null, null),
        ('Gym', HabitType.build, null, null),
        ('Swim', HabitType.build, null, null),
      ]);
      expect(s.logFor(s.habits.first).done, {for (var i = 1; i <= 21; i++) _day(-i), _day(-30)});
      expect(s.streakFor(s.habits.first).current, 21);
      final weekdays = [for (var i = 1; i <= 21; i++) addDays(now, -i)].where((d) => d.weekday <= 5).length;
      expect(s.streakFor(s.habits[1]).current, weekdays);
      expect(s.streakFor(s.habits[2]).inWeeks, isTrue);
      expect(s.streakFor(s.habits[2]).current, greaterThanOrEqualTo(3));
      expect(s.tasks.single.title, 'Call home');

      await s.toggleHabit(s.habits.first, now);
      expect(s.streakFor(s.habits.first).current, 22);
      await s.toggleHabit(s.habits.first, now);
      expect((await rows(s, s.habits.first)).length, 22);
    });
  });

  group('logging', () {
    test('what is written comes back after a restart', () async {
      final s = await _open();
      final water = await s.saveHabit(_habit('Water', target: 3));
      final sugar = await s.saveHabit(_habit('No sugar', type: HabitType.quit));
      final read = await s.saveHabit(_habit('Read', type: HabitType.measure, unit: 'min', target: 30));
      await s.toggleHabit(water, now);
      await s.toggleHabit(water, now);
      await s.setMark(sugar, now, DayMark.slip);
      await s.addAmount(read, now, 12.5);
      await s.setMark(read, addDays(now, -1), DayMark.rest);

      await s.load();
      expect(s.timesOnForTest(water, now), 2);
      expect(s.isHabitDoneOn(water, now), isFalse);
      expect(s.entryOn(sugar, now).mark, DayMark.slip);
      expect(s.amountOn(read, now), 12.5);
      expect(s.entryOn(read, addDays(now, -1)).mark, DayMark.rest);
      expect(s.habits.last.toMap(), read.toMap());

      final lock = await s.saveLock(AppLock(targetType: LinkedType.task, targetId: 7, packages: ['a.b']));
      await s.saveLock(lock.copy()..enabled = false);
      await s.load();
      expect(s.appLocks.single.toMap(), {...lock.toMap(), 'enabled': 0});
      await s.deleteLock(lock);
      await s.load();
      expect(s.appLocks, isEmpty);

      // Home screen widgets and older queries rely on this.
      expect(await s.db.query('habit_log', where: 'done = 1'), isEmpty);
    });

    test('several times a day: up to the goal, then one back', () async {
      final s = await _open();
      final h = await s.saveHabit(_habit('Water', target: 3));
      final seen = <(int, bool)>[];
      for (var i = 0; i < 4; i++) {
        await s.toggleHabit(h, now);
        seen.add((s.timesOnForTest(h, now), s.isHabitDoneOn(h, now)));
      }
      expect(seen, [(1, false), (2, false), (3, true), (2, false)]);
    });

    test('an amount counts from its goal on, and undo restores the day', () async {
      final s = await _open();
      final h = await s.saveHabit(_habit('Read', type: HabitType.measure, unit: 'min', target: 30));
      await s.addAmount(h, now, 15);
      expect((s.isHabitDoneOn(h, now), s.streakFor(h).current), (false, 0));
      final before = s.entryOn(h, now);
      await s.addAmount(h, now, 15);
      expect((s.isHabitDoneOn(h, now), s.streakFor(h).current), (true, 1));
      await s.setDay(h, now, before);
      expect((s.amountOn(h, now), s.isHabitDoneOn(h, now)), (15, false));
      await s.addAmount(h, now, -15);
      expect(await rows(s, h), isEmpty);
    });

    test('a rest day keeps the amount; a slip clears the tick', () async {
      final s = await _open();
      final read = await s.saveHabit(_habit('Read', type: HabitType.measure, unit: 'pages', target: 10));
      await s.addAmount(read, now, 12);
      await s.setMark(read, now, DayMark.rest);
      expect((s.isHabitDoneOn(read, now), s.amountOn(read, now)), (false, 12));
      await s.setMark(read, now, null);
      expect((s.isHabitDoneOn(read, now), s.amountOn(read, now)), (true, 12));

      final sugar = await s.saveHabit(_habit('No sugar', type: HabitType.quit));
      await s.toggleHabit(sugar, now);
      await s.setMark(sugar, now, DayMark.slip);
      expect((s.isHabitDoneOn(sugar, now), s.streakFor(sugar).current), (false, 0));
      await s.toggleHabit(sugar, now);
      expect(s.entryOn(sugar, now).isEmpty, isTrue);
    });

    test('a new goal changes today, not the days before', () async {
      final s = await _open();
      final h = await s.saveHabit(_habit('Read', type: HabitType.measure, unit: 'min', target: 30));
      for (var i = 0; i < 3; i++) {
        await s.setAmount(h, addDays(now, -i), 20);
      }
      expect(s.logFor(h).done, isEmpty);
      await s.saveHabit(h.copy()..target = 20);
      expect(s.logFor(h).done, {_day(0)});
      expect(s.habitById(h.id)!.target, 20);
    });

    test('rest days and slips leave nothing open today', () async {
      final s = await _open();
      final a = await s.saveHabit(_habit('Run'));
      final b = await s.saveHabit(_habit('No sugar', type: HabitType.quit));
      await s.saveHabit(_habit('Read'));
      expect(s.todayProgress, (0, 3));
      await s.setMark(a, now, DayMark.rest);
      await s.setMark(b, now, DayMark.slip);
      expect(s.todayProgress, (0, 1));
      expect(s.remainingToday, 1);
      // The week strip counts the slip as a day that wasn't done.
      expect(s.habitProgressOn(now), (0, 2));
      expect(s.habitsDueToday.length, 3);
    });

    test('a milestone is celebrated once, when it is reached', () async {
      final s = await _open();
      final h = await s.saveHabit(_habit('Run', type: HabitType.measure, unit: 'km', target: 5, per: TargetPeriod.week));
      await s.setAmount(h, addDays(weekStartOf(now, 1), -7), 5);
      expect(s.takeMilestone(), isNull);
      await s.addAmount(h, now, 5);
      expect(s.takeMilestone(), (habit: 'Run', count: 2, weeks: true));
      await s.addAmount(h, now, 1);
      expect(s.takeMilestone(), isNull);
    });
  });

  test('focus minutes are added once, in the unit of the habit', () async {
    final s = await _open();
    final hours = await s.saveHabit(_habit('Study', type: HabitType.measure, unit: 'hr', target: 1));
    final pages = await s.saveHabit(_habit('Read', type: HabitType.measure, unit: 'pages'));
    FocusSession session(Habit h, int minute, int length) => FocusSession(
          mode: TimerMode.countdown,
          startedAt: DateTime(now.year, now.month, now.day, 9, minute).toIso8601String(),
          durationMin: length,
          linkedType: LinkedType.habit,
          linkedId: h.id,
        );
    await s.logFocusSession(session(hours, 0, 30));
    await s.logFocusSession(session(hours, 0, 30));
    expect((s.amountOn(hours, now), s.isHabitDoneOn(hours, now)), (0.5, false));
    await s.logFocusSession(session(hours, 40, 30));
    expect((s.amountOn(hours, now), s.isHabitDoneOn(hours, now)), (1, true));
    await s.logFocusSession(session(pages, 50, 25));
    expect(s.amountOn(pages, now), 0);
  });

  test('categories are kept until deleted, in the order chosen', () async {
    final s = await _open();
    final health = await s.categoryNamed('Health', 'health');
    expect((await s.categoryNamed('health', 'other')).id, health.id);
    final a = await s.saveHabit(_habit('Run')..categoryId = health.id);
    final b = await s.saveHabit(_habit('Swim')..categoryId = health.id);
    await s.deleteHabit(a);
    expect(s.categoryOf(b)?.name, 'Health');
    await s.setHabitArchived(b, true);
    expect((s.categories.length, s.activeCategories.length), (1, 0));
    final work = await s.categoryNamed('Work', 'work');
    final family = await s.categoryNamed('Family', 'custom');

    expect(await s.renameCategory(work, 'health'), isFalse);
    expect(await s.renameCategory(work, 'Office'), isTrue);
    await s.reorderCategories(2, 0);
    Future<List<(Object?, Object?)>> stored() async =>
        [for (final r in await s.db.query('category', orderBy: 'sortOrder, id')) (r['id'], r['name'])];
    expect(await stored(), [(family.id, 'Family'), (health.id, 'Health'), (work.id, 'Office')]);

    await s.deleteCategory(health);
    expect(await stored(), [(family.id, 'Family'), (work.id, 'Office')]);
    expect((await s.db.query('habit')).single['categoryId'], isNull);
    await s.load();
    expect(s.categories.map((c) => c.name), ['Family', 'Office']);
    expect(s.categoryOf(s.habits.single), isNull);
  });

  group('backup', () {
    // The same trip through text as a real file.
    Map<String, Object?> file(Map<String, Object?> data) =>
        (jsonDecode(jsonEncode(data)) as Map).cast<String, Object?>();

    test('everything survives export and import', () async {
      final s = await _open();
      final c = await s.categoryNamed('Study', 'study');
      final read = await s.saveHabit(_habit('Read', type: HabitType.measure, unit: 'pages', target: 10)..categoryId = c.id);
      final sugar = await s.saveHabit(_habit('No sugar', type: HabitType.quit));
      await s.setAmount(read, now, 7.5);
      await s.setMark(read, addDays(now, -1), DayMark.rest);
      await s.setMark(sugar, now, DayMark.slip);
      await s.saveLock(AppLock(targetType: LinkedType.habit, targetId: read.id!, packages: ['a.b', 'c'], startTime: 420));
      final before = {for (final t in AppDatabase.tables) t: await s.db.query(t)};

      final backup = file(await s.exportData());
      await s.deleteHabit(read);
      await s.deleteHabit(sugar);
      await s.importData(backup);
      for (final t in AppDatabase.tables.where((t) => t != 'meta')) {
        expect(await s.db.query(t), before[t], reason: t);
      }
      expect(s.categoryOf(s.habits.first)?.name, 'Study');
      expect(s.appLocks.single.packages, ['a.b', 'c']);
    });

    test('a backup from 1.2.0 still imports', () async {
      final s = await _open();
      await s.saveHabit(_habit('Mine')..categoryId = (await s.categoryNamed('Work', 'work')).id);
      await s.importData(file({
        'app': 'habit_builder',
        'formatVersion': 1,
        'schemaVersion': 1,
        'tables': {
          'habit': [
            {
              'id': 4, 'name': 'Read', 'icon': 'book', 'colour': 0xFFE53935, 'scheduleType': 'daily', 'weekdays': 127, //
              'timesPerWeek': 3, 'reminderTime': 480, 'archived': 0, 'createdAt': _day(-9), 'sortOrder': 0,
            },
          ],
          'habit_log': [
            for (var i = 0; i < 5; i++) {'habitId': 4, 'date': _day(-i), 'done': 1},
          ],
          'meta': [
            {'key': 'onboarded', 'value': '1'},
          ],
        },
      }));
      expect((s.habits.single.name, s.habits.single.type), ('Read', HabitType.build));
      expect(s.streakFor(s.habits.single).current, 5);
      expect(s.categories, isEmpty);
    });

    test('a backup from a newer version is refused and changes nothing', () async {
      final s = await _open();
      await s.saveHabit(_habit('Mine'));
      final newer = file(await s.exportData())..['schemaVersion'] = AppDatabase.schemaVersion + 1;
      await expectLater(s.importData(newer), throwsFormatException);
      expect(s.habits.single.name, 'Mine');
    });
  });

  // `UPGRADE_DB=<file> flutter test test/database_test.dart` upgrades a copy
  // of a real phone's database.
  final real = Platform.environment['UPGRADE_DB'];
  test('a real database keeps its data', skip: real == null, () async {
    final path = p.join(dir.path, AppDatabase.fileName);
    await File(real!).copy(path);
    final old = await openDatabase(path, readOnly: true, singleInstance: false);
    final names = [for (final r in await old.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'")) r['name'] as String]
        .where(AppDatabase.tables.contains)
        .toList();
    final before = {for (final t in names) t: await old.query(t)};
    expect(await old.getVersion(), lessThan(AppDatabase.schemaVersion));
    await old.close();

    final s = await _open();
    for (final t in names.where((t) => t != 'meta')) {
      final after = await s.db.query(t);
      expect(after.length, before[t]!.length, reason: t);
      for (var i = 0; i < after.length; i++) {
        for (final e in before[t]![i].entries) {
          expect(after[i][e.key], e.value, reason: '$t.${e.key}');
        }
      }
    }
    for (final h in s.habits) {
      // ignore: avoid_print
      print('${h.name}: ${s.logFor(h).done.length} days, streak ${s.streakFor(h).current}');
    }
  });
}

extension on AppState {
  int timesOnForTest(Habit h, DateTime day) => timesOn(h, logFor(h), dateKey(day));
}
