package com.asmit.habit_builder.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.ArrayAdapter
import android.widget.ImageView
import android.widget.ListView
import android.widget.TextView
import com.asmit.habit_builder.R

/** "Choose a habit": shown when a widget for one habit is added. */
class WidgetConfigActivity : Activity() {
    private var widgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Leaving without a choice must not add the widget.
        setResult(RESULT_CANCELED)
        widgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID) return finish()
        setContentView(R.layout.widget_config)
        findViewById<View>(R.id.open_app).setOnClickListener {
            startActivity(WidgetActions.openAppIntent(this))
            finish()
        }
        WidgetUpdater.inBackground(null) {
            val habits = WidgetStore.use(this) { store ->
                val logs = store.allLogs()
                store.habits().map {
                    it to currentStreak(it, logs[it.id] ?: HabitLog(), store.today, store.weekStartDay)
                }
            }.orEmpty()
            runOnUiThread { show(habits) }
        }
    }

    private fun show(habits: List<Pair<Habit, Int>>) {
        val list = findViewById<ListView>(R.id.list)
        list.visibility = if (habits.isEmpty()) View.GONE else View.VISIBLE
        findViewById<View>(R.id.empty).visibility = if (habits.isEmpty()) View.VISIBLE else View.GONE
        list.adapter = object : ArrayAdapter<Pair<Habit, Int>>(this, 0, habits) {
            override fun getView(position: Int, convertView: View?, parent: ViewGroup): View {
                val row = convertView ?: layoutInflater.inflate(R.layout.widget_config_row, parent, false)
                val (habit, streak) = habits[position]
                row.findViewById<TextView>(R.id.name).text = habit.name
                row.findViewById<TextView>(R.id.subtitle).text = when {
                    streak == 0 -> getString(R.string.widget_streak_start)
                    habit.countsWeeks -> getString(R.string.widget_streak_weeks, streak)
                    else -> getString(R.string.widget_streak_days, streak)
                }
                val color = if (WidgetIcons.isNight(context)) WidgetIcons.onDark(habit.color) else WidgetIcons.onLight(habit.color)
                row.findViewById<ImageView>(R.id.icon)
                    .setImageBitmap(WidgetIcons.bitmap(this@WidgetConfigActivity, habit.icon, color, 28))
                return row
            }
        }
        list.setOnItemClickListener { _, _, position, _ -> choose(habits[position].first) }
    }

    private fun choose(habit: Habit) {
        WidgetPrefs.setHabitId(this, widgetId, habit.id)
        val app = applicationContext
        WidgetUpdater.inBackground(null) { WidgetUpdater.updateAll(app) }
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        finish()
    }
}
