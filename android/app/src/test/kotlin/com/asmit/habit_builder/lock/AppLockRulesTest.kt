package com.asmit.habit_builder.lock

import com.asmit.habit_builder.widget.Habit
import com.asmit.habit_builder.widget.HabitLog
import com.asmit.habit_builder.widget.Kind
import com.asmit.habit_builder.widget.Schedule
import com.asmit.habit_builder.widget.Task
import java.time.LocalDate
import java.time.LocalDateTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Same cases as test/app_lock_test.dart, so app and lock always agree. */
class AppLockRulesTest {
    private val today = LocalDate.of(2026, 12, 3) // Thursday
    private val daily = Habit(1, "Test", "check", 0, Schedule.DAILY, 0x7F, 3, null, LocalDate.of(2026, 11, 1))

    private fun holds(habit: Habit, log: HabitLog = HabitLog()) = habitHolds(habit, log, today, 1)

    private fun lock(start: Int) = AppLock(1, 1, null, setOf("a"), start)

    @Test
    fun aHabitHoldsUntilItIsDone() {
        assertTrue(holds(daily))
        assertFalse(holds(daily, HabitLog(setOf(today))))
        // Yesterday's tick opens nothing today.
        assertTrue(holds(daily, HabitLog(setOf(today.minusDays(1)))))
    }

    @Test
    fun daysOffAndRestDaysAreFree() {
        assertFalse(holds(daily.copy(schedule = Schedule.WEEKDAYS, weekdays = 0b0000111))) // Mon to Wed
        assertTrue(holds(daily.copy(schedule = Schedule.WEEKDAYS, weekdays = 0b0001000)))
        assertFalse(holds(daily, HabitLog(emptySet(), rest = setOf(today))))
    }

    @Test
    fun aFinishedWeekIsFree() {
        val twice = daily.copy(schedule = Schedule.TIMES_PER_WEEK, timesPerWeek = 2)
        assertTrue(holds(twice, HabitLog(setOf(today.minusDays(1)))))
        assertFalse(holds(twice, HabitLog(setOf(today.minusDays(1), today.minusDays(2)))))
    }

    @Test
    fun aHabitToQuitLocksNothing() = assertFalse(holds(daily.copy(kind = Kind.QUIT)))

    @Test
    fun aTaskHoldsFromItsDayOnUntilTicked() {
        val task = Task(1, "Papers", null, null, 1, false)
        assertTrue(taskHolds(task, today))
        assertTrue(taskHolds(task.copy(dueDate = today.minusDays(3)), today))
        assertFalse(taskHolds(task.copy(dueDate = today.plusDays(1)), today))
        assertFalse(taskHolds(task.copy(done = true), today))
    }

    @Test
    fun startsAtItsTimeAndLooksAgainAtMidnight() {
        val at = today.atTime(6, 59)
        assertFalse(hasStarted(lock(7 * 60), at))
        assertTrue(hasStarted(lock(7 * 60), at.plusMinutes(1)))
        assertTrue(hasStarted(lock(0), today.atStartOfDay()))

        val locks = listOf(lock(9 * 60), lock(7 * 60), lock(0))
        assertEquals(today.atTime(7, 0), nextChange(locks, at))
        assertEquals(today.atTime(9, 0), nextChange(locks, today.atTime(7, 0)))
        assertEquals(today.plusDays(1).atStartOfDay(), nextChange(locks, today.atTime(12, 0)))
        assertEquals(LocalDateTime.of(2026, 12, 4, 0, 0), nextChange(emptyList(), at))
    }

    // ------------------------------------------------------ apps on screen

    private fun open(name: String) = AppEvent(name, true)
    private fun leave(name: String) = AppEvent(name, false)

    @Test
    fun knowsTheAppInFrontUntilItIsLeft() {
        val apps = ForegroundApps()
        assertEquals(setOf("a"), apps.after(listOf(open("home"), leave("home"), open("a"))))
        // Nothing new: still in front.
        assertEquals(setOf("a"), apps.after(emptyList()))
        // The same events again, as they overlap, change nothing.
        assertEquals(setOf("a"), apps.after(listOf(open("a"))))
        assertEquals(setOf("home"), apps.after(listOf(leave("a"), open("home"))))
    }

    @Test
    fun aNewPageOfTheSameAppIsStillThatApp() {
        assertEquals(setOf("a"), ForegroundApps().after(listOf(open("a"), leave("a"), open("a"))))
    }

    @Test
    fun seesBothAppsOfASplitScreen() {
        assertEquals(setOf("a", "b"), ForegroundApps().after(listOf(open("a"), open("b"))))
    }

    @Test
    fun theFirstLookIgnoresAnAppThatNeverLeft() {
        // The phone was switched off with "a" open.
        val apps = ForegroundApps()
        assertEquals(setOf("home"), apps.first(listOf(open("a"), open("home"))))
        assertEquals(setOf("home"), apps.after(emptyList()))
        assertEquals(setOf("a"), ForegroundApps().first(listOf(open("home"), leave("home"), open("a"))))
        assertEquals(emptySet<String>(), ForegroundApps().first(listOf(open("a"), leave("a"))))
    }

    @Test
    fun aCrashedAppIsForgottenWhenAnotherOpens() {
        val apps = ForegroundApps()
        apps.after(listOf(open("a"))) // Crashes: Android never says it left.
        apps.after(listOf(open("home")))
        assertEquals(setOf("home"), apps.after(emptyList()))
    }

    // ------------------------------------------------------------- breaks

    @Test
    fun threeBreaksADay() {
        var breaks = Breaks(LocalDate.MIN, 0, emptyMap())
        assertEquals(3, breaks.left(today))
        for (left in listOf(2, 1, 0)) {
            breaks = breaks.take("a", today, 1_000)!!
            assertEquals(left, breaks.left(today))
        }
        assertNull(breaks.take("a", today, 1_000))
        assertEquals(3, breaks.left(today.plusDays(1)))
        assertEquals(2, breaks.take("a", today.plusDays(1), 1_000)!!.left(today.plusDays(1)))
    }

    @Test
    fun aBreakOpensOneAppForFiveMinutes() {
        val start = 1_000_000L
        val breaks = Breaks(today, 0, emptyMap()).take("a", today, start)!!
        assertTrue(breaks.isOpen("a", start))
        assertTrue(breaks.isOpen("a", start + 299_999))
        assertFalse(breaks.isOpen("a", start + 300_000))
        assertFalse(breaks.isOpen("b", start))
        // Setting the clock back must not open it for longer.
        assertFalse(breaks.isOpen("a", start - 60_000))
        // A second break leaves the first one running.
        assertTrue(breaks.take("b", today, start + 1)!!.isOpen("a", start + 2))
    }
}
