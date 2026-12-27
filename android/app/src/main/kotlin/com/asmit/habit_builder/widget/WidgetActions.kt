package com.asmit.habit_builder.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.util.Log
import com.asmit.habit_builder.MainActivity
import java.time.LocalDate

/** Intents behind every tap on a widget. */
object WidgetActions {
    const val TICK = "com.asmit.habitbuilder.widget.TICK"
    const val PINNED = "com.asmit.habitbuilder.widget.PINNED"
    const val MIDNIGHT = "com.asmit.habitbuilder.widget.MIDNIGHT"
    const val OPEN_APP = "com.asmit.habitbuilder.widget.OPEN_APP"

    const val HABIT = "habit"
    const val TASK = "task"
    const val CHORE = "chore"

    const val EXTRA_TYPE = "type"
    const val EXTRA_ID = "id"
    const val EXTRA_DONE = "done"
    const val EXTRA_TAP = "tap"
    const val EXTRA_DAY = "day"
    const val EXTRA_HABIT_ID = "habitId"
    const val EXTRA_FOCUS = "focus"

    private const val IMMUTABLE = PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
    private const val MUTABLE = PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT

    private fun receiver(context: Context, action: String) =
        Intent(context, WidgetActionReceiver::class.java).setAction(action)
            .addFlags(Intent.FLAG_RECEIVER_FOREGROUND)

    /** For a to-do or a chore. Carries the state to set, see [Tap]. */
    fun tickExtras(type: String, id: Int, done: Boolean): Intent =
        Intent().putExtra(EXTRA_TYPE, type).putExtra(EXTRA_ID, id).putExtra(EXTRA_DONE, done)

    /** No [day] means today at the moment of the tap. */
    fun tapExtras(habitId: Int, tap: Tap, day: LocalDate? = null): Intent =
        Intent().putExtra(EXTRA_TYPE, HABIT).putExtra(EXTRA_ID, habitId).putExtra(EXTRA_TAP, tap.name)
            .apply { if (day != null) putExtra(EXTRA_DAY, "$day") }

    fun tap(context: Context, habitId: Int, tap: Tap, day: LocalDate? = null): PendingIntent {
        // Survived and relapsed are two buttons for one day, so the tap is in here too.
        val data = Uri.parse("habitwidget://$HABIT/$habitId/${day ?: "today"}/$tap")
        val extras = tapExtras(habitId, tap, day)
        if (tap == Tap.ASK) return PendingIntent.getActivity(context, 0, askIntent(context, extras).setData(data), IMMUTABLE)
        return PendingIntent.getBroadcast(context, 0, receiver(context, TICK).setData(data).putExtras(extras), IMMUTABLE)
    }

    /** "How much?" for the habit and day in [extras]. */
    fun askIntent(context: Context, extras: Intent): Intent =
        Intent(context, WidgetAmountActivity::class.java).putExtras(extras)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)

    /** Shared by all rows of a list; each row fills in its own extras. */
    fun listTemplate(context: Context): PendingIntent =
        PendingIntent.getBroadcast(context, 0, receiver(context, TICK), MUTABLE)

    fun openAppIntent(context: Context, habitId: Int? = null): Intent =
        Intent(context, MainActivity::class.java).setAction(OPEN_APP).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .apply { if (habitId != null) putExtra(EXTRA_HABIT_ID, habitId) }

    /** Opens the focus timer, linked to a habit or a to-do. */
    fun focusIntent(context: Context, habitId: Int?, taskId: Int?): Intent =
        openAppIntent(context).putExtra(EXTRA_FOCUS, if (habitId != null) HABIT else TASK).putExtra(EXTRA_ID, habitId ?: taskId ?: -1)

    fun openApp(context: Context, habitId: Int? = null): PendingIntent =
        PendingIntent.getActivity(context, habitId ?: -1, openAppIntent(context, habitId), IMMUTABLE)

    fun chooseHabit(context: Context, widgetId: Int): PendingIntent {
        val intent = Intent(context, WidgetConfigActivity::class.java)
            .putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK)
        return PendingIntent.getActivity(context, widgetId, intent, IMMUTABLE)
    }

    fun midnight(context: Context): PendingIntent =
        PendingIntent.getBroadcast(context, 0, receiver(context, MIDNIGHT), IMMUTABLE)

    /** Asks the launcher to add a widget. False when the launcher can't. */
    fun pin(context: Context, kind: WidgetKind, habitId: Int?): Boolean {
        val manager = AppWidgetManager.getInstance(context)
        if (!manager.isRequestPinAppWidgetSupported) return false
        // Mutable: the system adds the new widget's id.
        val done = PendingIntent.getBroadcast(
            context,
            kind.ordinal,
            receiver(context, PINNED).putExtra(EXTRA_HABIT_ID, habitId ?: -1),
            MUTABLE,
        )
        return manager.requestPinAppWidget(ComponentName(context, kind.provider), null, done)
    }
}

class WidgetActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            WidgetActions.TICK -> if (intent.hasExtra(WidgetActions.EXTRA_TYPE)) tick(context, intent) else open(context, intent)
            WidgetActions.PINNED -> {
                val widgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
                val habitId = intent.getIntExtra(WidgetActions.EXTRA_HABIT_ID, -1)
                if (widgetId >= 0 && habitId >= 0) WidgetPrefs.setHabitId(context, widgetId, habitId)
                refresh(context)
            }
            // Midnight, clock, time zone and language changes.
            else -> refresh(context)
        }
    }

    private fun refresh(context: Context) =
        WidgetUpdater.inBackground(goAsync()) { WidgetUpdater.updateAll(context) }

    private fun tick(context: Context, intent: Intent) {
        val id = intent.getIntExtra(WidgetActions.EXTRA_ID, -1)
        val done = intent.getBooleanExtra(WidgetActions.EXTRA_DONE, false)
        val day = intent.getStringExtra(WidgetActions.EXTRA_DAY)?.let(LocalDate::parse)
        // Buttons drawn by version 1.2 and older only say done or not.
        val tap = intent.getStringExtra(WidgetActions.EXTRA_TAP)?.let(Tap::valueOf) ?: if (done) Tap.DONE else Tap.CLEAR
        if (tap == Tap.ASK) return start(context, WidgetActions.askIntent(context, intent))
        WidgetUpdater.inBackground(goAsync()) {
            WidgetStore.use(context) { store ->
                when (intent.getStringExtra(WidgetActions.EXTRA_TYPE)) {
                    WidgetActions.HABIT -> store.tapHabit(id, day ?: store.today, tap)
                    WidgetActions.TASK -> store.setTaskDone(id, done)
                    WidgetActions.CHORE -> store.setChoreDone(id, done)
                }
            }
            WidgetUpdater.updateAll(context)
            WidgetSyncService.schedule(context)
        }
    }

    /** A tap on a list row (not its tick button) opens the app. */
    private fun open(context: Context, intent: Intent) {
        val habitId = intent.getIntExtra(WidgetActions.EXTRA_HABIT_ID, -1).takeIf { it >= 0 }
        start(context, WidgetActions.openAppIntent(context, habitId))
    }

    private fun start(context: Context, intent: Intent) {
        try {
            context.startActivity(intent)
        } catch (e: RuntimeException) {
            Log.w("HabitWidgets", "Could not open a screen from a list row", e)
        }
    }
}
