import '../logic/units.dart';
import '../utils/dates.dart';

enum ScheduleType { daily, weekdays, timesPerWeek }

/// Build: something to do. Quit: something to stay away from, one day at a
/// time. Measure: an amount with a unit.
enum HabitType { build, quit, measure }

enum TargetPeriod { day, week }

class Habit {
  Habit({
    this.id,
    required this.name,
    required this.icon,
    required this.color,
    this.type = HabitType.build,
    this.unit,
    this.target,
    this.targetPeriod = TargetPeriod.day,
    this.step,
    this.categoryId,
    this.scheduleType = ScheduleType.daily,
    this.weekdays = everyDayMask,
    this.timesPerWeek = 3,
    this.reminderTime,
    this.alarm = false,
    this.archived = false,
    required this.createdAt,
    this.sortOrder = 0,
  });

  int? id;
  String name;
  String icon;
  int color;
  HabitType type;

  /// Measure only: an id from `habitUnits`, or the user's own word.
  String? unit;

  /// Measure: the amount to reach, null to accept any amount.
  /// Build: times a day, null for once.
  double? target;

  /// Measure only.
  TargetPeriod targetPeriod;

  /// Measure only: the first amount on offer. Null for the unit's own default.
  double? step;
  int? categoryId;
  ScheduleType scheduleType;
  int weekdays;
  int timesPerWeek;
  int? reminderTime;

  /// The reminder rings until it is stopped, instead of a notification.
  bool alarm;
  bool archived;
  String createdAt;
  int sortOrder;

  bool get rings => alarm && reminderTime != null;
  bool get isQuit => type == HabitType.quit;
  bool get isMeasure => type == HabitType.measure;

  int get timesPerDay => type == HabitType.build ? (target ?? 1).round().clamp(1, 99) : 1;

  /// Done several times a day: each tap adds one.
  bool get isCounted => timesPerDay > 1;

  /// The first amount on offer when adding to a measurable habit.
  double get quickAdd => step ?? defaultStep(unit);

  /// An amount to reach over the week, on any days.
  bool get hasWeeklyAmount => isMeasure && target != null && targetPeriod == TargetPeriod.week;

  /// The streak counts whole weeks instead of days.
  bool get countsWeeks => hasWeeklyAmount || scheduleType == ScheduleType.timesPerWeek;

  bool isScheduledOn(DateTime day) {
    switch (scheduleType) {
      case ScheduleType.daily:
      case ScheduleType.timesPerWeek:
        return true;
      case ScheduleType.weekdays:
        return hasWeekday(weekdays, day.weekday);
    }
  }

  /// The goal in a few words, such as "Every day" or "30 min a day".
  String scheduleLabel(int weekStartDay) {
    if (isMeasure) {
      if (target == null) return 'Any amount, every day';
      return '${formatAmount(target!, unit)} ${hasWeeklyAmount ? 'a week' : 'a day'}';
    }
    if (isQuit) return 'Stay away, every day';
    if (isCounted) return '$timesPerDay times a day';
    switch (scheduleType) {
      case ScheduleType.daily:
        return 'Every day';
      case ScheduleType.weekdays:
        return weekdaysLabel(weekdays, weekStartDay);
      case ScheduleType.timesPerWeek:
        return '$timesPerWeek× per week';
    }
  }

  Habit copy() => Habit.fromMap(toMap());

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'icon': icon,
        'colour': color,
        'type': type.name,
        'unit': unit,
        'target': target,
        'targetPeriod': targetPeriod.name,
        'step': step,
        'categoryId': categoryId,
        'scheduleType': scheduleType.name,
        'weekdays': weekdays,
        'timesPerWeek': timesPerWeek,
        'reminderTime': reminderTime,
        'alarm': alarm ? 1 : 0,
        'archived': archived ? 1 : 0,
        'createdAt': createdAt,
        'sortOrder': sortOrder,
      };

  factory Habit.fromMap(Map<String, Object?> m) => Habit(
        id: m['id'] as int?,
        name: m['name'] as String,
        icon: m['icon'] as String,
        color: m['colour'] as int,
        type: HabitType.values.asNameMap()[m['type']] ?? HabitType.build,
        unit: m['unit'] as String?,
        target: (m['target'] as num?)?.toDouble(),
        targetPeriod: TargetPeriod.values.asNameMap()[m['targetPeriod']] ?? TargetPeriod.day,
        step: (m['step'] as num?)?.toDouble(),
        categoryId: m['categoryId'] as int?,
        scheduleType: ScheduleType.values.firstWhere(
          (e) => e.name == m['scheduleType'],
          orElse: () => ScheduleType.daily,
        ),
        weekdays: (m['weekdays'] as int?) ?? everyDayMask,
        timesPerWeek: (m['timesPerWeek'] as int?) ?? 3,
        reminderTime: m['reminderTime'] as int?,
        alarm: m['alarm'] == 1,
        archived: (m['archived'] as int? ?? 0) == 1,
        createdAt: m['createdAt'] as String,
        sortOrder: (m['sortOrder'] as int?) ?? 0,
      );
}

class HabitCategory {
  HabitCategory({this.id, required this.name, required this.icon, this.sortOrder = 0});

  int? id;
  String name;
  String icon;
  int sortOrder;

  Map<String, Object?> toMap() => {'id': id, 'name': name, 'icon': icon, 'sortOrder': sortOrder};

  factory HabitCategory.fromMap(Map<String, Object?> m) => HabitCategory(
        id: m['id'] as int?,
        name: m['name'] as String,
        icon: m['icon'] as String,
        sortOrder: (m['sortOrder'] as int?) ?? 0,
      );
}

/// 0 = low, 1 = medium, 2 = high.
enum Priority { low, medium, high }

class TaskItem {
  TaskItem({
    this.id,
    required this.title,
    this.dueDate,
    this.dueTime,
    this.priority = Priority.medium,
    this.reminderTime,
    this.alarm = false,
    this.completedAt,
    required this.createdAt,
  });

  int? id;
  String title;
  String? dueDate;
  int? dueTime;
  Priority priority;
  int? reminderTime;

  /// The reminder rings until it is stopped, instead of a notification.
  bool alarm;
  String? completedAt; // ISO-8601 local timestamp
  String createdAt;

  bool get isDone => completedAt != null;
  bool get rings => alarm && reminderTime != null;

  /// Day the reminder fires on: the due date, or the creation day.
  String get reminderDate => dueDate ?? createdAt.substring(0, 10);

  Map<String, Object?> toMap() => {
        'id': id,
        'title': title,
        'dueDate': dueDate,
        'dueTime': dueTime,
        'priority': priority.index,
        'reminderTime': reminderTime,
        'alarm': alarm ? 1 : 0,
        'completedAt': completedAt,
        'createdAt': createdAt,
      };

  factory TaskItem.fromMap(Map<String, Object?> m) => TaskItem(
        id: m['id'] as int?,
        title: m['title'] as String,
        dueDate: m['dueDate'] as String?,
        dueTime: m['dueTime'] as int?,
        priority: Priority.values[((m['priority'] as int?) ?? 1).clamp(0, 2)],
        reminderTime: m['reminderTime'] as int?,
        alarm: m['alarm'] == 1,
        completedAt: m['completedAt'] as String?,
        createdAt: m['createdAt'] as String,
      );
}

class ChoreList {
  ChoreList({
    this.id,
    required this.name,
    this.weekdays = weekendMask,
    this.reminderTime = 600,
    this.sortOrder = 0,
  });

  int? id;
  String name;
  int weekdays;
  int? reminderTime;
  int sortOrder;

  Map<String, Object?> toMap() => {
        'id': id,
        'name': name,
        'weekdays': weekdays,
        'reminderTime': reminderTime,
        'sortOrder': sortOrder,
      };

  factory ChoreList.fromMap(Map<String, Object?> m) => ChoreList(
        id: m['id'] as int?,
        name: m['name'] as String,
        weekdays: (m['weekdays'] as int?) ?? weekendMask,
        reminderTime: m['reminderTime'] as int?,
        sortOrder: (m['sortOrder'] as int?) ?? 0,
      );
}

class Chore {
  Chore({
    this.id,
    required this.listId,
    required this.title,
    this.sortOrder = 0,
    this.doneThisWeek = false,
  });

  int? id;
  int listId;
  String title;
  int sortOrder;
  bool doneThisWeek;

  Map<String, Object?> toMap() => {
        'id': id,
        'listId': listId,
        'title': title,
        'sortOrder': sortOrder,
        'doneThisWeek': doneThisWeek ? 1 : 0,
      };

  factory Chore.fromMap(Map<String, Object?> m) => Chore(
        id: m['id'] as int?,
        listId: m['listId'] as int,
        title: m['title'] as String,
        sortOrder: (m['sortOrder'] as int?) ?? 0,
        doneThisWeek: (m['doneThisWeek'] as int? ?? 0) == 1,
      );
}

class ChoreWeekSummary {
  ChoreWeekSummary({
    required this.listId,
    required this.weekStartDate,
    required this.done,
    required this.total,
  });

  int listId;
  String weekStartDate;
  int done;
  int total;

  Map<String, Object?> toMap() => {
        'listId': listId,
        'weekStartDate': weekStartDate,
        'done': done,
        'total': total,
      };

  factory ChoreWeekSummary.fromMap(Map<String, Object?> m) => ChoreWeekSummary(
        listId: m['listId'] as int,
        weekStartDate: m['weekStartDate'] as String,
        done: m['done'] as int,
        total: m['total'] as int,
      );
}

enum TimerMode { pomodoro, countdown, stopwatch }

enum LinkedType { none, habit, task }

/// Keeps [packages] closed until a habit is done for the day, or a to-do for good.
class AppLock {
  AppLock({
    this.id,
    required this.targetType,
    required this.targetId,
    required this.packages,
    this.startTime = 0,
    this.enabled = true,
  });

  int? id;
  LinkedType targetType;
  int targetId;

  /// Android package names, such as com.instagram.android.
  List<String> packages;

  /// Minutes after midnight. 0 locks from the start of the day.
  int startTime;
  bool enabled;

  AppLock copy() => AppLock.fromMap(toMap());

  Map<String, Object?> toMap() => {
        'id': id,
        'targetType': targetType.name,
        'targetId': targetId,
        'packages': packages.join('\n'),
        'startTime': startTime,
        'enabled': enabled ? 1 : 0,
      };

  factory AppLock.fromMap(Map<String, Object?> m) => AppLock(
        id: m['id'] as int?,
        targetType: m['targetType'] == 'task' ? LinkedType.task : LinkedType.habit,
        targetId: m['targetId'] as int,
        packages: (m['packages'] as String).split('\n').where((p) => p.isNotEmpty).toList(),
        startTime: (m['startTime'] as int?) ?? 0,
        enabled: m['enabled'] != 0,
      );
}

class FocusSession {
  FocusSession({
    this.id,
    required this.mode,
    required this.startedAt,
    required this.durationMin,
    this.linkedType = LinkedType.none,
    this.linkedId,
  });

  int? id;
  TimerMode mode;
  String startedAt; // ISO-8601 local timestamp
  int durationMin;
  LinkedType linkedType;
  int? linkedId;

  String get dateKeyValue => startedAt.substring(0, 10);

  Map<String, Object?> toMap() => {
        'id': id,
        'mode': mode.name,
        'startedAt': startedAt,
        'durationMin': durationMin,
        'linkedType': linkedType.name,
        'linkedId': linkedId,
      };

  factory FocusSession.fromMap(Map<String, Object?> m) => FocusSession(
        id: m['id'] as int?,
        mode: TimerMode.values.firstWhere(
          (e) => e.name == m['mode'],
          orElse: () => TimerMode.countdown,
        ),
        startedAt: m['startedAt'] as String,
        durationMin: m['durationMin'] as int,
        linkedType: LinkedType.values.firstWhere(
          (e) => e.name == m['linkedType'],
          orElse: () => LinkedType.none,
        ),
        linkedId: m['linkedId'] as int?,
      );
}
