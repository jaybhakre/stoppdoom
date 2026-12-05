package com.stoppdoom.stoppdoom.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.View
import android.widget.RemoteViews
import com.stoppdoom.stoppdoom.MainActivity
import com.stoppdoom.stoppdoom.MascotAccents
import com.stoppdoom.stoppdoom.R
import com.stoppdoom.stoppdoom.data.HistoryRepository
import com.stoppdoom.stoppdoom.tracking.ProbeService

class ScrollWidget : ActivityWidgetProvider(ActivityWidgetKind.VIDEOS)
class ScrollingTimeWidget : ActivityWidgetProvider(ActivityWidgetKind.SCROLLING_TIME)
class LongestSessionWidget : ActivityWidgetProvider(ActivityWidgetKind.LONGEST_SESSION)

internal enum class ActivityWidgetKind(val title: Int) {
    VIDEOS(R.string.scroll_widget_name),
    SCROLLING_TIME(R.string.scrolling_time_widget_name),
    LONGEST_SESSION(R.string.longest_session_widget_name);

    val provider: Class<out AppWidgetProvider>
        get() = when (this) {
            VIDEOS -> ScrollWidget::class.java
            SCROLLING_TIME -> ScrollingTimeWidget::class.java
            LONGEST_SESSION -> LongestSessionWidget::class.java
        }
}

abstract class ActivityWidgetProvider internal constructor(
    private val kind: ActivityWidgetKind,
) : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        updateFromBroadcast(context, ids)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_MY_PACKAGE_REPLACED ->
                updateFromBroadcast(context, widgetIds(context, kind))
        }
    }

    private fun updateFromBroadcast(context: Context, ids: IntArray) {
        if (ids.isEmpty()) return
        val pending = goAsync()
        update(context.applicationContext, mapOf(kind to ids)) { pending?.finish() }
    }

    internal companion object {
        private val main = Handler(Looper.getMainLooper())
        private val pendingKinds = mutableSetOf<ActivityWidgetKind>()

        // Repository callbacks arrive on the main thread. Batch writes that settle close together.
        fun refresh(context: Context, includeVideos: Boolean = true) {
            val app = context.applicationContext
            val kinds = ActivityWidgetKind.entries.filter { kind ->
                (includeVideos || kind != ActivityWidgetKind.VIDEOS) && widgetIds(app, kind).isNotEmpty()
            }
            if (kinds.isEmpty()) return
            val alreadyScheduled = pendingKinds.isNotEmpty()
            pendingKinds.addAll(kinds)
            if (!alreadyScheduled) main.postDelayed({
                val targets = pendingKinds.associateWith { widgetIds(app, it) }
                    .filterValues { it.isNotEmpty() }
                pendingKinds.clear()
                if (targets.isNotEmpty()) update(app, targets)
            }, 350)
        }

        private fun widgetIds(context: Context, kind: ActivityWidgetKind): IntArray =
            runCatching {
                AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, kind.provider))
            }.getOrDefault(intArrayOf())

        private fun update(
            context: Context,
            targets: Map<ActivityWidgetKind, IntArray>,
            done: () -> Unit = {},
        ) {
            HistoryRepository.get(context).activityWidgetStats { stats ->
                try {
                    val appearance = stats?.daily?.theme ?: "system"
                    val manager = AppWidgetManager.getInstance(context)
                    val openApp = PendingIntent.getActivity(
                        context, 0, Intent(context, MainActivity::class.java).addFlags(
                            Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
                        ), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                    )
                    for ((kind, ids) in targets) {
                        val art = ActivityWidgetArt(context, kind, stats, ProbeService.connected)
                        val views = RemoteViews(context.packageName, R.layout.scroll_widget)
                        if (appearance == "system" && Build.VERSION.SDK_INT >= 31) {
                            views.setIcon(R.id.scroll_widget_art, "setImageIcon",
                                Icon.createWithBitmap(art.draw(dark = false)),
                                Icon.createWithBitmap(art.draw(dark = true)))
                        } else {
                            views.setImageViewBitmap(
                                R.id.scroll_widget_art, art.draw(MascotAccents.isDark(context, appearance))
                            )
                        }
                        views.setViewVisibility(R.id.scroll_widget_loading, View.GONE)
                        views.setContentDescription(R.id.scroll_widget_root, art.description)
                        views.setOnClickPendingIntent(R.id.scroll_widget_root, openApp)
                        manager.updateAppWidget(ids, views)
                    }
                } catch (error: RuntimeException) {
                    Log.w("StoppdoomWidget", "Unable to publish activity widgets", error)
                } finally {
                    done()
                }
            }
        }
    }
}
