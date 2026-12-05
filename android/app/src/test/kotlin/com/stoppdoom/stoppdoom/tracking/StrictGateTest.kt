package com.stoppdoom.stoppdoom.tracking

import com.stoppdoom.stoppdoom.data.EnforcementMode
import com.stoppdoom.stoppdoom.data.FeedQuota
import com.stoppdoom.stoppdoom.data.IslandStats
import java.time.LocalDate
import org.junit.Assert.*
import org.junit.Test

class StrictGateTest {
    @Test fun strictEnforcesThresholdAndConfirmedReentry() {
        val date = LocalDate.of(2026, 12, 3)
        val quota = FeedQuota("visit-a", date, IslandStats("REELS", 10, 10, 0),
            EnforcementMode.STRICT, false, true)
        assertFalse(needsScrollQuota(quota.copy(stats = quota.stats.copy(watched = 9))))
        assertTrue(needsScrollQuota(quota.copy(confirmed = false)))
        assertFalse(needsScrollQuota(quota.copy(mode = EnforcementMode.AWARENESS)))
        assertFalse(needsScrollQuota(quota.copy(mode = EnforcementMode.DISCIPLINE)))
        assertTrue(needsScrollQuota(quota))
        assertTrue(needsScrollQuota(quota.copy(stats = quota.stats.copy(watched = 12))))
        assertFalse(needsScrollQuota(quota.copy(date = date.plusDays(1), stats = quota.stats.copy(watched = 0))))
        assertTrue(needsScrollQuota(quota.copy(visitId = "visit-b")))
    }
}
