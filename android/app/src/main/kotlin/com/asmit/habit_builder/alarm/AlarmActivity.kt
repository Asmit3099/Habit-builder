package com.asmit.habit_builder.alarm

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.LayoutInflater
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import com.asmit.habit_builder.R
import com.asmit.habit_builder.widget.Habit
import com.asmit.habit_builder.widget.Task
import com.asmit.habit_builder.widget.WidgetActions
import com.asmit.habit_builder.widget.WidgetIcons
import com.asmit.habit_builder.widget.WidgetStore
import com.asmit.habit_builder.widget.WidgetUpdater

/**
 * The page of a ringing alarm, also over the lock screen: the time, a card for
 * everything that rings, Snooze and Stop. Closes itself when nothing rings.
 */
class AlarmActivity : Activity() {
    private class Card(val key: String, val habit: Habit?, val task: Task?, val line: String?)

    /** Android asks for the PIN before the app opens. The alarm is quiet by then. */
    private var unlocking = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        setContentView(R.layout.alarm)
        findViewById<Button>(R.id.stop).setOnClickListener { AlarmService.running?.stopRinging() ?: finish() }
        findViewById<Button>(R.id.snooze).apply {
            text = getString(R.string.alarm_snooze, Alarms.SNOOZE_MINUTES)
            setOnClickListener {
                val service = AlarmService.running ?: return@setOnClickListener finish()
                Toast.makeText(context, getString(R.string.alarm_snoozed, Alarms.SNOOZE_MINUTES), Toast.LENGTH_SHORT).show()
                service.snooze()
            }
        }
    }

    override fun onStart() {
        super.onStart()
        AlarmService.onChange = ::load
        load()
    }

    override fun onStop() {
        super.onStop()
        AlarmService.onChange = null
    }

    private fun load() {
        val keys = AlarmService.running?.keys.orEmpty()
        if (keys.isEmpty()) {
            if (!unlocking) finish()
            return
        }
        val context = applicationContext
        WidgetUpdater.inBackground(null) {
            val cards = WidgetStore.use(context) { store ->
                keys.map { key ->
                    val habit = Alarms.habitId(key)?.let(store::habit)
                    val line = habit?.let { WidgetUpdater.todayText(context, it, store.log(it.id), store) }
                    Card(key, habit, Alarms.taskId(key)?.let(store::task), line)
                }
            }
            // Without the cards the time, Snooze and Stop are still there.
            if (cards != null) runOnUiThread { show(cards) }
        }
    }

    private fun show(cards: List<Card>) {
        if (isFinishing) return
        val list = findViewById<LinearLayout>(R.id.cards)
        list.removeAllViews()
        val ringing = AlarmService.running?.keys.orEmpty()
        for (card in cards.filter { it.key in ringing }) {
            val view = LayoutInflater.from(this).inflate(R.layout.alarm_card, list, false)
            bind(view, card)
            list.addView(view)
        }
    }

    private fun bind(view: View, card: Card) {
        val habit = card.habit
        val color = when {
            habit == null -> getColor(R.color.widget_primary)
            WidgetIcons.isNight(this) -> WidgetIcons.onDark(habit.color)
            else -> WidgetIcons.onLight(habit.color)
        }
        view.findViewById<ImageView>(R.id.icon)
            .setImageBitmap(WidgetIcons.bitmap(this, habit?.icon ?: WidgetIcons.TASK, color, 28))
        view.findViewById<TextView>(R.id.name).text = habit?.name ?: card.task?.title
        view.findViewById<TextView>(R.id.subtitle).apply {
            text = card.line
            visibility = if (card.line == null) View.GONE else View.VISIBLE
        }
        view.findViewById<Button>(R.id.done).apply {
            // An amount, or survived and relapsed: that needs the app.
            val opens = habit != null && (habit.isMeasure || habit.isQuit)
            setText(
                when {
                    opens -> R.string.alarm_open
                    habit?.isCounted == true -> R.string.lock_add_one
                    else -> R.string.lock_mark_done
                },
            )
            setOnClickListener {
                isEnabled = false
                if (opens) open(card.key) else AlarmService.running?.markDone(card.key) ?: finish()
            }
        }
    }

    private fun open(key: String) {
        val go = {
            startActivity(WidgetActions.openAppIntent(this, Alarms.habitId(key)))
            unlocking = false
            load()
        }
        val lock = getSystemService(KeyguardManager::class.java)
        unlocking = true
        AlarmService.running?.drop(key)
        if (lock?.isKeyguardLocked != true) return go()
        lock.requestDismissKeyguard(
            this,
            object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = go()
                override fun onDismissCancelled() = gaveUp()
                override fun onDismissError() = gaveUp()
                private fun gaveUp() {
                    unlocking = false
                    load()
                }
            },
        )
    }

    companion object {
        fun intent(context: Context): Intent =
            Intent(context, AlarmActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)
    }
}
