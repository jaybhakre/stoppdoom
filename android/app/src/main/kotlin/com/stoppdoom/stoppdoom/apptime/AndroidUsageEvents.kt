package com.stoppdoom.stoppdoom.apptime

import android.app.AppOpsManager
import android.app.KeyguardManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.Context
import android.os.Build
import android.os.PowerManager
import android.os.Process
import android.os.SystemClock
import android.provider.Settings
import java.time.ZoneId

internal class AndroidUsageEvents(private val context: Context) {
    val supported get() = Build.VERSION.SDK_INT >= 28
    val ops: AppOpsManager get() = context.getSystemService(AppOpsManager::class.java)
    val allowed: Boolean
        get() = supported && runCatching {
            ops.checkOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName) ==
                AppOpsManager.MODE_ALLOWED
        }.getOrDefault(false)

    fun clock() = UsageClock(System.currentTimeMillis(), SystemClock.elapsedRealtime(), ZoneId.systemDefault(),
        Settings.Global.getInt(context.contentResolver, Settings.Global.BOOT_COUNT, -1))

    fun resetBoundary(): AppUsageCursor {
        val now = clock()
        // Reset is confirmed in Stoppdoom's foreground Activity, outside the selected apps.
        return AppUsageCursor(endUtc = now.utc, sampledUtc = now.utc, sampledElapsed = now.elapsed,
            zone = now.zone.id, bootCount = now.bootCount, readable = allowed,
            interactive = context.getSystemService(PowerManager::class.java).isInteractive,
            locked = context.getSystemService(KeyguardManager::class.java).isKeyguardLocked,
            otherResumed = true)
    }

    fun read(begin: Long, end: Long): Sequence<UsageSignal>? {
        val usage = context.getSystemService(UsageStatsManager::class.java).queryEvents(begin, end) ?: return null
        return sequence {
            val event = UsageEvents.Event()
            while (usage.getNextEvent(event)) {
                val kind = when (event.eventType) {
                    UsageEvents.Event.ACTIVITY_RESUMED -> UsageSignalKind.RESUME
                    UsageEvents.Event.ACTIVITY_PAUSED -> UsageSignalKind.PAUSE
                    UsageEvents.Event.SCREEN_INTERACTIVE -> UsageSignalKind.SCREEN_ON
                    UsageEvents.Event.SCREEN_NON_INTERACTIVE -> UsageSignalKind.SCREEN_OFF
                    UsageEvents.Event.KEYGUARD_SHOWN -> UsageSignalKind.LOCK
                    UsageEvents.Event.KEYGUARD_HIDDEN -> UsageSignalKind.UNLOCK
                    UsageEvents.Event.DEVICE_STARTUP, UsageEvents.Event.DEVICE_SHUTDOWN -> UsageSignalKind.RESET
                    else -> continue
                }
                yield(UsageSignal(event.timeStamp, kind, event.packageName))
            }
        }
    }
}
