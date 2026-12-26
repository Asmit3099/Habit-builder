package com.asmit.habit_builder.widget

import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Same rules as test/logic_test.dart, so widgets and app always agree. */
class WidgetLogicTest {
    private val today = LocalDate.of(2026, 12, 3) // Thursday

    private fun habit(
        schedule: Schedule = Schedule.DAILY,
        weekdays: Int = 0x7F,
        times: Int = 3,
        created: LocalDate = LocalDate.of(2026, 11, 1),
    ) = Habit(1, "Test", "check", 0, schedule, weekdays, times, null, created)

    private fun measure(target: Double? = null, perWeek: Boolean = false) =
        habit(created = LocalDate.of(2026, 11, 23))
            .copy(kind = Kind.MEASURE, unit = "min", target = target, targetPerWeek = perWeek)

    private fun days(from: LocalDate, count: Int) = (0L until count).map { from.plusDays(it) }.toSet()

    private fun dec(day: Int) = LocalDate.of(2026, 12, day)
    private fun nov(day: Int) = LocalDate.of(2026, 11, day)

    private fun currentStreak(habit: Habit, done: Set<LocalDate>, today: LocalDate, weekStartDay: Int) =
        currentStreak(habit, HabitLog(done), today, weekStartDay)

    private fun isDueToday(habit: Habit, done: Set<LocalDate>, today: LocalDate, weekStartDay: Int) =
        isDueToday(habit, HabitLog(done), today, weekStartDay)

    private fun dayStatus(habit: Habit, done: Set<LocalDate>, day: LocalDate, today: LocalDate, weekStartDay: Int) =
        dayStatus(habit, HabitLog(done), day, today, weekStartDay)

    @Test
    fun weekStartsOnMondayOrSunday() {
        assertEquals(LocalDate.of(2026, 11, 30), weekStartOf(today, 1))
        assertEquals(LocalDate.of(2026, 11, 29), weekStartOf(today, 7))
        assertEquals(LocalDate.of(2026, 11, 30), weekStartOf(LocalDate.of(2026, 11, 30), 1))
    }

    @Test
    fun openTodayDoesNotBreakADailyStreak() {
        val done = days(LocalDate.of(2026, 11, 28), 5) // 28 Nov .. 2 Dec
        assertEquals(5, currentStreak(habit(), done, today, 1))
        assertEquals(6, currentStreak(habit(), done + today, today, 1))
    }

    @Test
    fun missedDayBreaksTheStreak() {
        val done = days(LocalDate.of(2026, 11, 20), 6) + days(LocalDate.of(2026, 12, 1), 2)
        assertEquals(2, currentStreak(habit(), done, today, 1))
    }

    @Test
    fun ticksBeforeTheHabitWasCreatedStillCount() {
        val done = days(LocalDate.of(2026, 11, 30), 3)
        assertEquals(3, currentStreak(habit(created = LocalDate.of(2026, 12, 2)), done, today, 1))
    }

    @Test
    fun daysOffNeverBreakAWeekdayStreak() {
        val monWedFri = 0b0010101
        val done = setOf(LocalDate.of(2026, 11, 27), LocalDate.of(2026, 11, 30), LocalDate.of(2026, 12, 2))
        val h = habit(Schedule.WEEKDAYS, weekdays = monWedFri)
        assertEquals(3, currentStreak(h, done, today, 1))
        assertFalse(isDueToday(h, done, today, 1))
        assertEquals(DayStatus.NOT_SCHEDULED, dayStatus(h, done, today, today, 1))
        assertEquals(3, weekTarget(h))
    }

    @Test
    fun timesPerWeekCountsWholeWeeks() {
        val h = habit(Schedule.TIMES_PER_WEEK, times = 2)
        val done = days(LocalDate.of(2026, 11, 16), 2) + days(LocalDate.of(2026, 11, 23), 2)
        assertEquals(2, currentStreak(h, done, today, 1))
        assertEquals(3, currentStreak(h, done + days(LocalDate.of(2026, 11, 30), 2), today, 1))
        assertTrue(isDueToday(h, done, today, 1))
        // Target reached on other days: off today's list, unless ticked today.
        assertFalse(isDueToday(h, days(LocalDate.of(2026, 11, 30), 2), today, 1))
        assertTrue(isDueToday(h, days(LocalDate.of(2026, 11, 30), 2) + today, today, 1))
    }

    @Test
    fun dayStatusForDailyHabits() {
        val h = habit()
        val done = setOf(today.minusDays(1))
        assertEquals(DayStatus.DONE, dayStatus(h, done, today.minusDays(1), today, 1))
        assertEquals(DayStatus.MISSED, dayStatus(h, done, today.minusDays(2), today, 1))
        assertEquals(DayStatus.PENDING, dayStatus(h, done, today, today, 1))
        assertEquals(DayStatus.FUTURE, dayStatus(h, done, today.plusDays(1), today, 1))
        assertEquals(DayStatus.NOT_SCHEDULED, dayStatus(h, done, LocalDate.of(2026, 10, 31), today, 1))
    }

    @Test
    fun aSlipTodayEndsTheStreakAtOnce() {
        val h = habit().copy(kind = Kind.QUIT)
        val done = days(nov(28), 5) // 28 Nov .. 2 Dec
        assertEquals(5, currentStreak(h, HabitLog(done), today, 1))
        val slipped = HabitLog(done, slips = setOf(today))
        assertEquals(0, currentStreak(h, slipped, today, 1))
        assertEquals(DayStatus.SLIP, dayStatus(h, slipped, today, today, 1))
        assertTrue(isDueToday(h, slipped, today, 1))
        assertEquals(2, currentStreak(h, HabitLog(done + today - dec(1), slips = setOf(dec(1))), today, 1))
    }

    @Test
    fun restDaysArePassedOver() {
        val h = habit(created = nov(28))
        val log = HabitLog(setOf(nov(28), nov(29), dec(2)), rest = setOf(nov(30), dec(1)))
        assertEquals(3, currentStreak(h, log, today, 1))
        assertEquals(DayStatus.REST, dayStatus(h, log, dec(1), today, 1))
    }

    @Test
    fun restDaysMakeAWeeklyGoalSmaller() {
        val h = habit(Schedule.TIMES_PER_WEEK, times = 3, created = nov(9))
        val log = HabitLog(
            done = days(nov(9), 3) + days(nov(24), 2),
            rest = days(nov(16), 7) + nov(23) + days(nov(26), 4),
        )
        assertEquals(2, currentStreak(h, log, today, 1))
        assertEquals(0, currentStreak(h, HabitLog(log.done), today, 1))
    }

    @Test
    fun severalTimesADayCountsWhenTheLastOneIsDone() {
        val h = habit().copy(target = 3.0)
        val log = HabitLog(setOf(dec(1), dec(2)), mapOf(dec(2) to 3.0, dec(3) to 2.0))
        assertEquals(DayStatus.PARTLY, dayStatus(h, log, today, today, 1))
        assertEquals(listOf(3, 2, 0), listOf(dec(1), dec(3), nov(30)).map { timesOn(h, log, it) })
        assertEquals(2, currentStreak(h, log, today, 1))
    }

    @Test
    fun aDailyAmountCountsFromTheGoalOn() {
        val h = measure(30.0)
        assertFalse(amountCounts(h, 29.9))
        assertTrue(amountCounts(h, 30.0))
        val log = HabitLog(setOf(dec(1)), mapOf(dec(1) to 45.0, dec(2) to 10.0))
        assertEquals(
            listOf(DayStatus.DONE, DayStatus.PARTLY, DayStatus.PENDING),
            (1..3).map { dayStatus(h, log, dec(it), today, 1) },
        )
        assertEquals(0, currentStreak(h, log, today, 1))
        assertTrue(amountCounts(measure(), 0.1))
        assertFalse(amountCounts(measure(), 0.0))
    }

    @Test
    fun aWeeklyAmountCountsWholeWeeksByTheirTotal() {
        val h = measure(60.0, perWeek = true)
        fun log(vararg amounts: Pair<LocalDate, Double>) = mapOf(*amounts).let { HabitLog(it.keys, it) }
        val met = log(nov(23) to 20.0, nov(27) to 40.0, dec(1) to 30.0)
        assertEquals(1, currentStreak(h, met, today, 1))
        assertEquals(30.0, weekAmount(met, today, 1), 0.0)
        assertTrue(isDueToday(h, met, today, 1))
        val both = log(nov(23) to 20.0, nov(27) to 40.0, dec(1) to 30.0, dec(2) to 30.0)
        assertEquals(2, currentStreak(h, both, today, 1))
        assertFalse(isDueToday(h, both, today, 1))
        val short = log(nov(23) to 20.0, dec(1) to 60.0)
        assertEquals(1, currentStreak(h, short, today, 1))
        assertEquals(DayStatus.MISSED, dayStatus(h, short, nov(25), today, 1))
        assertEquals(DayStatus.NOT_SCHEDULED, dayStatus(h, met, nov(25), today, 1))
    }

    @Test
    fun aTapNeverErasesAnAmount() {
        val h = measure(30.0)
        val log = HabitLog(amounts = mapOf(today to 20.0))
        // Plus asks how much; no tap changes an amount by itself.
        assertEquals(Tap.ASK, tapFor(h, log, today))
        for (tap in Tap.entries) assertNull(afterTap(h, log, today, tap))
        assertEquals(DayEntry(true, 35.0), withAmount(h, 35.0))
        assertEquals(DayEntry(false, 7.5), withAmount(h, 7.5))
        assertTrue(withAmount(measure(null), 0.0).isEmpty)
    }

    @Test
    fun tapsCountUpToTheGoalAndThenBackByOne() {
        val h = habit().copy(target = 2.0)
        fun log(n: Double) = HabitLog(if (n >= 2) setOf(today) else emptySet(), mapOf(today to n))
        assertEquals(DayEntry(false, 1.0), afterTap(h, HabitLog(), today, tapFor(h, HabitLog(), today)))
        assertEquals(DayEntry(true, 2.0), afterTap(h, log(1.0), today, tapFor(h, log(1.0), today)))
        assertEquals(DayEntry(false, 1.0), afterTap(h, log(2.0), today, tapFor(h, log(2.0), today)))
        // A quick extra tap at the goal changes nothing.
        assertEquals(DayEntry(true, 2.0), afterTap(h, log(2.0), today, Tap.ADD))
        assertTrue(afterTap(h, log(1.0), today, Tap.REMOVE)!!.isEmpty)
    }

    @Test
    fun aPlainTapTicksAndClears() {
        val h = habit().copy(kind = Kind.QUIT)
        assertEquals(Tap.DONE, tapFor(h, HabitLog(), today))
        assertEquals(Tap.DONE, tapFor(h, HabitLog(rest = setOf(today)), today))
        assertEquals(Tap.CLEAR, tapFor(h, HabitLog(setOf(today)), today))
        assertEquals(Tap.DONE, tapFor(h, HabitLog(slips = setOf(today)), today))
        assertEquals(DayEntry(true), afterTap(h, HabitLog(), today, Tap.DONE))
        assertTrue(afterTap(h, HabitLog(setOf(today)), today, Tap.CLEAR)!!.isEmpty)
        assertNull(afterTap(h, HabitLog(), today, Tap.ADD))
    }

    @Test
    fun aQuitHabitSurvivesOrRelapses() {
        val h = habit().copy(kind = Kind.QUIT)
        val survived = HabitLog(setOf(today))
        val relapsed = HabitLog(slips = setOf(today))
        assertEquals(Tap.SLIP, relapseTapFor(HabitLog(), today))
        assertEquals(Tap.SLIP, relapseTapFor(survived, today))
        assertEquals(Tap.CLEAR, relapseTapFor(relapsed, today))
        val entry = afterTap(h, survived, today, Tap.SLIP)!!
        assertEquals(DayEntry(done = false, slip = true), entry)
        assertTrue(!entry.isEmpty)
        // A day in the week goes round: survived, relapsed, empty.
        assertEquals(Tap.DONE, dayTapFor(h, HabitLog(), today))
        assertEquals(Tap.SLIP, dayTapFor(h, survived, today))
        assertEquals(Tap.CLEAR, dayTapFor(h, relapsed, today))
        // Only a quit habit can relapse.
        assertNull(afterTap(habit(), HabitLog(), today, Tap.SLIP))
    }

    @Test
    fun typedAmountsAreReadLikeInTheApp() {
        assertEquals(2.5, parseAmount("2.5")!!, 0.0)
        assertEquals(2.5, parseAmount(" 2,5")!!, 0.0)
        assertEquals(1000.0, parseAmount("1,000")!!, 0.0)
        for (bad in listOf("", "0", ".", "1.2.3", "99999999")) assertNull(parseAmount(bad))
    }

    @Test
    fun amountsAreWrittenLikeInTheApp() {
        assertEquals("30 min", formatAmount(30.0, "min"))
        assertEquals("1 page", formatAmount(1.0, "pages"))
        assertEquals("1,000 steps", formatAmount(1000.0, "steps"))
        assertEquals("2 laps", formatAmount(2.0, "laps"))
        assertEquals("0.3", formatNumber(roundAmount(0.1 + 0.2)))
        assertEquals(
            listOf("0", "0.5", "12.5", "45", "100", "1k", "1.2k", "1.3k", "12k"),
            listOf(0.0, 0.5, 12.5, 45.0, 100.4, 999.6, 1240.0, 1250.0, 12400.0).map(::compactAmount),
        )
        assertEquals(15.0, measure().quickAdd, 0.0)
        assertEquals(1.0, defaultStep("laps"), 0.0)
    }

    @Test
    fun onlyTheLastSevenDaysCanBeTicked() {
        assertTrue(canTickOn(today, today))
        assertTrue(canTickOn(today.minusDays(6), today))
        assertFalse(canTickOn(today.minusDays(7), today))
        assertFalse(canTickOn(today.plusDays(1), today))
    }

    @Test
    fun choreResetWritesSummariesForSkippedWeeks() {
        val monday = LocalDate.of(2026, 11, 30)
        assertNull(planChoreReset(monday, today, 1))
        assertEquals(ChoreReset(monday, emptyList(), false), planChoreReset(null, today, 1))
        assertEquals(
            ChoreReset(monday, listOf(monday.minusDays(7) to true), true),
            planChoreReset(monday.minusDays(7), today, 1),
        )
        assertEquals(
            ChoreReset(monday, listOf(monday.minusDays(21) to true, monday.minusDays(7) to false), true),
            planChoreReset(monday.minusDays(21), today, 1),
        )
    }
}
