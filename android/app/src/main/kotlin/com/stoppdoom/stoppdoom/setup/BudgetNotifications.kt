package com.stoppdoom.stoppdoom.setup

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import com.stoppdoom.stoppdoom.MainActivity

internal object BudgetNotifications {
    private const val CHANNEL = "scroll_budgets"

    fun allowed(context: Context): Boolean {
        val manager = context.getSystemService(NotificationManager::class.java)
        return manager.areNotificationsEnabled() && (Build.VERSION.SDK_INT < 26 ||
            manager.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE)
    }

    @Suppress("DEPRECATION")
    fun show(context: Context, platform: String) {
        if (!allowed(context)) return
        val manager = context.getSystemService(NotificationManager::class.java)
        val builder = if (Build.VERSION.SDK_INT >= 26) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL, "Scroll budgets", NotificationManager.IMPORTANCE_LOW)
            )
            Notification.Builder(context, CHANNEL)
        } else Notification.Builder(context)
        val feed = if (platform == "REELS") "Reels" else "Shorts"
        val open = PendingIntent.getActivity(context, 0, Intent(context, MainActivity::class.java),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        runCatching {
            manager.notify(platform, 1, builder
                .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
                .setContentTitle("Daily $feed budget reached")
                .setContentText("Take a moment before your next scroll.")
                .setContentIntent(open)
                .setAutoCancel(true)
                .build())
        }
    }

    fun clear(context: Context) {
        val manager = context.getSystemService(NotificationManager::class.java)
        manager.cancel("REELS", 1)
        manager.cancel("SHORTS", 1)
    }
}
