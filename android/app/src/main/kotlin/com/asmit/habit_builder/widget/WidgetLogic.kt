package com.asmit.habit_builder.widget

import java.time.LocalDate
import java.time.temporal.ChronoUnit

/**
 * Pure date and streak rules for the home screen widgets.
 *
 * Mirrors lib/logic/streaks.dart and lib/logic/chore_reset.dart so widgets work
 * without starting Flutter. Change both sides together; WidgetLogicTest covers
 * the same cases as test/logic_test.dart.
 */
enum class Schedule { DAILY, WEEKDAYS, TIMES_PER_WEEK }

data class Habit(
    val id: Int,
    val name: String,
    val icon: String,
    val color: Int,
    val schedule: Schedule,
    val weekdays: Int,
    val timesPerWeek: Int,
    val reminderTime: Int?,
    val createdAt: LocalDate,
) {
    fun isScheduledOn(day: LocalDate): Boolean =
        schedule != Schedule.WEEKDAYS || hasWeekday(weekdays, day.dayOfWeek.value)
}

enum class DayStatus { DONE, MISSED, NOT_SCHEDULED, FUTURE, PENDING }

/** Bit (weekday - 1) is set when that weekday (1 = Monday) is selected. */
fun hasWeekday(mask: Int, weekday: Int): Boolean = mask and (1 shl (weekday - 1)) != 0

/** Start of the week containing [day]. [weekStartDay]: 1 = Monday ... 7 = Sunday. */
fun weekStartOf(day: LocalDate, weekStartDay: Int): LocalDate =
    day.minusDays(((day.dayOfWeek.value - weekStartDay + 7) % 7).toLong())

fun doneInWeek(done: Set<LocalDate>, day: LocalDate, weekStartDay: Int): Int {
    val start = weekStartOf(day, weekStartDay)
    return (0L..6L).count { start.plusDays(it) in done }
}

/** Current streak: days, or whole weeks for "X times per week" habits. */
fun currentStreak(habit: Habit, done: Set<LocalDate>, today: LocalDate, weekStartDay: Int): Int {
    val start = listOfNotNull(habit.createdAt, done.minOrNull(), today).min()
    var streak = 0
    if (habit.schedule == Schedule.TIMES_PER_WEEK) {
        val target = habit.timesPerWeek.coerceIn(1, 7)
        val thisWeek = weekStartOf(today, weekStartDay)
        val firstWeek = weekStartOf(start, weekStartDay)
        var week = thisWeek
        while (!week.isBefore(firstWeek)) {
            if (doneInWeek(done, week, weekStartDay) >= target) streak++ else if (week != thisWeek) break
            week = week.minusDays(7)
        }
        return streak
    }
    var day = today
    while (!day.isBefore(start)) {
        if (habit.isScheduledOn(day)) {
            // An open today never breaks the streak.
            if (day in done) streak++ else if (day != today) break
        }
        day = day.minusDays(1)
    }
    return streak
}

fun isDueToday(habit: Habit, done: Set<LocalDate>, today: LocalDate, weekStartDay: Int): Boolean {
    if (habit.createdAt.isAfter(today)) return false
    return when (habit.schedule) {
        Schedule.DAILY -> true
        Schedule.WEEKDAYS -> hasWeekday(habit.weekdays, today.dayOfWeek.value)
        Schedule.TIMES_PER_WEEK ->
            today in done || doneInWeek(done, today, weekStartDay) < habit.timesPerWeek
    }
}

fun dayStatus(
    habit: Habit,
    done: Set<LocalDate>,
    day: LocalDate,
    today: LocalDate,
    weekStartDay: Int,
): DayStatus {
    if (day in done) return DayStatus.DONE
    if (day.isAfter(today)) return DayStatus.FUTURE
    if (day.isBefore(habit.createdAt)) return DayStatus.NOT_SCHEDULED
    if (habit.schedule == Schedule.TIMES_PER_WEEK) {
        val weekOver = !weekStartOf(day, weekStartDay).plusDays(7).isAfter(today)
        if (!weekOver) return if (day == today) DayStatus.PENDING else DayStatus.NOT_SCHEDULED
        return if (doneInWeek(done, day, weekStartDay) >= habit.timesPerWeek) {
            DayStatus.NOT_SCHEDULED
        } else {
            DayStatus.MISSED
        }
    }
    if (!habit.isScheduledOn(day)) return DayStatus.NOT_SCHEDULED
    return if (day == today) DayStatus.PENDING else DayStatus.MISSED
}

/** Days the habit is expected this week ("3 of 5"). */
fun weekTarget(habit: Habit): Int = when (habit.schedule) {
    Schedule.DAILY -> 7
    Schedule.WEEKDAYS -> Integer.bitCount(habit.weekdays and 0x7F)
    Schedule.TIMES_PER_WEEK -> habit.timesPerWeek
}

/** Only today and the six days before it can be ticked, as in the app. */
fun canTickOn(day: LocalDate, today: LocalDate): Boolean =
    !day.isAfter(today) && ChronoUnit.DAYS.between(day, today) <= 6

/** What the weekly chore reset has to do before a chore can be ticked. */
data class ChoreReset(
    val newWeek: LocalDate,
    /** Weeks that need a summary row; true when this week's ticks belong to it. */
    val summaryWeeks: List<Pair<LocalDate, Boolean>>,
    val clearTicks: Boolean,
)

/** Null when the ticks already belong to the current week. */
fun planChoreReset(lastResetWeek: LocalDate?, today: LocalDate, weekStartDay: Int): ChoreReset? {
    val current = weekStartOf(today, weekStartDay)
    if (lastResetWeek == current) return null
    if (lastResetWeek == null || !lastResetWeek.isBefore(current)) {
        return ChoreReset(current, emptyList(), clearTicks = false)
    }
    val previous = current.minusDays(7)
    val weeks = mutableListOf(lastResetWeek to true)
    if (lastResetWeek != previous) weeks += previous to false
    return ChoreReset(current, weeks, clearTicks = true)
}
