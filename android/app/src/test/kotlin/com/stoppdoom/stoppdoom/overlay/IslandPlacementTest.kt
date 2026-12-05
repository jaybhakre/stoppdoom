package com.stoppdoom.stoppdoom.overlay

import com.stoppdoom.stoppdoom.data.IslandStats
import com.stoppdoom.stoppdoom.data.MascotMood
import org.junit.Assert.*
import org.junit.Test

class IslandPlacementTest {
    private val display = Box(0, 0, 1080, 2400)
    private val safe = Box(78, 168, 924, 2180)
    private val camera = Box(480, 0, 145, 136)

    @Test fun centeredPixelCutoutFitsGapAndLeavesTapAreaBelowStatusBar() {
        val island = placeIsland(display, safe, camera, true, 2.625f, 1f, 50)!!
        assertTrue(island.wraps)
        assertTrue(island.compact.centerX - island.cutoutGap / 2 <= camera.x)
        assertTrue(island.compact.centerX + island.cutoutGap / 2 >= camera.right)
        assertEquals(camera.centerX, island.compact.centerX)
        assertEquals(camera.centerX, island.expanded.centerX)
        assertEquals(camera.centerY, island.compact.y + island.compactVisualHeight / 2)
        assertTrue(island.compact.bottom - safe.y >= 63)
        assertEquals(95, island.compactVisualHeight)
        assertTrue(island.compact.width >= island.compactVisualHeight * 4)
        assertTrue(island.compactVisualHeight < island.compact.height)
        assertTrue(island.expanded.x >= safe.x)
        assertTrue(island.expanded.right <= safe.right)
        assertEquals(767, island.expanded.width)
    }

    @Test fun offsetMissingRotatedAndLargeTextUseSafeFallback() {
        val candidates = listOf(
            placeIsland(display, safe, Box(100, 0, 145, 136), true, 2.625f, 1f, 50),
            placeIsland(display, safe, null, true, 2.625f, 1f, 50),
            placeIsland(display, safe, camera, false, 2.625f, 1f, 50),
            placeIsland(display, safe, camera, true, 2.625f, 2f, 50)
        )
        candidates.forEach { result ->
            val island = result!!
            assertFalse(island.wraps)
            assertEquals(0, island.cutoutGap)
            assertTrue(island.compactVisualHeight < island.compact.height)
            assertTrue(island.compact.y >= safe.y)
            assertTrue(island.expanded.bottom <= safe.bottom)
        }
        assertNull(placeIsland(display, Box(0, 0, 80, 150), null, true, 2.625f, 1f, 50))
    }

    @Test fun mascotThresholdsUseUnroundedPlatformRatio() {
        val samples = mapOf(0L to MascotMood.HAPPY, 49L to MascotMood.HAPPY,
            50L to MascotMood.TIRED, 69L to MascotMood.TIRED, 70L to MascotMood.EXHAUSTED,
            99L to MascotMood.EXHAUSTED, 100L to MascotMood.DEAD)
        for ((views, mood) in samples) assertEquals(mood, IslandStats("REELS", views, 100, 0).mood)
        val over = IslandStats("SHORTS", 9, 7, 2500)
        assertEquals(0L, over.remaining)
        assertEquals(1f, over.progress, 0f)
    }
}
