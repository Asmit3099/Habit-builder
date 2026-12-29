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
import com.asmit.habit_builder.alarm.Alarms
import com.asmit.habit_builder.lock.AppLocks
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

    /** The row with survived and relapsed on a widget for one habit, in dp. */
    private const val ANSWERS_HEIGHT = 52
    private val TYPES = listOf(WidgetActions.HABIT, WidgetActions.TASK, WidgetActions.CHORE)

    /** For the pictures of many days, which can't follow the theme: clear on light and dark. */
    private const val PICTURE_SURVIVED = 0xFF43A047.toInt()
    private const val PICTURE_RELAPSED = 0xFFE53935.toInt()
    private const val PICTURE_OPEN = 0xFF808080.toInt()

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
        // A finished habit must not ring any more, and a new time has to be set.
        Alarms.sync(context)
        val manager = AppWidgetManager.getInstance(context)
        for (kind in WidgetKind.entries) {
            val ids = manager.getAppWidgetIds(ComponentName(context, kind.provider))
            if (ids.isNotEmpty()) update(context, kind, ids)
        }
        // Everything that changes a widget can also open or close a locked app.
        AppLocks.sync(context)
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
        WidgetKind.PROGRESS -> habitProgress(context, store, manager, id)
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
        WidgetKind.PROGRESS -> R.layout.widget_habit_progress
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
        val log = store.log(habit.id)
        views.bindHabitHeader(context, habit, log, store, pills = true)
        views.bindStreak(context, habit, log, store, narrow = true)
        views.setTaps(context, habit, log, store.today)
        views.setOnClickPendingIntent(android.R.id.background, WidgetActions.openApp(context, habit.id))
        views.setImageViewBitmap(R.id.grid, heatGrid(context, manager, widgetId, habit, log, store))
        return views
    }

    /** A ring that fills towards the goal, with the habit's button on it. */
    private fun habitProgress(
        context: Context,
        store: WidgetStore,
        manager: AppWidgetManager,
        widgetId: Int,
    ): RemoteViews {
        val views = newWidget(context, WidgetKind.PROGRESS)
        val habit = selectedHabit(context, store, widgetId) ?: return chooseHabit(context, views, widgetId)
        val log = store.log(habit.id)
        val today = store.today
        views.bindHabitHeader(context, habit, log, store, pills = true)
        views.setTaps(context, habit, log, today)
        views.setOnClickPendingIntent(android.R.id.background, WidgetActions.openApp(context, habit.id))

        fun of(goal: String) = context.getString(R.string.widget_of, goal)
        fun thisWeek(text: String) = context.getString(R.string.widget_two_lines, text, context.getString(R.string.widget_week_line))
        val reached: Double
        val goal: Double
        val under: String
        when {
            habit.isMeasure && habit.target != null -> {
                reached = if (habit.hasWeeklyAmount) weekAmount(log, today, store.weekStartDay) else log.amounts[today] ?: 0.0
                goal = habit.target
                under = of(formatAmount(goal, habit.unit)).let { if (habit.hasWeeklyAmount) thisWeek(it) else it }
            }
            habit.isMeasure -> {
                reached = log.amounts[today] ?: 0.0
                // Any amount is the goal.
                goal = reached.coerceAtLeast(1e-6)
                under = context.getString(R.string.widget_today_line, unitWord(habit.unit)).trim()
            }
            habit.isCounted -> {
                reached = timesOn(habit, log, today).toDouble()
                goal = habit.timesPerDay.toDouble()
                under = of(context.getString(R.string.widget_times_word, habit.timesPerDay))
            }
            else -> {
                reached = doneInWeek(log, today, store.weekStartDay).toDouble()
                goal = weekTarget(habit).toDouble()
                under = thisWeek(of(context.resources.getQuantityString(R.plurals.widget_days_word, goal.toInt(), goal.toInt())))
            }
        }
        views.setTextViewText(R.id.value, unitSign(habit.unit) + compactAmount(reached))
        views.setTextViewText(R.id.goal, under)
        views.setImageViewBitmap(R.id.ring, ring(context, manager, widgetId, habit, (reached / goal).coerceIn(0.0, 1.0)))
        return views
    }

    private fun ring(context: Context, manager: AppWidgetManager, widgetId: Int, habit: Habit, part: Double): Bitmap {
        val (width, height) = sizeOf(context, manager, widgetId)
        // Space left after the name and paddings in widget_habit_progress.xml.
        val answers = if (habit.isQuit) ANSWERS_HEIGHT else 0
        val dp = minOf(width - 24, height - 48 - answers).coerceIn(48, 240)
        val size = dp * context.resources.displayMetrics.density
        val bitmap = Bitmap.createBitmap(size.toInt(), size.toInt(), Bitmap.Config.ARGB_8888)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = size * 0.095f
            strokeCap = Paint.Cap.ROUND
            color = ColorUtils.setAlphaComponent(if (habit.isQuit) PICTURE_OPEN else habit.color, 0x33)
        }
        val inset = paint.strokeWidth / 2
        Canvas(bitmap).apply {
            drawOval(inset, inset, size - inset, size - inset, paint)
            paint.color = if (habit.isQuit) PICTURE_SURVIVED else habit.color
            if (part > 0) drawArc(inset, inset, size - inset, size - inset, -90f, (360 * part).toFloat(), false, paint)
        }
        return bitmap
    }

    private fun habitWeek(
        context: Context,
        store: WidgetStore,
        manager: AppWidgetManager,
        widgetId: Int,
    ): RemoteViews {
        val views = newWidget(context, WidgetKind.WEEK)
        val habit = selectedHabit(context, store, widgetId) ?: return chooseHabit(context, views, widgetId)
        val log = store.log(habit.id)
        val start = weekStartOf(store.today, store.weekStartDay)
        views.bindHabitHeader(context, habit, log, store)
        views.setViewVisibility(R.id.flame, View.GONE)
        val progress = when {
            habit.hasWeeklyAmount -> todayText(context, habit, log, store)!!
            habit.isMeasure -> context.getString(
                R.string.widget_this_week, formatAmount(weekAmount(log, store.today, store.weekStartDay), habit.unit),
            )
            else -> context.getString(
                R.string.widget_week_progress, doneInWeek(log, store.today, store.weekStartDay), weekTarget(habit),
            )
        }
        // A measured habit shows its focus time as its amount already.
        val focus = if (habit.isMeasure) 0 else store.focusMinutes(habit.id, start)
        val line = if (focus > 0) "$progress · ${context.getString(R.string.widget_focus_minutes, focus)}" else progress
        if (habit.isQuit) {
            // Two buttons leave less room; the days below say which week.
            val short = context.getString(
                R.string.widget_count, doneInWeek(log, store.today, store.weekStartDay), weekTarget(habit),
            )
            views.setSubtitle(short, line)
        } else {
            views.setSubtitle(line)
        }
        views.setTaps(context, habit, log, store.today)
        views.setOnClickPendingIntent(android.R.id.background, WidgetActions.openApp(context, habit.id))

        // Taller cells on a taller widget. 88dp: header, day letters and paddings.
        val cellHeight = (sizeOf(context, manager, widgetId).second - 88).coerceIn(36, 64)
        val spoken = DateTimeFormatter.ofPattern("EEEE d MMMM", Locale.getDefault())
        for (i in 0..6) {
            val day = start.plusDays(i.toLong())
            val status = dayStatus(habit, log, day, store.today, store.weekStartDay)
            val isDone = status == DayStatus.DONE
            val isToday = day == store.today
            val amount = log.amounts[day] ?: 0.0
            val shown = amount > 0 && (habit.isMeasure || !isDone)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setViewLayoutHeight(DAY_CELL[i], cellHeight.toFloat(), TypedValue.COMPLEX_UNIT_DIP)
            }
            views.setTextViewText(DAY_LABEL[i], letter(day))
            views.setTextColorRes(context, DAY_LABEL[i], if (isToday) R.color.widget_primary else R.color.widget_text_dim)
            views.bindDayCell(context, i, habit, status, isToday)
            val mark = if (shown) null else markFor(habit, status)
            views.setTextViewText(
                DAY_NUM[i],
                when {
                    shown -> compactAmount(amount)
                    mark != null -> ""
                    // Between amounts, a date would look like one.
                    habit.isMeasure || habit.isCounted -> "–"
                    else -> "${day.dayOfMonth}"
                },
            )
            if (isDone) {
                views.setTextColor(DAY_NUM[i], onColor(habit.color))
            } else {
                views.setTextColorRes(
                    context, DAY_NUM[i], if (day.isAfter(store.today)) R.color.widget_text_dim else R.color.widget_text,
                )
            }
            views.setViewVisibility(DAY_CHECK[i], if (mark != null) View.VISIBLE else View.GONE)
            views.setImageViewResource(DAY_CHECK[i], mark ?: R.drawable.widget_check)
            val palette = habitPalette(habit.color)
            views.tint(
                context, DAY_CHECK[i],
                when {
                    status == DayStatus.SLIP -> relapsed(context).fill.on()
                    isDone && habit.isQuit -> survived(context).fill.on()
                    isDone -> palette.fill.on()
                    else -> palette.line
                },
            )
            if (canTickOn(day, store.today)) {
                views.setOnClickPendingIntent(
                    DAY[i], WidgetActions.tap(context, habit.id, dayTapFor(habit, log, day), day),
                )
                views.setContentDescription(DAY[i], button(context, habit, log, store, day, day.format(spoken)).label)
            } else {
                // Replaces the tick this cell had last week.
                views.setOnClickPendingIntent(DAY[i], WidgetActions.openApp(context, habit.id))
                views.setContentDescription(
                    DAY[i], if (shown) "${day.format(spoken)}, ${formatAmount(amount, habit.unit)}" else day.format(spoken),
                )
            }
        }
        return views
    }

    /** The buttons of a widget for one habit. */
    private fun RemoteViews.setTaps(context: Context, habit: Habit, log: HabitLog, today: LocalDate) {
        if (habit.isQuit) {
            setOnClickPendingIntent(R.id.survived, WidgetActions.tap(context, habit.id, tapFor(habit, log, today)))
            setOnClickPendingIntent(R.id.relapsed, WidgetActions.tap(context, habit.id, relapseTapFor(log, today)))
        } else {
            setOnClickPendingIntent(R.id.tick, WidgetActions.tap(context, habit.id, tapFor(habit, log, today)))
        }
    }

    /** The same for a list row, which can only fill in what its list does. */
    private fun RemoteViews.setRowTaps(tap: Intent, relapse: Intent?) {
        setOnClickFillInIntent(R.id.tick, tap)
        setOnClickFillInIntent(R.id.survived, tap)
        if (relapse != null) setOnClickFillInIntent(R.id.relapsed, relapse)
    }

    private fun relapseExtras(habit: Habit, log: HabitLog, today: LocalDate): Intent? =
        if (habit.isQuit) WidgetActions.tapExtras(habit.id, relapseTapFor(log, today)) else null

    /** [pills]: survived and relapsed have a row of their own instead of two round buttons. */
    private fun RemoteViews.bindHabitHeader(
        context: Context, habit: Habit, log: HabitLog, store: WidgetStore, pills: Boolean = false,
    ) {
        setTextViewText(R.id.name, habit.name)
        val palette = habitPalette(habit.color)
        setImageViewBitmap(R.id.icon, WidgetIcons.bitmap(context, habit.icon, Color.WHITE, 26))
        tint(context, R.id.icon, palette.line)
        bindTick(context, palette, button(context, habit, log, store))
        bindAnswers(context, answers(habit, log, store.today), pills)
    }

    /** Where today stands. Null for a plain habit without a mark: its button says it. */
    fun todayText(context: Context, habit: Habit, log: HabitLog, store: WidgetStore): String? {
        val today = store.today
        if (today in log.rest) return context.getString(R.string.widget_rest_day)
        if (today in log.slips) return context.getString(R.string.widget_relapsed_today)
        if (habit.isQuit) return if (today in log.done) context.getString(R.string.widget_survived_today) else null
        if (habit.isCounted) return context.getString(R.string.widget_times, timesOn(habit, log, today), habit.timesPerDay)
        if (!habit.isMeasure) return null
        val amount = log.amounts[today] ?: 0.0
        if (habit.target == null) {
            return if (amount > 0) formatAmount(amount, habit.unit) else context.getString(R.string.widget_nothing_added)
        }
        val reached = if (habit.hasWeeklyAmount) weekAmount(log, today, store.weekStartDay) else amount
        val text = context.getString(
            R.string.widget_amount_of, formatNumber(reached, habit.unit), formatAmount(habit.target, habit.unit),
        )
        return if (habit.hasWeeklyAmount) context.getString(R.string.widget_this_week, text) else text
    }

    /** [narrow]: no room for the streak and an amount, so the amount goes first. */
    private fun RemoteViews.bindStreak(
        context: Context, habit: Habit, log: HabitLog, store: WidgetStore, narrow: Boolean = false,
    ) {
        val streak = currentStreak(habit, log, store.today, store.weekStartDay)
        val today = todayText(context, habit, log, store)
        val onlyToday = narrow && today != null && (habit.isMeasure || habit.isCounted)
        setViewVisibility(R.id.flame, if (streak > 0 && !onlyToday) View.VISIBLE else View.GONE)
        val full = context.getString(if (habit.countsWeeks) R.string.widget_streak_weeks else R.string.widget_streak_days, streak)
        when {
            // The flame says what the number is; read aloud it needs the word.
            streak > 0 && today != null -> setSubtitle(if (onlyToday) today else "$streak · $today", "$full, $today")
            streak > 0 -> setSubtitle(full)
            else -> setSubtitle(today ?: context.getString(R.string.widget_streak_start))
        }
    }

    private fun RemoteViews.setSubtitle(text: String, spoken: String = text) {
        setTextViewText(R.id.subtitle, text)
        setContentDescription(R.id.subtitle, spoken)
    }

    private class Button(val filled: Boolean, val icon: Int?, val label: String)

    private fun checkButton(context: Context, name: String, done: Boolean) = Button(
        done,
        if (done) R.drawable.widget_check else null,
        context.getString(if (done) R.string.widget_mark_undone else R.string.widget_mark_done, name),
    )

    /** How the button for a habit looks and what it says, [name] being the habit or the day. */
    private fun button(
        context: Context,
        habit: Habit,
        log: HabitLog,
        store: WidgetStore,
        day: LocalDate = store.today,
        name: String = habit.name,
    ): Button {
        val done = day in log.done
        val mark = markFor(habit, dayStatus(habit, log, day, store.today, store.weekStartDay))
        return when {
            habit.isMeasure -> Button(
                if (habit.hasWeeklyAmount) weekGoalMet(habit, log, day, store.weekStartDay) == true else done,
                R.drawable.widget_plus,
                context.getString(R.string.widget_add_to, name),
            )
            habit.isCounted -> Button(
                done,
                if (done) mark else R.drawable.widget_plus,
                context.getString(if (done) R.string.widget_take_back else R.string.widget_add_one, name),
            )
            habit.isQuit -> Button(
                done, mark,
                context.getString(
                    when (day) {
                        in log.done -> R.string.widget_day_survived
                        in log.slips -> R.string.widget_day_relapsed
                        else -> R.string.widget_day_open
                    },
                    name,
                ),
            )
            day in log.rest -> Button(false, mark, context.getString(R.string.widget_resting, name))
            else -> checkButton(context, name, done)
        }
    }

    /** The same marks as in the app: check, or shield for survived, dot for a rest day, cross for a relapse. */
    private fun markFor(habit: Habit, status: DayStatus): Int? = when (status) {
        DayStatus.DONE -> if (habit.isQuit) R.drawable.widget_shield else R.drawable.widget_check
        DayStatus.REST -> R.drawable.widget_dot
        DayStatus.SLIP -> R.drawable.widget_cross
        else -> null
    }

    /** Shape changes as well as colour, so "done" never relies on colour alone. */
    private fun RemoteViews.bindTick(context: Context, palette: Palette, button: Button) {
        setImageViewResource(R.id.tick_bg, if (button.filled) R.drawable.widget_circle else R.drawable.widget_ring)
        tint(context, R.id.tick_bg, if (button.filled) palette.fill else palette.line)
        setViewVisibility(R.id.tick_icon, if (button.icon != null) View.VISIBLE else View.GONE)
        setImageViewResource(R.id.tick_icon, button.icon ?: R.drawable.widget_check)
        tint(context, R.id.tick_icon, if (button.filled) palette.fill.on() else palette.line)
        setContentDescription(R.id.tick, button.label)
    }

    private class Answers(val name: String, val survived: Boolean, val relapsed: Boolean)

    private fun answers(habit: Habit, log: HabitLog, today: LocalDate): Answers? =
        if (habit.isQuit) Answers(habit.name, today in log.done, today in log.slips) else null

    /** Survived and relapsed take the place of the tick. The chosen one is filled. */
    private fun RemoteViews.bindAnswers(context: Context, answers: Answers?, pills: Boolean) {
        setViewVisibility(R.id.tick, if (answers == null) View.VISIBLE else View.GONE)
        setViewVisibility(R.id.answers, if (answers == null) View.GONE else View.VISIBLE)
        if (answers == null) return
        val full = if (pills) R.drawable.widget_pill else R.drawable.widget_circle
        val outline = if (pills) R.drawable.widget_pill_ring else R.drawable.widget_ring
        fun bind(view: Int, bg: Int, icon: Int, chosen: Boolean, colors: Palette, label: Int) {
            setImageViewResource(bg, if (chosen) full else outline)
            tint(context, bg, if (chosen) colors.fill else colors.line)
            tint(context, icon, if (chosen) colors.fill.on() else colors.line)
            val text = context.getString(label, answers.name)
            setContentDescription(view, if (chosen) context.getString(R.string.widget_chosen, text) else text)
        }
        bind(
            R.id.survived, R.id.survived_bg, R.id.survived_icon, answers.survived, survived(context), R.string.widget_survived,
        )
        bind(
            R.id.relapsed, R.id.relapsed_bg, R.id.relapsed_icon, answers.relapsed, relapsed(context), R.string.widget_relapsed,
        )
    }

    private fun RemoteViews.bindDayCell(context: Context, i: Int, habit: Habit, status: DayStatus, isToday: Boolean) {
        val slip = status == DayStatus.SLIP
        val colors = when {
            !habit.isQuit -> habitPalette(habit.color)
            slip -> relapsed(context)
            status == DayStatus.DONE -> survived(context)
            // Nothing said yet: a red or green habit colour would look like an answer.
            else -> palette(context, R.color.widget_text_dim)
        }
        tint(context, DAY_BG[i], colors.fill, cellAlpha(status))
        setViewVisibility(DAY_TODAY[i], if (isToday && status != DayStatus.DONE && !slip) View.VISIBLE else View.GONE)
        tint(context, DAY_TODAY[i], colors.line)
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
        log: HabitLog,
        store: WidgetStore,
    ): Bitmap {
        val (width, height) = sizeOf(context, manager, widgetId)
        // Space left after the header and paddings in widget_habit_card.xml.
        val gridWidth = (width - 28).coerceAtLeast(60).toFloat()
        // A quit habit has a lower header, and its two answers below it.
        val gridHeight = (height - if (habit.isQuit) 56 + ANSWERS_HEIGHT else 70).coerceAtLeast(40).toFloat()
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
        val open = if (habit.isQuit) PICTURE_OPEN else habit.color
        val outline = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = 1.5f * density
            color = open
        }
        val cross = Paint(outline).apply { color = Color.WHITE }
        val radius = size * 0.25f
        val first = weekStartOf(store.today, store.weekStartDay).minusWeeks(weeks - 1L)
        for (w in 0 until weeks) for (d in 0..6) {
            val day = first.plusDays(w * 7L + d)
            val status = dayStatus(habit, log, day, store.today, store.weekStartDay)
            if (status == DayStatus.FUTURE) continue
            val x = w * step
            val y = d * step
            fill.color = when {
                status == DayStatus.SLIP -> PICTURE_RELAPSED
                status == DayStatus.DONE && habit.isQuit -> PICTURE_SURVIVED
                else -> ColorUtils.setAlphaComponent(open, cellAlpha(status))
            }
            canvas.drawRoundRect(x, y, x + size, y + size, radius, radius, fill)
            if (status == DayStatus.REST) {
                fill.color = habit.color
                canvas.drawCircle(x + size / 2, y + size / 2, size * 0.16f, fill)
            } else if (status == DayStatus.SLIP) {
                val near = size * 0.3f
                val far = size - near
                canvas.drawLine(x + near, y + near, x + far, y + far, cross)
                canvas.drawLine(x + far, y + near, x + near, y + far, cross)
            }
            if (day == store.today && status != DayStatus.DONE && status != DayStatus.SLIP) {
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
        val logs = store.allLogs().withDefault { HabitLog() }
        val today = store.today
        val (due, later) = habits.partition { isDueToday(it, logs.getValue(it.id), today, store.weekStartDay) }
        val open = due.map { logs.getValue(it.id) }.filterNot { it.isMarked(today) }
        views.bindListHeader(context, R.string.widget_list_title, today, open.count { today in it.done }, open.size)
        val start = weekStartOf(today, store.weekStartDay)
        val rows = (due + later).take(MAX_ROWS).map { habit ->
            val log = logs.getValue(habit.id)
            val row = RemoteViews(context.packageName, R.layout.widget_habit_row)
            row.bindHabitHeader(context, habit, log, store)
            if (habit in due || currentStreak(habit, log, today, store.weekStartDay) > 0) {
                row.bindStreak(context, habit, log, store)
            } else {
                row.setViewVisibility(R.id.flame, View.GONE)
                row.setSubtitle(context.getString(R.string.widget_not_due))
            }
            for (i in 0..6) {
                val day = start.plusDays(i.toLong())
                val status = dayStatus(habit, log, day, today, store.weekStartDay)
                row.bindDayCell(context, i, habit, status, day == today)
                row.setTextViewText(DAY_NUM[i], letter(day))
                if (habit.isQuit && (status == DayStatus.DONE || status == DayStatus.SLIP)) {
                    row.setTextColorRes(context, DAY_NUM[i], R.color.widget_bg)
                } else if (status == DayStatus.DONE) {
                    row.setTextColor(DAY_NUM[i], onColor(habit.color))
                } else {
                    row.setTextColorRes(context, DAY_NUM[i], R.color.widget_text_dim)
                }
            }
            row.setRowTaps(
                WidgetActions.tapExtras(habit.id, tapFor(habit, log, today)), relapseExtras(habit, log, today),
            )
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
        val button: Button,
        val tap: Intent,
        /** False after a rest day or a relapse: nothing left to do, but not done. */
        val counts: Boolean = true,
        /** Only for a quit habit. */
        val answers: Answers? = null,
        val relapse: Intent? = null,
    )

    private fun todayTimeline(context: Context, store: WidgetStore, widgetId: Int): RemoteViews {
        val views = newWidget(context, WidgetKind.TODAY)
        val today = store.today
        val logs = store.allLogs().withDefault { HabitLog() }
        val accent = accentPalette(context)
        val entries = store.habits()
            .filter { isDueToday(it, logs.getValue(it.id), today, store.weekStartDay) }
            .map {
                val log = logs.getValue(it.id)
                Entry(
                    WidgetActions.HABIT, it.id, it.name, todayText(context, it, log, store) ?: "Habit", it.icon,
                    if (it.isQuit && today in log.done) survived(context) else habitPalette(it.color), it.reminderTime, overdue = false, priority = 1, done = today in log.done,
                    button = button(context, it, log, store),
                    tap = WidgetActions.tapExtras(it.id, tapFor(it, log, today)),
                    counts = !log.isMarked(today),
                    answers = answers(it, log, today),
                    relapse = relapseExtras(it, log, today),
                )
            } + store.tasksForToday().map {
            Entry(
                WidgetActions.TASK, it.id, it.title, if (it.priority == 2) "High priority" else "To-do",
                // Same as the app's full-day view (dayPlan in day_screen.dart).
                WidgetIcons.TASK, accent, it.dueTime ?: it.reminderTime,
                overdue = !it.done && it.dueDate != null && it.dueDate.isBefore(today), priority = it.priority, done = it.done,
                button = checkButton(context, it.title, it.done),
                tap = WidgetActions.tickExtras(WidgetActions.TASK, it.id, !it.done),
            )
        } + store.choresForToday().map {
            Entry(
                WidgetActions.CHORE, it.id, it.title, it.list, WidgetIcons.CHORE, accent, it.time,
                overdue = false, priority = 1, done = it.done,
                button = checkButton(context, it.title, it.done),
                tap = WidgetActions.tickExtras(WidgetActions.CHORE, it.id, !it.done),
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
        val next = sorted.firstOrNull { !it.done && it.counts && !it.overdue && it.time != null && it.time >= now }

        val open = entries.filter { it.counts }
        views.bindListHeader(context, R.string.widget_today_title, today, open.count { it.done }, open.size)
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
            row.bindTick(context, e.palette, e.button)
            row.bindAnswers(context, e.answers, pills = false)
            row.setRowTaps(e.tap, e.relapse)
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

    private fun accentPalette(context: Context) = palette(context, R.color.widget_primary)

    /** Green and red whatever the habit's own colour is. */
    private fun survived(context: Context) = palette(context, R.color.widget_survived)
    private fun relapsed(context: Context) = palette(context, R.color.widget_relapsed)

    private fun palette(context: Context, color: Int): Palette {
        fun of(night: Int): Int {
            val config = Configuration(context.resources.configuration)
            config.uiMode = (config.uiMode and Configuration.UI_MODE_NIGHT_MASK.inv()) or night
            return context.createConfigurationContext(config).getColor(color)
        }
        val tint = Tint(of(Configuration.UI_MODE_NIGHT_NO), of(Configuration.UI_MODE_NIGHT_YES))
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
        DayStatus.DONE, DayStatus.SLIP -> 0xFF
        DayStatus.PARTLY -> 0x80
        DayStatus.MISSED, DayStatus.PENDING -> 0x40
        DayStatus.REST, DayStatus.NOT_SCHEDULED, DayStatus.FUTURE -> 0x1A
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
