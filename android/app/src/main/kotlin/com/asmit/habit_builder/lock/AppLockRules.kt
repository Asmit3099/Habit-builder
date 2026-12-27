package com.asmit.habit_builder.lock

import com.asmit.habit_builder.widget.Habit
import com.asmit.habit_builder.widget.HabitLog
import com.asmit.habit_builder.widget.Task
import com.asmit.habit_builder.widget.isDueToday
import java.time.LocalDate
import java.time.LocalDateTime

/** Keeps [packages] closed until a habit or a to-do is done. Exactly one of the ids is set. */
data class AppLock(
    val id: Int,
    val habitId: Int?,
    val taskId: Int?,
    val packages: Set<String>,
    /** Minutes after midnight. */
    val startTime: Int,
)

/**
 * Pure rules for app locks. Mirrors lib/logic/app_lock.dart: change both
 * together. AppLockRulesTest covers the same cases as test/app_lock_test.dart.
 */
fun habitHolds(habit: Habit, log: HabitLog, today: LocalDate, weekStartDay: Int): Boolean =
    !habit.isQuit && today !in log.done && today !in log.rest && isDueToday(habit, log, today, weekStartDay)

fun taskHolds(task: Task, today: LocalDate): Boolean =
    !task.done && (task.dueDate == null || !task.dueDate.isAfter(today))

fun hasStarted(lock: AppLock, now: LocalDateTime): Boolean = now.hour * 60 + now.minute >= lock.startTime

/** When the answer can change without anybody ticking something: a start time, or midnight. */
fun nextChange(locks: List<AppLock>, now: LocalDateTime): LocalDateTime {
    val day = now.toLocalDate().atStartOfDay()
    return locks.map { day.plusMinutes(it.startTime.toLong()) }.filter { it.isAfter(now) }.minOrNull()
        ?: day.plusDays(1)
}

/** An app that came to the front or left it. */
data class AppEvent(val packageName: String, val resumed: Boolean)

/**
 * Which apps are on screen, from Android's usage events. Only the last app
 * opened is remembered. Anything longer would lock the phone for good when an
 * app crashes, because Android then never reports that it left.
 */
class ForegroundApps {
    private var top: String? = null

    /**
     * The first look goes back hours. An app that crashed in that time never
     * "left", so only the one opened last counts.
     */
    fun first(events: List<AppEvent>): Set<String> {
        after(events)
        return setOfNotNull(top)
    }

    /** [events] in order. They may overlap with the last call. */
    fun after(events: List<AppEvent>): Set<String> {
        val opened = linkedSetOf<String>()
        for ((name, resumed) in events) {
            if (resumed) {
                top = name
                opened += name
            } else {
                if (top == name) top = null
                opened -= name
            }
        }
        // Split screen can open two apps at once.
        return opened + setOfNotNull(top)
    }
}

/** "Open for 5 minutes", a few times a day for all locks together. */
data class Breaks(val day: LocalDate, val used: Int, val until: Map<String, Long>) {
    fun left(today: LocalDate): Int = if (day == today) (PER_DAY - used).coerceAtLeast(0) else PER_DAY

    fun isOpen(app: String, nowMs: Long): Boolean {
        val end = until[app] ?: return false
        // A clock set back must not make a break longer.
        return nowMs < end && end - nowMs <= LENGTH_MS
    }

    /** Null when none are left. */
    fun take(app: String, today: LocalDate, nowMs: Long): Breaks? {
        val left = left(today)
        if (left == 0) return null
        val running = until.filterValues { it > nowMs }
        return Breaks(today, PER_DAY - left + 1, running + (app to nowMs + LENGTH_MS))
    }

    companion object {
        const val PER_DAY = 3
        const val WAIT_SECONDS = 10
        const val LENGTH_MINUTES = 5
        const val LENGTH_MS = LENGTH_MINUTES * 60_000L
    }
}
