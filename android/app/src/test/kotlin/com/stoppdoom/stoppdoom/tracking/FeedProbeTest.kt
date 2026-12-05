package com.stoppdoom.stoppdoom.tracking

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FeedProbeTest {
    @Test fun bothHostsRequireVisiblePagerAndControl() {
        for (host in Host.entries) {
            val pager = setOf(host.pager.first())
            val feed = pager + host.controls.first()
            assertEquals(Surface.UNKNOWN, classify(host, emptySet(), true))
            assertEquals(Surface.CANDIDATE, classify(host, pager, true))
            assertEquals(Surface.UNKNOWN, classify(host, feed, false))
            assertEquals(Surface.FEED, classify(host, feed, true))
            assertEquals(Surface.UNKNOWN, classify(host, feed + "comments_list", true))
            assertEquals(Surface.OUTSIDE, classify(host, setOf("direct_thread_recycler_view"), true))
            assertTrue(hasFeedOverlay(host, setOf("comments_list")))
            assertTrue(hasFeedOverlay(host, feed + "bottom_sheet_container"))
            assertFalse(hasFeedOverlay(host, setOf("bottom_sheet_container")))
        }
    }

    @Test fun noiseReverseVisitsAndHostChanges() {
        for (host in Host.entries) {
            val probe = FeedProbe()
            for ((page, expected) in listOf(4 to 1, 4 to 1, 5 to 2, 5 to 2, 4 to 3)) {
                probe.propose(host, page, true)
                probe.confirm()
                assertEquals(expected, probe.count)
            }
            probe.exit()
            assertEquals(0, probe.count)
            probe.propose(host, 4, false)
            probe.confirm()
            probe.propose(Host.entries.first { it != host }, 4, true)
            probe.confirm()
            assertEquals(1, probe.count)
        }
    }

    @Test fun cancelledDragAndMissingRootDoNotCreateAnotherView() {
        val probe = FeedProbe()
        val host = Host.REELS
        probe.propose(host, 2, false)
        probe.confirm()
        probe.propose(host, 3, true)
        probe.propose(host, 2, true)
        probe.confirm()
        assertEquals(1, probe.count)
        probe.propose(host, 3, true)
        probe.suspendObservation()
        probe.confirm()
        probe.propose(host, 2, false)
        probe.confirm()
        assertEquals(1, probe.count)
    }

    @Test fun alignedShortsPagesCountNetMovementOnly() {
        val pager = SnappedPager()
        assertEquals(0, pager.settle(2200))
        pager.move(1328)
        pager.move(707)
        assertEquals(1, pager.settle(2200))
        assertEquals(1, pager.settle(2200))
        pager.move(600)
        pager.move(-600)
        assertEquals(1, pager.settle(2200))
        pager.move(-2100)
        assertEquals(0, pager.settle(2200))
        pager.move(2100)
        pager.cancelMotion()
        assertEquals(0, pager.settle(2200))
    }
    @Test fun returningFromPauseAdoptsNewPagerIndexWithoutCounting() {
        val probe = FeedProbe()
        assertTrue(probe.propose(Host.REELS, 4, false))
        probe.confirm()
        assertFalse(probe.rebase(Host.SHORTS, 0))
        assertTrue(probe.rebase(Host.REELS, 0))
        assertFalse(probe.propose(Host.REELS, 0, true))
        assertEquals(1, probe.count)
        assertTrue(probe.propose(Host.REELS, 1, true))
        probe.confirm()
        assertEquals(2, probe.count)
    }

}
