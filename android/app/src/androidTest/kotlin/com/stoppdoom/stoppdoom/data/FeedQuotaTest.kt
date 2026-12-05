package com.stoppdoom.stoppdoom.data

import androidx.room.Room
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.stoppdoom.stoppdoom.R
import com.stoppdoom.stoppdoom.sound.SoundFiles
import java.time.Instant
import java.time.ZoneId
import java.util.UUID
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class FeedQuotaTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val name = "quota-" + UUID.randomUUID()
    private fun open() = Room.databaseBuilder(context, HistoryDb::class.java, name).build()
    private var db = open()
    private var history = TrackingHistory(db)
    private val midnight = Instant.parse("2026-12-04T00:00:00Z").toEpochMilli()
    private fun at(ms: Long) = Observation(midnight + ms, 10_000 + ms, ZoneId.of("UTC"))
    private fun reels(count: Int, ms: Long) = history.observeFeed("REELS", count, at(ms))

    @After fun cleanup() {
        db.close()
        context.deleteDatabase(name)
    }

    @Test fun cuesFollowOnlyCommittedViewsAcrossEachPlatformThresholdAndMidnight() {
        history.configure("REELS", 2, null, null, at(-8_000))
        history.configure("SHORTS", 3, null, null, at(-8_000))
        assertTrue(history.saveSoundPreferences(SoundPreferences(true, "tap", 40, false, true)))
        history.setMode(EnforcementMode.DISCIPLINE)
        assertNull(reels(1, -7_000).cue)
        val atLimit = reels(2, -6_000)
        assertEquals(2L, atLimit.quota!!.stats.watched)
        assertEquals("tap", atLimit.cue!!.asset!!.id)
        assertEquals(40, atLimit.cue.volume)
        assertTrue(atLimit.cue.haptics)
        assertNull(reels(2, -6_000).cue)
        assertNull(reels(2, -5_000).cue)
        assertNotNull(reels(3, -4_000).cue)
        assertNull(reels(2, -3_000).cue)

        val nextDay = reels(3, 0)
        assertEquals(0L, nextDay.quota!!.stats.watched)
        assertFalse(nextDay.quota.atLimit)
        assertNull(nextDay.cue)
        assertNull(reels(4, 1_000).cue)
        assertNotNull(reels(5, 2_000).cue)
        history.stop(at(3_000), "exit")
        assertNull(history.observeFeed("SHORTS", 1, at(4_000)).cue)
        assertNull(history.observeFeed("SHORTS", 2, at(5_000)).cue)
        assertNotNull(history.observeFeed("SHORTS", 3, at(6_000)).cue)
    }

    @Test fun editsAndReentryUseDurableQuotaEvenWithIslandOff() {
        history.configure("REELS", 3, null, null, at(0))
        history.setMode(EnforcementMode.STRICT)
        history.setIsland(false)
        assertFalse(reels(1, 1_000).quota!!.atLimit)
        history.configure("REELS", 1, null, null, at(2_000))
        val date = at(2_000).local.toLocalDate()
        val reached = history.feedQuota("REELS", date)!!
        assertTrue(reached.atLimit)
        assertFalse(reached.islandEnabled)
        history.configure("REELS", 2, null, null, at(3_000))
        assertFalse(history.feedQuota("REELS", date)!!.atLimit)
        assertTrue(reels(2, 4_000).quota!!.atLimit)
        history.stop(at(5_000), "exit")
        val reentry = reels(1, 6_000)
        assertTrue(reentry.quota!!.atLimit)
        assertNotEquals(reached.visitId, reentry.quota.visitId)
        history.stop(at(7_000), "disconnect")
        db.close()
        db = open()
        history = TrackingHistory(db)
        val recovered = reels(1, 8_000)
        assertEquals(EnforcementMode.STRICT, recovered.quota!!.mode)
        assertFalse(recovered.quota.atLimit)
        assertEquals(3L, recovered.quota.stats.watched)
        assertTrue(reels(2, 9_000).quota!!.atLimit)
        history.configure("REELS", null, false, null, at(10_000))
        assertNull(history.feedQuota("REELS", date))
    }

    @Test fun scrollPausesPersistIndependentlyAndQuotaUsesCommittedSequence() {
        history.setScrollPause("REELS", true, 20)
        history.setScrollPause("SHORTS", false, 10)
        db.close()
        db = open()
        history = TrackingHistory(db)
        val reels = reels(1, 1_000).quota!!
        assertTrue(reels.pauseOnEntry)
        assertEquals(20, reels.pauseEvery)
        assertEquals(1, reels.sequence)
        assertEquals(1, reels(1, 2_000).quota?.sequence)
        val shorts = history.observeFeed("SHORTS", 1, at(3_000)).quota!!
        assertFalse(shorts.pauseOnEntry)
        assertEquals(10, shorts.pauseEvery)
        history.stop(at(4_000), "disconnect")
        val recovered = history.observeFeed("SHORTS", 1, at(5_000)).quota!!
        assertFalse(recovered.freshEntry)
        assertEquals(0, recovered.sequence)
    }

    @Test fun localImportValidatesAudioAndPersistsAnIndependentCopy() {
        val files = SoundFiles(context)
        assertThrows(Exception::class.java) {
            "invalid audio".byteInputStream().use { files.store(it, "Invalid") }
        }
        val asset = context.resources.openRawResource(R.raw.doom_tap).use { files.store(it, "Test tap") }
        val file = files.localFile(asset)
        try {
            assertTrue(file.isFile)
            assertEquals(240L, asset.durationMs)
            assertFalse(history.saveSoundPreferences(SoundPreferences(true, asset.id, 50, false, false)))
            history.addSound(asset)
            val settings = SoundPreferences(true, asset.id, 18, true, false)
            assertTrue(history.saveSoundPreferences(settings))
            db.close()
            db = open()
            history = TrackingHistory(db)
            assertEquals(settings, history.soundPreferences())
            assertEquals(asset, history.sounds().single { it.source == "private" })
            history.configure("REELS", 1, null, null, at(0))
            history.setMode(EnforcementMode.DISCIPLINE)
            val available = history.sounds().map { it.id }.toSet()
            for (sequence in 1..4) {
                val cue = reels(sequence, sequence * 1_000L).cue!!
                assertTrue(cue.asset!!.id in available)
                assertEquals(18, cue.volume)
            }
            assertTrue(history.saveSoundPreferences(settings.copy(enabled = false, haptics = true)))
            val hapticsOnly = reels(5, 5_000).cue!!
            assertNull(hapticsOnly.asset)
            assertTrue(hapticsOnly.haptics)
        } finally {
            file.delete()
        }
    }
}
