package com.stoppdoom.stoppdoom.mindfulness

import android.app.Presentation
import android.content.res.Configuration
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.View
import android.view.ViewGroup
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.ScrollView
import android.widget.TextView
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.stoppdoom.stoppdoom.tracking.Host
import java.util.concurrent.FutureTask
import org.junit.After
import org.junit.Assert.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class MindfulnessViewTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private lateinit var reader: ImageReader
    private lateinit var display: VirtualDisplay
    private lateinit var presentation: Presentation
    private lateinit var root: FrameLayout

    @Before fun attachContainer() = onMain {
        reader = ImageReader.newInstance(540, 960, PixelFormat.RGBA_8888, 2)
        reader.setOnImageAvailableListener({ it.acquireLatestImage()?.close() }, Handler(Looper.getMainLooper()))
        display = requireNotNull(context.getSystemService(DisplayManager::class.java).createVirtualDisplay(
            "Mindfulness test", 540, 960, 160, reader.surface,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_OWN_CONTENT_ONLY or DisplayManager.VIRTUAL_DISPLAY_FLAG_PRESENTATION))
        presentation = Presentation(context, display.display)
        root = FrameLayout(presentation.context)
        presentation.setContentView(root)
        presentation.show()
    }

    @After fun detachContainer() = onMain {
        if (::presentation.isInitialized) presentation.dismiss()
        if (::display.isInitialized) display.release()
        if (::reader.isInitialized) reader.close()
    }

    private fun onMain(action: () -> Unit) {
        val task = FutureTask(action, Unit)
        instrumentation.runOnMainSync(task)
        task.get()
    }

    @Test fun entryGatesOpenButLeaveIsImmediate() {
        var now = 0L
        val actions = mutableListOf<Boolean>()
        lateinit var screen: MindfulnessView
        onMain {
            screen = MindfulnessView(presentation.context, MindfulPause.Entry("Instagram"),
                null, "light", { now }, { actions.add(it) })
            root.addView(screen)
            assertFalse(screen.button("Open anyway").isEnabled)
            screen.button("Open anyway").performClick()
            assertTrue(actions.isEmpty())
            assertTrue(screen.button("Leave app").isEnabled)
            assertNotNull(screen.children().filterIsInstance<ImageView>().single().drawable)
            screen.button("Leave app").performClick()
            assertEquals(listOf(true), actions)
            root.removeView(screen)
            screen = MindfulnessView(presentation.context, MindfulPause.Entry("Instagram"),
                null, "dark", { now }, { actions.add(it) })
            root.addView(screen)
            now = 10_000
        }
        SystemClock.sleep(300)
        onMain {
            assertTrue(screen.button("Open anyway").isEnabled)
            screen.button("Open anyway").performClick()
            assertEquals(listOf(true, false), actions)
        }
    }

    @Test fun scrollAndTimeShareExerciseControlsAndSkip() {
        var now = 0L
        val actions = mutableListOf<Boolean>()
        lateinit var scroll: MindfulnessView
        onMain {
            scroll = MindfulnessView(presentation.context, MindfulPause.Scroll(20, "reels"),
                MindfulActivity.BREATHING, "light", { now }, { actions.add(it) })
            root.addView(scroll)
            assertTrue(scroll.hasText("That’s 20 reels."))
            assertTrue(scroll.hasText("Inhale"))
            assertFalse(scroll.button("Continue").isEnabled)
            assertFalse(scroll.hasText("Choose activity"))
            assertFalse(scroll.hasText("Hide activities"))
            assertTrue(scroll.hasText("Guided breathing\nFollow one slow breath."))
            now = 12_000
        }
        SystemClock.sleep(300)
        onMain {
            assertTrue(scroll.button("Continue").isEnabled)
            scroll.button("Continue").performClick()
            root.removeView(scroll)
            val time = MindfulnessView(presentation.context, MindfulPause.Time("Instagram", 10),
                MindfulActivity.LOOK_AWAY, "dark", { now },
                { actions.add(it) })
            root.addView(time)
            assertTrue(time.hasText("You’ve used Instagram for 10 minutes."))
            assertFalse(time.button("Continue").isEnabled)
            time.button("Skip exercise").performClick()
            assertEquals(listOf(false, false), actions)
        }
    }

    @Test fun detachingCancelsCountdownAndNewPanelStartsFresh() {
        var now = 0L
        lateinit var screen: MindfulnessView
        onMain {
            screen = MindfulnessView(presentation.context, MindfulPause.Entry("Instagram"),
                null, "light", { now }, { fail("Unexpected action") })
            root.addView(screen)
            root.removeView(screen)
            now = 30_000
        }
        SystemClock.sleep(300)
        onMain {
            assertFalse(screen.button("Open anyway").isEnabled)
            val fresh = MindfulnessView(presentation.context, MindfulPause.Entry("Instagram"),
                null, "light", { now }, { fail("Unexpected action") })
            root.addView(fresh)
            assertFalse(fresh.button("Open anyway").isEnabled)
            assertTrue(fresh.hasText("10s"))
        }
    }

    @Test fun largeTextInShortWindowKeepsActionsSeparateAndReachable() = onMain {
        val config = Configuration(presentation.context.resources.configuration).apply {
            fontScale = 2f
            screenWidthDp = 280
        }
        val compact = MindfulnessView(presentation.context.createConfigurationContext(config),
            MindfulPause.Time("Instagram", 10), MindfulActivity.LOOK_AWAY, "dark") { }
        root.addView(compact)
        compact.measure(View.MeasureSpec.makeMeasureSpec(280, View.MeasureSpec.EXACTLY),
            View.MeasureSpec.makeMeasureSpec(330, View.MeasureSpec.EXACTLY))
        compact.layout(0, 0, 280, 330)
        val scroll = compact.children().filterIsInstance<ScrollView>().single()
        val buttons = listOf(compact.button("Leave app"), compact.button("Continue"),
            compact.button("Skip exercise"))
        val bounds = buttons.map { button ->
            android.graphics.Rect(0, 0, button.width, button.height).also {
                scroll.offsetDescendantRectToMyCoords(button, it)
            }
        }
        assertTrue(bounds.zipWithNext().all { (above, below) -> above.bottom <= below.top })
        assertTrue(scroll.getChildAt(0).height >= bounds.last().bottom)
        assertTrue(scroll.getChildAt(0).height > scroll.height)
    }

    @Test fun allSevenVariantsUseTheCorrectActionsInBothThemes() = onMain {
        val screens = listOf(
            MindfulPause.Entry("Instagram") to "Do you really want to open Instagram?",
            MindfulPause.Entry(Host.REELS) to "Do you really want to watch Reels?",
            MindfulPause.Entry(Host.SHORTS) to "Do you really want to watch Shorts?",
            MindfulPause.Scroll(20, "reels") to "That’s 20 reels.",
            MindfulPause.Time("Instagram", 5) to "You’ve used Instagram for 5 minutes.",
            MindfulPause.Quota(context.packageName, "Instagram Reels", 104, 100, Host.REELS)
                to "That’s enough Reels for today.",
            MindfulPause.Quota(context.packageName, "Instagram", 1_203_000, 1_200_000) to "Time’s up."
        )
        for (theme in listOf("light", "dark")) {
            for ((model, heading) in screens) {
                val actions = mutableListOf<Boolean>()
                val exercise = MindfulActivity.LOOK_AWAY.takeIf {
                    model is MindfulPause.Scroll || model is MindfulPause.Time
                }
                val view = MindfulnessView(presentation.context, model, exercise, theme) { actions.add(it) }
                root.addView(view)
                assertEquals(theme == "dark", view.dark)
                assertTrue(view.hasText(heading))
                assertTrue(view.children().filterIsInstance<ImageView>().first().drawable != null)
                when (model) {
                    is MindfulPause.Entry -> {
                        assertTrue(view.hasText("10s"))
                        assertFalse(view.button(model.proceedLabel).isEnabled)
                    }
                    is MindfulPause.Quota -> {
                        assertTrue(view.hasText(model.app))
                        val figures = if (model.host == null) "20 min 3 sec / 20 min" else "104 / 100"
                        assertTrue(view.hasText(figures))
                        assertTrue(view.hasText("Daily limit"))
                        assertTrue(view.hasText("Midnight"))
                        assertEquals(listOf(model.leaveLabel), view.children().filterIsInstance<Button>()
                            .filter { it.visibility == View.VISIBLE }.map { it.text.toString() }.toList())
                    }
                    else -> {
                        assertTrue(view.hasText("Look away"))
                        assertFalse(view.button("Continue").isEnabled)
                        assertTrue(view.button("Skip exercise").isEnabled)
                    }
                }
                view.button(model.leaveLabel).performClick()
                assertEquals(listOf(true), actions)
                root.removeView(view)
            }
        }
        val shortsQuota = MindfulPause.Quota(context.packageName, "YouTube Shorts", 65, 60, Host.SHORTS)
        val shorts = MindfulnessView(presentation.context, shortsQuota, null, "dark") { }
        root.addView(shorts)
        assertTrue(shorts.hasText("That’s enough Shorts for today."))
        assertTrue(shorts.hasText("65 / 60"))
        assertTrue(shorts.button("Leave Shorts").isEnabled)
    }

    private fun View.children(): Sequence<View> = sequence {
        yield(this@children)
        if (this@children is ViewGroup) {
            for (i in 0 until childCount) yieldAll(getChildAt(i).children())
        }
    }

    private fun View.button(text: String) = children().filterIsInstance<Button>().single { it.text == text }
    private fun View.hasText(text: String) = children().filterIsInstance<TextView>().any { it.text == text }
}
