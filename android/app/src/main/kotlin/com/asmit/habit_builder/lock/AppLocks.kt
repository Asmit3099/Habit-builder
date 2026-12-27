package com.asmit.habit_builder.lock

import android.app.AlarmManager
import android.app.AppOpsManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.net.Uri
import android.os.Build
import android.os.Process
import android.provider.Settings
import android.telecom.TelecomManager
import android.util.Log
import androidx.core.content.ContextCompat
import androidx.core.content.edit
import androidx.core.graphics.drawable.toBitmap
import com.asmit.habit_builder.widget.Habit
import com.asmit.habit_builder.widget.HabitLog
import com.asmit.habit_builder.widget.Task
import com.asmit.habit_builder.widget.WidgetStore
import com.asmit.habit_builder.widget.WidgetUpdater
import java.io.ByteArrayOutputStream
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId

/** A lock that closes its apps right now, with what opens them again. */
data class ActiveLock(val lock: AppLock, val habit: Habit?, val log: HabitLog?, val task: Task?) {
    val target: String get() = habit?.name ?: task?.title ?: ""
}

/** What is locked, what Android allows, and when to look again. */
object AppLocks {
    const val CHECK = "com.asmit.habitbuilder.lock.CHECK"
    private const val TAG = "AppLocks"

    // -------------------------------------------------------------- locks

    /** Null when the data can't be read just now. */
    fun active(context: Context, now: LocalDateTime = LocalDateTime.now()): List<ActiveLock>? {
        if (!context.getDatabasePath(WidgetStore.DB_NAME).exists()) return emptyList()
        return WidgetStore.use(context) { store ->
            store.locks().filter { hasStarted(it, now) }.mapNotNull { lock ->
                if (lock.habitId != null) {
                    val habit = store.habit(lock.habitId) ?: return@mapNotNull null
                    val log = store.log(lock.habitId)
                    if (habitHolds(habit, log, store.today, store.weekStartDay)) ActiveLock(lock, habit, log, null) else null
                } else {
                    val task = store.task(lock.taskId ?: return@mapNotNull null) ?: return@mapNotNull null
                    if (taskHolds(task, store.today)) ActiveLock(lock, null, null, task) else null
                }
            }
        }
    }

    /**
     * Starts or stops the service to match the data. Call after every change,
     * off the main thread. Costs nothing for people without locks.
     */
    fun sync(context: Context, canRetry: Boolean = true) {
        val app = context.applicationContext
        val locks = if (app.getDatabasePath(WidgetStore.DB_NAME).exists()) WidgetStore.use(app) { it.locks() } ?: return else emptyList()
        val next = nextChange(locks, LocalDateTime.now()).plusSeconds(1).atZone(ZoneId.systemDefault()).toInstant()
        scheduleCheck(app, locks, next.toEpochMilli())
        val running = AppLockService.running
        if (running != null) return running.reload()
        if (locks.isEmpty() || !canLock(app) || active(app).isNullOrEmpty()) return
        try {
            ContextCompat.startForegroundService(app, Intent(app, AppLockService::class.java))
        } catch (e: IllegalStateException) {
            // Android refuses some starts from the background, but an exact
            // alarm may always start a service.
            Log.w(TAG, "Could not start the lock service", e)
            if (canRetry && canStartOnTime(app)) scheduleCheck(app, locks, System.currentTimeMillis() + 500)
        }
    }

    private fun scheduleCheck(context: Context, locks: List<AppLock>, at: Long) {
        val alarms = context.getSystemService(AlarmManager::class.java) ?: return
        val intent = PendingIntent.getBroadcast(
            context, 0,
            Intent(context, AppLockReceiver::class.java).setAction(CHECK).addFlags(Intent.FLAG_RECEIVER_FOREGROUND),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        if (locks.isEmpty()) return alarms.cancel(intent)
        if (canStartOnTime(context)) {
            alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
        } else {
            alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, intent)
        }
    }

    // -------------------------------------------------------- permissions

    fun canSeeApps(context: Context): Boolean {
        val ops = context.getSystemService(AppOpsManager::class.java) ?: return false
        @Suppress("DEPRECATION")
        val mode = ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName)
        return if (mode == AppOpsManager.MODE_DEFAULT) {
            context.checkSelfPermission(android.Manifest.permission.PACKAGE_USAGE_STATS) == PackageManager.PERMISSION_GRANTED
        } else {
            mode == AppOpsManager.MODE_ALLOWED
        }
    }

    fun canCover(context: Context): Boolean = Settings.canDrawOverlays(context)

    fun canLock(context: Context): Boolean = canSeeApps(context) && canCover(context)

    fun canStartOnTime(context: Context): Boolean = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
        context.getSystemService(AlarmManager::class.java)?.canScheduleExactAlarms() == true

    /** Android's page for one permission, most exact first: not every phone has them all. */
    fun settingsFor(context: Context, permission: String): List<Intent> {
        val app = Uri.parse("package:${context.packageName}")
        return when (permission) {
            "usage" -> listOf(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS, app), Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
            "overlay" -> listOf(
                Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, app), Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION),
            )
            "alarm" -> if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) emptyList() else {
                listOf(Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, app))
            }
            else -> emptyList()
        } + Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, app)
    }

    // --------------------------------------------------------------- apps

    /** Apps with an icon on the home screen, except [neverLocked]: package to name. */
    fun installedApps(context: Context): List<Pair<String, String>> {
        val pm = context.packageManager
        val never = neverLocked(context)
        return pm.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER), 0)
            .map { it.activityInfo }
            .filter { it.packageName !in never }
            .distinctBy { it.packageName }
            .map { it.packageName to it.applicationInfo.loadLabel(pm).toString() }
    }

    /**
     * What you need to use the phone, to call for help and to undo a lock.
     * Also checked while locking: a backup can come from another phone.
     */
    fun neverLocked(context: Context): Set<String> {
        val pm = context.packageManager
        fun handling(intent: Intent) = pm.queryIntentActivities(intent, 0).map { it.activityInfo.packageName }
        return buildSet {
            add(context.packageName)
            add("com.android.vending")
            add("com.android.systemui")
            addAll(handling(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)))
            addAll(handling(Intent(Settings.ACTION_SETTINGS)))
            addAll(handling(Intent(Intent.ACTION_DIAL)))
            context.getSystemService(TelecomManager::class.java)?.defaultDialerPackage?.let(::add)
        }
    }

    fun nameOf(context: Context, app: String): String = try {
        context.packageManager.run { getApplicationInfo(app, 0).loadLabel(this).toString() }
    } catch (_: PackageManager.NameNotFoundException) {
        app
    }

    /** A small PNG, or null when the app is gone. */
    fun icon(context: Context, app: String): ByteArray? = try {
        val size = (40 * context.resources.displayMetrics.density).toInt()
        val bitmap = context.packageManager.getApplicationIcon(app).toBitmap(size, size)
        ByteArrayOutputStream().also { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }.toByteArray()
    } catch (_: PackageManager.NameNotFoundException) {
        null
    }

    // ------------------------------------------------------------- breaks

    private fun prefs(context: Context) = context.getSharedPreferences("app_locks", Context.MODE_PRIVATE)

    fun breaks(context: Context): Breaks {
        val p = prefs(context)
        val day = p.getString("day", null)?.let(LocalDate::parse) ?: LocalDate.MIN
        val until = p.getStringSet("until", null).orEmpty().associate {
            it.substringBefore('=') to it.substringAfter('=').toLong()
        }
        return Breaks(day, p.getInt("used", 0), until)
    }

    /** Opens [app] for a few minutes. False when today's breaks are used up. */
    fun takeBreak(context: Context, app: String): Boolean {
        val next = breaks(context).take(app, LocalDate.now(), System.currentTimeMillis()) ?: return false
        prefs(context).edit {
            putString("day", "${next.day}")
            putInt("used", next.used)
            putStringSet("until", next.until.map { "${it.key}=${it.value}" }.toSet())
        }
        return true
    }
}

/** Start times, midnight, a restart and an app update. Clock changes come through the widgets. */
class AppLockReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) =
        WidgetUpdater.inBackground(goAsync()) { AppLocks.sync(context, canRetry = intent.action != AppLocks.CHECK) }
}
