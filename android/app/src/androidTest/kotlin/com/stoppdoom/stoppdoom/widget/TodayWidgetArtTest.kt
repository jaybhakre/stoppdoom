package com.stoppdoom.stoppdoom.widget

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.stoppdoom.stoppdoom.MascotAccents
import com.stoppdoom.stoppdoom.data.MascotMood
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class TodayWidgetArtTest {
    @Test fun compactAndWideRenderTonalSurfacesAndPartialProgress() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val art = TodayWidgetArt(context, "7h 00m", "29%", .29, MascotMood.HAPPY)
        for (dark in listOf(false, true)) {
            val palette = MascotAccents.colors(context, MascotMood.HAPPY, dark)
            assertNotEquals(MascotAccents.neutral(dark).cardSurface, palette.cardSurface)
            for (wide in listOf(false, true)) {
                val bitmap = art.draw(wide, dark)
                try {
                    val ringX = if (wide) 421 else 128
                    assertEquals(if (wide) 560 else 256, bitmap.width)
                    assertEquals(256, bitmap.height)
                    assertEquals(palette.cardSurface, bitmap.getPixel(30, 211))
                    assertEquals(palette.progress, bitmap.getPixel(ringX, 23))
                    assertEquals(palette.track, bitmap.getPixel(ringX, 233))
                } finally {
                    bitmap.recycle()
                }
            }
        }
    }
}
