package com.stoppdoom.stoppdoom.setup

import androidx.room.Room
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.stoppdoom.stoppdoom.apptime.AppDailyUsage
import com.stoppdoom.stoppdoom.apptime.AppTracking
import com.stoppdoom.stoppdoom.apptime.AppUsageCursor
import com.stoppdoom.stoppdoom.apptime.UsageBatch
import com.stoppdoom.stoppdoom.apptime.commitUsage
import com.stoppdoom.stoppdoom.data.HistoryDb
import com.stoppdoom.stoppdoom.data.Observation
import com.stoppdoom.stoppdoom.data.TrackingHistory
import java.io.StringWriter
import java.time.Instant
import java.time.ZoneId
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class HistoryControlsTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val db = Room.inMemoryDatabaseBuilder(context, HistoryDb::class.java).build()
    private val tracker = TrackingHistory(db)
    private val day = "2026-12-02"
    private val start = Instant.parse("2026-12-02T12:00:00Z").toEpochMilli()
    private fun sample(ms: Long) = Observation(start + ms, ms, ZoneId.of("UTC"))
    private fun csv(): List<String> = StringWriter().also { writeHistoryCsv(db, it) }
        .toString().trimEnd().split("\r\n")

    @After fun close() = db.close()

    @Test fun exportReconcilesAndResetPreservesSetupWithNoReplay() {
        tracker.configure("REELS", 15, true, null)
        tracker.setScrollPause("REELS", true, 10)
        tracker.finishSetup()
        tracker.setDob("2000-01-01")
        tracker.observe("REELS", 1, sample(0))
        tracker.observe("REELS", 2, sample(2_000))
        val app = AppTracking("example.app", start, limitMinutes = 30)
        db.appTime().save(app)
        db.appTime().usage(AppDailyUsage(app.packageId, day, 8_000))
        val oldCursor = AppUsageCursor(endUtc = start + 2_000, sampledUtc = start + 2_000,
            sampledElapsed = 2_000, zone = "UTC", bootCount = 1)
        db.appTime().cursor(oldCursor)

        val rows = csv()
        assertEquals(5, rows.size)
        assertEquals(2, rows.count { it.startsWith("view,") })
        assertTrue(rows.any { it.startsWith("scroll_time,") && ",2000," in it })
        assertTrue(rows.any { it == "app_time,$day,example.app,,,,8000," })
        assertFalse(rows.any { "2000-01-01" in it })

        val reset = sample(3_000)
        val boundary = oldCursor.copy(endUtc = reset.utc, sampledUtc = reset.utc, sampledElapsed = reset.elapsed)
        tracker.resetHistory(reset, boundary, "REELS")
        assertEquals(1, csv().size)
        assertFalse(commitUsage(db, oldCursor, UsageBatch(oldCursor, listOf(AppDailyUsage(app.packageId, day, 999)))))
        assertEquals(app.copy(selectedSince = reset.utc), db.appTime().tracking(app.packageId))
        assertTrue(tracker.preferences().onboarded)
        assertEquals("2000-01-01", tracker.preferences().dob)
        val feed = tracker.platforms().single { it.platform == "REELS" }
        assertEquals(15, feed.budget)
        assertEquals(10, feed.pauseEvery)
        assertEquals(0, tracker.observe("REELS", 1, sample(4_000)))
        assertEquals(1, csv().size)
        assertEquals(1, tracker.observe("REELS", 2, sample(6_000)))
        assertEquals(1, csv().count { it.startsWith("view,") })
    }

    @Test fun csvEscapesCommasQuotesAndLineBreaks() {
        val output = StringWriter()
        writeCsvRow(output, listOf("a,b", "say \"hi\"", "one\ntwo", null))
        assertEquals("\"a,b\",\"say \"\"hi\"\"\",\"one\ntwo\",\r\n", output.toString())
    }

    @Test fun budgetNotificationRequiresOptInAndANewThresholdView() {
        tracker.configure("REELS", 2, true, null)
        assertFalse(tracker.observeFeed("REELS", 1, sample(0)).notifyBudget)
        tracker.setNotifications(true)
        assertTrue(tracker.observeFeed("REELS", 2, sample(1_000)).notifyBudget)
        assertFalse(tracker.observeFeed("REELS", 2, sample(2_000)).notifyBudget)
        assertFalse(tracker.observeFeed("REELS", 3, sample(3_000)).notifyBudget)
    }
}
