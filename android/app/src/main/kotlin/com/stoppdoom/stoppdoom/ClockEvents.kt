package com.stoppdoom.stoppdoom

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Build
import io.flutter.plugin.common.EventChannel
import java.time.ZonedDateTime

internal fun civilClock(now: ZonedDateTime = ZonedDateTime.now()): Map<String, Long> {
    val date = now.toLocalDate()
    return mapOf(
        "now" to now.toInstant().toEpochMilli(),
        "offsetMs" to now.offset.totalSeconds * 1000L,
        "start" to date.atStartOfDay(now.zone).toInstant().toEpochMilli(),
        "end" to date.plusDays(1).atStartOfDay(now.zone).toInstant().toEpochMilli()
    )
}

internal class ClockEvents(private val context: Context) : EventChannel.StreamHandler {
    private var receiver: BroadcastReceiver? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        onCancel(null)
        val changes = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) = events.success(null)
        }
        val filter = IntentFilter(Intent.ACTION_TIME_CHANGED).apply {
            addAction(Intent.ACTION_TIMEZONE_CHANGED)
            addAction(Intent.ACTION_DATE_CHANGED)
        }
        if (Build.VERSION.SDK_INT >= 33) {
            context.registerReceiver(changes, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            context.registerReceiver(changes, filter)
        }
        receiver = changes
    }

    override fun onCancel(arguments: Any?) {
        receiver?.let(context::unregisterReceiver)
        receiver = null
    }
}
