package com.stoppdoom.stoppdoom.apptime

import org.junit.Assert.*
import org.junit.Test

class AppPausePolicyTest {
    private val config = AppTracking("alpha", 0, 5, true, true, 2)

    @Test fun strictWinsSimultaneousTriggersAndRemainsDueAfterDismissal() {
        val visit = AppVisitPolicy(0)
        assertEquals(AppPrompt.STRICT, visit.due(config, 300_000, 120_000))
        visit.handled()
        visit.resume(125_000)
        assertEquals(AppPrompt.STRICT, visit.due(config, 400_000, 125_000))
        assertNull(visit.due(config, 0, 125_000))
    }

    @Test fun monitorOnlyRunsOptionalPausesAndResumeRestartsTheSessionClock() {
        val visit = AppVisitPolicy(0)
        val monitor = config.copy(strict = false)
        assertEquals(AppPrompt.ENTRY, visit.due(monitor, 400_000, 1))
        visit.handled()
        visit.resume(150_000)
        assertNull(visit.due(monitor, 400_000, 269_999))
        assertEquals(1L, visit.sessionDelay(monitor, 269_999))
        assertEquals(AppPrompt.SESSION, visit.due(monitor, 400_000, 270_000))
    }

    @Test fun missingUsageSnapshotDoesNotBlockPausesOrEnforceAnUnverifiedQuota() {
        val visit = AppVisitPolicy(0)
        assertNull(visit.strictDelay(config, dailyMs = null))
        assertNull(visit.due(config, null, 0, strictOnly = true))
        assertEquals(AppPrompt.ENTRY, visit.due(config, null, 250))
        visit.handled()
        visit.resume(10_250)
        assertNull(visit.due(config, null, 130_249))
        assertEquals(AppPrompt.SESSION, visit.due(config, null, 130_250))
        assertEquals(AppPrompt.STRICT, visit.due(config, 300_000, 130_250))
    }

    @Test fun quotaPreflightIgnoresOptionalPromptsAndKeepsEntryPending() {
        val visit = AppVisitPolicy(0)
        assertNull(visit.due(config, 297_000, 120_000, strictOnly = true))
        assertEquals(3_000L, visit.strictDelay(config, 297_000))
        assertEquals(AppPrompt.STRICT, visit.due(config, 300_000, 123_000, strictOnly = true))
        assertEquals(AppPrompt.ENTRY, visit.due(config, 297_000, 125_000))
    }
}
