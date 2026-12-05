package com.stoppdoom.stoppdoom.apptime

import android.accessibilityservice.AccessibilityService
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import com.stoppdoom.stoppdoom.data.HistoryRepository
import com.stoppdoom.stoppdoom.mindfulness.ActivityRotation
import com.stoppdoom.stoppdoom.mindfulness.MindfulPause
import com.stoppdoom.stoppdoom.mindfulness.MindfulnessPlayback
import com.stoppdoom.stoppdoom.tracking.Host
import com.stoppdoom.stoppdoom.overlay.StrictPanel
import java.time.ZonedDateTime

/** Live accessibility windows drive visits. Only daily quotas need a UsageEvents sample. */
internal class AppInterventions(
    private val service: AccessibilityService,
    private val foreground: () -> String?,
    private val scrollPanelVisible: () -> Boolean,
    private val scrollStrictVisible: () -> Boolean,
    private val dismissScrollPause: () -> Unit,
    private val feedSettling: () -> Boolean,
    private val rotation: ActivityRotation,
    private val playback: MindfulnessPlayback,
    private val onPlaybackAbandoned: (String) -> Unit,
    private val onShown: () -> Unit,
    private val onResumed: (String) -> Unit
) {
    private val repository = AppTimeRepository.get(service)
    private val history = HistoryRepository.get(service)
    private val catalog = AppCatalog(service)
    private val panel = StrictPanel(service, playback)
    private val handler = Handler(Looper.getMainLooper())
    private var current: Visit? = null
    private var visiblePrompt: AppPrompt? = null
    private var ticket = 0L
    private var obscured = false
    private val deadline = Runnable { evaluate() }

    private data class Visit(val app: String, val policy: AppVisitPolicy)

    val windowId get() = panel.windowId
    val visible get() = panel.visible
    val optionalVisible get() = visible && visiblePrompt != AppPrompt.STRICT
    val strictVisible get() = visible && visiblePrompt == AppPrompt.STRICT

    fun connected() {
        repository.onPreferencesChanged = ::refresh
        onWindowChanged()
    }

    fun disconnected() {
        repository.onPreferencesChanged = null
        reset()
    }

    fun onWindowChanged() {
        val app = foreground()
        if (app == null) {
            if (playback.active) return
            if (!obscured) {
                obscured = true
                cancel()
            }
            return
        }
        if (current?.app != app) {
            cancel()
            val elapsed = SystemClock.elapsedRealtime()
            current = Visit(app, AppVisitPolicy(elapsed))
            obscured = false
            schedule(250)
        } else if (obscured) {
            obscured = false
            current?.policy?.resume(SystemClock.elapsedRealtime())
            schedule(250)
        }
    }

    fun refresh() {
        if (playback.active) {
            if (strictVisible) panel.recheckHost()
            return
        }
        cancel()
        onWindowChanged()
        if (current != null && !obscured) schedule(250)
    }

    fun countPanelStarted() {
        cancel()
    }

    fun checkQuotaBehindOverlay() {
        if (current != null) schedule(300)
    }

    fun countPanelEnded() {
        current?.policy?.resume(SystemClock.elapsedRealtime())
        if (current != null) schedule(350)
    }

    fun beforeFeedPause(packageId: String, ready: () -> Unit) {
        if (!repository.access) {
            ready()
            return
        }
        if (current?.app != packageId) onWindowChanged()
        if (current?.app == packageId) evaluate(ready) else ready()
    }

    fun reset() {
        cancel()
        current = null
        obscured = false
    }

    private fun evaluate(feedReady: (() -> Unit)? = null) {
        val visit = current ?: return
        if (!eligible(visit)) return
        if (feedReady != null) handler.removeCallbacks(deadline)
        val request = ++ticket
        repository.configuration(visit.app) { result ->
            if (request != ticket || !eligible(visit)) return@configuration
            val config = result.getOrNull()?.takeIf { it.selectedSince != null }
            val needsUsage = config?.let(::canCheckQuota) == true
            if (config == null ||
                (!needsUsage && (feedReady != null ||
                    (!config.activeEntryPause && config.activeSessionPauseMinutes == null)))) {
                feedReady?.invoke()
                return@configuration
            }
            val app = catalog.app(visit.app)?.takeIf { it.canIntervene }
            if (app == null) {
                feedReady?.invoke()
                return@configuration
            }
            if (!needsUsage) {
                apply(visit, app, config, used = null, feedReady)
                return@configuration
            }
            repository.refresh { response ->
                if (request != ticket || !eligible(visit)) return@refresh
                val snapshot = response.getOrNull()
                val currentConfig = if (snapshot == null) config else snapshot.settings.firstOrNull {
                    it.packageId == visit.app && it.selectedSince != null
                }
                if (currentConfig == null) {
                    feedReady?.invoke()
                    return@refresh
                }
                val used = snapshot?.takeIf { it.sourceReady && repository.access }?.let {
                    it.today.firstOrNull { usage -> usage.packageId == visit.app }?.elapsedMs ?: 0
                }
                apply(visit, app, currentConfig, used, feedReady)
            }
        }
    }

    private fun apply(visit: Visit, app: LaunchableApp, config: AppTracking, used: Long?,
                      feedReady: (() -> Unit)?) {
        val now = ZonedDateTime.now()
        val midnight = now.toLocalDate().plusDays(1).atStartOfDay(now.zone)
        val untilMidnight = midnight.toInstant().toEpochMilli() - now.toInstant().toEpochMilli()
        val elapsed = SystemClock.elapsedRealtime()
        val strictOnly = feedReady != null || visible || scrollPanelVisible()
        val prompt = visit.policy.due(config, used, elapsed, strictOnly)
        val strictDelay = visit.policy.strictDelay(config, used) ?: 2_000L.takeIf { canCheckQuota(config) }
        if (prompt == null) {
            val sessionDelay = if (strictOnly) null else visit.policy.sessionDelay(config, elapsed)
            val wait = listOfNotNull(strictDelay, sessionDelay).minOrNull()
            if (wait != null) schedule(minOf(wait, untilMidnight).coerceAtLeast(300))
            feedReady?.invoke()
            return
        }
        // A pending confirmed feed insert can make the scroll quota due.
        if (feedSettling()) {
            if (feedReady == null) schedule(300)
            return
        }
        if (prompt == AppPrompt.STRICT) {
            panel.hide()
            visiblePrompt = null
            dismissScrollPause()
        }
        val pause = when (prompt) {
            AppPrompt.STRICT -> MindfulPause.Quota(visit.app, app.label, requireNotNull(used),
                requireNotNull(config.limitMinutes) * 60_000L)
            AppPrompt.ENTRY -> MindfulPause.Entry(app.label)
            AppPrompt.SESSION -> MindfulPause.Time(app.label, requireNotNull(config.activeSessionPauseMinutes))
        }
        val playbackHost = visit.app.takeIf { prompt == AppPrompt.STRICT || Host.entries.any { host -> host.pkg == it } }
        val shown = panel.showMindfulness(pause, history.mindfulness, rotation, history.theme,
            playbackHost, canOverlay = { foreground() == visit.app }, onAbandon = {
                reset()
                onPlaybackAbandoned(visit.app)
            }) { leave -> dismiss(visit, leave) }
        if (!shown) return
        visiblePrompt = prompt
        visit.policy.handled()
        onShown()
        if (prompt == AppPrompt.STRICT) {
            handler.postDelayed({ refresh() }, untilMidnight.coerceAtLeast(1))
        } else if (strictDelay != null) {
            schedule(minOf(strictDelay, untilMidnight).coerceAtLeast(300))
        }
    }

    private fun canCheckQuota(config: AppTracking): Boolean =
        config.strict && config.limitMinutes != null && repository.access

    private fun dismiss(visit: Visit, leave: Boolean) {
        if (!visible || current !== visit) return
        val stillForeground = foreground() == visit.app && !scrollPanelVisible()
        cancel()
        visit.policy.resume(SystemClock.elapsedRealtime())
        if (stillForeground) {
            if (leave) service.performGlobalAction(AccessibilityService.GLOBAL_ACTION_HOME)
            else onResumed(visit.app)
        }
        schedule(450)
    }

    private fun eligible(visit: Visit): Boolean =
        !strictVisible && !scrollStrictVisible() && !playback.active &&
            current === visit && foreground() == visit.app

    private fun schedule(delay: Long) {
        handler.removeCallbacks(deadline)
        handler.postDelayed(deadline, delay)
    }

    private fun cancel() {
        ticket++
        handler.removeCallbacksAndMessages(null)
        visiblePrompt = null
        panel.hide()
    }
}
