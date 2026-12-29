package com.asmit.habit_builder.alarm

import com.asmit.habit_builder.widget.Habit
import com.asmit.habit_builder.widget.HabitLog
import com.asmit.habit_builder.widget.Task
import com.asmit.habit_builder.widget.isDueToday
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId

/**
 * Pure rules for reminders that ring. Unlike notifications they are planned
 * here and not in Dart, because an alarm has to look at the data at the moment
 * it rings: what is done already stays quiet.
 */
class AlarmItem(
    /** "habit/3" or "task/8". */
    val key: String,
    val title: String,
    /** One tap is enough to finish it, without opening the app. */
    val canTick: Boolean,
    /** Still to do today. */
    val isOpen: Boolean,
    /** When it rings next after a moment. Null for never. */
    val next: (LocalDateTime) -> LocalDateTime?,
)

/** Whether [day] still needs an answer. A habit to quit counts too: did you survive the day? */
fun isOpenOn(habit: Habit, log: HabitLog, day: LocalDate, weekStartDay: Int): Boolean =
    day !in log.done && !log.isMarked(day) && isDueToday(habit, log, day, weekStartDay)

fun nextAlarm(habit: Habit, log: HabitLog, after: LocalDateTime, weekStartDay: Int): LocalDateTime? {
    val minutes = habit.reminderTime ?: return null
    if (!habit.alarm) return null
    // Two weeks reach past a week that is complete already.
    return (0L..14L).asSequence()
        .map(after.toLocalDate()::plusDays)
        .map { it.atTime(minutes / 60, minutes % 60) }
        .firstOrNull { it.isAfter(after) && isOpenOn(habit, log, it.toLocalDate(), weekStartDay) }
}

/** Once, on the day it is due, or on the day it was written down. Same as `TaskItem.reminderDate`. */
fun nextAlarm(task: Task, after: LocalDateTime): LocalDateTime? {
    val minutes = task.reminderTime ?: return null
    val day = task.dueDate ?: task.createdOn ?: return null
    if (!task.alarm || task.done) return null
    return day.atTime(minutes / 60, minutes % 60).takeIf { it.isAfter(after) }
}

class AlarmPlan(
    /** Rings now. */
    val ring: List<AlarmItem>,
    /** Should have rung while the phone was off. */
    val missed: List<AlarmItem>,
    /** The next moment to ring, or null. */
    val next: Long?,
    val snoozed: Map<String, Long>,
)

/** How late an alarm may still ring. */
const val ALARM_GRACE_MS = 2 * 60_000L

/**
 * What to do at [now]. [planned] is the `next` of the last plan (0 for none):
 * everything between it and now is due. So it doesn't matter who asks first,
 * the alarm itself or a tick a moment later, and nothing rings twice.
 */
fun planAlarms(
    items: List<AlarmItem>,
    snoozed: Map<String, Long>,
    planned: Long,
    now: Long,
    zone: ZoneId,
): AlarmPlan {
    fun local(ms: Long) = LocalDateTime.ofInstant(Instant.ofEpochMilli(ms), zone)
    fun AlarmItem.after(ms: Long): Long? = next(local(ms))?.atZone(zone)?.toInstant()?.toEpochMilli()

    // A snoozed item that was finished or changed in the meantime is over.
    val waiting = snoozed.filterKeys { key -> items.any { it.key == key && it.isOpen } }
    val due = items.filter { item ->
        waiting[item.key]?.let { it <= now } == true ||
            planned in 1..now && item.after(planned - 1)?.let { it <= now } == true
    }
    val late = planned in 1 until now - ALARM_GRACE_MS
    val later = waiting.filterValues { it > now }
    return AlarmPlan(
        ring = if (late) emptyList() else due,
        missed = if (late) due else emptyList(),
        next = (items.mapNotNull { it.after(now) } + later.values).minOrNull(),
        snoozed = later,
    )
}
