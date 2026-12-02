import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/logic/chore_reset.dart';
import 'package:habit_builder/logic/streaks.dart';
import 'package:habit_builder/models/models.dart';
import 'package:habit_builder/services/timer_state.dart';
import 'package:habit_builder/utils/dates.dart';

Habit habit({
  ScheduleType type = ScheduleType.daily,
  int weekdays = everyDayMask,
  int times = 3,
  String created = '2026-11-01',
}) =>
    Habit(
      id: 1,
      name: 'Test',
      icon: 'check',
      color: 0,
      scheduleType: type,
      weekdays: weekdays,
      timesPerWeek: times,
      createdAt: created,
    );

Set<String> days(DateTime from, int count) =>
    {for (var i = 0; i < count; i++) dateKey(addDays(from, i))};

void main() {
  group('dates', () {
    test('weekStartOf with Monday and Sunday starts', () {
      final thu = DateTime(2026, 12, 3); // Thursday
      expect(dateKey(weekStartOf(thu, DateTime.monday)), '2026-11-30');
      expect(dateKey(weekStartOf(thu, DateTime.sunday)), '2026-11-29');
      final mon = DateTime(2026, 11, 30, 23, 59);
      expect(dateKey(weekStartOf(mon, DateTime.monday)), '2026-11-30');
    });
  });

  group('streaks', () {
    final today = DateTime(2026, 12, 3, 10);

    test('daily streak counts back from today; open today does not break it', () {
      final h = habit();
      final done = days(DateTime(2026, 11, 28), 5); // 28 Nov .. 2 Dec
      final s = computeStreak(h, done, today: today, weekStartDay: 1);
      expect(s.current, 5);
      expect(s.best, 5);
      final s2 = computeStreak(h, {...done, '2026-12-03'}, today: today, weekStartDay: 1);
      expect(s2.current, 6);
    });

    test('a missed past day breaks the streak; best is kept', () {
      final h = habit();
      final done = {
        ...days(DateTime(2026, 11, 20), 6), // 20..25
        ...days(DateTime(2026, 12, 1), 2), // 1..2 Dec (26..30 missed)
      };
      final s = computeStreak(h, done, today: today, weekStartDay: 1);
      expect(s.current, 2);
      expect(s.best, 6);
    });

    test('unscheduled days do not break a weekday streak', () {
      // Mon/Wed/Fri only.
      final mask = (1 << 0) | (1 << 2) | (1 << 4);
      final h = habit(type: ScheduleType.weekdays, weekdays: mask);
      final done = {'2026-11-23', '2026-11-25', '2026-11-27', '2026-11-30', '2026-12-02'};
      final s = computeStreak(h, done, today: today, weekStartDay: 1);
      expect(s.current, 5);
      expect(s.best, 5);
    });

    test('times-per-week streak counts weeks that met the target', () {
      final h = habit(type: ScheduleType.timesPerWeek, times: 2);
      final done = {
        '2026-11-09', '2026-11-10', // week of 9 Nov: 2
        '2026-11-17', '2026-11-19', // week of 16 Nov: 2
        '2026-11-24', '2026-11-28', // week of 23 Nov: 2
        '2026-12-01', // this week: 1 so far (in progress)
      };
      final s = computeStreak(h, done, today: today, weekStartDay: 1);
      expect(s.inWeeks, isTrue);
      expect(s.current, 3);
      expect(s.best, 3);
    });

    test('times-per-week habit leaves Today once the weekly target is met', () {
      final h = habit(type: ScheduleType.timesPerWeek, times: 2);
      expect(isDueToday(h, {'2026-12-01'}, today, 1), isTrue);
      expect(isDueToday(h, {'2026-12-01', '2026-12-02'}, today, 1), isFalse);
      expect(isDueToday(h, {'2026-12-01', '2026-12-03'}, today, 1), isTrue); // done today stays
    });

    test('heatmap statuses', () {
      final mask = (1 << 0) | (1 << 2); // Mon, Wed
      final h = habit(type: ScheduleType.weekdays, weekdays: mask);
      final done = {'2026-11-30'};
      expect(dayStatus(h, done, DateTime(2026, 11, 30), today, 1), DayStatus.done);
      expect(dayStatus(h, done, DateTime(2026, 12, 2), today, 1), DayStatus.missed);
      expect(dayStatus(h, done, DateTime(2026, 12, 1), today, 1), DayStatus.notScheduled);
      expect(dayStatus(h, done, DateTime(2026, 12, 9), today, 1), DayStatus.future);
    });
  });

  group('weekly chore reset', () {
    final lists = [ChoreList(id: 1, name: 'Weekend'), ChoreList(id: 2, name: 'Empty')];
    List<Chore> chores() => [
          Chore(id: 1, listId: 1, title: 'Laundry', doneThisWeek: true),
          Chore(id: 2, listId: 1, title: 'Dusting', doneThisWeek: true),
          Chore(id: 3, listId: 1, title: 'Groceries'),
        ];

    test('no change within the same week', () {
      final plan = planChoreReset(
        lastResetWeek: '2026-11-30',
        now: DateTime(2026, 12, 6, 23, 59),
        weekStartDay: 1,
        lists: lists,
        chores: chores(),
      );
      expect(plan, isNull);
    });

    test('first run only records the current week', () {
      final plan = planChoreReset(
        lastResetWeek: null,
        now: DateTime(2026, 12, 3),
        weekStartDay: 1,
        lists: lists,
        chores: chores(),
      )!;
      expect(plan.newWeekKey, '2026-11-30');
      expect(plan.clearFlags, isFalse);
      expect(plan.summaries, isEmpty);
    });

    test('resets at 00:00 on the week-start day and saves last week score', () {
      final plan = planChoreReset(
        lastResetWeek: '2026-11-30',
        now: DateTime(2026, 12, 7, 0, 0, 1),
        weekStartDay: 1,
        lists: lists,
        chores: chores(),
      )!;
      expect(plan.newWeekKey, '2026-12-07');
      expect(plan.clearFlags, isTrue);
      expect(plan.summaries, hasLength(1)); // empty list gets no summary
      final s = plan.summaries.single;
      expect((s.listId, s.weekStartDate, s.done, s.total), (1, '2026-11-30', 2, 3));
    });

    test('works after several skipped weeks: last week shows 0 done', () {
      final plan = planChoreReset(
        lastResetWeek: '2026-11-02',
        now: DateTime(2026, 12, 3),
        weekStartDay: 1,
        lists: lists,
        chores: chores(),
      )!;
      expect(plan.newWeekKey, '2026-11-30');
      expect(plan.clearFlags, isTrue);
      final byWeek = {for (final s in plan.summaries) s.weekStartDate: s};
      expect(byWeek['2026-11-02']!.done, 2); // ticks belonged to that week
      expect(byWeek['2026-11-23']!.done, 0); // last week: nothing done
      expect(byWeek['2026-11-23']!.total, 3);
    });

    test('Sunday week start', () {
      final plan = planChoreReset(
        lastResetWeek: '2026-11-29',
        now: DateTime(2026, 12, 6, 0, 0, 1), // Sunday
        weekStartDay: DateTime.sunday,
        lists: lists,
        chores: chores(),
      )!;
      expect(plan.newWeekKey, '2026-12-06');
      expect(plan.summaries.single.weekStartDate, '2026-11-29');
    });
  });

  group('timer state', () {
    test('countdown pause/resume keeps remaining time', () {
      final s = TimerState(mode: TimerMode.countdown, durationSec: 60);
      s.start(0);
      expect(s.remainingSec(10000), 50);
      s.pause(10000);
      expect(s.remainingSec(99999), 50);
      s.resume(100000);
      expect(s.remainingSec(110000), 40);
      expect(s.isComplete(150000), isTrue);
    });

    test('survives encode/decode', () {
      final s = TimerState(mode: TimerMode.pomodoro, durationSec: 1500, linkedType: LinkedType.task, linkedId: 7)
        ..start(1000);
      final d = TimerState.decode(s.encode())!;
      expect(d.status, TimerStatus.running);
      expect(d.linkedId, 7);
      expect(d.remainingSec(61000), 1440);
    });
  });
}
