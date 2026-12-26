import 'package:flutter_test/flutter_test.dart';
import 'package:habit_builder/logic/chore_reset.dart';
import 'package:habit_builder/logic/habit_log.dart';
import 'package:habit_builder/logic/streaks.dart';
import 'package:habit_builder/logic/units.dart';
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

HabitLog ticks(Set<String> done) => HabitLog(done: done);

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
      final s = computeStreak(h, ticks(done), today: today, weekStartDay: 1);
      expect(s.current, 5);
      expect(s.best, 5);
      final s2 = computeStreak(h, ticks({...done, '2026-12-03'}), today: today, weekStartDay: 1);
      expect(s2.current, 6);
    });

    test('a missed past day breaks the streak; best is kept', () {
      final h = habit();
      final done = {
        ...days(DateTime(2026, 11, 20), 6), // 20..25
        ...days(DateTime(2026, 12, 1), 2), // 1..2 Dec (26..30 missed)
      };
      final s = computeStreak(h, ticks(done), today: today, weekStartDay: 1);
      expect(s.current, 2);
      expect(s.best, 6);
    });

    test('unscheduled days do not break a weekday streak', () {
      // Mon/Wed/Fri only.
      final mask = (1 << 0) | (1 << 2) | (1 << 4);
      final h = habit(type: ScheduleType.weekdays, weekdays: mask);
      final done = {'2026-11-23', '2026-11-25', '2026-11-27', '2026-11-30', '2026-12-02'};
      final s = computeStreak(h, ticks(done), today: today, weekStartDay: 1);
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
      final s = computeStreak(h, ticks(done), today: today, weekStartDay: 1);
      expect(s.inWeeks, isTrue);
      expect(s.current, 3);
      expect(s.best, 3);
    });

    test('times-per-week habit leaves Today once the weekly target is met', () {
      final h = habit(type: ScheduleType.timesPerWeek, times: 2);
      expect(isDueToday(h, ticks({'2026-12-01'}), today, 1), isTrue);
      expect(isDueToday(h, ticks({'2026-12-01', '2026-12-02'}), today, 1), isFalse);
      expect(isDueToday(h, ticks({'2026-12-01', '2026-12-03'}), today, 1), isTrue); // done today stays
    });

    test('heatmap statuses', () {
      final mask = (1 << 0) | (1 << 2); // Mon, Wed
      final h = habit(type: ScheduleType.weekdays, weekdays: mask);
      final done = {'2026-11-30'};
      expect(dayStatus(h, ticks(done), DateTime(2026, 11, 30), today, 1), DayStatus.done);
      expect(dayStatus(h, ticks(done), DateTime(2026, 12, 2), today, 1), DayStatus.missed);
      expect(dayStatus(h, ticks(done), DateTime(2026, 12, 1), today, 1), DayStatus.notScheduled);
      expect(dayStatus(h, ticks(done), DateTime(2026, 12, 9), today, 1), DayStatus.future);
    });
  });

  // WidgetLogicTest.kt has the same cases.
  group('kinds of habits', () {
    final today = DateTime(2026, 12, 3, 10); // Thursday
    String key(int day) => dateKey(DateTime(2026, 12, day));
    Habit measure({double? target, TargetPeriod per = TargetPeriod.day}) => habit(created: '2026-11-23')
      ..type = HabitType.measure
      ..unit = 'min'
      ..target = target
      ..targetPeriod = per;
    StreakResult streak(Habit h, HabitLog log) => computeStreak(h, log, today: today, weekStartDay: 1);
    DayStatus status(Habit h, HabitLog log, int day) => dayStatus(h, log, DateTime(2026, 12, day), today, 1);

    test('a slip today ends the streak at once, an open today does not', () {
      final h = habit()..type = HabitType.quit;
      final done = days(DateTime(2026, 11, 28), 5); // 28 Nov .. 2 Dec
      expect(streak(h, HabitLog(done: done)).current, 5);
      final slipped = HabitLog(done: done, slips: {key(3)});
      expect((streak(h, slipped).current, streak(h, slipped).best), (0, 5));
      expect(status(h, slipped, 3), DayStatus.slip);
      expect(isDueToday(h, slipped, today, 1), isTrue);
      // The day after, a new run starts.
      expect(streak(h, HabitLog(done: {...done, key(3)}..remove(key(1)), slips: {key(1)})).current, 2);
    });

    test('an unmarked quit day does not count, like a missed day', () {
      final h = habit()..type = HabitType.quit;
      final log = HabitLog(done: {key(1), key(3)});
      expect(streak(h, log).current, 1);
      expect(status(h, log, 2), DayStatus.missed);
    });

    test('rest days are passed over', () {
      final h = habit(created: '2026-11-28');
      final log = HabitLog(done: {'2026-11-28', '2026-11-29', key(2)}, rest: {'2026-11-30', key(1)});
      expect((streak(h, log).current, streak(h, log).best), (3, 3));
      expect(status(h, log, 1), DayStatus.rest);
      // 28 Nov .. 3 Dec is six days, two of them rest.
      expect(habitCompletion(h, log, DateTime(2026, 11, 28), today), (3.0, 4.0));
    });

    test('rest days make a weekly goal smaller, and a week of them is passed over', () {
      final h = habit(type: ScheduleType.timesPerWeek, times: 3, created: '2026-11-09');
      final log = HabitLog(done: {
        '2026-11-09', '2026-11-10', '2026-11-11', // 3 of 3
        '2026-11-24', '2026-11-25', // 2, with 5 rest days
      }, rest: {
        ...days(DateTime(2026, 11, 16), 7),
        '2026-11-23',
        ...days(DateTime(2026, 11, 26), 4),
      });
      expect(streak(h, log).current, 2);
      expect(streak(h, HabitLog(done: log.done)).current, 0);
    });

    test('several times a day counts when the last one is done', () {
      final h = habit()..target = 3;
      expect((amountCounts(h, 2), amountCounts(h, 3)), (false, true));
      final log = HabitLog(done: {key(1), key(2)}, amounts: {key(2): 3, key(3): 2});
      expect(status(h, log, 3), DayStatus.partly);
      expect((timesOn(h, log, key(1)), timesOn(h, log, key(3)), timesOn(h, log, '2026-11-30')), (3, 2, 0));
      expect(streak(h, log).current, 2);
      expect(h.scheduleLabel(1), '3 times a day');
    });

    test('a daily amount counts from the goal on', () {
      final h = measure(target: 30);
      expect((amountCounts(h, 29.9), amountCounts(h, 30)), (false, true));
      final log = HabitLog(done: {key(1)}, amounts: {key(1): 45, key(2): 10});
      expect((status(h, log, 1), status(h, log, 2), status(h, log, 3)),
          (DayStatus.done, DayStatus.partly, DayStatus.pending));
      expect(streak(h, log).current, 0);
    });

    test('without a goal any amount counts', () {
      expect((amountCounts(measure(), 0.1), amountCounts(measure(), 0)), (true, false));
      expect(measure().scheduleLabel(1), 'Any amount, every day');
    });

    test('a weekly amount counts whole weeks by their total', () {
      final h = measure(target: 60, per: TargetPeriod.week);
      HabitLog log(Map<String, double> amounts) => HabitLog(done: amounts.keys.toSet(), amounts: amounts);
      final met = log({'2026-11-23': 20, '2026-11-27': 40, key(1): 30});
      expect((streak(h, met).current, streak(h, met).inWeeks), (1, true));
      expect(weekAmount(met, today, 1), 30);
      expect(isDueToday(h, met, today, 1), isTrue);
      final both = log({...met.amounts, key(2): 30});
      expect(streak(h, both).current, 2);
      expect(isDueToday(h, both, today, 1), isFalse);
      expect(isDueToday(h, log({...both.amounts, key(3): 1}), today, 1), isTrue);
      final short = log({'2026-11-23': 20, key(1): 60});
      expect(streak(h, short).current, 1);
      expect(dayStatus(h, short, DateTime(2026, 11, 25), today, 1), DayStatus.missed);
      expect(dayStatus(h, met, DateTime(2026, 11, 25), today, 1), DayStatus.notScheduled);
      final (d, e) = habitCompletion(h, short, DateTime(2026, 11, 23), DateTime(2026, 11, 29));
      expect(d / e, closeTo(20 / 60, 1e-9));
    });
  });

  group('amounts', () {
    test('are written the way people say them', () {
      expect(formatAmount(30, 'min'), '30 min');
      expect(formatAmount(1, 'pages'), '1 page');
      expect(formatAmount(1000, 'steps'), '1,000 steps');
      expect(formatAmount(0.1 + 0.2, 'km'), '0.3 km');
      expect(formatAmount(2, 'laps'), '2 laps');
      expect(formatAmount(250, moneyUnit), '${currencySign}250');
    });

    test('stay short in a day circle', () {
      expect([0.5, 12.5, 45.0, 100.4, 999.6, 1240.0, 12400.0].map(compactAmount),
          ['0.5', '12.5', '45', '100', '1k', '1.2k', '12k']);
    });

    test('can be typed with a comma or a point', () {
      expect(['2.5', '2,5', ' 30 ', '1,000', '12,500.5'].map(parseAmount), [2.5, 2.5, 30, 1000, 12500.5]);
      expect(['', '0', '-3', 'abc', '1.2.3', 'NaN', '1e400'].map(parseAmount), everyElement(isNull));
      expect(parseAmount(editableAmount(12345.678)), 12345.678);
    });

    test('focus minutes turn into the unit of the habit', () {
      expect([for (final u in ['min', 'hr', 'sec', 'pages', null]) focusAmount(25, u)], [25, 0.417, 1500, null, null]);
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
