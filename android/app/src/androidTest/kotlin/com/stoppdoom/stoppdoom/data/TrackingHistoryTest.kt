package com.stoppdoom.stoppdoom.data

import androidx.room.Room
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID
import org.junit.*
import org.junit.Assert.*
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class TrackingHistoryTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val name = "fixture-" + UUID.randomUUID()
    private fun open() = Room.databaseBuilder(context, HistoryDb::class.java, name).build()
    private var db = open()
    private var tracker = TrackingHistory(db)
    private val day = LocalDate.parse("2026-12-02")
    private val start = Instant.parse("2026-12-02T23:59:55Z").toEpochMilli()
    private fun sample(ms: Long, zone: String = "UTC") = Observation(start + ms, ms, ZoneId.of(zone))
    private fun totals() = tracker.snapshot(day, day.plusDays(1))

    @After fun cleanup() {
        db.close()
        context.deleteDatabase(name)
    }

    @Test fun sameHostGraceResumesTheSessionAndStartsANewFeedEntry() {
        val today = day.plusDays(1)
        val first = tracker.observeFeed("REELS", 1, sample(5_000))
        for (time in 20_000L..305_000L step 15_000L) tracker.observe("REELS", 1, sample(time))
        tracker.pauseForHostGap(sample(305_000), resetFeedEntry = true)

        val resumed = tracker.observeFeed("REELS", 1, sample(315_000))
        assertTrue(resumed.viewRecorded)
        assertEquals(1, resumed.quota!!.sequence)
        assertNotEquals(first.quota!!.visitId, resumed.quota.visitId)
        for (time in 330_000L..795_000L step 15_000L) tracker.observe("REELS", 1, sample(time))

        val snapshot = tracker.snapshot(today, today)
        assertEquals(780_000L, snapshot["elapsedMs"])
        assertEquals(780_000L, snapshot["longestSessionMs"])
        assertEquals(1, (snapshot["sessions"] as List<*>).size)
        assertEquals(2L, snapshot["views"])
        assertEquals(780_000L, tracker.activityWidgetStats(today).longestSessionMs)
    }

    @Test fun graceExpiryKeepsTheLastConfirmedTimeAndDoesNotRecountAnUnchangedPage() {
        val today = day.plusDays(1)
        tracker.observe("REELS", 1, sample(5_000))
        tracker.pauseForHostGap(sample(9_000), resetFeedEntry = false)
        val paused = db.history().openVisits().single()
        tracker.expireHostGap(sample(99_000))
        assertTrue(db.history().openVisits().isEmpty())
        val resumed = tracker.observeFeed("REELS", 1, sample(99_000))
        assertFalse(resumed.viewRecorded)
        tracker.observe("REELS", 2, sample(103_000))

        val snapshot = tracker.snapshot(today, today)
        assertEquals(sample(9_000).utc, paused.lastUtc)
        assertNotEquals(paused.id, db.history().openVisits().single().id)
        assertEquals(8_000L, snapshot["elapsedMs"])
        assertEquals(4_000L, snapshot["longestSessionMs"])
        assertEquals(2, (snapshot["sessions"] as List<*>).size)
        assertEquals(2L, snapshot["views"])
    }

    @Test fun commentsKeepTheSessionAndVideoPastTheNavigationGraceDeadline() {
        val today = day.plusDays(1)
        for (platform in listOf("REELS", "SHORTS")) {
            val first = tracker.observeFeed(platform, 1, sample(5_000))
            val session = db.history().openVisits().single()
            tracker.pauseForHostGap(sample(9_000), resetFeedEntry = false)
            tracker.pauseForFeedOverlay(sample(9_100))
            tracker.expireHostGap(sample(99_000))
            val resumed = tracker.observeFeed(platform, 1, sample(109_000))
            assertFalse(resumed.viewRecorded)
            assertEquals(first.quota!!.visitId, resumed.quota!!.visitId)
            assertEquals(session.id, db.history().openVisits().single().id)
            tracker.stop(sample(113_000), "exit")
            assertEquals(8_000L, tracker.snapshot(today, today)["longestSessionMs"])
        }
        assertEquals(2L, tracker.snapshot(today, today)["views"])
    }

    @Test fun retryReverseMidnightAndSuspendedGap() {
        tracker.observe("REELS", 1, sample(0))
        tracker.observe("REELS", 2, sample(4_000))
        val revision = tracker.revision()
        tracker.observe("REELS", 2, sample(4_000))
        tracker.observe("REELS", 1, sample(0))
        assertEquals(revision, tracker.revision())
        tracker.observe("REELS", 3, sample(6_000))
        tracker.stop(sample(8_000), null)
        tracker.observe("REELS", 3, sample(90_000))
        tracker.stop(sample(92_000), "lock")
        tracker.observe("SHORTS", 1, sample(100_000))
        tracker.stop(sample(104_000), "exit")
        assertEquals(4L, totals()["views"])
        assertEquals(14_000L, totals()["elapsedMs"])
        assertEquals(10_000L, totals()["longestSessionMs"])
        assertEquals(0, totals()["peakHour"])
        val before = tracker.snapshot(day, day)
        assertEquals(2L, before["views"])
        assertEquals(5_000L, before["longestSessionMs"])
        assertEquals(9_000L, tracker.snapshot(day.plusDays(1), day.plusDays(1))["elapsedMs"])
    }

    @Test fun reopenAfterCrashAndRebootUsesFreshBaseline() {
        tracker.observe("SHORTS", 1, sample(0))
        tracker.observe("SHORTS", 1, sample(15_000))
        db.close()
        db = open()
        tracker = TrackingHistory(db)
        assertTrue(db.history().openVisits().isEmpty())
        assertEquals(15_000L, totals()["elapsedMs"])
        val restart = sample(120_000).copy(elapsed = 10)
        assertEquals(0, tracker.observe("SHORTS", 1, restart))
        tracker.observe("SHORTS", 2, restart.copy(utc = restart.utc + 2000, elapsed = 2010))
        assertEquals(2L, totals()["views"])
        assertEquals(17_000L, totals()["elapsedMs"])
    }

    @Test fun failedInsertRollsBackDurationSequenceAndRevision() {
        tracker.observe("REELS", 1, sample(0))
        val revision = tracker.revision()
        val sql = db.openHelper.writableDatabase
        sql.execSQL("""CREATE TRIGGER fail_view BEFORE INSERT ON view_event BEGIN
            SELECT RAISE(ABORT, 'fixture'); END""")
        assertThrows(RuntimeException::class.java) { tracker.observe("REELS", 2, sample(4000)) }
        assertEquals(revision, tracker.revision())
        assertEquals(0L, totals()["elapsedMs"])
        assertEquals(1, db.history().openVisits().single().sequence)
        sql.execSQL("DROP TRIGGER fail_view")
        tracker.observe("REELS", 2, sample(4000))
        assertEquals(2L, totals()["views"])
        assertEquals(4000L, totals()["elapsedMs"])
    }

    @Test fun budgetsThemeAndPriorPeriodCutoffSurviveReopen() {
        tracker.observe("REELS", 1, sample(0))
        tracker.observe("REELS", 2, sample(4_000))
        tracker.stop(sample(4_000), "exit")
        tracker.configure("REELS", 17, false, null)
        tracker.configure(null, null, null, "dark")
        val revision = tracker.revision()
        db.close()
        db = open()
        tracker = TrackingHistory(db)
        assertEquals(PlatformConfig("REELS", false, 17), tracker.platforms().single { it.platform == "REELS" })
        assertEquals("dark", tracker.snapshot(day, day)["theme"])
        assertEquals(revision, tracker.revision())
        assertEquals(2L, tracker.snapshot(day, day)["views"])
        assertEquals(1L, tracker.snapshot(day, day, java.time.LocalTime.parse("23:59:57"))["views"])
    }

    @Test fun optionalBirthDatePersistsAndCanBeCleared() {
        assertNull(tracker.snapshot(day, day)["dob"])
        tracker.setDob("2000-02-29")
        val revision = tracker.revision()
        db.close()
        db = open()
        tracker = TrackingHistory(db)
        assertEquals("2000-02-29", tracker.snapshot(day, day)["dob"])
        tracker.setDob(null)
        assertNull(tracker.snapshot(day, day)["dob"])
        assertEquals(revision + 1, tracker.revision())
    }

    @Test fun islandUsesDailyPlatformTotalAndActiveVisitTime() {
        tracker.observe("REELS", 1, sample(0))
        tracker.stop(sample(1_000), "exit")
        tracker.observe("SHORTS", 1, sample(1_500))
        tracker.stop(sample(2_000), "exit")
        tracker.observe("REELS", 1, sample(3_000))
        tracker.observe("REELS", 1, sample(4_000))
        assertEquals(IslandStats("REELS", 2, 60, 1000), tracker.islandStats("REELS", day))
        tracker.configure("REELS", 3, null, null)
        assertEquals(1L, tracker.islandStats("REELS", day)?.remaining)
        tracker.observe("REELS", 1, sample(6_000))
        assertEquals(IslandStats("REELS", 0, 3, 3000), tracker.islandStats("REELS", day.plusDays(1)))
        tracker.setIsland(false)
        assertNull(tracker.islandStats("REELS", day.plusDays(1)))
        assertEquals(3L, totals()["views"])
    }

    @Test fun travelBackToEarlierDatePreservesAttribution() {
        tracker.observe("SHORTS", 1, sample(0, "Asia/Kolkata"))
        tracker.observe("SHORTS", 2, sample(3000, "America/Los_Angeles"))
        tracker.observe("SHORTS", 3, sample(6000, "Asia/Kolkata"))
        assertEquals(1L, tracker.snapshot(day, day)["views"])
        assertEquals(3000L, tracker.snapshot(day, day)["elapsedMs"])
        val later = tracker.snapshot(day.plusDays(1), day.plusDays(1))
        assertEquals(2L, later["views"])
        assertEquals(3000L, later["elapsedMs"])
    }
}
