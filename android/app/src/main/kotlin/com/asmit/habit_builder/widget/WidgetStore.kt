package com.asmit.habit_builder.widget

import android.content.ContentValues
import android.content.Context
import android.database.Cursor
import android.database.sqlite.SQLiteDatabase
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
    )

    fun doneDates(habitId: Int): Set<LocalDate> =
        db.rawQuery("SELECT date FROM habit_log WHERE done = 1 AND habitId = ?", arrayOf("$habitId"))
            .useRows { it.getString(0).toDateOrNull() }.filterNotNull().toSet()

    fun allDoneDates(): Map<Int, Set<LocalDate>> =
        db.rawQuery("SELECT habitId, date FROM habit_log WHERE done = 1", null)
            .useRows { it.getInt(0) to it.getString(1).toDateOrNull() }
            .groupBy({ it.first }, { it.second })
            .mapValues { (_, dates) -> dates.filterNotNull().toSet() }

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
    ).useRows {
        Task(
            id = it.int("id"),
            title = it.text("title"),
            dueDate = it.textOrNull("dueDate")?.toDateOrNull(),
            dueTime = it.intOrNull("dueTime"),
            priority = it.int("priority"),
            done = it.textOrNull("completedAt") != null,
        )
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

    fun setHabitDone(habitId: Int, day: LocalDate, done: Boolean) {
        if (habit(habitId) == null || !canTickOn(day, today)) return
        if (done) {
            val row = ContentValues().apply {
                put("habitId", habitId)
                put("date", "$day")
                put("done", 1)
            }
            db.insertWithOnConflict("habit_log", null, row, SQLiteDatabase.CONFLICT_REPLACE)
        } else {
            db.delete("habit_log", "habitId = ? AND date = ?", arrayOf("$habitId", "$day"))
        }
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
        private const val DB_NAME = "habit_builder.db"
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

private fun String.toDateOrNull(): LocalDate? =
    try {
        LocalDate.parse(take(10))
    } catch (_: java.time.format.DateTimeParseException) {
        null
    }
