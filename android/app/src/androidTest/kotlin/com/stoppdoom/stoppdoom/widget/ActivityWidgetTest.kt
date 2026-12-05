package com.stoppdoom.stoppdoom.widget

import androidx.room.Room
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.stoppdoom.stoppdoom.MascotAccents
import com.stoppdoom.stoppdoom.data.HistoryDb
import com.stoppdoom.stoppdoom.data.MascotMood
import com.stoppdoom.stoppdoom.data.PlatformConfig
import com.stoppdoom.stoppdoom.data.Preferences
import com.stoppdoom.stoppdoom.data.Presentation
import com.stoppdoom.stoppdoom.data.Segment
import com.stoppdoom.stoppdoom.data.TrackingHistory
import com.stoppdoom.stoppdoom.data.Visit
import java.time.LocalDate
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class ActivityWidgetTest {
    @Test fun widgetsUseRecordedLocalDayAndKeepFeedCountsSeparateFromMood() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val today = LocalDate.parse("2026-12-05")
        val yesterday = today.minusDays(1)
        val db = Room.inMemoryDatabaseBuilder(context, HistoryDb::class.java).build()
        try {
            val dao = db.history()
            dao.seed(Preferences())
            dao.seed(PlatformConfig("REELS", enabled = true, budget = 2))
            dao.seed(PlatformConfig("SHORTS", enabled = false, budget = 100))
            dao.insert(Visit("r", "REELS", 0, 60_000, 60_000))
            dao.insert(Visit("a", "SHORTS", 80_000, 200_000, 200_000))
            dao.insert(Segment(sessionId = "r", startUtc = 0, endUtc = 15_000,
                zone = "UTC", localDate = yesterday.toString(), elapsedMs = 15_000))
            dao.insert(Segment(sessionId = "r", startUtc = 15_000, endUtc = 60_000,
                zone = "UTC", localDate = today.toString(), elapsedMs = 45_000))
            dao.insert(Segment(sessionId = "a", startUtc = 80_000, endUtc = 200_000,
                zone = "UTC", localDate = today.toString(), elapsedMs = 120_000))
            dao.insert(Presentation("r", 1, "REELS", 20_000, "UTC", today.toString(), 0))
            dao.insert(Presentation("a", 1, "SHORTS", 80_000, "UTC", today.toString(), 0))

            val stats = TrackingHistory(db).activityWidgetStats(today)
            assertEquals(listOf(null, null, null, null, null, 15_000L, 165_000L), stats.dailyScrollMs)
            assertEquals(listOf(45_000L, 120_000L), stats.recentSessionMs)
            assertEquals(120_000L, stats.longestSessionMs)
            assertEquals(1L, stats.daily.reels)
            assertEquals(1L, stats.daily.shorts)
            assertEquals(1L, stats.daily.views)
            assertEquals(2L, stats.daily.budget)

            for (kind in ActivityWidgetKind.entries) {
                for (dark in listOf(false, true)) {
                    val art = ActivityWidgetArt(context, kind, stats, active = true)
                    val bitmap = art.draw(dark)
                    try {
                        assertEquals(256, bitmap.width)
                        assertEquals(256, bitmap.height)
                        val palette = MascotAccents.colors(context, MascotMood.TIRED, dark)
                        assertEquals(palette.cardSurface, bitmap.getPixel(15, 128))
                    } finally {
                        bitmap.recycle()
                    }
                }
            }
        } finally {
            db.close()
        }
    }
}
