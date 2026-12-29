package com.asmit.habit_builder.alarm

import com.asmit.habit_builder.widget.Habit
import com.asmit.habit_builder.widget.HabitLog
import com.asmit.habit_builder.widget.Kind
import com.asmit.habit_builder.widget.Schedule
import com.asmit.habit_builder.widget.Task
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class AlarmRulesTest {
    private val zone = ZoneId.of("Asia/Kolkata")
    private val today = LocalDate.of(2026, 12, 3) // Thursday
    private val seven = today.atTime(7, 0)
    private val eight = today.atTime(8, 0)
    private val daily = Habit(
        1, "Run", "run", 0, Schedule.DAILY, 0x7F, 3, 8 * 60, LocalDate.of(2026, 11, 1), alarm = true,
    )
    private val task = Task(1, "Papers", null, null, 1, false, reminderTime = 8 * 60, alarm = true, createdOn = today)

    private fun next(habit: Habit, after: LocalDateTime = seven, log: HabitLog = HabitLog()) =
        nextAlarm(habit, log, after, 1)

    private fun ms(at: LocalDateTime) = at.atZone(zone).toInstant().toEpochMilli()

    // ------------------------------------------------------ when it rings

    @Test
    fun aHabitRingsAtItsTime() {
        assertEquals(eight, next(daily))
        assertEquals(eight.plusDays(1), next(daily, after = eight))
    }

    @Test
    fun onlyWithTheAlarmOnAndATime() {
        assertNull(next(daily.copy(alarm = false)))
        assertNull(next(daily.copy(reminderTime = null)))
        assertNull(nextAlarm(task.copy(alarm = false), seven))
        assertNull(nextAlarm(task.copy(reminderTime = null), seven))
    }

    @Test
    fun whatIsAnsweredStaysQuietToday() {
        val tomorrow = eight.plusDays(1)
        assertEquals(tomorrow, next(daily, log = HabitLog(setOf(today))))
        assertEquals(tomorrow, next(daily, log = HabitLog(rest = setOf(today))))
        assertEquals(tomorrow, next(daily.copy(kind = Kind.QUIT), log = HabitLog(slips = setOf(today))))
        // A habit to quit asks whether you survived the day.
        assertEquals(eight, next(daily.copy(kind = Kind.QUIT)))
    }

    @Test
    fun daysOffStayQuiet() {
        val mondays = daily.copy(schedule = Schedule.WEEKDAYS, weekdays = 0b0000001)
        assertEquals(LocalDate.of(2026, 12, 7).atTime(8, 0), next(mondays))
    }

    @Test
    fun aFinishedWeekStaysQuietUntilTheNext() {
        val twice = daily.copy(schedule = Schedule.TIMES_PER_WEEK, timesPerWeek = 2)
        assertEquals(eight, next(twice, log = HabitLog(setOf(today.minusDays(1)))))
        val done = HabitLog(setOf(today.minusDays(1), today.minusDays(2)))
        assertEquals(LocalDate.of(2026, 12, 7).atTime(8, 0), next(twice, log = done))
    }

    @Test
    fun aTaskRingsOnceOnItsDay() {
        assertEquals(eight, nextAlarm(task, seven))
        assertNull(nextAlarm(task, eight))
        assertEquals(eight.plusDays(4), nextAlarm(task.copy(dueDate = today.plusDays(4)), seven))
        assertNull(nextAlarm(task.copy(dueDate = today.minusDays(1)), seven))
        assertNull(nextAlarm(task.copy(done = true), seven))
    }

    // ----------------------------------------------------------- the plan

    private fun item(habit: Habit = daily, log: HabitLog = HabitLog(), day: LocalDate = today) =
        AlarmItem("habit/${habit.id}", habit.name, true, isOpenOn(habit, log, day, 1)) { nextAlarm(habit, log, it, 1) }

    private fun plan(
        now: LocalDateTime,
        planned: LocalDateTime? = null,
        items: List<AlarmItem> = listOf(item()),
        snoozed: Map<String, LocalDateTime> = emptyMap(),
    ) = planAlarms(items, snoozed.mapValues { ms(it.value) }, planned?.let(::ms) ?: 0, ms(now), zone)

    private fun List<AlarmItem>.keys() = map { it.key }

    @Test
    fun setsTheFirstOfAllAlarms() {
        val late = item(daily.copy(id = 2, reminderTime = 20 * 60))
        val plan = plan(seven, items = listOf(late, item()))
        assertEquals(ms(eight), plan.next)
        assertTrue(plan.ring.isEmpty() && plan.missed.isEmpty())
        assertNull(plan(seven, items = emptyList()).next)
    }

    @Test
    fun ringsWhatIsDueAndSetsTheNextDay() {
        val now = eight.plusSeconds(1)
        val plan = plan(now, planned = eight)
        assertEquals(listOf("habit/1"), plan.ring.keys())
        assertEquals(ms(eight.plusDays(1)), plan.next)
        // The next look, a moment later, must not ring again.
        assertTrue(plan(now.plusSeconds(5), planned = eight.plusDays(1)).ring.isEmpty())
    }

    @Test
    fun everythingAtTheSameTimeRingsTogether() {
        val other = AlarmItem("task/1", "Papers", true, true) { nextAlarm(task, it) }
        assertEquals(listOf("habit/1", "task/1"), plan(eight, planned = eight, items = listOf(item(), other)).ring.keys())
    }

    @Test
    fun doneBeforeItsTimeDoesNotRing() {
        val plan = plan(eight, planned = eight, items = listOf(item(log = HabitLog(setOf(today)))))
        assertTrue(plan.ring.isEmpty() && plan.missed.isEmpty())
        assertEquals(ms(eight.plusDays(1)), plan.next)
    }

    @Test
    fun anAlarmSetForEarlierTodayDoesNotRing() {
        // Nothing was planned, or something later.
        assertTrue(plan(eight.plusHours(1)).ring.isEmpty())
        assertTrue(plan(eight.plusHours(1), planned = eight.plusHours(2)).ring.isEmpty())
    }

    @Test
    fun aPhoneThatWasOffSaysWhatItMissed() {
        val plan = plan(eight.plusHours(3), planned = eight)
        assertTrue(plan.ring.isEmpty())
        assertEquals(listOf("habit/1"), plan.missed.keys())
        assertEquals(ms(eight.plusDays(1)), plan.next)
    }

    @Test
    fun snoozedRingsAgain() {
        val again = eight.plusMinutes(10)
        val waiting = plan(eight.plusMinutes(1), planned = eight.plusDays(1), snoozed = mapOf("habit/1" to again))
        assertTrue(waiting.ring.isEmpty())
        assertEquals(ms(again), waiting.next)
        assertEquals(setOf("habit/1"), waiting.snoozed.keys)

        val ringing = plan(again, planned = again, snoozed = mapOf("habit/1" to again))
        assertEquals(listOf("habit/1"), ringing.ring.keys())
        assertTrue(ringing.snoozed.isEmpty())
        assertEquals(ms(eight.plusDays(1)), ringing.next)
    }

    @Test
    fun snoozedAndThenDoneStaysQuiet() {
        val again = eight.plusMinutes(10)
        val done = listOf(item(log = HabitLog(setOf(today))))
        val plan = plan(again, planned = again, items = done, snoozed = mapOf("habit/1" to again))
        assertTrue(plan.ring.isEmpty() && plan.snoozed.isEmpty())
        assertFalse(plan.next == ms(again))
    }
}
