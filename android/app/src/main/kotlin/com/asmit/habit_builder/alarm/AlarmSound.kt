package com.asmit.habit_builder.alarm

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.provider.Settings
import android.util.Log
import com.asmit.habit_builder.R
import java.io.IOException

/**
 * Plays the phone's own alarm sound over and over, at the alarm volume. That
 * also works in silent mode, and in Do Not Disturb while it lets alarms through.
 */
class AlarmSound(private val context: Context) {
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ALARM)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
        .build()
    private val audio = context.getSystemService(AudioManager::class.java)
    private val vibrator = context.getSystemService(Vibrator::class.java)

    /** Pauses music while it rings. */
    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
        .setAudioAttributes(attributes)
        .build()
    private var player: MediaPlayer? = null
    private var on = false

    fun start() {
        if (on) return
        on = true
        @Suppress("DEPRECATION")
        vibrator?.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 600, 600), 0), attributes)
        // In the middle of a call it only vibrates.
        if (audio?.mode == AudioManager.MODE_IN_CALL || audio?.mode == AudioManager.MODE_IN_COMMUNICATION) return
        audio?.requestAudioFocus(focus)
        player = play { setDataSource(context, Settings.System.DEFAULT_ALARM_ALERT_URI) }
            // No alarm sound chosen on this phone, or its file is gone.
            ?: play { context.resources.openRawResourceFd(R.raw.success).use { setDataSource(it) } }
    }

    private fun play(source: MediaPlayer.() -> Unit): MediaPlayer? {
        val player = MediaPlayer()
        try {
            player.setAudioAttributes(attributes)
            player.setWakeMode(context, PowerManager.PARTIAL_WAKE_LOCK)
            player.source()
            player.isLooping = true
            player.prepare()
            player.start()
            return player
        } catch (e: IOException) {
            Log.w("Alarms", "Could not play the alarm sound", e)
        } catch (e: RuntimeException) {
            Log.w("Alarms", "Could not play the alarm sound", e)
        }
        player.release()
        return null
    }

    fun stop() {
        if (!on) return
        on = false
        player?.release()
        player = null
        vibrator?.cancel()
        audio?.abandonAudioFocusRequest(focus)
    }
}
