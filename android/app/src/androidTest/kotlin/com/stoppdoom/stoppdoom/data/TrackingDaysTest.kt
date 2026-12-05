package com.stoppdoom.stoppdoom.data

import androidx.room.Room
import com.stoppdoom.stoppdoom.mindfulness.MindfulActivity
import com.stoppdoom.stoppdoom.mindfulness.MindfulnessPreferences
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class TrackingDaysTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private val name = "streak-" + UUID.randomUUID()
    private val zone = ZoneId.of("America/New_York")
    private val march = LocalDate.of(2026, 3, 7)
    private var db: HistoryDb? = null

    private fun history(): TrackingHistory {
        db?.close()
        val opened = Room.databaseBuilder(context, HistoryDb::class.java, name)
            .addMigrations(HistoryDb.migrate1To2, HistoryDb.migrate2To3, HistoryDb.migrate3To4,
                HistoryDb.migrate4To5, HistoryDb.migrate5To6, HistoryDb.migrate6To7).build()
        db = opened
        return TrackingHistory(opened)
    }

    private fun at(date: LocalDate, hours: Long = 0): Observation {
        val utc = date.atStartOfDay(zone).plusHours(hours).toInstant().toEpochMilli()
        return Observation(utc, utc - march.atStartOfDay(zone).toInstant().toEpochMilli(), zone)
    }

    private fun streak(history: TrackingHistory, now: Observation): Map<*, *> {
        val date = now.local.toLocalDate()
        return history.snapshot(date.minusDays(6), date, homeNow = now)["streak"] as Map<*, *>
    }

    @After fun cleanup() {
        db?.close()
        context.deleteDatabase(name)
    }

    @Test fun midnightOnDstKeepsTodayOpenAndPersistsOldLimits() {
        var history = history()
        history.configure("REELS", 1, null, null, at(march))
        history.trackingDays.connected(at(march))
        history.observe("REELS", 1, at(march, 1))
        history.observe("REELS", 2, at(march, 2))
        val next = march.plusDays(1)
        history.configure("REELS", 5, null, null, at(next))
        assertEquals(mapOf(march.toString() to false), streak(history, at(next))["completed"])
        assertEquals(0, streak(history, at(next))["count"])
        assertEquals(true, streak(history, at(next))["todayCovered"])

        val afterDst = march.plusDays(2)
        assertEquals(23L, (at(afterDst).elapsed - at(next).elapsed) / 3_600_000)
        assertEquals(1, streak(history, at(afterDst))["count"])
        history = history()
        val persisted = streak(history, at(afterDst, 1))
        assertEquals(1, persisted["count"])
        assertEquals(false, persisted["todayCovered"])
        assertEquals(mapOf(march.toString() to false, next.toString() to true), persisted["completed"])
    }

    @Test fun partialDaysAndSelectionChangesDoNotQualify() {
        val history = history()
        history.trackingDays.connected(at(march, 1))
        val next = march.plusDays(1)
        assertEquals(emptyMap<String, Boolean>(), streak(history, at(next))["completed"])
        history.configure("SHORTS", null, false, null, at(next, 2))
        val third = next.plusDays(1)
        assertEquals(0, streak(history, at(third))["count"])
        history.trackingDays.disconnected(at(third, 5))
        history.trackingDays.connected(at(third, 6))
        assertEquals(0, streak(history, at(third.plusDays(1)))["count"])
    }

    @Test fun travelledDatesAndClockJumpsDoNotInventCoverage() {
        val history = history()
        history.trackingDays.connected(at(march))
        val next = at(march.plusDays(1))
        val travelled = next.copy(zone = ZoneId.of("Asia/Tokyo"))
        assertEquals(0, streak(history, travelled)["count"])
        assertEquals(false, streak(history, travelled)["todayCovered"])
        val advancedClock = travelled.copy(utc = travelled.utc + 86_400_000, elapsed = travelled.elapsed + 60_000)
        assertEquals(emptyMap<String, Boolean>(), streak(history, advancedClock)["completed"])
    }

    @Test fun v1MigrationRetainsUsageAndPreferencesWithoutVerifyingBackHistory() = migration(1)

    @Test fun v2MigrationAlsoRetainsFinalizedDays() = migration(2)

    @Test fun v3MigrationKeepsExistingDataAndStartsWithNoSelectedApps() = migration(3)

    @Test fun v4MigrationKeepsDataAndLeavesScrollPausesOff() = migration(4)

    @Test fun v5MigrationKeepsDataAndSeedsMindfulnessOptions() = migration(5)

    @Test fun mindfulnessPreferencesSurviveReopenIncludingNoActivities() {
        val preferred = MindfulnessPreferences(setOf(MindfulActivity.RESET), MindfulActivity.RESET)
        history().saveMindfulness(preferred)
        assertEquals(preferred, history().mindfulness())
        val none = MindfulnessPreferences(emptySet())
        history().saveMindfulness(none)
        assertEquals(none, history().mindfulness())
    }

    private fun migration(version: Int) {
        val schemaPath = "com.stoppdoom.stoppdoom.data.HistoryDb/$version.json"
        val schema = instrumentation.context.assets.open(schemaPath).bufferedReader().use {
            JSONObject(it.readText()).getJSONObject("database")
        }
        context.openOrCreateDatabase(name, 0, null).use { old ->
            val entities = schema.getJSONArray("entities")
            for (index in 0 until entities.length()) {
                val entity = entities.getJSONObject(index)
                val table = entity.getString("tableName")
                old.execSQL(entity.getString("createSql").replace("\${TABLE_NAME}", table))
                val indices = entity.optJSONArray("indices") ?: continue
                for (i in 0 until indices.length()) {
                    old.execSQL(indices.getJSONObject(i).getString("createSql").replace("\${TABLE_NAME}", table))
                }
            }
            val setup = schema.getJSONArray("setupQueries")
            for (index in 0 until setup.length()) old.execSQL(setup.getString(index))
            old.execSQL("INSERT INTO platform_config (platform, enabled, budget) VALUES ('REELS', 1, 23)")
            old.execSQL("INSERT INTO session VALUES ('legacy', 'REELS', 1, 2, 2, 'exit', 1)")
            old.execSQL("INSERT INTO view_event VALUES ('legacy', 1, 'REELS', 1, 'UTC', '2026-03-07', 3)")
            if (version >= 2) old.execSQL("INSERT INTO tracking_day VALUES ('2026-03-07', 1)")
            old.version = version
        }
        val history = history()
        val snapshot = history.snapshot(march, march)
        assertEquals(1L, snapshot["views"])
        val reels = history.platforms().single { it.platform == "REELS" }
        assertEquals(23, reels.budget)
        assertFalse(reels.pauseOnEntry)
        assertNull(reels.pauseEvery)
        assertEquals(if (version == 1) emptyMap() else mapOf(march.toString() to true),
            streak(history, at(march.plusDays(1)))["completed"])
        assertEquals(SoundPreferences(false, "tap", 50, false, false), history.soundPreferences())
        assertEquals("awareness", snapshot["mode"])
        assertEquals(MindfulnessPreferences(), history.mindfulness())
        assertTrue(db!!.appTime().tracking().isEmpty())
        assertNull(db!!.appTime().cursor())
    }
}
