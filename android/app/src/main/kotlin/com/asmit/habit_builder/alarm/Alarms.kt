package com.asmit.habit_builder.alarm

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat
import androidx.core.content.edit
import com.asmit.habit_builder.lock.AppLocks
import com.asmit.habit_builder.widget.Tap
import com.asmit.habit_builder.widget.WidgetActions
import com.asmit.habit_builder.widget.WidgetStore
import com.asmit.habit_builder.widget.WidgetSyncService
import com.asmit.habit_builder.widget.WidgetUpdater
import com.asmit.habit_builder.widget.tapFor
import java.time.ZoneId

/** Sets the phone's alarm clock for reminders that ring, and starts the ringing. */
object Alarms {
    const val RING = "com.asmit.habitbuilder.alarm.RING"
    const val SNOOZE = "com.asmit.habitbuilder.alarm.SNOOZE"
    const val STOP = "com.asmit.habitbuilder.alarm.STOP"
    const val DONE = "com.asmit.habitbuilder.alarm.DONE"
    const val SNOOZE_MINUTES = 10

    private const val TAG = "Alarms"
    private const val HABIT = "habit"
    private const val TASK = "task"

    /**
     * Rings what is due and sets the next alarm. Call after every change, off
     * the main thread.
     */
    fun sync(context: Context) {
        val app = context.applicationContext
        val now = System.currentTimeMillis()
        // Without these Android would let it ring with no way to stop it, or
        // not at all. The app sends notifications instead (notifications.dart).
        val items = if (canRing(app)) items(app) else emptyList()
        val planned = prefs(app).getLong(NEXT, 0)
        if (items == null) {
            // The app is writing. The alarm that was set must not get lost over that.
            Log.w(TAG, "Could not read the alarms")
            if (planned > now) setClock(app, planned) else if (now - planned < ALARM_GRACE_MS) setClock(app, now + 2_000)
            return
        }
        val plan = planAlarms(items, snoozed(app), planned, now, ZoneId.systemDefault())
        save(app, plan.next ?: 0, plan.snoozed)
        setClock(app, plan.next)
        if (plan.missed.isNotEmpty()) AlarmNotifications.missed(app, plan.missed.map { it.title }, planned)
        if (plan.ring.isNotEmpty()) ring(app, plan.ring, planned)
        // Ticked in the app or on a widget while it rings.
        AlarmService.running?.keepOnly(items.filter { it.isOpen }.map { it.key }.toSet())
    }

    private fun ring(context: Context, items: List<AlarmItem>, at: Long) {
        try {
            ContextCompat.startForegroundService(context, AlarmService.intent(context, items))
        } catch (e: IllegalStateException) {
            Log.w(TAG, "Android refused to start the alarm", e)
            AlarmNotifications.missed(context, items.map { it.title }, at)
        }
    }

    /** Null when the data can't be read just now. */
    private fun items(context: Context): List<AlarmItem>? {
        if (!context.getDatabasePath(WidgetStore.DB_NAME).exists()) return emptyList()
        repeat(5) {
            WidgetStore.use(context, ::read)?.let { return it }
            Thread.sleep(100)
        }
        return null
    }

    private fun read(store: WidgetStore): List<AlarmItem> {
        val week = store.weekStartDay
        return store.habits().filter { it.alarm && it.reminderTime != null }.map { habit ->
            val log = store.log(habit.id)
            AlarmItem(
                "$HABIT/${habit.id}", habit.name,
                canTick = !habit.isMeasure && !habit.isQuit,
                isOpen = isOpenOn(habit, log, store.today, week),
            ) { nextAlarm(habit, log, it, week) }
        } + store.openTasks().filter { it.alarm && it.reminderTime != null }.map { task ->
            AlarmItem("$TASK/${task.id}", task.title, canTick = true, isOpen = true) { nextAlarm(task, it) }
        }
    }

    // -------------------------------------------------------------- clock

    /** Android shows its alarm icon for these, and never delays them to save power. */
    private fun setClock(context: Context, at: Long?) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val intent = send(context, RING)
        if (at == null) return alarms.cancel(intent)
        try {
            alarms.setAlarmClock(AlarmManager.AlarmClockInfo(at, WidgetActions.openApp(context)), intent)
        } catch (e: SecurityException) {
            Log.w(TAG, "The permission for alarms is gone", e)
        }
    }

    fun send(context: Context, action: String): PendingIntent = PendingIntent.getBroadcast(
        context, 0,
        Intent(context, AlarmReceiver::class.java).setAction(action).addFlags(Intent.FLAG_RECEIVER_FOREGROUND),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    // -------------------------------------------------------- permissions

    private fun canRing(context: Context): Boolean =
        AppLocks.canStartOnTime(context) && AlarmNotifications.areAllowed(context)

    /** Whether the alarm page may open by itself on a locked phone. */
    fun canFillLockScreen(context: Context): Boolean = Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
        context.getSystemService(NotificationManager::class.java)?.canUseFullScreenIntent() == true

    // ------------------------------------------------------------ answers

    fun habitId(key: String): Int? = key.removePrefix("$HABIT/").toIntOrNull()
    fun taskId(key: String): Int? = key.removePrefix("$TASK/").toIntOrNull()

    /** Ticks a habit or a to-do. A habit for several times a day goes up by one. */
    fun markDone(context: Context, key: String) {
        val app = context.applicationContext
        WidgetUpdater.inBackground(null) {
            WidgetStore.use(app) { store ->
                taskId(key)?.let { store.setTaskDone(it, true) }
                habitId(key)?.let(store::habit)?.let { habit ->
                    val tap = tapFor(habit, store.log(habit.id), store.today)
                    if (tap == Tap.DONE || tap == Tap.ADD) store.tapHabit(habit.id, store.today, tap)
                }
            }
            WidgetUpdater.updateAll(app)
            WidgetSyncService.schedule(app)
        }
    }

    fun snooze(context: Context, keys: Set<String>) {
        val app = context.applicationContext
        WidgetUpdater.inBackground(null) {
            val until = System.currentTimeMillis() + SNOOZE_MINUTES * 60_000L
            save(app, prefs(app).getLong(NEXT, 0), snoozed(app) + keys.associateWith { until })
            sync(app)
        }
    }

    // ------------------------------------------------------------ storage

    private const val NEXT = "next"
    private const val SNOOZED = "snoozed"

    private fun prefs(context: Context) = context.getSharedPreferences("alarms", Context.MODE_PRIVATE)

    private fun snoozed(context: Context): Map<String, Long> =
        prefs(context).getStringSet(SNOOZED, null).orEmpty().associate {
            it.substringBefore('=') to it.substringAfter('=').toLong()
        }

    private fun save(context: Context, next: Long, snoozed: Map<String, Long>) = prefs(context).edit {
        putLong(NEXT, next)
        putStringSet(SNOOZED, snoozed.map { "${it.key}=${it.value}" }.toSet())
    }
}

/**
 * The alarm itself, the buttons on its notification, a restart, an app update
 * and the permission for alarms. Clock changes come through the widgets.
 */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val service = AlarmService.running
        when (intent.action) {
            Alarms.SNOOZE -> service?.snooze() ?: AlarmNotifications.clear(context)
            Alarms.STOP -> service?.stopRinging() ?: AlarmNotifications.clear(context)
            Alarms.DONE -> service?.markDone() ?: AlarmNotifications.clear(context)
            else -> WidgetUpdater.inBackground(goAsync()) { Alarms.sync(context) }
        }
    }
}
