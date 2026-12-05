package com.stoppdoom.stoppdoom.widget

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.os.Build
import com.stoppdoom.stoppdoom.MascotAccents
import com.stoppdoom.stoppdoom.R
import com.stoppdoom.stoppdoom.data.ActivityWidgetStats
import com.stoppdoom.stoppdoom.data.MascotMood
import java.text.NumberFormat

internal class ActivityWidgetArt(
    private val context: Context,
    private val kind: ActivityWidgetKind,
    private val stats: ActivityWidgetStats?,
    active: Boolean,
) {
    private val regular = runCatching {
        Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/Inter.ttf")
    }.getOrDefault(Typeface.DEFAULT)
    private val semibold = weight(600)
    private val heavy = weight(800)
    private val title = context.getString(kind.title)
    private val daily = stats?.daily
    private val hasActiveFeeds = active && daily?.enabledFeeds?.isNotEmpty() == true
    private val mood = daily?.takeIf { hasActiveFeeds && it.budget > 0 }
        ?.let { MascotMood.forUsage(it.views, it.budget) }
    private val number = NumberFormat.getIntegerInstance()
    private val reels = daily?.reels?.takeIf { it > 0 || active && "REELS" in daily.enabledFeeds }
    private val shorts = daily?.shorts?.takeIf { it > 0 || active && "SHORTS" in daily.enabledFeeds }
    private val views = if (reels == null && shorts == null) null else (reels ?: 0) + (shorts ?: 0)
    private val timeToday = stats?.dailyScrollMs?.lastOrNull() ?: if (hasActiveFeeds) 0L else null
    private val longest = stats?.longestSessionMs?.takeIf { it > 0 || hasActiveFeeds }
    private val value = when (kind) {
        ActivityWidgetKind.VIDEOS -> views?.let(number::format)
        ActivityWidgetKind.SCROLLING_TIME -> timeToday?.let(::duration)
        ActivityWidgetKind.LONGEST_SESSION -> longest?.let(::duration)
    }

    val description: String = when {
        value == null -> context.getString(R.string.activity_widget_no_data, title)
        kind == ActivityWidgetKind.VIDEOS -> context.getString(
            R.string.scroll_widget_accessibility, value, count(reels), count(shorts)
        )
        else -> context.getString(R.string.activity_widget_accessibility, title, value)
    }

    fun draw(dark: Boolean): Bitmap {
        val palette = MascotAccents.colors(context, mood, dark)
        val ink = MascotAccents.ink(dark)
        val bitmap = Bitmap.createBitmap(256, 256, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.color = palette.cardSurface
        canvas.drawRoundRect(0f, 0f, 256f, 256f, 34f, 34f, paint)
        text(canvas, paint, title, 26f, 49f, 22f, 204f, ink, semibold)
        text(canvas, paint, value ?: "—", 25f, 148f, 96f, 206f, ink, heavy)

        when (kind) {
            ActivityWidgetKind.VIDEOS -> {
                drawPlatforms(canvas, paint, ink, palette.cardSurface, palette.divider)
            }
            ActivityWidgetKind.SCROLLING_TIME -> {
                drawDays(canvas, paint, palette.progress, palette.divider)
                text(canvas, paint, context.getString(R.string.scrolling_time_widget_period),
                    26f, 231f, 14f, 204f, palette.secondaryText, semibold)
            }
            ActivityWidgetKind.LONGEST_SESSION -> {
                drawSessions(canvas, paint, palette.progress)
                text(canvas, paint, context.getString(R.string.today_widget_today),
                    26f, 231f, 17f, 204f, palette.secondaryText, semibold)
            }
        }
        return bitmap
    }

    private fun drawPlatforms(canvas: Canvas, paint: Paint, ink: Int, surface: Int, divider: Int) {
        paint.color = ink
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = 2.5f
        canvas.drawRoundRect(26f, 194f, 52f, 220f, 6f, 6f, paint)
        canvas.drawCircle(39f, 207f, 6f, paint)
        paint.style = Paint.Style.FILL
        canvas.drawCircle(46.5f, 199.5f, 1.6f, paint)
        text(canvas, paint, count(reels), 61f, 215f, 24f, 57f, ink, semibold)

        paint.color = divider
        canvas.drawRect(127f, 191f, 129f, 223f, paint)
        paint.color = ink
        canvas.save()
        canvas.rotate(-26f, 154f, 207f)
        canvas.drawRoundRect(140f, 195f, 167f, 207f, 6f, 6f, paint)
        canvas.drawRoundRect(140f, 207f, 167f, 219f, 6f, 6f, paint)
        canvas.restore()
        paint.color = surface
        canvas.drawPath(Path().apply {
            moveTo(151f, 202f)
            lineTo(159f, 207f)
            lineTo(151f, 212f)
            close()
        }, paint)
        text(canvas, paint, count(shorts), 175f, 215f, 24f, 55f, ink, semibold)
    }

    private fun drawDays(canvas: Canvas, paint: Paint, accent: Int, divider: Int) {
        val days = stats?.dailyScrollMs ?: return
        val max = days.filterNotNull().maxOrNull()?.coerceAtLeast(1) ?: return
        for ((index, elapsed) in days.withIndex()) {
            val left = 26f + 30f * index
            paint.color = if (elapsed == null) divider else accent
            val height = if (elapsed == null) 2f else 4f + 40f * (elapsed.toFloat() / max)
            canvas.drawRoundRect(left, 209f - height, left + 21f, 209f, 5f, 5f, paint)
        }
    }

    private fun drawSessions(canvas: Canvas, paint: Paint, accent: Int) {
        val sessions = stats?.recentSessionMs.orEmpty()
        if (sessions.isEmpty()) return
        val max = sessions.max().coerceAtLeast(1)
        fun y(value: Long) = 206f - 38f * (value.toFloat() / max)
        paint.color = accent
        if (sessions.size == 1) {
            canvas.drawCircle(128f, y(sessions.single()), 4f, paint)
            return
        }
        val step = 204f / (sessions.size - 1)
        val line = Path().apply {
            moveTo(26f, y(sessions.first()))
            for (index in 1..sessions.lastIndex) {
                val x = 26f + index * step
                val middle = x - step / 2
                cubicTo(middle, y(sessions[index - 1]), middle, y(sessions[index]), x, y(sessions[index]))
            }
        }
        paint.style = Paint.Style.STROKE
        paint.strokeCap = Paint.Cap.ROUND
        paint.strokeWidth = 3.5f
        canvas.drawPath(line, paint)
        paint.style = Paint.Style.FILL
    }

    private fun text(canvas: Canvas, paint: Paint, text: String, x: Float, y: Float,
                     size: Float, width: Float, color: Int, font: Typeface) {
        paint.color = color
        paint.typeface = font
        paint.textSize = size
        val measured = paint.measureText(text)
        if (measured > width) paint.textSize *= width / measured
        canvas.drawText(text, x, y, paint)
    }

    private fun count(value: Long?) = value?.let(number::format) ?: "—"

    private fun duration(elapsedMs: Long): String {
        val seconds = elapsedMs / 1000
        val minutes = seconds / 60
        return when {
            seconds < 60 -> context.getString(R.string.activity_widget_seconds, seconds)
            minutes < 60 -> context.getString(R.string.today_widget_minutes, minutes)
            else -> context.getString(R.string.activity_widget_hours_minutes, minutes / 60, minutes % 60)
        }
    }

    private fun weight(value: Int): Typeface = if (Build.VERSION.SDK_INT >= 28) {
        Typeface.create(regular, value, false)
    } else {
        Typeface.create(regular, Typeface.BOLD)
    }
}
