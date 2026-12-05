package com.stoppdoom.stoppdoom.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import com.stoppdoom.stoppdoom.MainActivity
import com.stoppdoom.stoppdoom.MascotAccents
import com.stoppdoom.stoppdoom.R
import com.stoppdoom.stoppdoom.civilClock
import com.stoppdoom.stoppdoom.data.HistoryRepository
import com.stoppdoom.stoppdoom.data.MascotMood
import com.stoppdoom.stoppdoom.tracking.ProbeService
import java.text.NumberFormat

class TodayWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        publishFromBroadcast(context, ids)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        manager: AppWidgetManager,
        id: Int,
        options: Bundle,
    ) {
        publishFromBroadcast(context, intArrayOf(id))
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            REFRESH, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> publishFromBroadcast(context, widgetIds(context))
        }
    }

    override fun onDisabled(context: Context) {
        refreshIntent(context, PendingIntent.FLAG_NO_CREATE)?.let {
            context.getSystemService(AlarmManager::class.java).cancel(it)
            it.cancel()
        }
    }

    private fun publishFromBroadcast(context: Context, ids: IntArray) {
        if (ids.isEmpty()) return
        val pending = goAsync()
        publish(context.applicationContext, ids) { pending?.finish() }
    }

    internal companion object {
        private const val REFRESH = "com.stoppdoom.stoppdoom.widget.REFRESH_TODAY"
        private const val REFRESH_INTERVAL = 5 * 60_000L
        private const val WIDE_MIN_WIDTH = 224

        fun refresh(context: Context) {
            val app = context.applicationContext
            val ids = widgetIds(app)
            if (ids.isNotEmpty()) publish(app, ids)
        }

        private fun widgetIds(context: Context): IntArray = runCatching {
            AppWidgetManager.getInstance(context)
                .getAppWidgetIds(ComponentName(context, TodayWidget::class.java))
        }.getOrDefault(intArrayOf())

        private fun refreshIntent(context: Context, flags: Int): PendingIntent? =
            PendingIntent.getBroadcast(
                context, 0, Intent(context, TodayWidget::class.java).setAction(REFRESH),
                flags or PendingIntent.FLAG_IMMUTABLE
            )

        private fun schedule(context: Context, now: Long, midnight: Long) {
            if (widgetIds(context).isEmpty()) return
            val trigger = minOf(now + REFRESH_INTERVAL - now % REFRESH_INTERVAL, midnight)
            refreshIntent(context, PendingIntent.FLAG_UPDATE_CURRENT)?.let {
                // RTC is non-wakeup. Android may batch this inexact update.
                context.getSystemService(AlarmManager::class.java).set(AlarmManager.RTC, trigger, it)
            }
        }

        private fun publish(context: Context, ids: IntArray, done: () -> Unit = {}) {
            HistoryRepository.get(context).dailyWidgetStats { stats ->
                try {
                    val clock = civilClock()
                    val now = clock.getValue("now")
                    val midnight = clock.getValue("end")
                    val dayLength = (midnight - clock.getValue("start")).coerceAtLeast(1)
                    val remaining = (midnight - now).coerceIn(0, dayLength)
                    val fraction = remaining.toDouble() / dayLength
                    val minutes = remaining / 60_000
                    val duration = when {
                        minutes == 0L -> context.getString(R.string.today_widget_under_minute)
                        minutes < 60 -> context.getString(R.string.today_widget_minutes, minutes)
                        else -> context.getString(R.string.today_widget_hours_minutes, minutes / 60, minutes % 60)
                    }
                    val percent = NumberFormat.getPercentInstance().format(fraction)
                    val appearance = stats?.theme ?: "system"
                    val mood = stats?.takeIf { ProbeService.connected && it.budget > 0 }
                        ?.let { MascotMood.forUsage(it.views, it.budget) }
                    val art = TodayWidgetArt(context, duration, percent, fraction, mood)
                    val description = context.getString(R.string.today_widget_accessibility, duration, percent)
                    val openApp = PendingIntent.getActivity(
                        context, 1, Intent(context, MainActivity::class.java).addFlags(
                            Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                        ), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                    )

                    fun layout(wide: Boolean) = RemoteViews(context.packageName, R.layout.today_widget).apply {
                        if (appearance == "system" && Build.VERSION.SDK_INT >= 31) {
                            setIcon(R.id.today_widget_art, "setImageIcon",
                                Icon.createWithBitmap(art.draw(wide, dark = false)),
                                Icon.createWithBitmap(art.draw(wide, dark = true)))
                        } else {
                            setImageViewBitmap(R.id.today_widget_art, art.draw(wide, MascotAccents.isDark(context, appearance)))
                        }
                        setViewVisibility(R.id.today_widget_loading, View.GONE)
                        setContentDescription(R.id.today_widget_root, description)
                        setOnClickPendingIntent(R.id.today_widget_root, openApp)
                    }

                    val manager = AppWidgetManager.getInstance(context)
                    val compact = layout(wide = false)
                    val wide = layout(wide = true)
                    if (Build.VERSION.SDK_INT >= 31) {
                        manager.updateAppWidget(ids, RemoteViews(mapOf(
                            SizeF(100f, 100f) to compact,
                            SizeF(WIDE_MIN_WIDTH.toFloat(), 100f) to wide
                        )))
                    } else {
                        for (id in ids) {
                            val width = manager.getAppWidgetOptions(id)
                                .getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
                            manager.updateAppWidget(id, if (width >= WIDE_MIN_WIDTH) wide else compact)
                        }
                    }
                    schedule(context, now, midnight)
                } catch (error: RuntimeException) {
                    Log.w("StoppdoomWidget", "Unable to publish the Today widget", error)
                } finally {
                    done()
                }
            }
        }
    }
}
