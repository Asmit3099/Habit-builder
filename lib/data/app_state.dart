import 'dart:async';

import 'package:flutter/material.dart';
import 'package:sqflite/sqflite.dart';

import '../logic/app_lock.dart';
import '../logic/chore_reset.dart';
import '../logic/habit_log.dart';
import '../logic/streaks.dart';
import '../logic/units.dart';
import '../ui/celebration.dart' show Haptics, Sounds;
import '../ui/palettes.dart' show defaultPaletteId, wallpaperPaletteId;
import '../models/models.dart';
import '../utils/dates.dart';
import 'database.dart';

/// The three views of the Habits tab.
enum HabitsView {
  weekly,
  tick,
  measure;

  bool shows(Habit h) => switch (this) {
        weekly => true,
        tick => !h.isMeasure,
        measure => h.isMeasure,
      };
}

/// The page the app starts on.
enum StartPage {
  today(0),
  weekly(1, HabitsView.weekly),
  tick(1, HabitsView.tick),
  measure(1, HabitsView.measure),
  todos(2),
  chores(2);

  const StartPage(this.tab, [this.view]);

  /// Its place in the tab bar.
  final int tab;
  final HabitsView? view;
}

/// Holds all app data in memory (for instant ticks) and writes through to
/// SQLite. Screens read from here via Provider.
class AppState extends ChangeNotifier {
  AppState(this._db);

  final AppDatabase _db;
  Database get db => _db.db;

  /// Called (debounced) after any change that may affect reminders.
  void Function(AppState state)? onRemindersChanged;

  List<Habit> habits = [];
  final Map<int, HabitLog> logs = {};
  List<HabitCategory> categories = [];
  List<TaskItem> tasks = [];
  List<AppLock> appLocks = [];
  List<ChoreList> choreLists = [];
  List<Chore> chores = [];
  List<ChoreWeekSummary> choreSummaries = [];
  List<FocusSession> focusSessions = [];
  final Map<String, String> _meta = {};

  bool loaded = false;
  Timer? _syncDebounce;
  Timer? _midnightTimer;

  @override
  void notifyListeners() {
    _streaks.clear();
    super.notifyListeners();
  }

  // ---------------------------------------------------------------- settings

  String? meta(String key) => _meta[key];
  int _metaInt(String key, int fallback) => int.tryParse(_meta[key] ?? '') ?? fallback;
  bool _metaBool(String key, bool fallback) =>
      _meta.containsKey(key) ? _meta[key] == '1' : fallback;

  Future<void> setMeta(String key, String? value, {bool notify = true}) async {
    if (value == null) {
      _meta.remove(key);
      await db.delete('meta', where: 'key = ?', whereArgs: [key]);
    } else {
      _meta[key] = value;
      await db.insert('meta', {'key': key, 'value': value},
          conflictAlgorithm: ConflictAlgorithm.replace);
    }
    if (notify) notifyListeners();
  }

  ThemeMode get themeMode => switch (_meta['themeMode']) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      };
  Future<void> setThemeMode(ThemeMode m) => setMeta('themeMode', m.name);

  /// New installs start on Green & Black. Installs from before palettes
  /// (1.1.1 and older) keep their wallpaper colours until they choose.
  String get paletteId => _meta['palette'] ?? (onboarded ? wallpaperPaletteId : defaultPaletteId);
  Future<void> setPalette(String id) => setMeta('palette', id);

  /// True until someone who had the old look picks or keeps one.
  bool get offerNewLook => onboarded && !_meta.containsKey('palette');
  Future<void> answerNewLook({required bool accept}) async {
    await setPalette(accept ? defaultPaletteId : wallpaperPaletteId);
  }

  bool get pureBlack => _metaBool('pureBlack', false);
  Future<void> setPureBlack(bool v) => setMeta('pureBlack', v ? '1' : '0');

  /// 1 = Monday ... 7 = Sunday. Monday by default (PRD decision for India).
  int get weekStartDay => _metaInt('weekStart', DateTime.monday);
  Future<void> setWeekStartDay(int day) async {
    await setMeta('weekStart', '$day', notify: false);
    // Adopt the new week boundary without wiping this week's ticks.
    await setMeta('lastResetWeek', dateKey(weekStartOf(DateTime.now(), day)));
  }

  int get pomoFocusMin => _metaInt('pomoFocus', 25);
  int get pomoShortBreakMin => _metaInt('pomoShort', 5);
  int get pomoLongBreakMin => _metaInt('pomoLong', 15);
  int get pomoRoundsBeforeLong => _metaInt('pomoRounds', 4);
  int get countdownMin => _metaInt('countdownMin', 30);
  Future<void> setTimerDefaults({
    int? focus,
    int? shortBreak,
    int? longBreak,
    int? rounds,
    int? countdown,
  }) async {
    if (focus != null) await setMeta('pomoFocus', '$focus', notify: false);
    if (shortBreak != null) await setMeta('pomoShort', '$shortBreak', notify: false);
    if (longBreak != null) await setMeta('pomoLong', '$longBreak', notify: false);
    if (rounds != null) await setMeta('pomoRounds', '$rounds', notify: false);
    if (countdown != null) await setMeta('countdownMin', '$countdown', notify: false);
    notifyListeners();
  }

  TimerMode get lastTimerMode => TimerMode.values.firstWhere(
        (m) => m.name == _meta['lastTimerMode'],
        orElse: () => TimerMode.pomodoro,
      );
  Future<void> setLastTimerMode(TimerMode m) => setMeta('lastTimerMode', m.name);

  /// The view last used on the Habits tab. Weekly, the calmest one, at first.
  HabitsView get habitsView => HabitsView.values.asNameMap()[_meta['habitsView']] ?? HabitsView.weekly;
  Future<void> setHabitsView(HabitsView v) => setMeta('habitsView', v.name);

  StartPage get startPage => StartPage.values.asNameMap()[_meta['openOn']] ?? StartPage.today;
  Future<void> setStartPage(StartPage p) => setMeta('openOn', p.name);

  int get defaultReminderTime => _metaInt('reminderDefault', 8 * 60);
  Future<void> setDefaultReminderTime(int m) => setMeta('reminderDefault', '$m');
  int get choreReminderDefault => _metaInt('choreReminderDefault', 10 * 60);
  Future<void> setChoreReminderDefault(int m) => setMeta('choreReminderDefault', '$m');

  bool get nudgeEnabled => _metaBool('nudgeEnabled', false);
  int get nudgeTime => _metaInt('nudgeTime', 21 * 60);
  Future<void> setNudge({bool? enabled, int? time}) async {
    if (enabled != null) await setMeta('nudgeEnabled', enabled ? '1' : '0', notify: false);
    if (time != null) await setMeta('nudgeTime', '$time', notify: false);
    notifyListeners();
    _scheduleReminderSync();
  }

  /// Number of different days with at least one habit ticked.
  int get daysWithTicks => {for (final log in logs.values) ...log.done}.length;

  bool get onboarded => _metaBool('onboarded', false);
  Future<void> setOnboarded() async {
    // Written down first: without it an onboarded app counts as an old one.
    await setMeta('palette', paletteId, notify: false);
    await setMeta('onboarded', '1');
  }

  bool get hapticsEnabled => _metaBool('haptics', true);
  Future<void> setHapticsEnabled(bool v) async {
    Haptics.enabled = v;
    await setMeta('haptics', v ? '1' : '0');
  }

  bool get confetti => _metaBool('confetti', true);
  Future<void> setConfetti(bool v) => setMeta('confetti', v ? '1' : '0');

  bool get tickSound => _metaBool('tickSound', false);
  Future<void> setTickSound(bool v) async {
    Sounds.enabled = v;
    // Lets you hear what was switched on.
    Sounds.tick();
    await setMeta('tickSound', v ? '1' : '0');
  }

  /// Kept for the future "Remove ads" purchase (no ads in v1).
  bool get adsRemoved => _metaBool('adsRemoved', false);
  Future<void> setAdsRemoved(bool v) => setMeta('adsRemoved', v ? '1' : '0');

  // ---------------------------------------------------------------- loading

  Future<void> load() async {
    final metaRows = await db.query('meta');
    _meta
      ..clear()
      ..addEntries(metaRows.map((r) => MapEntry(r['key'] as String, (r['value'] ?? '') as String)));

    habits = (await db.query('habit', orderBy: 'sortOrder, id')).map(Habit.fromMap).toList();
    // Query first: a reload after a widget tick must never show empty ticks.
    final logRows = await db.query('habit_log');
    logs.clear();
    for (final r in logRows) {
      logs.putIfAbsent(r['habitId'] as int, HabitLog.new).addRow(r);
    }
    categories =
        (await db.query('category', orderBy: 'sortOrder, id')).map(HabitCategory.fromMap).toList();
    tasks = (await db.query('task')).map(TaskItem.fromMap).toList();
    appLocks = (await db.query('app_lock', orderBy: 'id')).map(AppLock.fromMap).toList();
    choreLists =
        (await db.query('chore_list', orderBy: 'sortOrder, id')).map(ChoreList.fromMap).toList();
    chores = (await db.query('chore', orderBy: 'sortOrder, id')).map(Chore.fromMap).toList();
    choreSummaries =
        (await db.query('chore_week_summary')).map(ChoreWeekSummary.fromMap).toList();
    focusSessions =
        (await db.query('focus_session', orderBy: 'startedAt')).map(FocusSession.fromMap).toList();

    await runWeeklyResetIfNeeded(notify: false);
    Haptics.enabled = hapticsEnabled;
    Sounds.enabled = tickSound;
    loaded = true;
    _armMidnightTimer();
    notifyListeners();
    _scheduleReminderSync();
  }

  /// Called on start, on resume and at midnight while the app is open.
  Future<void> onDayMaybeChanged() async {
    await runWeeklyResetIfNeeded();
    notifyListeners();
    _scheduleReminderSync();
  }

  void _armMidnightTimer() {
    _midnightTimer?.cancel();
    final now = DateTime.now();
    final next = addDays(dateOnly(now), 1).add(const Duration(seconds: 2));
    _midnightTimer = Timer(next.difference(now), () {
      onDayMaybeChanged();
      _armMidnightTimer();
    });
  }

  Future<void> runWeeklyResetIfNeeded({bool notify = true}) async {
    final plan = planChoreReset(
      lastResetWeek: _meta['lastResetWeek'],
      now: DateTime.now(),
      weekStartDay: weekStartDay,
      lists: choreLists,
      chores: chores,
    );
    if (plan == null) return;
    await db.transaction((txn) async {
      for (final s in plan.summaries) {
        await txn.insert('chore_week_summary', s.toMap(),
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      if (plan.clearFlags) await txn.update('chore', {'doneThisWeek': 0});
      await txn.insert('meta', {'key': 'lastResetWeek', 'value': plan.newWeekKey},
          conflictAlgorithm: ConflictAlgorithm.replace);
    });
    _meta['lastResetWeek'] = plan.newWeekKey;
    for (final s in plan.summaries) {
      choreSummaries.removeWhere((e) => e.listId == s.listId && e.weekStartDate == s.weekStartDate);
      choreSummaries.add(s);
    }
    if (plan.clearFlags) {
      for (final c in chores) {
        c.doneThisWeek = false;
      }
    }
    if (notify) notifyListeners();
  }

  void _scheduleReminderSync() {
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(milliseconds: 600), () {
      onRemindersChanged?.call(this);
    });
  }

  @override
  void dispose() {
    _syncDebounce?.cancel();
    _midnightTimer?.cancel();
    super.dispose();
  }

  // ---------------------------------------------------------------- habits

  List<Habit> get activeHabits => habits.where((h) => !h.archived).toList();
  List<Habit> get archivedHabits => habits.where((h) => h.archived).toList();

  /// Read only: changes go through [setDay].
  HabitLog logFor(Habit h) => logs[h.id] ?? HabitLog();

  DayEntry entryOn(Habit h, DateTime day) => logFor(h)[dateKey(day)];

  bool isHabitDoneOn(Habit h, DateTime day) => logFor(h).done.contains(dateKey(day));

  double amountOn(Habit h, DateTime day) => logFor(h).amounts[dateKey(day)] ?? 0;

  double weekAmountFor(Habit h, DateTime day) => weekAmount(logFor(h), day, weekStartDay);

  DayStatus statusOn(Habit h, DateTime day) =>
      dayStatus(h, logFor(h), day, DateTime.now(), weekStartDay);

  /// Streaks are asked for on every build, and a long history takes a while.
  final Map<int, StreakResult> _streaks = {};
  String? _streakDay;

  StreakResult streakFor(Habit h) {
    final now = DateTime.now();
    if (_streakDay != dateKey(now)) {
      _streaks.clear();
      _streakDay = dateKey(now);
    }
    return _streaks[h.id!] ??= computeStreak(h, logFor(h), today: now, weekStartDay: weekStartDay);
  }

  List<Habit> get habitsDueToday {
    final now = DateTime.now();
    return activeHabits.where((h) => isDueToday(h, logFor(h), now, weekStartDay)).toList();
  }

  /// Habits shown for [day] in the Today week strip (any day of this week).
  List<Habit> habitsDueOn(DateTime day) {
    final d = dateOnly(day);
    if (d == dateOnly(DateTime.now())) return habitsDueToday;
    final key = dateKey(d);
    return activeHabits
        .where((h) => logFor(h).has(key) || (h.createdAt.compareTo(key) <= 0 && h.isScheduledOn(d)))
        .toList();
  }

  /// (done, total) of habits for [day]. Rest days are left out.
  (int, int) habitProgressOn(DateTime day) {
    final list = habitsDueOn(day).where((h) => entryOn(h, day).mark != DayMark.rest);
    return (list.where((h) => isHabitDoneOn(h, day)).length, list.length);
  }

  /// Set when a tick reaches a streak milestone; the UI celebrates it once.
  ({String habit, int count, bool weeks})? _milestone;
  ({String habit, int count, bool weeks})? takeMilestone() {
    final m = _milestone;
    _milestone = null;
    return m;
  }

  static const _dayMilestones = {3, 7, 14, 21, 30, 50, 75, 100, 150, 200, 365};
  static const _weekMilestones = {2, 4, 8, 12, 26, 52};

  Habit? habitById(int? id) {
    for (final h in habits) {
      if (h.id == id) return h;
    }
    return null;
  }

  Future<Habit> saveHabit(Habit h) async {
    if (h.id == null) {
      h.sortOrder = habits.isEmpty ? 0 : habits.map((e) => e.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
      final map = h.toMap()..remove('id');
      h.id = await db.insert('habit', map);
      habits.add(h);
    } else {
      final i = habits.indexWhere((e) => e.id == h.id);
      if (i >= 0) habits[i] = h;
      await db.update('habit', h.toMap(), where: 'id = ?', whereArgs: [h.id]);
      // A new goal applies from today on. Earlier days keep what they earned.
      final now = DateTime.now();
      final e = entryOn(h, now);
      if (e.amount != null && e.mark == null) await setAmount(h, now, e.amount!);
    }
    notifyListeners();
    _scheduleReminderSync();
    return h;
  }

  Future<void> setHabitArchived(Habit h, bool archived) async {
    h.archived = archived;
    await saveHabit(h);
  }

  Future<void> deleteHabit(Habit h) async {
    habits.removeWhere((e) => e.id == h.id);
    logs.remove(h.id);
    await _dropLocks(LinkedType.habit, h.id!);
    notifyListeners();
    await db.delete('habit_log', where: 'habitId = ?', whereArgs: [h.id]);
    await db.delete('habit', where: 'id = ?', whereArgs: [h.id]);
    _scheduleReminderSync();
  }

  /// Every change to a habit's day goes through here. Memory first, then
  /// disk. For Undo, pass the [entryOn] from before.
  Future<void> setDay(Habit h, DateTime day, DayEntry entry) async {
    final key = dateKey(day);
    final before = streakFor(h).current;
    logs.putIfAbsent(h.id!, HabitLog.new)[key] = entry;
    _streaks.remove(h.id);
    if (key == todayKey()) {
      final s = streakFor(h);
      if (s.current > before && (s.inWeeks ? _weekMilestones : _dayMilestones).contains(s.current)) {
        _milestone = (habit: h.name, count: s.current, weeks: s.inWeeks);
      }
    }
    notifyListeners();
    if (entry.isEmpty) {
      await db.delete('habit_log', where: 'habitId = ? AND date = ?', whereArgs: [h.id, key]);
    } else {
      await db.insert('habit_log', entry.toMap(h.id!, key), conflictAlgorithm: ConflictAlgorithm.replace);
    }
    _scheduleReminderSync();
  }

  /// One tap marks done, a second tap undoes. A habit for several times a
  /// day goes up by one, and back by one once it is complete.
  Future<void> toggleHabit(Habit h, DateTime day) {
    final log = logFor(h);
    final key = dateKey(day);
    if (h.isCounted) {
      final n = timesOn(h, log, key);
      return setAmount(h, day, (n < h.timesPerDay ? n + 1 : h.timesPerDay - 1).toDouble());
    }
    final e = log[key];
    return setDay(h, day, e.done || e.mark == DayMark.slip ? DayEntry.none : const DayEntry(done: true));
  }

  Future<void> markHabitDone(Habit h, DateTime day) async {
    if (!isHabitDoneOn(h, day)) await toggleHabit(h, day);
  }

  /// Replaces the day's amount (or number of times). Zero clears the day.
  Future<void> setAmount(Habit h, DateTime day, double amount) {
    final v = roundAmount(amount);
    return setDay(h, day, v <= 0 ? DayEntry.none : DayEntry(done: amountCounts(h, v), amount: v));
  }

  Future<void> addAmount(Habit h, DateTime day, double amount) =>
      setAmount(h, day, amountOn(h, day) + amount);

  /// Marks a rest day or a relapse; null takes the mark off again. An amount
  /// already logged on a rest day stays.
  Future<void> setMark(Habit h, DateTime day, DayMark? mark) {
    final amount = mark == DayMark.slip ? null : entryOn(h, day).amount;
    return setDay(
      h,
      day,
      DayEntry(
        done: mark == null && amount != null && amountCounts(h, amount),
        amount: amount,
        mark: mark,
      ),
    );
  }

  // ---------------------------------------------------------------- categories

  HabitCategory? categoryOf(Habit h) {
    for (final c in categories) {
      if (c.id == h.categoryId) return c;
    }
    return null;
  }

  /// Categories that have a habit on the Habits tab.
  List<HabitCategory> get activeCategories =>
      categories.where((c) => habits.any((h) => !h.archived && h.categoryId == c.id)).toList();

  /// The category with this name, added when it is new.
  Future<HabitCategory> categoryNamed(String name, String icon) async {
    for (final c in categories) {
      if (c.name.toLowerCase() == name.toLowerCase()) return c;
    }
    final c = HabitCategory(name: name, icon: icon, sortOrder: categories.isEmpty ? 0 : categories.last.sortOrder + 1);
    c.id = await db.insert('category', c.toMap()..remove('id'));
    categories.add(c);
    notifyListeners();
    return c;
  }

  /// Archived habits included.
  List<Habit> habitsIn(HabitCategory c) => habits.where((h) => h.categoryId == c.id).toList();

  bool hasCategoryNamed(String name, {HabitCategory? except}) =>
      categories.any((c) => c != except && c.name.toLowerCase() == name.toLowerCase());

  /// False when another category has this name.
  Future<bool> renameCategory(HabitCategory c, String name) async {
    if (hasCategoryNamed(name, except: c)) return false;
    c.name = name;
    notifyListeners();
    await db.update('category', {'name': name}, where: 'id = ?', whereArgs: [c.id]);
    return true;
  }

  /// Its habits stay, without a category.
  Future<void> deleteCategory(HabitCategory c) async {
    for (final h in habitsIn(c)) {
      h.categoryId = null;
    }
    categories.remove(c);
    notifyListeners();
    await db.transaction((txn) async {
      await txn.update('habit', {'categoryId': null}, where: 'categoryId = ?', whereArgs: [c.id]);
      await txn.delete('category', where: 'id = ?', whereArgs: [c.id]);
    });
  }

  Future<void> reorderCategories(int oldIndex, int newIndex) async {
    categories.insert(newIndex, categories.removeAt(oldIndex));
    for (final (i, c) in categories.indexed) {
      c.sortOrder = i;
    }
    notifyListeners();
    await db.transaction((txn) async {
      for (final c in categories) {
        await txn.update('category', {'sortOrder': c.sortOrder}, where: 'id = ?', whereArgs: [c.id]);
      }
    });
  }

  // ---------------------------------------------------------------- tasks

  TaskItem? taskById(int? id) {
    for (final t in tasks) {
      if (t.id == id) return t;
    }
    return null;
  }

  /// Open tasks with a reminder that is still to come, soonest first.
  List<TaskItem> get tasksWithReminder {
    final now = DateTime.now();
    DateTime at(TaskItem t) => reminderAt(t.reminderDate, t.reminderTime!);
    return tasks.where((t) => !t.isDone && t.reminderTime != null && at(t).isAfter(now)).toList()
      ..sort((a, b) => at(a).compareTo(at(b)));
  }

  /// Habits, tasks and chore lists that will remind.
  int get reminderCount =>
      activeHabits.where((h) => h.reminderTime != null).length +
      tasksWithReminder.length +
      choreLists.where((l) => l.reminderTime != null).length;

  static int _compareToday(TaskItem a, TaskItem b) {
    final p = b.priority.index.compareTo(a.priority.index);
    if (p != 0) return p;
    final at = a.dueTime ?? 24 * 60;
    final bt = b.dueTime ?? 24 * 60;
    if (at != bt) return at.compareTo(bt);
    return a.createdAt.compareTo(b.createdAt);
  }

  /// Unfinished past-due tasks, oldest first.
  List<TaskItem> get overdueTasks {
    final today = todayKey();
    final list = tasks
        .where((t) => !t.isDone && t.dueDate != null && t.dueDate!.compareTo(today) < 0)
        .toList()
      ..sort((a, b) {
        final d = a.dueDate!.compareTo(b.dueDate!);
        return d != 0 ? d : _compareToday(a, b);
      });
    return list;
  }

  /// Open tasks due today or without a date, by priority then due time.
  List<TaskItem> get todayOpenTasks {
    final today = todayKey();
    return tasks.where((t) => !t.isDone && (t.dueDate == null || t.dueDate == today)).toList()
      ..sort(_compareToday);
  }

  /// Tasks finished today that belonged on today's list.
  List<TaskItem> get todayCompletedTasks {
    final today = todayKey();
    return tasks
        .where((t) =>
            t.isDone &&
            t.completedAt!.startsWith(today) &&
            (t.dueDate == null || t.dueDate!.compareTo(today) <= 0))
        .toList()
      ..sort((a, b) => a.completedAt!.compareTo(b.completedAt!));
  }

  List<TaskItem> get upcomingTasks {
    final today = todayKey();
    return tasks.where((t) => !t.isDone && t.dueDate != null && t.dueDate!.compareTo(today) > 0).toList()
      ..sort((a, b) {
        final d = a.dueDate!.compareTo(b.dueDate!);
        return d != 0 ? d : _compareToday(a, b);
      });
  }

  List<TaskItem> get completedTasks =>
      tasks.where((t) => t.isDone).toList()..sort((a, b) => b.completedAt!.compareTo(a.completedAt!));

  Future<TaskItem> saveTask(TaskItem t) async {
    if (t.id == null) {
      final map = t.toMap()..remove('id');
      t.id = await db.insert('task', map);
      tasks.add(t);
    } else {
      await db.update('task', t.toMap(), where: 'id = ?', whereArgs: [t.id]);
    }
    notifyListeners();
    _scheduleReminderSync();
    return t;
  }

  Future<void> setTaskDone(TaskItem t, bool done) async {
    t.completedAt = done ? DateTime.now().toIso8601String() : null;
    notifyListeners();
    await db.update('task', {'completedAt': t.completedAt}, where: 'id = ?', whereArgs: [t.id]);
    _scheduleReminderSync();
  }

  Future<void> deleteTask(TaskItem t) async {
    tasks.remove(t);
    _locksOfDeletedTask[t.id!] = await _dropLocks(LinkedType.task, t.id!);
    notifyListeners();
    await db.delete('task', where: 'id = ?', whereArgs: [t.id]);
    _scheduleReminderSync();
  }

  /// Re-inserts a deleted task with its original id (Undo).
  Future<void> restoreTask(TaskItem t) async {
    tasks.add(t);
    notifyListeners();
    await db.insert('task', t.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    for (final l in _locksOfDeletedTask.remove(t.id) ?? const <AppLock>[]) {
      await saveLock(l);
    }
    _scheduleReminderSync();
  }

  // ---------------------------------------------------------------- app locks

  AppLockState lockStateOf(AppLock l) => lockState(
        l,
        habit: lockHabit(l),
        log: logs[l.targetId],
        task: lockTask(l),
        now: DateTime.now(),
        weekStartDay: weekStartDay,
      );

  Habit? lockHabit(AppLock l) => l.targetType == LinkedType.habit ? habitById(l.targetId) : null;
  TaskItem? lockTask(AppLock l) => l.targetType == LinkedType.task ? taskById(l.targetId) : null;

  /// Locks that close apps, now or on another day.
  int get activeLockCount => appLocks
      .where((l) => !const {AppLockState.off, AppLockState.noTarget, AppLockState.finished}.contains(lockStateOf(l)))
      .length;

  /// Adds a lock, changes it, or puts a deleted one back (Undo).
  Future<AppLock> saveLock(AppLock l) async {
    if (l.id == null) {
      l.id = await db.insert('app_lock', l.toMap()..remove('id'));
      appLocks.add(l);
    } else {
      final i = appLocks.indexWhere((e) => e.id == l.id);
      i < 0 ? appLocks.add(l) : appLocks[i] = l;
      appLocks.sort((a, b) => a.id!.compareTo(b.id!));
      await db.insert('app_lock', l.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
    }
    notifyListeners();
    return l;
  }

  Future<void> deleteLock(AppLock l) async {
    appLocks.removeWhere((e) => e.id == l.id);
    notifyListeners();
    await db.delete('app_lock', where: 'id = ?', whereArgs: [l.id]);
  }

  /// For the Undo of a deleted to-do.
  final Map<int, List<AppLock>> _locksOfDeletedTask = {};

  Future<List<AppLock>> _dropLocks(LinkedType type, int id) async {
    final gone = appLocks.where((l) => l.targetType == type && l.targetId == id).toList();
    for (final l in gone) {
      await deleteLock(l);
    }
    return gone;
  }

  // ---------------------------------------------------------------- chores

  List<Chore> choresOf(ChoreList l) => chores.where((c) => c.listId == l.id).toList()
    ..sort((a, b) => a.sortOrder != b.sortOrder ? a.sortOrder.compareTo(b.sortOrder) : (a.id ?? 0).compareTo(b.id ?? 0));

  List<ChoreList> get choreListsToday {
    final wd = DateTime.now().weekday;
    return choreLists.where((l) => hasWeekday(l.weekdays, wd)).toList();
  }

  ChoreWeekSummary? lastWeekSummary(ChoreList l) {
    final key = dateKey(addDays(weekStartOf(DateTime.now(), weekStartDay), -7));
    for (final s in choreSummaries) {
      if (s.listId == l.id && s.weekStartDate == key) return s;
    }
    return null;
  }

  Future<ChoreList> saveChoreList(ChoreList l) async {
    if (l.id == null) {
      l.sortOrder = choreLists.length;
      final map = l.toMap()..remove('id');
      l.id = await db.insert('chore_list', map);
      choreLists.add(l);
    } else {
      await db.update('chore_list', l.toMap(), where: 'id = ?', whereArgs: [l.id]);
    }
    notifyListeners();
    _scheduleReminderSync();
    return l;
  }

  Future<void> deleteChoreList(ChoreList l) async {
    choreLists.remove(l);
    chores.removeWhere((c) => c.listId == l.id);
    choreSummaries.removeWhere((s) => s.listId == l.id);
    notifyListeners();
    await db.transaction((txn) async {
      await txn.delete('chore', where: 'listId = ?', whereArgs: [l.id]);
      await txn.delete('chore_week_summary', where: 'listId = ?', whereArgs: [l.id]);
      await txn.delete('chore_list', where: 'id = ?', whereArgs: [l.id]);
    });
    _scheduleReminderSync();
  }

  Future<Chore> addChore(ChoreList l, String title) async {
    final existing = choresOf(l);
    final c = Chore(
      listId: l.id!,
      title: title.trim(),
      sortOrder: existing.isEmpty ? 0 : existing.last.sortOrder + 1,
    );
    final map = c.toMap()..remove('id');
    c.id = await db.insert('chore', map);
    chores.add(c);
    notifyListeners();
    _scheduleReminderSync();
    return c;
  }

  Future<void> renameChore(Chore c, String title) async {
    c.title = title.trim();
    notifyListeners();
    await db.update('chore', {'title': c.title}, where: 'id = ?', whereArgs: [c.id]);
  }

  Future<void> deleteChore(Chore c) async {
    chores.remove(c);
    notifyListeners();
    await db.delete('chore', where: 'id = ?', whereArgs: [c.id]);
    _scheduleReminderSync();
  }

  Future<void> toggleChore(Chore c) async {
    c.doneThisWeek = !c.doneThisWeek;
    notifyListeners();
    await db.update('chore', {'doneThisWeek': c.doneThisWeek ? 1 : 0},
        where: 'id = ?', whereArgs: [c.id]);
    _scheduleReminderSync();
  }

  Future<void> reorderChores(ChoreList l, int oldIndex, int newIndex) async {
    final items = choresOf(l);
    final moved = items.removeAt(oldIndex);
    items.insert(newIndex, moved);
    for (var i = 0; i < items.length; i++) {
      items[i].sortOrder = i;
    }
    notifyListeners();
    final batch = db.batch();
    for (final c in items) {
      batch.update('chore', {'sortOrder': c.sortOrder}, where: 'id = ?', whereArgs: [c.id]);
    }
    await batch.commit(noResult: true);
  }

  // ---------------------------------------------------------------- focus

  int focusMinutesOn(DateTime day) {
    final key = dateKey(day);
    return focusSessions.where((s) => s.dateKeyValue == key).fold(0, (a, s) => a + s.durationMin);
  }

  /// Saves a finished session once (sessions are keyed by their start time).
  Future<void> logFocusSession(FocusSession s) async {
    if (focusSessions.any((e) => e.startedAt == s.startedAt)) return;
    final map = s.toMap()..remove('id');
    s.id = await db.insert('focus_session', map);
    focusSessions.add(s);
    notifyListeners();
    final h = s.linkedType == LinkedType.habit ? habitById(s.linkedId) : null;
    final amount = h != null && h.isMeasure ? focusAmount(s.durationMin, h.unit) : null;
    if (amount != null) await addAmount(h!, parseDateKey(s.dateKeyValue), amount);
  }

  // ---------------------------------------------------------------- today

  /// (done, total) across today's habits, tasks and chores. A rest day or a
  /// slip is an answer: it isn't done, but there is nothing left to do.
  (int, int) get todayProgress {
    final now = DateTime.now();
    var done = 0;
    var total = 0;
    for (final h in habitsDueToday) {
      if (entryOn(h, now).mark != null) continue;
      total++;
      if (isHabitDoneOn(h, now)) done++;
    }
    final open = overdueTasks.length + todayOpenTasks.length;
    final finished = todayCompletedTasks.length;
    total += open + finished;
    done += finished;
    for (final l in choreListsToday) {
      final items = choresOf(l);
      total += items.length;
      done += items.where((c) => c.doneThisWeek).length;
    }
    return (done, total);
  }

  bool get isEmpty => habits.isEmpty && tasks.isEmpty && choreLists.isEmpty;

  // ---------------------------------------------------------------- stats

  /// Habit completion % between [from] and [to]; null if nothing expected.
  double? habitCompletionPct(DateTime from, DateTime to) {
    var done = 0.0;
    var expected = 0.0;
    for (final h in activeHabits) {
      final (d, e) = habitCompletion(h, logFor(h), from, to);
      done += d;
      expected += e;
    }
    return expected == 0 ? null : done / expected;
  }

  /// Everything logged for a measurable habit from [from] to today.
  double amountSince(Habit h, DateTime from) {
    final key = dateKey(from);
    return roundAmount(logFor(h)
        .amounts
        .entries
        .where((e) => e.key.compareTo(key) >= 0)
        .fold(0, (sum, e) => sum + e.value));
  }

  double? choreCompletionThisWeek() {
    var done = 0;
    var total = 0;
    for (final l in choreLists) {
      final items = choresOf(l);
      total += items.length;
      done += items.where((c) => c.doneThisWeek).length;
    }
    return total == 0 ? null : done / total;
  }

  /// Chore completion for weeks that started this calendar month, including
  /// the current week.
  double? choreCompletionThisMonth() {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);
    final currentWeek = dateKey(weekStartOf(now, weekStartDay));
    var done = 0;
    var total = 0;
    for (final s in choreSummaries) {
      if (s.weekStartDate == currentWeek) continue;
      final d = parseDateKey(s.weekStartDate);
      if (!d.isBefore(monthStart) && choreLists.any((l) => l.id == s.listId)) {
        done += s.done;
        total += s.total;
      }
    }
    for (final l in choreLists) {
      final items = choresOf(l);
      total += items.length;
      done += items.where((c) => c.doneThisWeek).length;
    }
    return total == 0 ? null : done / total;
  }

  /// Number of things still open today (for the evening nudge).
  int get remainingToday {
    final (done, total) = todayProgress;
    return total - done;
  }

  // ---------------------------------------------------------------- backup

  Future<Map<String, Object?>> exportData() async {
    final data = <String, Object?>{};
    for (final t in AppDatabase.tables) {
      var rows = await db.query(t);
      if (t == 'meta') {
        rows = rows.where((r) => r['key'] != 'adsRemoved').toList();
      }
      data[t] = rows;
    }
    return {
      'app': 'habit_builder',
      'formatVersion': 1,
      'schemaVersion': AppDatabase.schemaVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'tables': data,
    };
  }

  /// Replaces all data with [json] (validated first). Throws FormatException.
  Future<void> importData(Map<String, Object?> json) async {
    if (json['app'] != 'habit_builder' || json['tables'] is! Map) {
      throw const FormatException('This file is not a Habit Builder backup.');
    }
    if ((json['schemaVersion'] as int? ?? 1) > AppDatabase.schemaVersion) {
      throw const FormatException(
          'This backup is from a newer version of Habit Builder. Update the app, then import it again.');
    }
    final tablesJson = (json['tables'] as Map).cast<String, Object?>();
    final keepAdsRemoved = _meta['adsRemoved'];
    final look = {'palette': paletteId, 'pureBlack': pureBlack ? '1' : '0', 'themeMode': themeMode.name};
    await db.transaction((txn) async {
      for (final t in AppDatabase.tables.reversed) {
        await txn.delete(t);
      }
      for (final t in AppDatabase.tables) {
        final rows = tablesJson[t];
        if (rows is! List) continue;
        for (final r in rows) {
          if (r is! Map) continue;
          final row = r.cast<String, Object?>();
          if (t == 'meta' && row['key'] == 'adsRemoved') continue;
          await txn.insert(t, row, conflictAlgorithm: ConflictAlgorithm.replace);
        }
      }
      if (keepAdsRemoved != null) {
        await txn.insert('meta', {'key': 'adsRemoved', 'value': keepAdsRemoved},
            conflictAlgorithm: ConflictAlgorithm.replace);
      }
      // A backup from before palettes has no look of its own: keep this one.
      for (final e in look.entries) {
        await txn.insert('meta', {'key': e.key, 'value': e.value},
            conflictAlgorithm: ConflictAlgorithm.ignore);
      }
    });
    await load();
  }
}
