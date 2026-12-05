package com.stoppdoom.stoppdoom.mindfulness

import android.accessibilityservice.AccessibilityService
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock

/** Ignore our own task until Android returns to the original host or the user goes elsewhere. */
internal class MindfulnessPlayback(
    private val service: AccessibilityService,
    private val foreground: () -> String?,
) {
    private val handler = Handler(Looper.getMainLooper())
    private var session: Session? = null
    val active get() = session != null

    fun show(host: String, render: (Context, (Boolean) -> Unit) -> MindfulnessView,
             fallback: () -> Boolean, leaveInHost: Boolean, resume: (Boolean) -> Unit, discard: () -> Unit): Boolean {
        if (session != null) return false
        val next = Session(host, render, fallback, leaveInHost, resume, discard)
        session = next
        MindfulnessActivity.request = next
        val launched = runCatching {
            service.startActivity(Intent(service, MindfulnessActivity::class.java)
                .putExtra("pause", next.id)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_MULTIPLE_TASK or
                    Intent.FLAG_ACTIVITY_NO_ANIMATION or Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS or
                    Intent.FLAG_ACTIVITY_NO_USER_ACTION))
        }.isSuccess
        if (launched) handler.postDelayed(next.launchTimeout, 1_300)
        else clear(next)
        return launched
    }

    fun returnToHost() = session?.choose(false)

    fun foregroundChanged() {
        session?.checkReturn()
    }

    fun cancel() {
        val pending = session ?: return
        clear(pending)
        pending.activity?.close()
    }

    private fun clear(active: Session) {
        if (session !== active) return
        session = null
        MindfulnessActivity.request = null
        handler.removeCallbacksAndMessages(null)
    }

    internal inner class Session(
        private val host: String,
        val render: (Context, (Boolean) -> Unit) -> MindfulnessView,
        private val fallback: () -> Boolean,
        private val leaveInHost: Boolean,
        private val resume: (Boolean) -> Unit,
        private val discard: () -> Unit
    ) {
        val id = SystemClock.elapsedRealtimeNanos()
        var activity: MindfulnessActivity? = null
            private set
        private var returnDeadline: Long? = null
        private var left = false
        private var leaveRequested = false
        private val recheck = Runnable { checkReturn() }

        val launchTimeout = Runnable {
            if (session === this && activity == null) {
                clear(this)
                if (foreground() != host || !fallback()) discard()
            }
        }

        fun attach(view: MindfulnessActivity): Boolean {
            if (session !== this || activity != null) return false
            activity = view
            handler.removeCallbacks(launchTimeout)
            return true
        }

        fun choose(leave: Boolean) {
            if (session !== this || returnDeadline != null) return
            leaveRequested = leave
            left = leave && !leaveInHost && service.performGlobalAction(AccessibilityService.GLOBAL_ACTION_HOME)
            if (!leave || leaveInHost) restorePinnedHost()
            closeAndAwaitForeground()
        }

        private fun restorePinnedHost() {
            if (Build.VERSION.SDK_INT < 26 || activity?.hasWindowFocus() != true) return
            val pinned = service.windows.any { window ->
                window.isInPictureInPictureMode && window.root?.packageName?.toString() == host
            }
            if (!pinned) return
            service.packageManager.getLaunchIntentForPackage(host)?.let { launcher ->
                // Bring the pinned task forward without clearing the host's stack or reopening a clip.
                runCatching { activity?.startActivity(launcher.addFlags(Intent.FLAG_ACTIVITY_NO_ANIMATION)) }
            }
        }

        fun stopped(view: MindfulnessActivity) {
            if (session === this && activity === view && returnDeadline == null) closeAndAwaitForeground()
        }

        private fun closeAndAwaitForeground() {
            returnDeadline = SystemClock.uptimeMillis() + 1_500
            activity?.close()
            handler.postDelayed(recheck, 80)
        }

        fun checkReturn() {
            val deadline = returnDeadline ?: return
            if (session !== this) return
            val focused = foreground()?.takeUnless { it == service.packageName }
            when (pauseReturn(host, focused, left, SystemClock.uptimeMillis() >= deadline)) {
                PauseReturn.WAIT -> {
                    handler.removeCallbacks(recheck)
                    handler.postDelayed(recheck, 80)
                }
                PauseReturn.RESUME -> {
                    clear(this)
                    resume(leaveRequested)
                }
                PauseReturn.DISCARD -> {
                    clear(this)
                    discard()
                }
            }
        }
    }
}


internal enum class PauseReturn { WAIT, RESUME, DISCARD }

internal fun pauseReturn(host: String, foreground: String?, left: Boolean, expired: Boolean): PauseReturn =
    when {
        foreground == host && !left -> PauseReturn.RESUME
        foreground == null && !expired -> PauseReturn.WAIT
        else -> PauseReturn.DISCARD
    }
