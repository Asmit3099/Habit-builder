package com.asmit.habit_builder.widget

import android.app.AlarmManager
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.os.Build
import android.text.format.DateFormat
import android.util.Log
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import androidx.core.graphics.ColorUtils
import androidx.core.widget.RemoteViewsCompat
import com.asmit.habit_builder.R
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.TextStyle
import java.util.Calendar
import java.util.Locale
import java.util.concurrent.Executors

/** Builds and pushes the content of every home screen widget. */
object WidgetUpdater {
    private const val MAX_ROWS = 40
    private val TYPES = listOf(WidgetActions.HABIT, WidgetActions.TASK, WidgetActions.CHORE)

    private val DAY = intArrayOf(R.id.day_0, R.id.day_1, R.id.day_2, R.id.day_3, R.id.day_4, R.id.day_5, R.id.day_6)
    private val DAY_LABEL = intArrayOf(
        R.id.day_label_0, R.id.day_label_1, R.id.day_label_2, R.id.day_label_3,
        R.id.day_label_4, R.id.day_label_5, R.id.day_label_6,
    )
    private val DAY_CELL = intArrayOf(
        R.id.day_cell_0, R.id.day_cell_1, R.id.day_cell_2, R.id.day_cell_3,
        R.id.day_cell_4, R.id.day_cell_5, R.id.day_cell_6,
    )
    private val DAY_BG = intArrayOf(
        R.id.day_bg_0, R.id.day_bg_1, R.id.day_bg_2, R.id.day_bg_3, R.id.day_bg_4, R.id.day_bg_5, R.id.day_bg_6,
    )
    private val DAY_TODAY = intArrayOf(
        R.id.day_today_0, R.id.day_today_1, R.id.day_today_2, R.id.day_today_3,
        R.id.day_today_4, R.id.day_today_5, R.id.day_today_6,
    )
    private val DAY_NUM = intArrayOf(
        R.id.day_num_0, R.id.day_num_1, R.id.day_num_2, R.id.day_num_3, R.id.day_num_4, R.id.day_num_5, R.id.day_num_6,
    )
    private val DAY_CHECK = intArrayOf(
        R.id.day_check_0, R.id.day_check_1, R.id.day_check_2, R.id.day_check_3,
        R.id.day_check_4, R.id.day_check_5, R.id.day_check_6,
    )

    private val executor = Executors.newSingleThreadExecutor()

    /** One worker thread, so ticks and redraws never overlap. */
    fun inBackground(pending: BroadcastReceiver.PendingResult?, work: () -> Unit) {
        executor.execute {
            try {
                work()
            } catch (e: RuntimeException) {
                Log.e("HabitWidgets", "Widget update failed", e)
            } finally {
                pending?.finish()
            }
        }
    }

    fun updateAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        for (kind in WidgetKind.entries) {
            val ids = manager.getAppWidgetIds(ComponentName(context, kind.provider))
            if (ids.isNotEmpty()) update(context, kind, ids)
        }
    }

    fun update(context: Context, kind: WidgetKind, ids: IntArray) {
        val manager = AppWidgetManager.getInstance(context)
        WidgetStore.use(context) { store ->
            for (id in ids) manager.updateAppWidget(id, build(context, store, manager, kind, id))
        } ?: ids.forEach { manager.updateAppWidget(it, noData(context, kind)) }
        scheduleMidnight(context)
    }

    private fun build(
        context: Context,
        store: WidgetStore,
        manager: AppWidgetManager,
        kind: WidgetKind,
        id: Int,
    ): RemoteViews = when (kind) {
        WidgetKind.CARD -> habitCard(context, store, manager, id)
        WidgetKind.WEEK -> habitWeek(context, store, manager, id)
        WidgetKind.LIST -> habitList(context, store, id)
        WidgetKind.TODAY -> todayTimeline(context, store, id)
    }

    /** Widgets roll over to the new day just after midnight. */
    private fun scheduleMidnight(context: Context) {
        val at = LocalDate.now().plusDays(1).atStartOfDay(ZoneId.systemDefault()).plusSeconds(5)
        context.getSystemService(AlarmManager::class.java)
            ?.set(AlarmManager.RTC, at.toInstant().toEpochMilli(), WidgetActions.midnight(context))
    }

    // -------------------------------------------------------------- empty

    private fun layoutOf(kind: WidgetKind) = when (kind) {
        WidgetKind.CARD -> R.layout.widget_habit_card
        WidgetKind.WEEK -> R.layout.widget_habit_week
        WidgetKind.LIST, WidgetKind.TODAY -> R.layout.widget_list
    }

    /**
     * Every widget starts here. Launchers apply an update to the views already
     * on screen, so whatever [showEmpty] hid stays hidden until it is shown again.
     */
    private fun newWidget(context: Context, kind: WidgetKind) =
        RemoteViews(context.packageName, layoutOf(kind)).apply {
            setViewVisibility(R.id.content, View.VISIBLE)
            setViewVisibility(R.id.empty, View.GONE)
        }

    private fun noData(context: Context, kind: WidgetKind) =
        newWidget(context, kind).apply {
            showEmpty(context.getString(R.string.widget_open_app), null)
            setOnClickPendingIntent(android.R.id.background, WidgetActions.openApp(context))
        }

    private fun RemoteViews.showEmpty(title: String, text: String?) {
        setViewVisibility(R.id.content, View.GONE)
        setViewVisibility(R.id.empty, View.VISIBLE)
        setTextViewText(R.id.empty_title, title)
        setTextViewText(R.id.empty_text, text ?: "")
        setViewVisibility(R.id.empty_text, if (text == null) View.GONE else View.VISIBLE)
    }

    // --------------------------------------------------------- one habit

    private fun selectedHabit(context: Context, store: WidgetStore, widgetId: Int): Habit? =
        WidgetPrefs.habitId(context, widgetId)?.let(store::habit)

    private fun chooseHabit(context: Context, views: RemoteViews, widgetId: Int) = views.apply {
        showEmpty(context.getString(R.string.widget_choose), null)
        setOnClickPendingIntent(android.R.id.background, WidgetActions.chooseHabit(context, widgetId))
    }

    private fun habitCard(
        context: Context,
        store: WidgetStore,
        manager: AppWidgetManager,
        widgetId: Int,
    ): RemoteViews {
        val views = newWidget(context, WidgetKind.CARD)
        val habit = selectedHabit(context, store, widgetId) ?: return chooseHabit(context, views, widgetId)
        val done = store.doneDates(habit.id)
        views.bindHabitHeader(context, habit, store.today in done)
        views.bindStreak(context, habit, currentStreak(habit, done, store.today, store.weekStartDay))
        views.setOnClickPendingIntent(R.id.tick, WidgetActions.tick(context, WidgetActions.HABIT, habit.id, store.today !in done))
        views.setOnClickPendingIntent(android.R.id.background, WidgetActions.openApp(context, habit.id))
        views.setImageViewBitmap(R.id.grid, heatGrid(context, manager, widgetId, habit, done, store))
        return views
    }

    private fun habitWeek(
        context: Context,
        store: WidgetStore,
        manager: AppWidgetManager,
        widgetId: Int,
    ): RemoteViews {
        val views = newWidget(context, WidgetKind.WEEK)
        val habit = selectedHabit(context, store, widgetId) ?: return chooseHabit(context, views, widgetId)
        val done = store.doneDates(habit.id)
        val start = weekStartOf(store.today, store.weekStartDay)
        views.bindHabitHeader(context, habit, store.today in done)
        views.setViewVisibility(R.id.flame, View.GONE)
        val progress = context.getString(
            R.string.widget_week_progress, doneInWeek(done, store.today, store.weekStartDay), weekTarget(habit),
        )
        val focus = store.focusMinutes(habit.id, start)
        views.setTextViewText(
            R.id.subtitle,
            if (focus > 0) "$progress · ${context.getString(R.string.widget_focus_minutes, focus)}" else progress,
        )
        views.setOnClickPendingIntent(R.id.tick, WidgetActions.tick(context, WidgetActions.HABIT, habit.id, store.today !in done))
        views.setOnClickPendingIntent(android.R.id.background, WidgetActions.openApp(context, habit.id))

        // Taller cells on a taller widget. 88dp: header, day letters and paddings.
        val cellHeight = (sizeOf(context, manager, widgetId).second - 88).coerceIn(36, 64)
        val spoken = DateTimeFormatter.ofPattern("EEEE d MMMM", Locale.getDefault())
        for (i in 0..6) {
            val day = start.plusDays(i.toLong())
            val isDone = day in done
            val isToday = day == store.today
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setViewLayoutHeight(DAY_CELL[i], cellHeight.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
            }
            views.setTextViewText(DAY_LABEL[i], letter(day))
            views.setTextColorRes(context, DAY_LABEL[i], if (isToday) R.color.widget_primary else R.color.widget_text_dim)
            views.bindDayCell(context, i, habit, dayStatus(habit, done, day, store.today, store.weekStartDay), isToday)
            views.setTextViewText(DAY_NUM[i], if (isDone) "" else "${day.dayOfMonth}")
            views.setTextColorRes(
                context, DAY_NUM[i], if (day.isAfter(store.today)) R.color.widget_text_dim else R.color.widget_text,
            )
            views.setViewVisibility(DAY_CHECK[i], if (isDone) View.VISIBLE else View.GONE)
            views.tint(context, DAY_CHECK[i], habitPalette(habit.color).fill.on())
            if (canTickOn(day, store.today)) {
                views.setOnClickPendingIntent(DAY[i], WidgetActions.tick(context, WidgetActions.HABIT, habit.id, !isDone, day))
                views.setContentDescription(
                    DAY[i],
                    context.getString(
                        if (isDone) R.string.widget_mark_undone else R.string.widget_mark_done, day.format(spoken),
                    ),
                )
            } else {
                // Replaces the tick this cell had last week.
                views.setOnClickPendingIntent(DAY[i], WidgetActions.openApp(context, habit.id))
                views.setContentDescription(DAY[i], day.format(spoken))
            }
        }
        return views
    }

    private fun RemoteViews.bindHabitHeader(context: Context, habit: Habit, doneToday: Boolean) {
        setTextViewText(R.id.name, habit.name)
        val palette = habitPalette(habit.color)
        setImageViewBitmap(R.id.icon, WidgetIcons.bitmap(context, habit.icon, Color.WHITE, 26))
        tint(context, R.id.icon, palette.line)
        bindTick(context, habit.name, palette, doneToday)
    }

    private fun RemoteViews.bindStreak(context: Context, habit: Habit, streak: Int) {
        setViewVisibility(R.id.flame, if (streak > 0) View.VISIBLE else View.GONE)
        val unit = if (habit.schedule == Schedule.TIMES_PER_WEEK) R.string.widget_streak_weeks else R.string.widget_streak_days
        setTextViewText(
            R.id.subtitle,
            if (streak > 0) context.getString(unit, streak) else context.getString(R.string.widget_streak_start),
        )
    }

    /** Shape changes as well as colour, so "done" never relies on colour alone. */
    private fun RemoteViews.bindTick(context: Context, name: String, palette: Palette, done: Boolean) {
        setImageViewResource(R.id.tick_bg, if (done) R.drawable.widget_circle else R.drawable.widget_ring)
        tint(context, R.id.tick_bg, if (done) palette.fill else palette.line)
        setViewVisibility(R.id.tick_icon, if (done) View.VISIBLE else View.GONE)
        tint(context, R.id.tick_icon, palette.fill.on())
        setContentDescription(
            R.id.tick, context.getString(if (done) R.string.widget_mark_undone else R.string.widget_mark_done, name),
        )
    }

    private fun RemoteViews.bindDayCell(context: Context, i: Int, habit: Habit, status: DayStatus, isToday: Boolean) {
        val palette = habitPalette(habit.color)
        tint(context, DAY_BG[i], palette.fill, cellAlpha(status))
        setViewVisibility(DAY_TODAY[i], if (isToday && status != DayStatus.DONE) View.VISIBLE else View.GONE)
        tint(context, DAY_TODAY[i], palette.line)
    }

    /** Width and height in dp for the current orientation. */
    private fun sizeOf(context: Context, manager: AppWidgetManager, widgetId: Int): Pair<Int, Int> {
        val options = manager.getAppWidgetOptions(widgetId)
        val landscape = context.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val width = options.getInt(
            if (landscape) AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH else AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH,
        )
        val height = options.getInt(
            if (landscape) AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT,
        )
        return (if (width > 0) width else 200) to (if (height > 0) height else 160)
    }

    /** Rows are weekdays, columns are weeks, newest on the right. */
    private fun heatGrid(
        context: Context,
        manager: AppWidgetManager,
        widgetId: Int,
        habit: Habit,
        done: Set<LocalDate>,
        store: WidgetStore,
    ): Bitmap {
        val (width, height) = sizeOf(context, manager, widgetId)
        // Space left after the header and paddings in widget_habit_card.xml.
        val gridWidth = (width - 28).coerceAtLeast(60).toFloat()
        val gridHeight = (height - 70).coerceAtLeast(40).toFloat()
        val gap = if (gridHeight < 90) 2f else 3f
        val cell = ((gridHeight - 6 * gap) / 7).coerceIn(4f, 16f)
        val weeks = ((gridWidth + gap) / (cell + gap)).toInt().coerceIn(4, 40)

        val density = context.resources.displayMetrics.density
        val step = (cell + gap) * density
        val size = cell * density
        val bitmap = Bitmap.createBitmap(
            (weeks * step - gap * density).toInt(), (7 * step - gap * density).toInt(), Bitmap.Config.ARGB_8888,
        )
        val canvas = Canvas(bitmap)
        val fill = Paint(Paint.ANTI_ALIAS_FLAG)
        val outline = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 1.5f * density
            color = habit.color
        }
        val radius = size * 0.25f
        val first = weekStartOf(store.today, store.weekStartDay).minusWeeks(weeks - 1L)
        for (w in 0 until weeks) for (d in 0..6) {
            val day = first.plusDays(w * 7L + d)
            val status = dayStatus(habit, done, day, store.today, store.weekStartDay)
            if (status == DayStatus.FUTURE) continue
            val x = w * step
            val y = d * step
            fill.color = ColorUtils.setAlphaComponent(habit.color, cellAlpha(status))
            canvas.drawRoundRect(x, y, x + size, y + size, radius, radius, fill)
            if (day == store.today && status != DayStatus.DONE) {
                val inset = outline.strokeWidth / 2
                canvas.drawRoundRect(x + inset, y + inset, x + size - inset, y + size - inset, radius, radius, outline)
            }
        }
        return bitmap
    }

    // -------------------------------------------------------------- lists

    private fun RemoteViews.bindListHeader(context: Context, title: Int, today: LocalDate, done: Int, total: Int) {
        val pattern = DateFormat.getBestDateTimePattern(Locale.getDefault(), "EEEMMMd")
        setTextViewText(R.id.title, context.getString(title))
        setTextViewText(R.id.date, today.format(DateTimeFormatter.ofPattern(pattern, Locale.getDefault())))
        setTextViewText(R.id.count, if (total == 0) "" else context.getString(R.string.widget_count, done, total))
        setOnClickPendingIntent(R.id.header, WidgetActions.openApp(context))
    }

    private fun RemoteViews.bindRows(context: Context, widgetId: Int, rows: List<Pair<Long, RemoteViews>>) {
        val items = RemoteViewsCompat.RemoteCollectionItems.Builder().setHasStableIds(true).setViewTypeCount(1)
        rows.forEach { (id, row) -> items.addItem(id, row) }
        RemoteViewsCompat.setRemoteAdapter(context, this, widgetId, R.id.list, items.build())
        setPendingIntentTemplate(R.id.list, WidgetActions.listTemplate(context))
    }

    private fun habitList(context: Context, store: WidgetStore, widgetId: Int): RemoteViews {
        val views = newWidget(context, WidgetKind.LIST)
        val habits = store.habits()
        if (habits.isEmpty()) {
            views.showEmpty(context.getString(R.string.widget_no_habits), context.getString(R.string.widget_open_app))
            views.setOnClickPendingIntent(android.R.id.background, WidgetActions.openApp(context))
            return views
        }
        val doneDates = store.allDoneDates()
        val today = store.today
        val (due, later) = habits.partition { isDueToday(it, doneDates[it.id].orEmpty(), today, store.weekStartDay) }
        views.bindListHeader(
            context, R.string.widget_list_title, today, due.count { today in doneDates[it.id].orEmpty() }, due.size,
        )
        val start = weekStartOf(today, store.weekStartDay)
        val rows = (due + later).take(MAX_ROWS).map { habit ->
            val done = doneDates[habit.id].orEmpty()
            val row = RemoteViews(context.packageName, R.layout.widget_habit_row)
            row.bindHabitHeader(context, habit, today in done)
            val streak = currentStreak(habit, done, today, store.weekStartDay)
            if (habit in due || streak > 0) {
                row.bindStreak(context, habit, streak)
            } else {
                row.setViewVisibility(R.id.flame, View.GONE)
                row.setTextViewText(R.id.subtitle, context.getString(R.string.widget_not_due))
            }
            for (i in 0..6) {
                val day = start.plusDays(i.toLong())
                val status = dayStatus(habit, done, day, today, store.weekStartDay)
                row.bindDayCell(context, i, habit, status, day == today)
                row.setTextViewText(DAY_NUM[i], letter(day))
                if (status == DayStatus.DONE) {
                    row.setTextColor(DAY_NUM[i], onColor(habit.color))
                } else {
                    row.setTextColorRes(context, DAY_NUM[i], R.color.widget_text_dim)
                }
            }
            row.setOnClickFillInIntent(R.id.tick, WidgetActions.tickExtras(WidgetActions.HABIT, habit.id, today !in done))
            row.setOnClickFillInIntent(R.id.row, Intent().putExtra(WidgetActions.EXTRA_HABIT_ID, habit.id))
            habit.id.toLong() to row
        }
        views.bindRows(context, widgetId, rows)
        return views
    }

    private data class Entry(
        val type: String,
        val id: Int,
        val title: String,
        val label: String,
        val icon: String,
        val palette: Palette,
        val time: Int?,
        val overdue: Boolean,
        val priority: Int,
        val done: Boolean,
    )

    private fun todayTimeline(context: Context, store: WidgetStore, widgetId: Int): RemoteViews {
        val views = newWidget(context, WidgetKind.TODAY)
        val today = store.today
        val doneDates = store.allDoneDates()
        val accent = accentPalette(context)
        val entries = store.habits()
            .filter { isDueToday(it, doneDates[it.id].orEmpty(), today, store.weekStartDay) }
            .map {
                Entry(
                    WidgetActions.HABIT, it.id, it.name, "Habit", it.icon, habitPalette(it.color), it.reminderTime,
                    overdue = false, priority = 1, done = today in doneDates[it.id].orEmpty(),
                )
            } + store.tasksForToday().map {
            Entry(
                WidgetActions.TASK, it.id, it.title, if (it.priority == 2) "High priority" else "To-do",
                WidgetIcons.TASK, accent, it.dueTime,
                overdue = !it.done && it.dueDate != null && it.dueDate.isBefore(today), priority = it.priority, done = it.done,
            )
        } + store.choresForToday().map {
            Entry(
                WidgetActions.CHORE, it.id, it.title, it.list, WidgetIcons.CHORE, accent, it.time,
                overdue = false, priority = 1, done = it.done,
            )
        }
        if (entries.isEmpty()) {
            views.showEmpty(context.getString(R.string.widget_nothing_today), context.getString(R.string.widget_open_app))
            views.setOnClickPendingIntent(android.R.id.background, WidgetActions.openApp(context))
            return views
        }
        // Overdue first, then by time, then "any time". Ticked items keep their
        // place so rows don't jump under the user's finger.
        val sorted = entries.sortedWith(
            compareByDescending<Entry> { it.overdue }.thenBy { it.time ?: Int.MAX_VALUE }.thenByDescending { it.priority },
        ).take(MAX_ROWS)
        val now = LocalTime.now().toSecondOfDay() / 60
        val next = sorted.firstOrNull { !it.done && !it.overdue && it.time != null && it.time >= now }

        views.bindListHeader(context, R.string.widget_today_title, today, entries.count { it.done }, entries.size)
        val rows = sorted.mapIndexed { i, e ->
            val row = RemoteViews(context.packageName, R.layout.widget_timeline_row)
            val time = e.time?.let { clock(context, it) }
            val whenText = when {
                e.overdue -> context.getString(R.string.widget_overdue)
                time == null -> context.getString(R.string.widget_any_time)
                e === next -> context.getString(R.string.widget_next, time)
                else -> time
            }
            row.setTextViewText(R.id.subtitle, "$whenText · ${e.label}")
            row.setTextColorRes(
                context, R.id.subtitle, if (e === next || e.overdue) R.color.widget_primary else R.color.widget_text_dim,
            )
            row.setTextViewText(R.id.name, e.title)
            row.setTextColorRes(context, R.id.name, if (e.done) R.color.widget_text_dim else R.color.widget_text)
            row.setViewVisibility(R.id.rail_top, if (i == 0) View.INVISIBLE else View.VISIBLE)
            row.setViewVisibility(R.id.rail_bottom, if (i == sorted.lastIndex) View.INVISIBLE else View.VISIBLE)
            row.tint(context, R.id.avatar, e.palette.fill, if (e.done) 0xFF else 0x33)
            row.setImageViewBitmap(R.id.icon, WidgetIcons.bitmap(context, e.icon, Color.WHITE, 20))
            row.tint(context, R.id.icon, if (e.done) e.palette.fill.on() else e.palette.line)
            row.bindTick(context, e.title, e.palette, e.done)
            row.setOnClickFillInIntent(R.id.tick, WidgetActions.tickExtras(e.type, e.id, !e.done))
            row.setOnClickFillInIntent(
                R.id.row,
                Intent().apply { if (e.type == WidgetActions.HABIT) putExtra(WidgetActions.EXTRA_HABIT_ID, e.id) },
            )
            TYPES.indexOf(e.type) * 1_000_000_000L + e.id to row
        }
        views.bindRows(context, widgetId, rows)
        return views
    }

    // ------------------------------------------------------------ helpers

    private fun letter(day: LocalDate) = day.dayOfWeek.getDisplayName(TextStyle.NARROW, Locale.getDefault())

    private fun clock(context: Context, minutes: Int): String {
        val time = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, minutes / 60)
            set(Calendar.MINUTE, minutes % 60)
        }
        return DateFormat.getTimeFormat(context).format(time.time)
    }

    /** Same rule as `onHabitColor` in palettes.dart: white while it is clear enough, otherwise near-black. */
    private fun onColor(color: Int) =
        if (ColorUtils.calculateContrast(Color.WHITE, color) >= 3) Color.WHITE else 0xFF0A0A0A.toInt()

    /** The same colour for light and for dark mode. */
    private class Tint(val day: Int, val night: Int) {
        fun on() = Tint(onColor(day), onColor(night))
    }

    /** [fill] for solid shapes, [line] for icons and rings on the widget background. */
    private class Palette(val fill: Tint, val line: Tint)

    private fun habitPalette(color: Int) =
        Palette(Tint(color, color), Tint(WidgetIcons.onLight(color), WidgetIcons.onDark(color)))

    private fun accentPalette(context: Context): Palette {
        fun primary(night: Int): Int {
            val config = Configuration(context.resources.configuration)
            config.uiMode = (config.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or night
            return context.createConfigurationContext(config).getColor(R.color.widget_primary)
        }
        val tint = Tint(primary(Configuration.UI_MODE_NIGHT_NO), primary(Configuration.UI_MODE_NIGHT_YES))
        return Palette(tint, tint)
    }

    /**
     * Colours a white shape or icon. See-through shapes use [alpha]: a
     * translucent colour would be mixed with the white instead of the widget.
     */
    private fun RemoteViews.tint(context: Context, view: Int, tint: Tint, alpha: Int = 0xFF) {
        setInt(view, "setImageAlpha", alpha)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            setColorInt(view, "setColorFilter", tint.day, tint.night)
        } else {
            setInt(view, "setColorFilter", if (WidgetIcons.isNight(context)) tint.night else tint.day)
        }
    }

    private fun cellAlpha(status: DayStatus): Int = when (status) {
        DayStatus.DONE -> 0xFF
        DayStatus.MISSED, DayStatus.PENDING -> 0x40
        DayStatus.NOT_SCHEDULED, DayStatus.FUTURE -> 0x1A
    }

    /** On Android 12+ the launcher re-reads the colour when the theme changes. */
    private fun RemoteViews.setTextColorRes(context: Context, view: Int, color: Int) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            setColor(view, "setTextColor", color)
        } else {
            setTextColor(view, context.getColor(color))
        }
    }
}
