package com.asmit.habit_builder.widget

import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import androidx.core.graphics.ColorUtils

/**
 * Draws the app's own habit icons for widgets, from the Material icon font that
 * Flutter bundles. Keys and code points must match `habitIcons` in
 * lib/ui/common.dart; test/widget_icons_test.dart fails when they drift.
 */
object WidgetIcons {
    const val TASK = "task"
    const val CHORE = "chore"

    private val CODE_POINTS = mapOf(
        "check" to 0xe15a,
        "water" to 0xf0695,
        "book" to 0xf1c2,
        "fitness" to 0xe28d,
        "run" to 0xe1dc,
        "meditate" to 0xe56f,
        "sleep" to 0xeecb,
        "food" to 0xf316,
        "study" to 0xf33c,
        "code" to 0xe176,
        "art" to 0xef02,
        "music" to 0xf1fb,
        "money" to 0xf336,
        "nosmoke" to 0xe5c7,
        "plant" to 0xf17b,
        "heart" to 0xe25c,
        "sun" to 0xf4bc,
        "walk" to 0xe1e1,
        "pill" to 0xf1bf,
        "phone" to 0xe4af,
        "journal" to 0xf04f6,
        "clean" to 0xef56,
        "pets" to 0xf285,
        "language" to 0xe67b,
        "chart" to 0xf5a9,
        "block" to 0xe0e1,
        "task" to 0xe646,
        "chore" to 0xef56,
    )

    private var typeface: Typeface? = null

    @Synchronized
    private fun font(context: Context): Typeface? {
        if (typeface == null) {
            typeface = try {
                Typeface.createFromAsset(context.assets, "flutter_assets/fonts/MaterialIcons-Regular.otf")
            } catch (_: RuntimeException) {
                null
            }
        }
        return typeface
    }

    fun isNight(context: Context): Boolean =
        context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES

    /** Bright habit colours are too pale on a light widget. Same as `shownInLight` in palettes.dart. */
    private val SHOWN_IN_LIGHT = mapOf(
        0xFFF8777D.toInt() to 0xFFDF5A60.toInt(),
        0xFFFFA06A.toInt() to 0xFFDA631F.toInt(),
        0xFF75B1FF.toInt() to 0xFF3F86E4.toInt(),
        0xFFA48FFF.toInt() to 0xFF8973EB.toInt(),
        0xFFD387FF.toInt() to 0xFFB55EE8.toInt(),
        0xFF7ED8A1.toInt() to 0xFF409662.toInt(),
        0xFF68D7DD.toInt() to 0xFF369297.toInt(),
    )

    /** An icon in a habit's colour, on a light background. */
    fun onLight(color: Int): Int = SHOWN_IN_LIGHT[color] ?: color

    /** The same on a dark background: dark colours (brown, deep purple) get lighter. */
    fun onDark(color: Int): Int =
        if (color in SHOWN_IN_LIGHT) color else ColorUtils.blendARGB(color, Color.WHITE, 0.4f)

    fun bitmap(context: Context, key: String, color: Int, sizeDp: Int): Bitmap {
        val px = (sizeDp * context.resources.displayMetrics.density).toInt().coerceAtLeast(1)
        val bitmap = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
        val font = font(context) ?: return bitmap
        val glyph = String(Character.toChars(CODE_POINTS[key] ?: CODE_POINTS.getValue("check")))
        val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = font
            textSize = px.toFloat()
            textAlign = Paint.Align.CENTER
            this.color = color
        }
        val baseline = px / 2f - (paint.descent() + paint.ascent()) / 2f
        Canvas(bitmap).drawText(glyph, px / 2f, baseline, paint)
        return bitmap
    }
}
