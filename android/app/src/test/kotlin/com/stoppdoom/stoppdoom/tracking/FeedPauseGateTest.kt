package com.stoppdoom.stoppdoom.tracking

import com.stoppdoom.stoppdoom.data.EnforcementMode
import com.stoppdoom.stoppdoom.data.FeedQuota
import com.stoppdoom.stoppdoom.data.IslandStats
import java.time.LocalDate
import org.junit.Assert.*
import org.junit.Test

class FeedPauseGateTest {
    private val today = LocalDate.of(2026, 12, 6)
    private val quota = FeedQuota("reels-visit", today, IslandStats("REELS", 100, 100, 0),
        EnforcementMode.AWARENESS, true, true, pauseEvery = 10)

    @Test fun repeatsEveryTenNewViewsAndIgnoresIdenticalHeartbeat() {
        val gate = FeedPauseGate()
        assertNull(gate.due(quota.copy(sequence = 9)))
        for (sequence in listOf(10, 20, 30)) {
            val current = quota.copy(sequence = sequence)
            assertEquals(FeedPause.INTERVAL, gate.due(current))
            gate.handled(current)
            assertNull(gate.due(current))
            assertNull(gate.due(current.copy(sequence = sequence + 1)))
        }
    }

    @Test fun entryAndStrictConsumeTheCurrentIntervalAndUnconfirmedReconnectCannotPrompt() {
        val gate = FeedPauseGate()
        val entry = quota.copy(sequence = 1, pauseOnEntry = true, pauseEvery = 20)
        assertEquals(FeedPause.ENTRY, gate.due(entry))
        gate.handled(entry)
        assertNull(gate.due(entry))
        assertNull(gate.due(entry.copy(sequence = 20)))
        assertEquals(FeedPause.INTERVAL, gate.due(entry.copy(sequence = 21)))
        gate.handled(entry.copy(sequence = 21, mode = EnforcementMode.STRICT))
        assertNull(gate.due(entry.copy(sequence = 21)))
        val newVisit = entry.copy(visitId = "new", freshEntry = false)
        assertNull(gate.due(newVisit.copy(confirmed = false, sequence = 0)))
        assertNull(gate.due(newVisit))
    }

    @Test fun editingTheIntervalStartsFromTheCurrentView() {
        val gate = FeedPauseGate()
        assertNull(gate.due(quota.copy(sequence = 8)))
        val changed = quota.copy(sequence = 8, pauseEvery = 30)
        assertNull(gate.due(changed))
        assertNull(gate.due(changed.copy(sequence = 37)))
        assertEquals(FeedPause.INTERVAL, gate.due(changed.copy(sequence = 38)))
        assertNull(gate.due(changed.copy(pauseEvery = null, sequence = 38)))
    }
    @Test fun eachConfirmedFeedVisitHasItsOwnEntryPause() {
        val gate = FeedPauseGate()
        val entry = quota.copy(sequence = 1, pauseOnEntry = true)
        assertEquals(FeedPause.ENTRY, gate.due(entry))
        gate.handled(entry)
        assertEquals(FeedPause.INTERVAL, gate.due(entry.copy(sequence = 11)))
        assertEquals(FeedPause.ENTRY, gate.due(entry.copy(visitId = "next")))
    }

}
