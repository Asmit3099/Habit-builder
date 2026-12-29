package com.asmit.habit_builder.widget

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
import com.asmit.habit_builder.lock.AppLock
import java.io.Closeable
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeFormatter

data class Task(
    val id: Int,
    val title: String,
    val dueDate: LocalDate?,
    val dueTime: Int?,
    val priority: Int,
    val done: Boolean,
    val reminderTime: Int? = null,
    /** The reminder rings until it is stopped. */
    val alarm: Boolean = false,
    val createdOn: LocalDate? = null,
)

data class Chore(val id: Int, val title: String, val list: String, val time: Int?, val done: Boolean)

/**
 * Reads and ticks the app's SQLite data directly (see lib/data/database.dart),
 * so widgets are instant and stay right after midnight even when the app has
 * not been opened. Call off the main thread and always close.
 */
class WidgetStore private constructor(private val db: SQLiteDatabase) : Closeable {

    val today: LocalDate = LocalDate.now()
    private val meta: Map<String, String> = db.rawQuery("SELECT key, value FROM meta", null).useRows {
        it.getString(0) to (it.getString(1) ?: "")
    }.toMap()

    val weekStartDay: Int = meta["weekStart"]?.toIntOrNull()?.takeIf { it in 1..7 } ?: 1

    fun habits(): List<Habit> =
        db.rawQuery("SELECT * FROM habit WHERE archived = 0 ORDER BY sortOrder, id", null).useRows(::habit)

    fun habit(id: Int): Habit? =
        db.rawQuery("SELECT * FROM habit WHERE archived = 0 AND id = ?", arrayOf("$id")).useRows(::habit).firstOrNull()

    private fun habit(c: Cursor) = Habit(
        id = c.int("id"),
        name = c.text("name"),
        icon = c.text("icon"),
        // Colours are stored as unsigned ARGB, which overflows a signed Int.
        color = c.getLong(c.getColumnIndexOrThrow("colour")).toInt(),
        schedule = when (c.text("scheduleType")) {
            "weekdays" -> Schedule.WEEKDAYS
            "timesPerWeek" -> Schedule.TIMES_PER_WEEK
            else -> Schedule.DAILY
        },
        weekdays = c.int("weekdays"),
        timesPerWeek = c.int("timesPerWeek"),
        reminderTime = c.intOrNull("reminderTime"),
        createdAt = c.text("createdAt").toDateOrNull() ?: today,
        // Added in schema 2. After an update, widgets draw before the app was
        // opened and has added them, so they may be missing here.
        kind = when (c.optional("type", Cursor::getString)) {
            "quit" -> Kind.QUIT
            "measure" -> Kind.MEASURE
            else -> Kind.BUILD
        },
        unit = c.optional("unit", Cursor::getString),
        target = c.optional("target", Cursor::getDouble),
        targetPerWeek = c.optional("targetPeriod", Cursor::getString) == "week",
        step = c.optional("step", Cursor::getDouble),
        // Added in schema 4.
        alarm = c.optional("alarm", Cursor::getInt) == 1,
    )

    fun log(habitId: Int): HabitLog =
        logs("SELECT * FROM habit_log WHERE habitId = ?", arrayOf("$habitId"))[habitId] ?: HabitLog()

    fun allLogs(): Map<Int, HabitLog> = logs("SELECT * FROM habit_log", null)

    private fun logs(sql: String, args: Array<String>?): Map<Int, HabitLog> {
        class Days {
            val done = mutableSetOf<LocalDate>()
            val amounts = mutableMapOf<LocalDate, Double>()
            val rest = mutableSetOf<LocalDate>()
            val slips = mutableSetOf<LocalDate>()
        }
        val habits = mutableMapOf<Int, Days>()
        db.rawQuery(sql, args).useRows { c ->
            val day = c.text("date").toDateOrNull() ?: return@useRows
            val days = habits.getOrPut(c.int("habitId"), ::Days)
            if (c.int("done") == 1) days.done += day
            c.optional("value", Cursor::getDouble)?.let { days.amounts[day] = it }
            when (c.optional("state", Cursor::getString)) {
                "rest" -> days.rest += day
                "slip" -> days.slips += day
            }
        }
        return habits.mapValues { (_, d) -> HabitLog(d.done, d.amounts, d.rest, d.slips) }
    }

    /** Minutes of focus sessions linked to a habit since [from]. */
    fun focusMinutes(habitId: Int, from: LocalDate): Int =
        db.rawQuery(
            "SELECT COALESCE(SUM(durationMin), 0) FROM focus_session " +
                "WHERE linkedType = 'habit' AND linkedId = ? AND startedAt >= ?",
            arrayOf("$habitId", "$from"),
        ).useRows { it.getInt(0) }.first()

    /** Overdue, due today, undated, and finished today: the Today screen's tasks. */
    fun tasksForToday(): List<Task> = db.rawQuery(
        "SELECT * FROM task WHERE (dueDate IS NULL OR dueDate <= ?) " +
            "AND (completedAt IS NULL OR completedAt LIKE ?) ORDER BY createdAt",
        arrayOf("$today", "$today%"),
    ).useRows(::task)

    fun openTasks(): List<Task> = db.rawQuery("SELECT * FROM task WHERE completedAt IS NULL", null).useRows(::task)

    fun task(id: Int): Task? = db.rawQuery("SELECT * FROM task WHERE id = ?", arrayOf("$id")).useRows(::task).firstOrNull()

    private fun task(c: Cursor) = Task(
        id = c.int("id"),
        title = c.text("title"),
        dueDate = c.textOrNull("dueDate")?.toDateOrNull(),
        dueTime = c.intOrNull("dueTime"),
        priority = c.int("priority"),
        done = c.textOrNull("completedAt") != null,
        reminderTime = c.intOrNull("reminderTime"),
        alarm = c.optional("alarm", Cursor::getInt) == 1,
        createdOn = c.text("createdAt").toDateOrNull(),
    )

    /** App locks that are on, without those whose to-do is finished. */
    fun locks(): List<AppLock> {
        // Added in schema 3, so missing until the app was opened after an update.
        val exists = db.rawQuery("SELECT 1 FROM sqlite_master WHERE name = 'app_lock'", null).use { it.count > 0 }
        if (!exists) return emptyList()
        return db.rawQuery(
            "SELECT * FROM app_lock WHERE enabled = 1 AND (targetType = 'habit' " +
                "OR targetId IN (SELECT id FROM task WHERE completedAt IS NULL)) ORDER BY id",
            null,
        ).useRows {
            val target = it.int("targetId")
            val isTask = it.text("targetType") == "task"
            AppLock(
                id = it.int("id"),
                habitId = target.takeIf { !isTask },
                taskId = target.takeIf { isTask },
                packages = it.text("packages").split('\n').filterTo(linkedSetOf(), String::isNotEmpty),
                startTime = it.int("startTime"),
            )
        }
    }

    fun choresForToday(): List<Chore> {
        // Ticks from an earlier week no longer count, even before the app resets them.
        val stale = choreReset()?.clearTicks == true
        return db.rawQuery(
            "SELECT c.id, c.title, c.doneThisWeek, l.name AS list, l.weekdays, l.reminderTime " +
                "FROM chore c JOIN chore_list l ON l.id = c.listId " +
                "ORDER BY l.sortOrder, l.id, c.sortOrder, c.id",
            null,
        ).useRows {
            val dueToday = hasWeekday(it.int("weekdays"), today.dayOfWeek.value)
            if (!dueToday) null else Chore(
                id = it.int("id"),
                title = it.text("title"),
                list = it.text("list"),
                time = it.intOrNull("reminderTime"),
                done = !stale && it.int("doneThisWeek") == 1,
            )
        }.filterNotNull()
    }

    private fun choreReset() = planChoreReset(meta["lastResetWeek"]?.toDateOrNull(), today, weekStartDay)

    // ------------------------------------------------------------- writes

    fun tapHabit(habitId: Int, day: LocalDate, tap: Tap) {
        val habit = habit(habitId) ?: return
        if (!canTickOn(day, today)) return
        write(habitId, day, afterTap(habit, log(habitId), day, tap) ?: return)
    }

    /** Sets a measurable habit's amount for [day], worked out from the one it has. */
    fun changeAmount(habitId: Int, day: LocalDate, change: (Double) -> Double) {
        val habit = habit(habitId)?.takeIf { it.isMeasure } ?: return
        if (!canTickOn(day, today)) return
        write(habitId, day, withAmount(habit, change(log(habitId).amounts[day] ?: 0.0)))
    }

    private fun write(habitId: Int, day: LocalDate, entry: DayEntry) {
        if (entry.isEmpty) {
            db.delete("habit_log", "habitId = ? AND date = ?", arrayOf("$habitId", "$day"))
            return
        }
        val row = ContentValues().apply {
            put("habitId", habitId)
            put("date", "$day")
            put("done", if (entry.done) 1 else 0)
            // Only habits from schema 2 have these, so the columns exist.
            if (entry.amount != null) put("value", entry.amount)
            if (entry.slip) put("state", "slip")
        }
        db.insertWithOnConflict("habit_log", null, row, SQLiteDatabase.CONFLICT_REPLACE)
    }

    fun setTaskDone(taskId: Int, done: Boolean) {
        val row = ContentValues()
        if (done) row.put("completedAt", LocalDateTime.now().format(TIMESTAMP)) else row.putNull("completedAt")
        db.update("task", row, "id = ?", arrayOf("$taskId"))
    }

    fun setChoreDone(choreId: Int, done: Boolean) {
        db.beginTransaction()
        try {
            resetChoresIfNeeded()
            val row = ContentValues().apply { put("doneThisWeek", if (done) 1 else 0) }
            db.update("chore", row, "id = ?", arrayOf("$choreId"))
            db.setTransactionSuccessful()
        } finally {
            db.endTransaction()
        }
    }

    /** Same steps as AppState.runWeeklyResetIfNeeded. */
    private fun resetChoresIfNeeded() {
        val plan = choreReset() ?: return
        for ((week, countTicks) in plan.summaryWeeks) {
            val done = if (countTicks) "SUM(doneThisWeek)" else "0"
            db.execSQL(
                "INSERT OR REPLACE INTO chore_week_summary (listId, weekStartDate, done, total) " +
                    "SELECT listId, ?, $done, COUNT(*) FROM chore GROUP BY listId",
                arrayOf("$week"),
            )
        }
        if (plan.clearTicks) db.execSQL("UPDATE chore SET doneThisWeek = 0")
        db.execSQL(
            "INSERT OR REPLACE INTO meta (key, value) VALUES ('lastResetWeek', ?)",
            arrayOf("${plan.newWeek}"),
        )
    }

    override fun close() = db.close()

    companion object {
        const val DB_NAME = "habit_builder.db"
        private val TIMESTAMP = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS")

        /** Runs [block] on the database, or returns null when the app has no data yet. */
        fun <T> use(context: Context, block: (WidgetStore) -> T): T? {
            val file = context.getDatabasePath(DB_NAME)
            if (!file.exists()) return null
            return try {
                val db = SQLiteDatabase.openDatabase(file.path, null, SQLiteDatabase.OPEN_READWRITE)
                db.use { WidgetStore(it).let(block) }
            } catch (e: android.database.SQLException) {
                // The app may still be creating the database on first launch.
                android.util.Log.w("HabitWidgets", "Could not read habit data", e)
                null
            }
        }
    }
}

private fun <T> Cursor.useRows(map: (Cursor) -> T): List<T> = use { c ->
    buildList { while (c.moveToNext()) add(map(c)) }
}

private fun Cursor.int(name: String) = getInt(getColumnIndexOrThrow(name))
private fun Cursor.text(name: String) = getString(getColumnIndexOrThrow(name)) ?: ""
private fun Cursor.textOrNull(name: String): String? = getString(getColumnIndexOrThrow(name))
private fun Cursor.intOrNull(name: String): Int? =
    getColumnIndexOrThrow(name).let { if (isNull(it)) null else getInt(it) }

/** Null for an empty value and for a column this database doesn't have yet. */
private fun <T> Cursor.optional(name: String, read: Cursor.(Int) -> T): T? =
    getColumnIndex(name).let { if (it < 0 || isNull(it)) null else read(it) }

private fun String.toDateOrNull(): LocalDate? =
    try {
        LocalDate.parse(take(10))
    } catch (_: java.time.format.DateTimeParseException) {
        null
    }
