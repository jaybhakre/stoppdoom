package com.stoppdoom.stoppdoom.apptime

import java.time.Instant
import java.time.ZoneId
import org.junit.Assert.*
import org.junit.Test

class UsageAccountingTest {
    private val zone = ZoneId.of("America/New_York")
    private val midnight = Instant.parse("2026-03-08T05:00:00Z").toEpochMilli()
    private val selection = mapOf("alpha" to midnight - 10_000, "beta" to midnight + 12_000)
    private fun event(time: Long, kind: UsageSignalKind, app: String? = null) =
        UsageSignal(midnight + time, kind, app)
    private fun clock(time: Long, boot: Int = 1) = UsageClock(midnight + time, 120_000 + time, zone, boot)
    private fun cursor(time: Long) = AppUsageCursor(endUtc = midnight + time, sampledUtc = midnight + time,
        sampledElapsed = 120_000 + time, zone = zone.id, bootCount = 1)

    @Test fun selectedOnlyAndLockResetAcrossMidnightAndRepeatedCollection() {
        val prior = cursor(-15_000)
        val now = clock(32_000)
        val part = accountUsage(usageWindow(prior, now)!!, now, selection, sequenceOf(
            event(-14_000, UsageSignalKind.SCREEN_ON),
            event(-14_000, UsageSignalKind.RESUME, "alpha"),
            event(3_000, UsageSignalKind.PAUSE, "alpha"),
            event(3_000, UsageSignalKind.RESUME, "unselected"),
            event(8_000, UsageSignalKind.PAUSE, "unselected"),
            event(8_000, UsageSignalKind.RESUME, "beta"),
            event(15_000, UsageSignalKind.LOCK),
            event(16_000, UsageSignalKind.SCREEN_OFF),
            event(21_000, UsageSignalKind.SCREEN_ON),
            event(23_000, UsageSignalKind.UNLOCK)
        ))
        assertEquals(listOf(
            AppDailyUsage("alpha", "2026-03-07", 10_000),
            AppDailyUsage("alpha", "2026-03-08", 3_000),
            AppDailyUsage("beta", "2026-03-08", 10_000)
        ), part.usage)
        assertEquals("beta", part.foreground)
        assertNull(usageWindow(part.cursor, now))
        val later = clock(38_000)
        val resumed = accountUsage(usageWindow(part.cursor, later)!!, later, selection, sequenceOf(
            event(29_999, UsageSignalKind.PAUSE, "beta"),
            event(34_000, UsageSignalKind.PAUSE, "beta")
        ))
        assertEquals(listOf(AppDailyUsage("beta", "2026-03-08", 4_000)), resumed.usage)
        assertNull(resumed.foreground)
    }

    @Test fun overlapsAreExcludedAndUnselectedIdentifiersAreNeverCheckpointed() {
        val now = clock(18_000)
        val batch = accountUsage(usageWindow(cursor(0), now)!!, now, selection, sequenceOf(
            event(0, UsageSignalKind.SCREEN_ON),
            event(0, UsageSignalKind.RESUME, "alpha"),
            event(3_000, UsageSignalKind.RESUME, "unselected"),
            event(7_000, UsageSignalKind.PAUSE, "unselected"),
            event(12_000, UsageSignalKind.RESUME, "beta"),
            event(14_000, UsageSignalKind.PAUSE, "alpha")
        ))
        assertEquals(listOf(
            AppDailyUsage("alpha", "2026-03-08", 8_000),
            AppDailyUsage("beta", "2026-03-08", 2_000)
        ), batch.usage)
        assertEquals("beta", batch.cursor.resumedSelected)
    }

    @Test fun rebootClockChangeAndAccessRecoveryDoNotChargeUnknownIntervals() {
        val previous = cursor(0).copy(interactive = true, resumedSelected = "alpha")
        val afterBoot = clock(40_000, 2).copy(elapsed = 5_000)
        val reboot = usageWindow(previous, afterBoot)!!
        assertEquals(midnight + 35_000, reboot.cursor.endUtc)
        assertTrue(accountUsage(reboot, afterBoot, selection, emptySequence()).usage.isEmpty())
        val clockJump = clock(120_000).copy(elapsed = 121_000)
        val corrected = usageWindow(previous, clockJump)!!
        assertEquals(corrected.end, corrected.cursor.endUtc)
        val regained = clock(22_000)
        val window = usageWindow(previous.copy(readable = false), regained)!!
        val batch = accountUsage(window, regained, selection, sequenceOf(
            event(1_000, UsageSignalKind.SCREEN_ON),
            event(1_000, UsageSignalKind.RESUME, "alpha")
        ))
        assertTrue(batch.usage.isEmpty())
        assertEquals("alpha", batch.foreground)
    }

    @Test fun dailySplitUsesActualDstMidnight() {
        val first = midnight + 82_799_000 // 23-hour spring-forward day
        val end = first + 4_000
        val now = UsageClock(end, 900_000 + end - midnight, zone, 1)
        val cursor = AppUsageCursor(endUtc = first, sampledUtc = end - 4_000,
            sampledElapsed = now.elapsed - 4_000, zone = zone.id, bootCount = 1,
            interactive = true, resumedSelected = "alpha")
        val batch = accountUsage(usageWindow(cursor, now)!!, now, selection, emptySequence())
        assertEquals(listOf(AppDailyUsage("alpha", "2026-03-08", 1_000),
            AppDailyUsage("alpha", "2026-03-09", 1_000)), batch.usage)
    }
}
