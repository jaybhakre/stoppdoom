package com.stoppdoom.stoppdoom.data

import android.os.SystemClock
import java.time.Instant
import java.time.ZoneId

internal const val HEARTBEAT_MS = 15_000L
internal data class Observation(val utc: Long, val elapsed: Long, val zone: ZoneId) {
    val local get() = Instant.ofEpochMilli(utc).atZone(zone)
    companion object {
        fun now() = Observation(System.currentTimeMillis(), SystemClock.elapsedRealtime(), ZoneId.systemDefault())
    }
}

// Attribute elapsed time using the zone and wall clock at the beginning of the interval.
// A delayed callback cannot establish continuous exposure across an unobserved gap.
internal fun exposure(id: String, from: Observation, to: Observation): List<Segment> {
    val duration = to.elapsed - from.elapsed
    if (duration !in 1..(HEARTBEAT_MS + 1000)) return emptyList()
    val end = from.utc + duration
    val parts = mutableListOf<Segment>()
    var start = from.utc
    while (start < end) {
        val date = Instant.ofEpochMilli(start).atZone(from.zone).toLocalDate()
        val midnight = date.plusDays(1).atStartOfDay(from.zone).toInstant().toEpochMilli()
        val stop = minOf(end, midnight)
        parts += Segment(sessionId = id, startUtc = start, endUtc = stop, zone = from.zone.id,
            localDate = date.toString(), elapsedMs = stop - start)
        start = stop
    }
    return parts
}
