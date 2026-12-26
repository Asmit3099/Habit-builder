package com.asmit.habit_builder.widget

import java.math.RoundingMode
import java.text.DecimalFormat
import java.text.DecimalFormatSymbols
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.util.Currency
import java.util.Locale
import kotlin.math.roundToInt
import kotlin.math.roundToLong

/**
 * Pure date, streak and amount rules for the home screen widgets.
 *
 * Mirrors lib/logic/streaks.dart, lib/logic/units.dart and
 * lib/logic/chore_reset.dart so widgets work without starting Flutter. Change
 * both sides together; WidgetLogicTest covers the same cases as
 * test/logic_test.dart.
 */
enum class Schedule { DAILY, WEEKDAYS, TIMES_PER_WEEK }

enum class Kind { BUILD, QUIT, MEASURE }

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
    val kind: Kind = Kind.BUILD,
    val unit: String? = null,
    /** Measure: the amount to reach. Build: times a day. */
    val target: Double? = null,
    val targetPerWeek: Boolean = false,
    val step: Double? = null,
) {
    val isMeasure get() = kind == Kind.MEASURE
    val timesPerDay get() = if (kind == Kind.BUILD) (target ?: 1.0).roundToInt().coerceIn(1, 99) else 1

    /** Done several times a day: each tap adds one. */
    val isCounted get() = timesPerDay > 1

    /** What one tap adds to a measurable habit. */
    val quickAdd get() = step ?: defaultStep(unit)
    val hasWeeklyAmount get() = isMeasure && target != null && targetPerWeek

    /** The streak counts whole weeks instead of days. */
    val countsWeeks get() = hasWeeklyAmount || schedule == Schedule.TIMES_PER_WEEK

    fun isScheduledOn(day: LocalDate): Boolean =
        schedule != Schedule.WEEKDAYS || hasWeekday(weekdays, day.dayOfWeek.value)
}

/** Every logged day of one habit. A day in [done] counts for the streak. */
data class HabitLog(
    val done: Set<LocalDate> = emptySet(),
    val amounts: Map<LocalDate, Double> = emptyMap(),
    val rest: Set<LocalDate> = emptySet(),
    val slips: Set<LocalDate> = emptySet(),
) {
    fun has(day: LocalDate) = day in done || day in amounts || isMarked(day)

    /** A rest day or a slip: not done, but nothing is left to do either. */
    fun isMarked(day: LocalDate) = day in rest || day in slips
}

enum class DayStatus { DONE, PARTLY, MISSED, REST, SLIP, NOT_SCHEDULED, FUTURE, PENDING }

/** Bit (weekday - 1) is set when that weekday (1 = Monday) is selected. */
fun hasWeekday(mask: Int, weekday: Int): Boolean = mask and (1 shl (weekday - 1)) != 0

/** Start of the week containing [day]. [weekStartDay]: 1 = Monday ... 7 = Sunday. */
fun weekStartOf(day: LocalDate, weekStartDay: Int): LocalDate =
    day.minusDays(((day.dayOfWeek.value - weekStartDay + 7) % 7).toLong())

private fun weekDays(day: LocalDate, weekStartDay: Int): List<LocalDate> =
    weekStartOf(day, weekStartDay).let { start -> (0L..6L).map(start::plusDays) }

/** Whether [amount] is enough for the day to count. */
fun amountCounts(habit: Habit, amount: Double): Boolean = when {
    !habit.isMeasure -> amount >= habit.timesPerDay
    habit.target == null || habit.hasWeeklyAmount -> amount > 0
    else -> amount >= habit.target - 1e-6
}

/** How many times a habit was done on a day. A plain tick is all of them. */
fun timesOn(habit: Habit, log: HabitLog, day: LocalDate): Int =
    log.amounts[day]?.roundToInt() ?: if (day in log.done) habit.timesPerDay else 0

fun doneInWeek(log: HabitLog, day: LocalDate, weekStartDay: Int): Int =
    weekDays(day, weekStartDay).count { it in log.done }

/** Everything logged in the week containing [day]. */
fun weekAmount(log: HabitLog, day: LocalDate, weekStartDay: Int): Double =
    roundAmount(weekDays(day, weekStartDay).sumOf { log.amounts[it] ?: 0.0 })

/** Whether the week reached a weekly goal. Null when rest days left no day to reach it. */
fun weekGoalMet(habit: Habit, log: HabitLog, day: LocalDate, weekStartDay: Int): Boolean? {
    val open = weekDays(day, weekStartDay).count { it !in log.rest }
    if (open == 0) return null
    if (habit.hasWeeklyAmount) return weekAmount(log, day, weekStartDay) >= habit.target!! - 1e-6
    return doneInWeek(log, day, weekStartDay) >= minOf(habit.timesPerWeek.coerceIn(1, 7), open)
}

/** Current streak: days, or whole weeks for weekly goals. */
fun currentStreak(habit: Habit, log: HabitLog, today: LocalDate, weekStartDay: Int): Int {
    val start = listOfNotNull(habit.createdAt, log.done.minOrNull(), log.amounts.keys.minOrNull(), today).min()
    var streak = 0
    if (habit.countsWeeks) {
        val thisWeek = weekStartOf(today, weekStartDay)
        val firstWeek = weekStartOf(start, weekStartDay)
        var week = thisWeek
        while (!week.isBefore(firstWeek)) {
            when (weekGoalMet(habit, log, week, weekStartDay)) {
                true -> streak++
                false -> if (week != thisWeek) break
                null -> {}
            }
            week = week.minusDays(7)
        }
        return streak
    }
    var day = today
    while (!day.isBefore(start)) {
        if (habit.isScheduledOn(day)) {
            if (day in log.done) streak++
            else if (day in log.slips) break
            // An open today and a rest day never break the streak.
            else if (day != today && day !in log.rest) break
        }
        day = day.minusDays(1)
    }
    return streak
}

fun isDueToday(habit: Habit, log: HabitLog, today: LocalDate, weekStartDay: Int): Boolean = when {
    habit.createdAt.isAfter(today) -> false
    habit.countsWeeks -> log.has(today) || weekGoalMet(habit, log, today, weekStartDay) == false
    else -> habit.isScheduledOn(today)
}

fun dayStatus(
    habit: Habit,
    log: HabitLog,
    day: LocalDate,
    today: LocalDate,
    weekStartDay: Int,
): DayStatus {
    if (day in log.done) return DayStatus.DONE
    if (day in log.slips) return DayStatus.SLIP
    if (day in log.rest) return DayStatus.REST
    if (day.isAfter(today)) return DayStatus.FUTURE
    if ((log.amounts[day] ?: 0.0) > 0) return DayStatus.PARTLY
    if (day.isBefore(habit.createdAt)) return DayStatus.NOT_SCHEDULED
    if (habit.countsWeeks) {
        val weekOver = !weekStartOf(day, weekStartDay).plusDays(7).isAfter(today)
        if (!weekOver) return if (day == today) DayStatus.PENDING else DayStatus.NOT_SCHEDULED
        return if (weekGoalMet(habit, log, day, weekStartDay) == false) DayStatus.MISSED else DayStatus.NOT_SCHEDULED
    }
    if (!habit.isScheduledOn(day)) return DayStatus.NOT_SCHEDULED
    return if (day == today) DayStatus.PENDING else DayStatus.MISSED
}

// ------------------------------------------------------------------- taps

/**
 * What a tap changes. [DONE] and [CLEAR] carry the state to set, so a quick
 * double tap can't undo itself. [ADD] counts every tap.
 */
enum class Tap { DONE, CLEAR, ADD, REMOVE }

data class DayEntry(val done: Boolean, val amount: Double? = null) {
    val isEmpty get() = !done && (amount ?: 0.0) <= 0
}

/** What the button for [day] does next. */
fun tapFor(habit: Habit, log: HabitLog, day: LocalDate): Tap = when {
    habit.isMeasure -> Tap.ADD
    habit.isCounted -> if (timesOn(habit, log, day) < habit.timesPerDay) Tap.ADD else Tap.REMOVE
    day in log.done || day in log.slips -> Tap.CLEAR
    else -> Tap.DONE
}

/**
 * The day after a tap. Null changes nothing: the button was drawn before the
 * habit became another kind, and a plain tick must never replace an amount.
 */
fun afterTap(habit: Habit, log: HabitLog, day: LocalDate, tap: Tap): DayEntry? {
    val counts = habit.isMeasure || habit.isCounted
    if (tap == Tap.DONE || tap == Tap.CLEAR) return if (counts) null else DayEntry(done = tap == Tap.DONE)
    if (!counts) return null
    val amount = if (habit.isMeasure) {
        if (tap == Tap.REMOVE) return null
        roundAmount((log.amounts[day] ?: 0.0) + habit.quickAdd)
    } else {
        (timesOn(habit, log, day) + if (tap == Tap.ADD) 1 else -1).coerceIn(0, habit.timesPerDay).toDouble()
    }
    return DayEntry(amountCounts(habit, amount), amount)
}

// ---------------------------------------------------------------- amounts

private const val MONEY = "money"

private class HabitUnit(val id: String, val step: Double, val one: String? = null)

/** Same table as `habitUnits` in units.dart; test/widget_icons_test.dart compares them. */
private val UNITS = listOf(
    HabitUnit("min", 15.0),
    HabitUnit("hr", 0.5),
    HabitUnit("sec", 30.0),
    HabitUnit("km", 1.0),
    HabitUnit("mi", 1.0),
    HabitUnit("steps", 1000.0, "step"),
    HabitUnit("pages", 5.0, "page"),
    HabitUnit("words", 100.0, "word"),
    HabitUnit("reps", 10.0, "rep"),
    HabitUnit("glasses", 1.0, "glass"),
    HabitUnit("kcal", 100.0),
    HabitUnit("money", 10.0),
).associateBy { it.id }

fun defaultStep(unit: String?): Double = UNITS[unit]?.step ?: 1.0

fun roundAmount(v: Double): Double = (v * 1000).roundToLong() / 1000.0

/** The app writes numbers the English way in every language, so widgets do too. */
private fun number(pattern: String, v: Double): String =
    DecimalFormat(pattern, DecimalFormatSymbols(Locale.US)).apply { roundingMode = RoundingMode.HALF_UP }.format(v)

private fun currencySign(): String = try {
    Currency.getInstance(Locale.getDefault()).getSymbol(Locale.getDefault())
} catch (_: IllegalArgumentException) {
    "$" // The phone's language has no country.
}

/** What stands before a number: the currency sign for money. */
fun unitSign(unit: String?): String = if (unit == MONEY) currencySign() else ""

fun formatNumber(v: Double, unit: String? = null): String = unitSign(unit) + number("#,##0.##", v)

/** "30 min", "1 page", "₹250". */
fun formatAmount(v: Double, unit: String?): String {
    val word = if (v == 1.0) UNITS[unit]?.one ?: unitWord(unit) else unitWord(unit)
    return "${formatNumber(v, unit)} $word".trim()
}

/** Fits in a day cell: "0.5", "45", "1.2k", "12k". */
fun compactAmount(v: Double): String {
    fun short(x: Double, whole: Int) = number(if (x < whole) "0.#" else "0", x)
    return if (v >= 999.5) "${short(v / 1000, 10)}k" else short(v, 100)
}

/** What stands after a number. */
fun unitWord(unit: String?): String = if (unit == MONEY) "" else unit.orEmpty()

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
