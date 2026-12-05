package com.stoppdoom.stoppdoom.overlay

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.view.View
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.stoppdoom.stoppdoom.MascotAccents
import com.stoppdoom.stoppdoom.data.IslandStats
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import kotlin.math.roundToInt

@RunWith(AndroidJUnit4::class)
class IslandRenderingTest {
    @Test fun mascotMoodsRenderAndExpandedPanelShowsProgress() {
        val instrumentation = InstrumentationRegistry.getInstrumentation()
        instrumentation.runOnMainSync {
            val view = IslandView(instrumentation.targetContext)
            val density = view.resources.displayMetrics.density
            fun dp(value: Int) = (value * density).roundToInt()
            val display = Box(0, 0, dp(400), dp(800))
            val safe = Box(dp(16), dp(54), dp(368), dp(722))
            val camera = Box(dp(181), 0, dp(42), dp(48))
            val stats = IslandStats("SHORTS", 10, 20, 72_000)
            val placement = placeIsland(display, safe, camera, true, density, 1f,
                view.compactTextWidth(stats))!!
            assertTrue(placement.wraps)

            fun render(fraction: Float): Bitmap {
                fun size(compact: Int, expanded: Int) =
                    (compact + (expanded - compact) * fraction).roundToInt()
                val width = size(placement.compact.width, placement.expanded.width)
                val height = size(placement.compact.height, placement.expanded.height)
                view.fraction = fraction
                view.measure(View.MeasureSpec.makeMeasureSpec(width, View.MeasureSpec.EXACTLY),
                    View.MeasureSpec.makeMeasureSpec(height, View.MeasureSpec.EXACTLY))
                view.layout(0, 0, width, height)
                return Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888).also {
                    view.draw(Canvas(it))
                }
            }

            val mascots = listOf(100, 20, 14, 10).map { budget ->
                view.bind(stats.copy(budget = budget), placement, dark = true)
                val compact = render(0f)
                val wingWidth = (compact.width - placement.cutoutGap) / 2 - dp(4)
                val pixels = IntArray(wingWidth * placement.compactVisualHeight)
                compact.getPixels(pixels, 0, wingWidth, dp(4), 0, wingWidth, placement.compactVisualHeight)
                assertTrue(pixels.any { Color.red(it) > 160 })
                assertEquals(Color.TRANSPARENT, compact.getPixel(compact.width / 2, compact.height - 1))
                pixels.toList()
            }
            assertEquals(4, mascots.distinct().size)

            view.bind(stats, placement, dark = true)
            view.setExpanded(true)
            assertEquals("10 Shorts watched today. 10 left. Daily limit 20. Session 1m. Collapse Doom Island.",
                view.contentDescription.toString())
            val fraction = .89f
            val animating = render(fraction)
            val visualHeight = placement.compactVisualHeight
            val belowPanel = (visualHeight + (placement.expanded.height - visualHeight) * fraction)
                .roundToInt() + 1
            assertEquals(Color.TRANSPARENT, animating.getPixel(animating.width / 4, belowPanel))
            val expanded = render(1f)
            val top = placement.expandedContentTop
            val contentHeight = expanded.height - top
            val metricsLeft = (expanded.width * .34f + dp(14)).roundToInt()
            val metricsWidth = expanded.width - dp(18) - metricsLeft
            val barY = top + (contentHeight * .52f).roundToInt()
            val colors = MascotAccents.colors(view.context, stats.mood, dark = true)
            assertEquals(colors.progress, expanded.getPixel(metricsLeft + metricsWidth / 4, barY))
            assertEquals(colors.track, expanded.getPixel(metricsLeft + metricsWidth * 3 / 4, barY))
            assertEquals(colors.divider, expanded.getPixel(expanded.width / 2, top + dp(3)))
            val footerY = top + (contentHeight * .73f).roundToInt()
            val dividerReds = (Color.red(colors.cardSurface) + 1)..Color.red(colors.divider)
            assertTrue((-1..1).any { offset ->
                Color.red(expanded.getPixel(expanded.width / 2, footerY + offset)) in dividerReds
            })
        }
    }
}
