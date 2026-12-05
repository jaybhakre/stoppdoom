package com.stoppdoom.stoppdoom

import java.time.Instant
import java.time.ZoneId
import java.time.ZonedDateTime
import org.junit.Assert.assertEquals
import org.junit.Test

class CivilClockTest {
    @Test fun usesActualCivilDayLengthAcrossDst() {
        val zone = ZoneId.of("America/New_York")
        val spring = civilClock(ZonedDateTime.of(2026, 3, 8, 12, 0, 0, 0, zone))
        val fall = civilClock(ZonedDateTime.of(2026, 11, 1, 12, 0, 0, 0, zone))
        assertEquals(23 * 3600000L, spring.getValue("end") - spring.getValue("start"))
        assertEquals(25 * 3600000L, fall.getValue("end") - fall.getValue("start"))
        assertEquals(12 * 3600000L, spring.getValue("end") - spring.getValue("now"))
        assertEquals(12 * 3600000L, fall.getValue("end") - fall.getValue("now"))
    }

    @Test fun sameInstantUsesTheZoneAndClosesDecemberAtNewYear() {
        val instant = Instant.parse("2026-12-31T19:00:00Z")
        val utc = civilClock(instant.atZone(ZoneId.of("UTC")))
        val india = civilClock(instant.atZone(ZoneId.of("Asia/Kolkata")))
        assertEquals(utc["now"], india["now"])
        assertEquals(Instant.parse("2027-01-01T00:00:00Z").toEpochMilli(), utc["end"])
        assertEquals(Instant.parse("2027-01-01T18:30:00Z").toEpochMilli(), india["end"])
    }
}
