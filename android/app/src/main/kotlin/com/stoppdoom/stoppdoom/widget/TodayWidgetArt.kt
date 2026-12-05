package com.stoppdoom.stoppdoom.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Typeface
import com.stoppdoom.stoppdoom.MascotAccents
import com.stoppdoom.stoppdoom.R
import com.stoppdoom.stoppdoom.data.MascotMood

internal class TodayWidgetArt(
    private val context: Context,
    private val duration: String,
    private val percent: String,
    private val fraction: Double,
    private val mood: MascotMood?,
) {
    private val regular = runCatching {
        Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/Inter.ttf")
    }.getOrDefault(Typeface.DEFAULT)
    private val bold = Typeface.create(regular, Typeface.BOLD)

    fun draw(wide: Boolean, dark: Boolean): Bitmap {
        val width = if (wide) 560 else 256
        val bitmap = Bitmap.createBitmap(width, 256, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val palette = MascotAccents.colors(context, mood, dark)
        val ink = MascotAccents.ink(dark)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.color = palette.cardSurface
        canvas.drawRoundRect(0f, 0f, width.toFloat(), 256f, 38f, 38f, paint)
        val ringX = if (wide) 421f else 128f
        drawWidgetRing(canvas, paint, ringX, 128f, 101f, fraction, palette)

        fun text(value: String, x: Float, y: Float, size: Float, maxWidth: Float, color: Int, strong: Boolean = false) {
            paint.typeface = if (strong) bold else regular
            paint.textSize = size
            val measured = paint.measureText(value)
            if (measured > maxWidth) paint.textSize *= maxWidth / measured
            paint.color = color
            canvas.drawText(value, x, y, paint)
        }

        val today = context.getString(R.string.today_widget_today)
        val left = context.getString(R.string.today_widget_left)
        if (wide) {
            paint.textAlign = Paint.Align.LEFT
            text(today, 36f, 66f, 28f, 260f, ink, strong = true)
            text(duration, 36f, 133f, 67f, 260f, ink, strong = true)
            text(left, 36f, 171f, 27f, 260f, ink)
            text(context.getString(R.string.today_widget_midnight), 36f, 211f, 23f, 260f, palette.progress)
            paint.textAlign = Paint.Align.CENTER
            text(percent, ringX, 126f, 52f, 154f, palette.progress, strong = true)
            text(context.getString(R.string.today_widget_of_day), ringX, 157f, 21f, 150f, ink)
            text(context.getString(R.string.today_widget_remaining), ringX, 181f, 21f, 150f, ink)
        } else {
            paint.textAlign = Paint.Align.CENTER
            text(today, ringX, 91f, 24f, 152f, ink, strong = true)
            text(duration, ringX, 143f, 44f, 174f, ink, strong = true)
            text(left, ringX, 177f, 22f, 150f, ink)
        }
        return bitmap
    }
}
