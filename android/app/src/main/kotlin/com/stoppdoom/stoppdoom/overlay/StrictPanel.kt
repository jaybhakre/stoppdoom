package com.stoppdoom.stoppdoom.overlay

import android.accessibilityservice.AccessibilityService
import android.graphics.PixelFormat
import android.view.View
import android.view.WindowManager
import com.stoppdoom.stoppdoom.mindfulness.ActivityRotation
import com.stoppdoom.stoppdoom.mindfulness.MindfulPause
import com.stoppdoom.stoppdoom.mindfulness.MindfulnessPlayback
import com.stoppdoom.stoppdoom.mindfulness.MindfulnessPreferences
import com.stoppdoom.stoppdoom.mindfulness.MindfulnessView

internal class StrictPanel(
    private val service: AccessibilityService,
    private val playback: MindfulnessPlayback
) {
    private var hosted = false
    private val manager = service.getSystemService(WindowManager::class.java)
    private var layer: View? = null
    private var attachedId: Int? = null
    val windowId get() = attachedId ?: layer?.createAccessibilityNodeInfo()?.windowId?.takeIf { it >= 0 }
        ?.also { attachedId = it }

    fun recheckHost() {
        if (hosted) playback.returnToHost()
    }

    val visible get() = hosted || layer != null

    fun showMindfulness(pause: MindfulPause, preferences: MindfulnessPreferences,
                        rotation: ActivityRotation, theme: String, playbackHost: String?,
                        onAbandon: () -> Unit, leaveInHost: Boolean = false,
                        canOverlay: () -> Boolean = { true }, onOverlayShown: () -> Unit = {},
                        action: (Boolean) -> Unit): Boolean {
        if (visible) return false
        val initial = when (pause) {
            is MindfulPause.Scroll, is MindfulPause.Time -> rotation.choose(preferences)
            else -> null
        }
        fun fallback(): Boolean {
            hosted = false
            if (!canOverlay()) return false
            val shown = attach(MindfulnessView(service, pause, initial, theme, action = action))
            if (shown) {
                if (initial != null) rotation.shown(initial)
                onOverlayShown()
            }
            return shown
        }
        if (playbackHost != null) {
            hosted = playback.show(playbackHost, { context, choose ->
                if (initial != null) rotation.shown(initial)
                MindfulnessView(context, pause, initial, theme, action = choose)
            }, ::fallback, leaveInHost, action, {
                hosted = false
                onAbandon()
            })
            if (hosted) return true
        }
        return fallback()
    }

    private fun attach(overlay: View): Boolean {
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT, WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT
        ).apply { setTitle("Stoppdoom intervention") }
        overlay.fitsSystemWindows = true
        try {
            manager.addView(overlay, params)
        } catch (_: WindowManager.BadTokenException) {
            return false
        } catch (_: WindowManager.InvalidDisplayException) {
            return false
        }
        layer = overlay
        return true
    }

    fun hide() {
        if (hosted) {
            hosted = false
            playback.cancel()
        }
        val attached = layer
        layer = null
        attachedId = null
        if (attached != null) runCatching { manager.removeViewImmediate(attached) }
    }

}
