package com.stoppdoom.stoppdoom.tracking

import com.stoppdoom.stoppdoom.data.FeedQuota

internal enum class FeedPause { ENTRY, INTERVAL }

/** The durable visit sequence drives reminders. Heartbeats and repeated snapshots cannot advance it. */
internal class FeedPauseGate {
    private var visit: String? = null
    private var interval: Int? = null
    private var baseline = 0
    private var entryHandled = false

    fun due(quota: FeedQuota): FeedPause? {
        if (visit != quota.visitId) {
            visit = quota.visitId
            interval = quota.pauseEvery
            baseline = 0
            entryHandled = false
        } else if (interval != quota.pauseEvery) {
            interval = quota.pauseEvery
            baseline = quota.sequence
        }
        if (!quota.confirmed) return null
        if (quota.freshEntry && quota.sequence == 1 && quota.pauseOnEntry && !entryHandled) {
            return FeedPause.ENTRY
        }
        val step = interval ?: return null
        return FeedPause.INTERVAL.takeIf { quota.sequence - baseline >= step }
    }

    fun handled(quota: FeedQuota) {
        visit = quota.visitId
        interval = quota.pauseEvery
        baseline = quota.sequence
        entryHandled = true
    }
}
