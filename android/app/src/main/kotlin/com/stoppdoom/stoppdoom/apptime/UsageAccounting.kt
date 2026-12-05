package com.stoppdoom.stoppdoom.apptime

import java.time.Instant
import java.time.ZoneId
import kotlin.math.abs

internal const val EVENT_SETTLE_MS = 2_000L
private const val EVENT_LOOKBACK_MS = 36 * 60 * 60_000L

internal enum class UsageSignalKind { RESUME, PAUSE, SCREEN_ON, SCREEN_OFF, LOCK, UNLOCK, RESET }
internal data class UsageSignal(val utc: Long, val kind: UsageSignalKind, val packageId: String? = null)
internal data class UsageClock(val utc: Long, val elapsed: Long, val zone: ZoneId, val bootCount: Int)
internal data class UsageWindow(val cursor: AppUsageCursor, val end: Long, val creditFrom: Long = cursor.endUtc)
internal data class UsageBatch(val cursor: AppUsageCursor, val usage: List<AppDailyUsage>) {
    val foreground: String? get() = cursor.foreground()
}

internal fun AppUsageCursor.foreground(): String? =
    resumedSelected.takeIf { interactive && !locked && !otherResumed && it.isNotEmpty() && '\n' !in it }

internal fun usageWindow(previous: AppUsageCursor?, now: UsageClock): UsageWindow? {
    val end = now.utc - EVENT_SETTLE_MS
    if (previous != null && previous.endUtc >= end) return null
    val bootTime = now.utc - now.elapsed
    val zone = now.zone.id
    val restarted = previous != null && (
        previous.bootCount != now.bootCount || now.elapsed < previous.sampledElapsed
    )
    val discontinuity = previous != null && !restarted &&
        abs((now.utc - previous.sampledUtc) - (now.elapsed - previous.sampledElapsed)) > 5_000
    val regained = previous?.readable == false
    val start = when {
        previous == null || regained -> maxOf(bootTime, end - EVENT_LOOKBACK_MS)
        discontinuity || previous.zone != zone -> end
        restarted -> maxOf(previous.endUtc, bootTime, end - EVENT_LOOKBACK_MS)
        else -> maxOf(previous.endUtc, end - EVENT_LOOKBACK_MS)
    }.coerceAtMost(end)
    val cursor = if (previous != null && !regained && !restarted && !discontinuity &&
        previous.zone == zone && start == previous.endUtc) previous
        else AppUsageCursor(endUtc = start, sampledUtc = now.utc, sampledElapsed = now.elapsed,
            zone = zone, bootCount = now.bootCount,
            interactive = previous?.interactive == true && !restarted && start == end,
            locked = previous?.locked == true && !restarted && start == end)
    return UsageWindow(cursor, end, if (regained) end else start)
}

internal fun accountUsage(
    window: UsageWindow,
    now: UsageClock,
    selection: Map<String, Long>,
    events: Sequence<UsageSignal>
): UsageBatch {
    val seed = window.cursor
    var time = seed.endUtc
    var interactive = seed.interactive
    var locked = seed.locked
    val resumed = seed.resumedSelected.split('\n').filter { it in selection }.toMutableSet()
    var other = seed.otherResumed
    val totals = linkedMapOf<Pair<String, String>, Long>()

    fun credit(until: Long) {
        val app = resumed.singleOrNull()
        if (interactive && !locked && !other && app != null) {
            var start = maxOf(time, window.creditFrom, selection.getValue(app))
            while (start < until) {
                val date = Instant.ofEpochMilli(start).atZone(now.zone).toLocalDate()
                val midnight = date.plusDays(1).atStartOfDay(now.zone).toInstant().toEpochMilli()
                val stop = minOf(until, midnight)
                val key = app to date.toString()
                totals[key] = (totals[key] ?: 0) + stop - start
                start = stop
            }
        }
        time = until
    }

    for (event in events) {
        if (event.utc < time || event.utc >= window.end) continue
        credit(event.utc)
        val app = event.packageId
        when (event.kind) {
            UsageSignalKind.RESUME -> {
                if (app != null && app in selection) resumed.add(app)
                else other = true
            }
            UsageSignalKind.PAUSE -> {
                if (app != null && app in selection) resumed.remove(app)
                else other = false
            }
            UsageSignalKind.SCREEN_ON -> interactive = true
            UsageSignalKind.SCREEN_OFF -> interactive = false
            UsageSignalKind.LOCK -> locked = true
            UsageSignalKind.UNLOCK -> locked = false
            UsageSignalKind.RESET -> {
                resumed.clear()
                other = false
                interactive = false
                locked = false
            }
        }
    }
    credit(window.end)
    return UsageBatch(
        AppUsageCursor(endUtc = window.end, sampledUtc = now.utc, sampledElapsed = now.elapsed,
            zone = now.zone.id, bootCount = now.bootCount, interactive = interactive, locked = locked,
            resumedSelected = resumed.joinToString("\n"), otherResumed = other),
        totals.map { (key, elapsed) -> AppDailyUsage(key.first, key.second, elapsed) }
    )
}
