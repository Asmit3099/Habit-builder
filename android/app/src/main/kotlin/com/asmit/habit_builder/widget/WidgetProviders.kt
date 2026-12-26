package com.asmit.habit_builder.widget

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.os.Bundle

/** The widgets on offer. [key] is the name lib/services/native_bridge.dart uses. */
enum class WidgetKind(
    val key: String,
    val provider: Class<out AppWidgetProvider>,
    /** True when each widget shows one habit that the user picks. */
    val perHabit: Boolean,
) {
    CARD("card", HabitCardWidget::class.java, true),
    WEEK("week", HabitWeekWidget::class.java, true),
    PROGRESS("progress", HabitProgressWidget::class.java, true),
    LIST("list", HabitListWidget::class.java, false),
    TODAY("today", TodayTimelineWidget::class.java, false),
}

abstract class HabitWidgetProvider(private val kind: WidgetKind) : AppWidgetProvider() {

    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val pending = goAsync()
        WidgetUpdater.inBackground(pending) { WidgetUpdater.update(context, kind, ids) }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) = onUpdate(context, manager, intArrayOf(id))

    override fun onDeleted(context: Context, ids: IntArray) = WidgetPrefs.remove(context, ids)

    override fun onRestored(context: Context, oldIds: IntArray, newIds: IntArray) =
        WidgetPrefs.remap(context, oldIds, newIds)
}

class HabitCardWidget : HabitWidgetProvider(WidgetKind.CARD)
class HabitWeekWidget : HabitWidgetProvider(WidgetKind.WEEK)
class HabitProgressWidget : HabitWidgetProvider(WidgetKind.PROGRESS)
class HabitListWidget : HabitWidgetProvider(WidgetKind.LIST)
class TodayTimelineWidget : HabitWidgetProvider(WidgetKind.TODAY)

/** Remembers which habit each widget for one habit shows. */
object WidgetPrefs {
    private fun prefs(context: Context) = context.getSharedPreferences("home_widgets", Context.MODE_PRIVATE)

    fun habitId(context: Context, widgetId: Int): Int? =
        prefs(context).getInt("habit_$widgetId", -1).takeIf { it >= 0 }

    fun setHabitId(context: Context, widgetId: Int, habitId: Int) =
        prefs(context).edit().putInt("habit_$widgetId", habitId).apply()

    fun remove(context: Context, widgetIds: IntArray) {
        val edit = prefs(context).edit()
        widgetIds.forEach { edit.remove("habit_$it") }
        edit.apply()
    }

    /** Widget ids change when Android restores a backup on a new phone. */
    fun remap(context: Context, oldIds: IntArray, newIds: IntArray) {
        val habits = oldIds.map { habitId(context, it) }
        remove(context, oldIds)
        newIds.forEachIndexed { i, id -> habits.getOrNull(i)?.let { setHabitId(context, id, it) } }
    }
}
