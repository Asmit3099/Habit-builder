package com.asmit.habit_builder.alarm

import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import androidx.core.app.ServiceCompat

/**
 * Rings until every habit and to-do in it is answered, or for [RING_MS]. The
 * answers come from [AlarmActivity], from the notification, and from ticks in
 * the app. Use it on the main thread only, except for [keepOnly].
 */
class AlarmService : Service() {
    private class Ringing(val title: String, val canTick: Boolean)

    private val main = Handler(Looper.getMainLooper())
    private val ringing = linkedMapOf<String, Ringing>()
    private val sound by lazy { AlarmSound(this) }
    private var startId = 0
    private var startedAt = 0L

    /** Keeps the phone awake with the screen off, also when only the vibration runs. */
    private val awake by lazy {
        getSystemService(PowerManager::class.java).newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "HabitBuilder:alarm")
            .apply { setReferenceCounted(false) }
    }

    private val giveUp = Runnable {
        AlarmNotifications.missed(this, ringing.values.map { it.title }, startedAt)
        stopRinging()
    }

    val keys: Set<String> get() = ringing.keys.toSet()

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        this.startId = startId
        val ticks = intent?.getBooleanArrayExtra(TICKS)
        val titles = intent?.getStringArrayExtra(TITLES)
        intent?.getStringArrayExtra(KEYS)?.forEachIndexed { i, key ->
            ringing[key] = Ringing(titles?.getOrNull(i).orEmpty(), ticks?.getOrNull(i) == true)
        }
        startedAt = System.currentTimeMillis()
        try {
            ServiceCompat.startForeground(
                this, AlarmNotifications.RINGING, notification(alert = true),
                if (Build.VERSION.SDK_INT >= 34) ServiceInfo.FOREGROUND_SERVICE_TYPE_SYSTEM_EXEMPTED else 0,
            )
        } catch (e: RuntimeException) {
            // Without its notification there would be no way to stop it.
            Log.w("Alarms", "Not allowed to ring", e)
            giveUp.run()
            return START_NOT_STICKY
        }
        running = this
        awake.acquire(RING_MS + 10_000)
        sound.start()
        main.removeCallbacks(giveUp)
        main.postDelayed(giveUp, RING_MS)
        onChange?.invoke()
        return START_NOT_STICKY
    }

    private fun notification(alert: Boolean) = AlarmNotifications.ringing(
        this, ringing.values.map { it.title }, canTick = ringing.values.singleOrNull()?.canTick == true, alert,
    )

    fun snooze() {
        Alarms.snooze(this, keys)
        stopRinging()
    }

    /** From the notification, which only offers it when a single thing rings. */
    fun markDone() = keys.forEach(::markDone)

    fun markDone(key: String) {
        Alarms.markDone(this, key)
        drop(key)
    }

    /** Answered: the rest keeps ringing. */
    fun drop(key: String) = keep(keys - key)

    /** Everything else was finished somewhere else. Can be called from any thread. */
    fun keepOnly(open: Set<String>) {
        main.post { keep(open) }
    }

    private fun keep(open: Set<String>) {
        if (!ringing.keys.retainAll(open)) return
        if (ringing.isEmpty()) return stopRinging()
        AlarmNotifications.update(this, notification(alert = false))
        onChange?.invoke()
    }

    fun stopRinging() {
        silence()
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        // Not when another alarm is about to start here.
        stopSelfResult(startId)
        onChange?.invoke()
    }

    private fun silence() {
        if (running === this) running = null
        ringing.clear()
        main.removeCallbacks(giveUp)
        sound.stop()
        if (awake.isHeld) awake.release()
    }

    override fun onDestroy() {
        silence()
        onChange?.invoke()
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        /** After this it goes quiet and leaves a notification. */
        private const val RING_MS = 5 * 60_000L
        private const val KEYS = "keys"
        private const val TITLES = "titles"
        private const val TICKS = "ticks"

        /** Only while it rings. */
        @Volatile
        var running: AlarmService? = null
            private set

        /** The open alarm page. */
        var onChange: (() -> Unit)? = null

        fun intent(context: Context, items: List<AlarmItem>): Intent = Intent(context, AlarmService::class.java)
            .putExtra(KEYS, items.map { it.key }.toTypedArray())
            .putExtra(TITLES, items.map { it.title }.toTypedArray())
            .putExtra(TICKS, items.map { it.canTick }.toBooleanArray())
    }
}
