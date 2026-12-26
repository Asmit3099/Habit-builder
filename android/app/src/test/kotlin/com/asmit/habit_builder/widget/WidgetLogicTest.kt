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

    private fun days(from: LocalDate, count: Int) = (0L until count).map { from.plusDays(it) }.toSet()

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
