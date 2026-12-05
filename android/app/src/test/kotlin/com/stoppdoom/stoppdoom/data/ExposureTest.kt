package com.stoppdoom.stoppdoom.data

import java.time.Instant
import java.time.ZoneId
import org.junit.Assert.*
import org.junit.Test

class ExposureTest {
    @Test fun dstAndClockAdjustmentsUseElapsedTime() {
        for (instant in listOf("2026-03-08T06:59:55Z", "2026-11-01T05:59:55Z")) {
            val from = Observation(Instant.parse(instant).toEpochMilli(), 4000, ZoneId.of("America/New_York"))
            for (jump in listOf(-3600000L, 0L, 3600000L)) {
                val to = from.copy(utc = from.utc + 15000 + jump, elapsed = 19000)
                val part = exposure("visit", from, to).single()
                assertEquals(from.local.toLocalDate().toString(), part.localDate)
                assertEquals(15000L, part.elapsedMs)
                assertEquals(from.utc + 15000, part.endUtc)
            }
            assertTrue(exposure("visit", from, from.copy(elapsed = 0)).isEmpty())
            assertTrue(exposure("visit", from, from.copy(elapsed = 100000)).isEmpty())
        }
    }
}
