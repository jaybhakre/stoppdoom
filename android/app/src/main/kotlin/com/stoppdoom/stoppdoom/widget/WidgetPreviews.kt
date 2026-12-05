package com.stoppdoom.stoppdoom.widget

import android.annotation.TargetApi
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProviderInfo
import android.content.ComponentName
import android.content.Context
import android.graphics.Bitmap
import android.graphics.drawable.Icon
import android.os.Build
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import com.stoppdoom.stoppdoom.R
import com.stoppdoom.stoppdoom.data.ActivityWidgetStats
import com.stoppdoom.stoppdoom.data.DailyWidgetStats
import com.stoppdoom.stoppdoom.data.MascotMood
import java.text.NumberFormat

internal object WidgetPreviews {
    private var started = false

    // Called on the main thread. Publish at most once per process, independently of placed widgets.
    fun publish(context: Context) {
        if (Build.VERSION.SDK_INT < 35 || started) return
        started = true
        Thread({ publishExamples(context) }, "stoppdoom-widget-previews").start()
    }

    @TargetApi(35)
    private fun publishExamples(context: Context) {
        val manager = AppWidgetManager.getInstance(context) ?: return
        val category = AppWidgetProviderInfo.WIDGET_CATEGORY_HOME_SCREEN

        fun publishPreview(
            provider: Class<*>, layout: Int, rootId: Int, artId: Int, loadingId: Int,
            draw: (Boolean) -> Bitmap,
        ) {
            try {
                val views = RemoteViews(context.packageName, layout).apply {
                    setIcon(artId, "setImageIcon", Icon.createWithBitmap(draw(false)),
                        Icon.createWithBitmap(draw(true)))
                    setViewVisibility(loadingId, View.GONE)
                    setContentDescription(rootId, context.getString(R.string.widget_preview_example))
                }
                manager.setWidgetPreview(ComponentName(context, provider), category, views)
            } catch (error: RuntimeException) {
                Log.w("StoppdoomWidget", "Unable to publish preview for ${provider.simpleName}", error)
            }
        }

        // The launcher can cache these previews. Use examples instead of private or stale history.
        val example = ActivityWidgetStats(
            daily = DailyWidgetStats(63L, 7L, setOf("REELS", "SHORTS"), 200L, "system"),
            dailyScrollMs = listOf(null, null, null, null, 15_000L, 126_000L, 360_000L),
            longestSessionMs = 60_000L,
            recentSessionMs = listOf(4_000L, 20_000L, 7_000L, 9_000L, 60_000L, 28_000L),
        )
        for (kind in ActivityWidgetKind.entries) {
            val art = ActivityWidgetArt(context, kind, example, active = true)
            publishPreview(kind.provider, R.layout.scroll_widget, R.id.scroll_widget_root, R.id.scroll_widget_art,
                R.id.scroll_widget_loading, art::draw)
        }

        val fraction = (5 * 60 + 42) / (24.0 * 60)
        val todayArt = TodayWidgetArt(context,
            context.getString(R.string.today_widget_hours_minutes, 5, 42),
            NumberFormat.getPercentInstance().format(fraction), fraction, MascotMood.forUsage(70L, 200L))
        publishPreview(TodayWidget::class.java, R.layout.today_widget, R.id.today_widget_root, R.id.today_widget_art,
            R.id.today_widget_loading) { dark -> todayArt.draw(wide = false, dark = dark) }
    }
}
