package com.stoppdoom.stoppdoom.apptime

import androidx.room.Room
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.stoppdoom.stoppdoom.data.HistoryDb
import java.time.Instant
import java.time.ZoneId
import java.util.UUID
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class AppTimeStoreTest {
    private val context = InstrumentationRegistry.getInstrumentation().targetContext

    @Test fun selectionRulesAndDailyTotalsSurviveReopenAndRejectReplayedBatch() {
        val name = "app-time-" + UUID.randomUUID()
        fun open() = Room.databaseBuilder(context, HistoryDb::class.java, name).build()
        fun withDb(test: (HistoryDb) -> Unit) {
            val db = open()
            try {
                test(db)
            } finally {
                db.close()
            }
        }
        val zone = ZoneId.of("UTC")
        val day = Instant.parse("2026-12-06T00:00:00Z").toEpochMilli()
        val config = AppTracking("example.app", day, 93, true, true, 15)
        val first = UsageClock(day + 25_000, 500_000, zone, 1)
        val batch = accountUsage(usageWindow(null, first)!!, first, mapOf(config.packageId to day), sequenceOf(
            UsageSignal(day - 1_000, UsageSignalKind.SCREEN_ON),
            UsageSignal(day + 3_000, UsageSignalKind.RESUME, config.packageId)
        ))
        try {
            withDb { db ->
                db.appTime().save(config)
                assertTrue(commitUsage(db, null, batch))
                assertFalse(commitUsage(db, null, batch))
                assertEquals(20_000L, db.appTime().usage(config.packageId, "2026-12-06"))
            }
            withDb { db ->
                val dao = db.appTime()
                assertEquals(config, dao.tracking(config.packageId))
                val checkpoint = dao.cursor()
                assertEquals(batch.cursor, checkpoint)
                val second = first.copy(utc = first.utc + 6_000, elapsed = first.elapsed + 6_000)
                val next = accountUsage(usageWindow(checkpoint, second)!!, second,
                    mapOf(config.packageId to day), sequenceOf(
                        UsageSignal(day + 25_000, UsageSignalKind.PAUSE, config.packageId),
                        UsageSignal(day + 25_000, UsageSignalKind.RESUME, "unselected"),
                    ))
                assertTrue(commitUsage(db, checkpoint, next))
                assertEquals(22_000L, dao.usage(config.packageId, "2026-12-06"))
                assertNull(dao.usage("unselected", "2026-12-06"))
                assertEquals("", dao.cursor()?.resumedSelected)
            }
        } finally {
            context.deleteDatabase(name)
        }
    }
}
