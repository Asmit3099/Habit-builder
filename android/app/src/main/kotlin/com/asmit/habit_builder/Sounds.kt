package com.asmit.habit_builder

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool

/** The short sounds for ticks. They follow the phone's silent mode. */
object Sounds {
    private var pool: SoundPool? = null
    private val loaded = mutableMapOf<Int, Int>()

    fun play(context: Context, resource: Int) {
        val pool = pool ?: create().also { pool = it }
        val id = loaded[resource]
        if (id == null) {
            // Played by the listener as soon as it is loaded.
            loaded[resource] = pool.load(context, resource, 1)
        } else {
            start(pool, id)
        }
    }

    private fun create(): SoundPool = SoundPool.Builder()
        .setMaxStreams(2)
        .setAudioAttributes(
            AudioAttributes.Builder()
                .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
                .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                .build(),
        )
        .build()
        .apply { setOnLoadCompleteListener { pool, id, status -> if (status == 0) start(pool, id) } }

    private fun start(pool: SoundPool, id: Int) {
        pool.play(id, 1f, 1f, 1, 0, 1f)
    }
}
