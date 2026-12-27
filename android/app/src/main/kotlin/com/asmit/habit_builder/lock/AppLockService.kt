package com.asmit.habit_builder.lock

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import androidx.core.app.ServiceCompat
import com.asmit.habit_builder.R
import com.asmit.habit_builder.widget.WidgetActions
import java.time.LocalDateTime

/**
 * Runs only while an app is locked. With the screen on it looks once a second
 * which app is open and covers a locked one with [AppLockActivity]. What it
 * sees is compared and forgotten: nothing is stored or sent.
 */
class AppLockService : Service() {
    private val thread = HandlerThread("AppLocks").apply { start() }
    private val handler = Handler(thread.looper)
    private val apps = ForegroundApps()
    private var lastLook = 0L

    private var locks: List<ActiveLock> = emptyList()
    private var closed: Set<String> = emptySet()
    private var validUntil: LocalDateTime = LocalDateTime.MIN

    private val screen = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            handler.removeCallbacks(look)
            if (intent.action == Intent.ACTION_SCREEN_ON) handler.post(look)
        }
    }

    private val look = object : Runnable {
        override fun run() {
            if (LocalDateTime.now() >= validUntil && !load()) return
            if (getSystemService(PowerManager::class.java)?.isInteractive != true) return
            closeLockedApps()
            handler.postDelayed(this, EVERY_MS)
        }
    }

    override fun onCreate() {
        super.onCreate()
        running = this
        // Android wants the notification at once, before the data is read.
        try {
            ServiceCompat.startForeground(
                this, NOTIFICATION, notification(getString(R.string.lock_notification_title), null),
                if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE else 0,
            )
        } catch (e: IllegalStateException) {
            // Android restarted the service at a moment when it may not run.
            Log.w("AppLocks", "Not allowed to run now", e)
            stopSelf()
        }
        registerReceiver(screen, IntentFilter(Intent.ACTION_SCREEN_ON).apply { addAction(Intent.ACTION_SCREEN_OFF) })
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        reload()
        return START_STICKY
    }

    /** Something was ticked or a lock was changed. */
    fun reload() {
        handler.post {
            handler.removeCallbacks(look)
            validUntil = LocalDateTime.MIN
            look.run()
        }
    }

    /** False when nothing is locked any more: the service then stops. */
    private fun load(): Boolean {
        val now = LocalDateTime.now()
        val found = if (AppLocks.canLock(this)) AppLocks.active(this, now) else emptyList()
        if (found == null) {
            // The app is writing. Keep the locks as they are and look again.
            return true
        }
        locks = found
        if (found.isEmpty()) {
            handler.removeCallbacks(look)
            stopSelf()
            return false
        }
        closed = found.flatMap { it.lock.packages }.toSet() - AppLocks.neverLocked(this)
        // Also notices a permission that was taken away.
        validUntil = minOf(nextChange(emptyList(), now), now.plusMinutes(1))
        showNotification(found)
        return true
    }

    private fun closeLockedApps() {
        val now = System.currentTimeMillis()
        // Events can arrive a little late, so look at the last seconds again.
        // The first time, find an app that has been open for a while.
        // Not from before the phone started: an app open at that moment never left.
        val first = lastLook == 0L || lastLook > now
        val from = if (first) now - minOf(FIRST_LOOK_MS, SystemClock.elapsedRealtime()) else lastLook - OVERLAP_MS
        lastLook = now
        val events = events(from, now + 1)
        val open = if (first) apps.first(events) else apps.after(events)
        if (AppLockActivity.isShowing) return
        val breaks = AppLocks.breaks(this)
        val app = open.lastOrNull { it in closed && !breaks.isOpen(it, now) } ?: return
        startActivity(AppLockActivity.intent(this, app))
    }

    private fun events(from: Long, to: Long): List<AppEvent> {
        val events = getSystemService(UsageStatsManager::class.java)?.queryEvents(from, to) ?: return emptyList()
        val event = UsageEvents.Event()
        return buildList {
            while (events.getNextEvent(event)) {
                // The same numbers as MOVE_TO_FOREGROUND and _BACKGROUND before Android 10.
                @Suppress("DEPRECATION")
                when (event.eventType) {
                    UsageEvents.Event.MOVE_TO_FOREGROUND -> add(AppEvent(event.packageName, true))
                    UsageEvents.Event.MOVE_TO_BACKGROUND -> add(AppEvent(event.packageName, false))
                }
            }
        }
    }

    // ------------------------------------------------------- notification

    private var shown: Pair<String, String?>? = null

    private fun showNotification(found: List<ActiveLock>) {
        val text = if (found.size == 1) {
            val names = found.first().lock.packages.map { AppLocks.nameOf(this, it) }.sorted()
            val rest = names.size - 1
            val title = if (rest == 0) getString(R.string.lock_title, names.first())
            else resources.getQuantityString(R.plurals.lock_title_more, rest, names.first(), rest)
            title to getString(R.string.lock_until, found.first().target)
        } else {
            getString(R.string.lock_notification_title) to
                getString(R.string.lock_until, found.map { it.target }.distinct().joinToString(", "))
        }
        if (text == shown) return
        shown = text
        getSystemService(NotificationManager::class.java)?.notify(NOTIFICATION, notification(text.first, text.second))
    }

    private fun notification(title: String, text: String?): Notification {
        getSystemService(NotificationManager::class.java)?.createNotificationChannel(
            NotificationChannel(CHANNEL, getString(R.string.lock_channel), NotificationManager.IMPORTANCE_LOW).apply {
                description = getString(R.string.lock_channel_description)
                setShowBadge(false)
            },
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_check)
            .setContentTitle(title)
            .setContentText(text)
            .setContentIntent(WidgetActions.openApp(this))
            .setOngoing(true)
            .setShowWhen(false)
            .setCategory(Notification.CATEGORY_SERVICE)
            .build()
    }

    override fun onDestroy() {
        running = null
        unregisterReceiver(screen)
        handler.removeCallbacksAndMessages(null)
        thread.quitSafely()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        private const val CHANNEL = "app_locks"
        private const val NOTIFICATION = 7401
        private const val EVERY_MS = 1_000L
        private const val OVERLAP_MS = 3_000L
        private const val FIRST_LOOK_MS = 6 * 60 * 60_000L

        @Volatile
        var running: AppLockService? = null
            private set
    }
}
