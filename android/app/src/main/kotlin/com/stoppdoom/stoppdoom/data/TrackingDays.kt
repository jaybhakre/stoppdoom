package com.stoppdoom.stoppdoom.data

import java.time.LocalDate
import kotlin.math.abs

/** Coverage begins at service connection. Process gaps and clock changes break continuity. */
internal class TrackingDays(private val db: HistoryDb) {
    private val dao = db.history()
    private var started: Observation? = null
    private var checked: Observation? = null

    fun connected(now: Observation) {
        started = now
        checked = now
    }

    fun disconnected(now: Observation) {
        observe(now)
        started = null
        checked = null
    }

    fun clockChanged(now: Observation) {
        if (started != null) connected(now)
    }

    fun observe(now: Observation) {
        val start = started ?: return
        val previous = checked ?: return
        val elapsed = now.elapsed - previous.elapsed
        if (elapsed < 0) return
        if (now.zone != previous.zone || now.utc < previous.utc ||
            abs(now.utc - previous.utc - elapsed) > 2_000) {
            connected(now)
            return
        }
        val today = now.local.toLocalDate()
        val previousDay = previous.local.toLocalDate()
        if (previousDay < today) {
            db.runInTransaction {
                val limits = dao.platforms().filter { it.enabled }
                if (limits.isNotEmpty() && limits.all { it.budget > 0 }) {
                    var date = previousDay
                    if (start.utc > date.atStartOfDay(now.zone).toInstant().toEpochMilli()) {
                        date = date.plusDays(1)
                    }
                    while (date < today) {
                        val key = date.toString()
                        dao.completeDay(TrackingDay(key, limits.all { dao.dailyViews(key, it.platform) <= it.budget }))
                        date = date.plusDays(1)
                    }
                }
            }
        }
        checked = now
    }

    // Call on the serial worker, within the same read transaction as the chart bins.
    fun summary(first: LocalDate, today: LocalDate, now: Observation): Map<String, Any> {
        val todayKey = today.toString()
        var expected = today.minusDays(1)
        var count = 0
        for (date in dao.qualifiedDays(todayKey)) {
            if (date != expected.toString()) break
            count++
            expected = expected.minusDays(1)
        }
        val start = started
        val todayCovered = start != null && now.local.toLocalDate() == today && start.zone == now.zone &&
            start.utc <= today.atStartOfDay(now.zone).toInstant().toEpochMilli()
        return mapOf(
            "count" to count,
            "todayCovered" to todayCovered,
            "completed" to dao.completedDays(first.toString(), today.minusDays(1).toString())
                .associate { it.localDate to it.withinLimits }
        )
    }
}
