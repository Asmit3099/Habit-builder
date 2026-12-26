import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/data/app_state.dart';
import 'package:habit_builder/data/database.dart';
import 'package:habit_builder/logic/habit_log.dart';
import 'package:habit_builder/models/models.dart';
import 'package:habit_builder/services/focus_timer.dart';
import 'package:habit_builder/services/timer_state.dart';
import 'package:habit_builder/ui/theme.dart';
import 'package:habit_builder/utils/dates.dart';
import 'package:provider/provider.dart';
import 'package:sqflite/sqflite.dart';

const smallPhone = Size(320, 640);
const phone = Size(412, 915);

/// One screen in the app's own theme, on a phone with system bars.
Future<void> showScreen(
  WidgetTester tester,
  AppState state,
  Widget screen, {
  Size size = phone,
  double textScale = 1,
  bool still = false,
  EdgeInsets bars = const EdgeInsets.only(top: 24, bottom: 48),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  final timer = FocusTimerController(state)..state = TimerState(mode: TimerMode.pomodoro, durationSec: 1500);
  final (light, dark) = appThemes(paletteId: state.paletteId, pureBlack: state.pureBlack);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: state),
      ChangeNotifierProvider.value(value: timer),
    ],
    child: MaterialApp(
      theme: light,
      darkTheme: dark,
      themeMode: state.themeMode,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: still,
          padding: bars,
          viewPadding: bars,
        ),
        child: child!,
      ),
      home: screen,
    ),
  ));
  await tester.pumpAndSettle();
}

/// The test font draws every letter as a full square. Android's own font shows
/// what really fits.
Future<void> loadPhoneFonts() async {
  final dir = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String name) async =>
      ByteData.sublistView(await File('$dir/$name').readAsBytes());
  final roboto = FontLoader('Roboto');
  for (final w in ['light', 'regular', 'medium', 'bold', 'black']) {
    roboto.addFont(read('roboto-$w.ttf'));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')..addFont(read('materialicons-regular.otf'))).load();
}

class _FakeAppDatabase extends Fake implements AppDatabase {
  @override
  final Database db = _FakeDatabase();
}

/// Accepts every write and remembers the settings; [AppState] keeps its own
/// copy of the rest in memory.
class _FakeDatabase extends Fake with _Writes implements Database {
  @override
  final Map<String, Object?> meta = {};

  @override
  Future<T> transaction<T>(Future<T> Function(Transaction txn) action, {bool? exclusive}) =>
      action(_FakeTransaction(meta));
}

class _FakeTransaction extends Fake with _Writes implements Transaction {
  _FakeTransaction(this.meta);

  @override
  final Map<String, Object?> meta;
}

mixin _Writes implements DatabaseExecutor {
  int _id = 100;

  Map<String, Object?> get meta;

  @override
  Future<int> insert(String table, Map<String, Object?> values,
      {String? nullColumnHack, ConflictAlgorithm? conflictAlgorithm}) async {
    if (table == 'meta') {
      final key = values['key'] as String;
      if (conflictAlgorithm != ConflictAlgorithm.ignore || !meta.containsKey(key)) meta[key] = values['value'];
    }
    return ++_id;
  }

  @override
  Future<int> update(String table, Map<String, Object?> values,
          {String? where, List<Object?>? whereArgs, ConflictAlgorithm? conflictAlgorithm}) async =>
      1;

  @override
  Future<int> delete(String table, {String? where, List<Object?>? whereArgs}) async {
    if (table == 'meta') where == null ? meta.clear() : meta.remove(whereArgs!.single);
    return 1;
  }

  @override
  Future<List<Map<String, Object?>>> query(String table,
          {bool? distinct,
          List<String>? columns,
          String? where,
          List<Object?>? whereArgs,
          String? groupBy,
          String? having,
          String? orderBy,
          int? limit,
          int? offset}) async =>
      table == 'meta' ? [for (final e in meta.entries) {'key': e.key, 'value': e.value}] : [];
}

AppState emptyState() => AppState(_FakeAppDatabase());

/// A busy day with long names, to catch text that doesn't fit.
Future<AppState> busyState() async {
  final s = emptyState();
  await s.setOnboarded();
  final today = DateTime.now();
  String day(int offset) => dateKey(addDays(today, offset));
  final created = day(-60);
  s.habits = [
    Habit(id: 1, name: 'Drink 8 glasses of water', icon: 'water', color: 0xFF1E88E5, createdAt: created),
    Habit(id: 2, name: 'Read ten pages of a really long book', icon: 'book', color: 0xFF5E35B1, createdAt: created),
    Habit(id: 3, name: 'Run', icon: 'run', color: 0xFFFDD835, createdAt: created),
    Habit(id: 4, name: 'Old habit', icon: 'code', color: 0xFFA48FFF, createdAt: created, archived: true),
    Habit(id: 5, name: 'No phone in bed', icon: 'block', color: 0xFFF8777D, createdAt: created, type: HabitType.quit, categoryId: 1),
    Habit(id: 6, name: 'Reading', icon: 'chart', color: 0xFF75B1FF, createdAt: created, type: HabitType.measure, unit: 'min', target: 30, categoryId: 2),
    Habit(
        id: 7,
        name: 'Run for the half marathon',
        icon: 'run',
        color: 0xFF63D471,
        createdAt: created,
        type: HabitType.measure,
        unit: 'km',
        target: 20,
        targetPeriod: TargetPeriod.week),
    Habit(id: 8, name: 'Stretch', icon: 'heart', color: 0xFFFF9F43, createdAt: created, target: 3, categoryId: 2),
    Habit(id: 9, name: 'Money put aside', icon: 'star', color: 0xFF26A69A, createdAt: created, type: HabitType.measure, unit: 'money'),
  ];
  s.categories = [
    HabitCategory(id: 1, name: 'Evening', icon: 'evening'),
    HabitCategory(id: 2, name: 'Self-improvement', icon: 'custom', sortOrder: 1),
  ];
  s.logs[1] = HabitLog(done: {for (var i = 0; i < 40; i++) day(-i)});
  s.logs[2] = HabitLog(done: {for (var i = 1; i < 9; i++) day(-i)});
  s.logs[5] = HabitLog(done: {for (var i = 1; i < 30; i++) if (i != 9) day(-i)}, slips: {day(-9)});
  s.logs[6] = HabitLog(
    done: {for (var i = 1; i < 50; i += 2) day(-i)},
    amounts: {for (var i = 1; i < 50; i++) day(-i): i.isOdd ? 45 : 12.5, day(0): 15},
    rest: {day(-51)},
  );
  s.logs[7] = HabitLog(
    done: {for (var i = 0; i < 50; i += 3) day(-i)},
    amounts: {for (var i = 0; i < 50; i += 3) day(-i): 7.25},
  );
  s.logs[8] = HabitLog(done: {day(-1)}, amounts: {day(-1): 3, day(0): 1}, rest: {day(-2)});
  s.logs[9] = HabitLog(done: {day(-1), day(-20)}, amounts: {day(-1): 12500, day(-20): 250});
  s.tasks = [
    TaskItem(id: 1, title: 'Send the signed rental papers to the office', dueDate: day(-2), createdAt: created),
    TaskItem(id: 2, title: 'Call home', dueDate: day(0), dueTime: 18 * 60, reminderTime: 17 * 60, createdAt: created),
    TaskItem(id: 3, title: 'Book tickets', dueDate: day(3), createdAt: created),
  ];
  s.choreLists = [ChoreList(id: 1, name: 'Weekend chores', weekdays: 0x7F)];
  s.chores = [
    Chore(id: 1, listId: 1, title: 'Laundry', doneThisWeek: true),
    Chore(id: 2, listId: 1, title: 'Wipe mirrors and windows'),
  ];
  return s;
}
