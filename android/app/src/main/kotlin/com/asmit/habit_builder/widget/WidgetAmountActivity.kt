package com.asmit.habit_builder.widget

import android.app.Activity
import android.os.Bundle
import android.view.View
import android.view.inputmethod.EditorInfo
import android.view.inputmethod.InputMethodManager
import android.widget.Button
import android.widget.EditText
import android.widget.ImageView
import android.widget.TextView
import com.asmit.habit_builder.R
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import java.util.Locale

/**
 * "How much?" in a small window over the home screen: opened by the plus
 * button of a measurable habit. Can also replace or reset the day's amount.
 */
class WidgetAmountActivity : Activity() {
    private var habitId = -1
    private lateinit var day: LocalDate

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        habitId = intent.getIntExtra(WidgetActions.EXTRA_ID, -1)
        day = intent.getStringExtra(WidgetActions.EXTRA_DAY)?.let(LocalDate::parse) ?: LocalDate.now()
        WidgetUpdater.inBackground(null) {
            val found = WidgetStore.use(this) { store ->
                store.habit(habitId)?.takeIf { it.isMeasure }?.let { habit ->
                    val log = store.log(habitId)
                    val amount = log.amounts[day] ?: 0.0
                    val line = if (day == store.today) {
                        WidgetUpdater.todayText(this, habit, log, store)
                    } else {
                        val date = day.format(DateTimeFormatter.ofPattern("EEE d MMM", Locale.getDefault()))
                        "$date · ${formatAmount(amount, habit.unit)}"
                    }
                    Triple(habit, amount, line)
                }
            }
            runOnUiThread { if (found == null) finish() else show(found.first, found.second, found.third) }
        }
    }

    private fun show(habit: Habit, soFar: Double, line: String?) {
        if (isFinishing) return
        setContentView(R.layout.widget_amount)
        val color = if (WidgetIcons.isNight(this)) WidgetIcons.onDark(habit.color) else WidgetIcons.onLight(habit.color)
        findViewById<ImageView>(R.id.icon).setImageBitmap(WidgetIcons.bitmap(this, habit.icon, color, 28))
        findViewById<TextView>(R.id.name).text = habit.name
        findViewById<TextView>(R.id.subtitle).text = line
        findViewById<TextView>(R.id.unit).text = unitSign(habit.unit) + unitWord(habit.unit)

        for ((id, times) in listOf(R.id.quick_1 to 1, R.id.quick_2 to 2, R.id.quick_4 to 4)) {
            val amount = habit.quickAdd * times
            findViewById<Button>(id).apply {
                text = getString(R.string.widget_quick, formatAmount(amount, habit.unit))
                setOnClickListener { save { it + amount } }
            }
        }
        val field = findViewById<EditText>(R.id.amount)
        fun typed(use: (Double) -> Unit) {
            val amount = parseAmount(field.text.toString())
            if (amount == null) field.requestFocus() else use(amount)
        }
        val add = { typed { amount -> save { it + amount } } }
        findViewById<View>(R.id.add).setOnClickListener { add() }
        field.setOnEditorActionListener { _, action, _ ->
            if (action == EditorInfo.IME_ACTION_DONE) add()
            true
        }
        // Nothing to replace or reset on an empty day.
        findViewById<View>(R.id.change).visibility = if (soFar > 0) View.VISIBLE else View.GONE
        findViewById<View>(R.id.set_total).setOnClickListener { typed { amount -> save { amount } } }
        findViewById<View>(R.id.reset).setOnClickListener { save { 0.0 } }
        field.requestFocus()
        field.post { getSystemService(InputMethodManager::class.java)?.showSoftInput(field, 0) }
    }

    private fun save(change: (Double) -> Double) {
        val app = applicationContext
        WidgetUpdater.inBackground(null) {
            WidgetStore.use(app) { it.changeAmount(habitId, day, change) }
            WidgetUpdater.updateAll(app)
            WidgetSyncService.schedule(app)
        }
        finish()
    }
}
