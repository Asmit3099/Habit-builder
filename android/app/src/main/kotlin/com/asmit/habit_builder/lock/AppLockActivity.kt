package com.asmit.habit_builder.lock

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import android.os.CountDownTimer
import android.os.PowerManager
import android.view.View
import android.widget.Button
import android.widget.ImageView
import android.widget.TextView
import android.widget.Toast
import android.window.OnBackInvokedDispatcher
import com.asmit.habit_builder.R
import com.asmit.habit_builder.widget.HabitLog
import com.asmit.habit_builder.widget.Tap
import com.asmit.habit_builder.widget.WidgetActions
import com.asmit.habit_builder.widget.WidgetAmountActivity
import com.asmit.habit_builder.widget.WidgetIcons
import com.asmit.habit_builder.widget.WidgetStore
import com.asmit.habit_builder.widget.WidgetSyncService
import com.asmit.habit_builder.widget.WidgetUpdater
import com.asmit.habit_builder.widget.tapFor
import com.asmit.habit_builder.widget.timesOn
import java.time.LocalDate

/**
 * Covers a locked app: what to do first, a button to tick it, and a way back.
 * Closes itself, and so uncovers the app, once nothing locks it any more.
 */
class AppLockActivity : Activity() {
    private lateinit var app: String
    private var wait: CountDownTimer? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        app = intent.getStringExtra(EXTRA_APP) ?: return finish()
        // Back would uncover the locked app for a moment.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            onBackInvokedDispatcher.registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, ::goHome)
        }
    }

    @Deprecated("Only called before Android 13")
    override fun onBackPressed() = goHome()

    override fun onStart() {
        super.onStart()
        isShowing = true
    }

    override fun onResume() {
        super.onResume()
        load()
    }

    override fun onStop() {
        super.onStop()
        isShowing = false
        stopWaiting()
        // Left for another app: the next visit starts fresh. When only the
        // screen went dark this page must stay, or the app shows underneath.
        val screenOn = getSystemService(PowerManager::class.java)?.isInteractive == true
        if (screenOn && !isChangingConfigurations) finish()
    }

    private fun load() {
        val context = applicationContext
        WidgetUpdater.inBackground(null) {
            val locks = AppLocks.active(context)
            val lock = locks?.firstOrNull { app in it.lock.packages }
            val left = AppLocks.breaks(context).left(LocalDate.now())
            runOnUiThread {
                when {
                    // The app is writing just now: ask again, don't open.
                    locks == null -> window.decorView.postDelayed({ if (!isFinishing) load() }, 300)
                    lock == null -> unlocked()
                    else -> show(lock, left)
                }
            }
        }
    }

    private fun unlocked() {
        if (isFinishing) return
        Toast.makeText(this, getString(R.string.lock_open_again, AppLocks.nameOf(this, app)), Toast.LENGTH_SHORT).show()
        finish()
    }

    private fun show(lock: ActiveLock, breaksLeft: Int) {
        if (isFinishing) return
        setContentView(R.layout.app_lock)
        val name = AppLocks.nameOf(this, app)
        findViewById<TextView>(R.id.title).text = getString(R.string.lock_title, name)
        findViewById<ImageView>(R.id.app_icon).setImageDrawable(
            try {
                packageManager.getApplicationIcon(app)
            } catch (_: PackageManager.NameNotFoundException) {
                null
            },
        )
        findViewById<TextView>(R.id.name).text = lock.target
        findViewById<TextView>(R.id.back).setOnClickListener { goHome() }
        findViewById<TextView>(R.id.focus).setOnClickListener {
            startActivity(WidgetActions.focusIntent(this, lock.lock.habitId, lock.lock.taskId))
            finish()
        }
        if (lock.habit != null) showHabit(lock) else showTask(lock)
        showBreak(name, breaksLeft)
    }

    private fun showHabit(lock: ActiveLock) {
        val habit = lock.habit ?: return
        val log = lock.log ?: HabitLog()
        val color = if (WidgetIcons.isNight(this)) WidgetIcons.onDark(habit.color) else WidgetIcons.onLight(habit.color)
        findViewById<ImageView>(R.id.icon).setImageBitmap(WidgetIcons.bitmap(this, habit.icon, color, 28))
        val today = LocalDate.now()
        val soFar = findViewById<TextView>(R.id.subtitle)
        val tap = tapFor(habit, log, today)
        val done = findViewById<Button>(R.id.done)
        done.setText(
            when (tap) {
                Tap.ASK -> R.string.lock_add_amount
                Tap.ADD -> R.string.lock_add_one
                else -> R.string.lock_mark_done
            },
        )
        done.setOnClickListener {
            if (tap == Tap.ASK) {
                // On top of this page, not in a task of its own: this page
                // looks again when the question closes.
                startActivity(
                    Intent(this, WidgetAmountActivity::class.java).putExtras(WidgetActions.tapExtras(habit.id, Tap.ASK)),
                )
            } else {
                done.isEnabled = false
                change { it.tapHabit(habit.id, it.today, tap) }
            }
        }
        val context = applicationContext
        WidgetUpdater.inBackground(null) {
            val text = WidgetStore.use(context) { WidgetUpdater.todayText(context, habit, log, it) }
                ?: getString(R.string.lock_not_done).takeIf { timesOn(habit, log, today) == 0 }
            runOnUiThread { soFar.text = text }
        }
    }

    private fun showTask(lock: ActiveLock) {
        val task = lock.task ?: return
        findViewById<ImageView>(R.id.icon)
            .setImageBitmap(WidgetIcons.bitmap(this, WidgetIcons.TASK, getColor(R.color.widget_primary), 28))
        findViewById<TextView>(R.id.subtitle).setText(R.string.lock_not_done)
        findViewById<Button>(R.id.done).apply {
            setText(R.string.lock_mark_done)
            setOnClickListener {
                isEnabled = false
                change { it.setTaskDone(task.id, true) }
            }
        }
    }

    private fun change(write: (WidgetStore) -> Unit) {
        val context = applicationContext
        WidgetUpdater.inBackground(null) {
            WidgetStore.use(context, write)
            WidgetUpdater.updateAll(context)
            WidgetSyncService.schedule(context)
        }
        load()
    }

    // -------------------------------------------------------------- break

    private fun showBreak(name: String, left: Int) {
        val button = findViewById<Button>(R.id.pause)
        val note = findViewById<TextView>(R.id.pause_note)
        stopWaiting()
        button.isEnabled = left > 0
        if (left == 0) {
            button.visibility = View.GONE
            note.text = getString(R.string.lock_no_breaks, Breaks.PER_DAY)
            return
        }
        button.text = getString(R.string.lock_break, Breaks.LENGTH_MINUTES)
        note.text = resources.getQuantityString(R.plurals.lock_breaks_left, left, left)
        button.setOnClickListener {
            button.isEnabled = false
            wait = object : CountDownTimer(Breaks.WAIT_SECONDS * 1000L, 200) {
                override fun onTick(leftMs: Long) {
                    button.text = getString(R.string.lock_wait, (leftMs + 999) / 1000)
                }

                override fun onFinish() {
                    button.isEnabled = true
                    button.text = getString(R.string.lock_open_now, name)
                    button.setOnClickListener {
                        if (AppLocks.takeBreak(this@AppLockActivity, app)) finish() else load()
                    }
                }
            }.start()
        }
    }

    private fun stopWaiting() {
        wait?.cancel()
        wait = null
    }

    private fun goHome() {
        startActivity(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        finish()
    }

    companion object {
        private const val EXTRA_APP = "app"

        @Volatile
        var isShowing = false
            private set

        fun intent(context: Context, app: String): Intent =
            Intent(context, AppLockActivity::class.java).putExtra(EXTRA_APP, app)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
    }
}
