package com.stoppdoom.stoppdoom.tracking

import com.stoppdoom.stoppdoom.apptime.AppInterventions
import com.stoppdoom.stoppdoom.data.HEARTBEAT_MS
import com.stoppdoom.stoppdoom.data.Observation
import com.stoppdoom.stoppdoom.data.SCROLL_SESSION_GRACE_MS
import com.stoppdoom.stoppdoom.data.FeedQuota
import com.stoppdoom.stoppdoom.overlay.StrictPanel
import com.stoppdoom.stoppdoom.mindfulness.ActivityRotation
import com.stoppdoom.stoppdoom.mindfulness.MindfulPause
import com.stoppdoom.stoppdoom.mindfulness.MindfulnessPlayback
import com.stoppdoom.stoppdoom.mindfulness.feedName
import com.stoppdoom.stoppdoom.sound.DoomAudio
import java.time.LocalDate
import com.stoppdoom.stoppdoom.data.HistoryRepository
import com.stoppdoom.stoppdoom.overlay.DoomIsland
import android.content.res.Configuration
import java.time.ZonedDateTime
import android.accessibilityservice.AccessibilityService
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.content.pm.ApplicationInfo
import android.graphics.Rect
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.os.SystemClock
import android.util.Log
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.view.accessibility.AccessibilityWindowInfo

class ProbeService : AccessibilityService() {
    companion object {
        var connected = false
            private set
    }

    private val consent by lazy { AccessibilityConsent(this) }
    private val consentListener = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
        if (key == AccessibilityConsent.VERSION_KEY && !consent.granted) {
            disconnect()
            disableSelf()
        }
    }
    private val history by lazy { HistoryRepository.get(this) }
    private val island by lazy { DoomIsland(this, ::canExpandIsland) }
    private val playback by lazy {
        MindfulnessPlayback(this, ::foregroundPackage)
    }
    private val strict by lazy { StrictPanel(this, playback) }
    private var ignoreScrollBefore = 0L
    private var awaitingPagerMotion = false
    private var scrollQuota: FeedQuota? = null
    private var pendingQuotaCount: Int? = null
    private var navigatingFromFeed = false
    private val quotaExpiry = Runnable {
        if (playback.active) strict.recheckHost() else refreshFeed()
    }
    private val pauseGate = FeedPauseGate()
    private var visiblePause: Pair<FeedPause, Int?>? = null
    private val activityRotation = ActivityRotation()
    private val appInterventions by lazy {
        AppInterventions(this, ::foregroundPackage,
            { strict.visible }, { scrollQuota != null },
            { if (visiblePause != null) hideFeedPanel(resumeAppTimer = false) },
            { geometryHost != null || reducer.pending != null || pendingQuotaCount != null },
            activityRotation, playback, onPlaybackAbandoned = ::abandonIntervention, ::suspendProbe, ::prepareHostReturn)
    }
    private val audio by lazy { DoomAudio.get(this) }
    private var preferencesGeneration = 0L
    private var observing: Host? = null
    private var checkReconnect = true
    private var visitHost: Host? = null
    private var inHostGap = false
    private var resetEntryInGap = false
    private var feedOverlayOpen = false
    private val hostGapExpiry = Runnable { history.expireHostGap() }
    private var generation = 0L
    private val heartbeat: Runnable = object : Runnable {
        override fun run() {
            if (playback.active) return
            val host = observing ?: return
            val root = activeHostRoot() ?: return suspendWithoutFeedRoot()
            if (root.windowId != window || hostOf(root) != host) return probeFeed()
            val evidence = inspect(root, host)
            if (history.failed) return suspendProbe()
            if (evidence.surface != Surface.FEED) {
                return suspendForEvidence(host, evidence)
            }
            if (strict.visible) refreshFeed()
            else persist(host)
            scheduleHeartbeat()
        }
    }
    private val trace by lazy { SignalTrace(this) }
    private val snapped = SnappedPager()
    private var geometryMode = false
    private var geometryHost: Host? = null
    private val reducer = FeedProbe()
    private val handler = Handler(Looper.getMainLooper())
    private var lastSurface: Surface? = null
    // A window-state package is an early rejection hint, never proof of node ownership.
    private var foregroundHint: WindowPackageHint? = null
    private var verifiedForeground: WindowPackageHint? = null
    private var window = -1
    private var registered = false
    private val debug by lazy { applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0 }
    private val screenOff = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == Intent.ACTION_SCREEN_OFF) {
                appInterventions.reset()
                leave("lock")
            } else {
                appInterventions.refresh()
                if (scrollQuota != null && playback.active) strict.recheckHost()
                history.trackingClockChanged(reset = intent.action != Intent.ACTION_DATE_CHANGED)
                if (observing != null) {
                    handler.removeCallbacks(heartbeat)
                    heartbeat.run()
                }
            }
        }
    }

    override fun onServiceConnected() {
        if (!consent.granted) {
            disableSelf()
            return
        }
        checkReconnect = true
        history.initialize()
        history.trackingServiceConnected()
        history.onFeedPreferencesChanged = {
            preferencesGeneration++
            audio.stop(preview = false)
            if (visitHost?.let { !history.isEnabled(it.name) } == true) leave("disabled")
            if (scrollQuota != null && playback.active) strict.recheckHost() else refreshFeed()
        }
        history.beforeHistoryReset = {
            val feed = observing?.name
            leave("reset")
            appInterventions.reset()
            feed
        }
        history.afterHistoryReset = {
            probeFeed()
            appInterventions.onWindowChanged()
        }
        connected = true
        consent.preferences.registerOnSharedPreferenceChangeListener(consentListener)
        if (!registered) registerReceiver(screenOff, IntentFilter(Intent.ACTION_SCREEN_OFF).apply {
            addAction(Intent.ACTION_TIME_CHANGED)
            addAction(Intent.ACTION_TIMEZONE_CHANGED)
            addAction(Intent.ACTION_DATE_CHANGED)
        })
        registered = true
        appInterventions.connected()
    }

    private fun singleFocusedApp(): AccessibilityWindowInfo? {
        if (!connected || !consent.granted || !getSystemService(PowerManager::class.java).isInteractive ||
            getSystemService(KeyguardManager::class.java).isKeyguardLocked) return null
        val apps = windows.filter { it.type == AccessibilityWindowInfo.TYPE_APPLICATION }
        return apps.singleOrNull()?.takeIf { it.isFocused }
    }

    private fun activeApplicationRoot(
        allowedPackages: Set<String>? = null,
        expectedWindowId: Int? = null,
        app: AccessibilityWindowInfo? = singleFocusedApp(),
    ): AccessibilityNodeInfo? {
        if (app == null || (expectedWindowId != null && app.id != expectedWindowId)) return null
        if (allowedPackages != null && !mayReadFeedWindow(app.id, foregroundHint, allowedPackages)) return null
        val activeRoot = rootInActiveWindow ?: return null
        val overlay = activeRoot.windowId == island.windowId || activeRoot.windowId == strict.windowId ||
            activeRoot.windowId == appInterventions.windowId
        if (!app.isActive && !overlay) return null
        val root = when {
            activeRoot.windowId == app.id -> activeRoot
            overlay -> app.root
            else -> null
        }
        val packageName = root?.packageName?.toString() ?: return null
        verifiedForeground = WindowPackageHint(app.id, packageName)
        return root.takeIf { allowedPackages == null || packageName in allowedPackages }
    }

    private fun foregroundPackage(): String? {
        val app = singleFocusedApp() ?: return null
        if (app.isActive) {
            verifiedForeground?.takeIf { it.windowId == app.id }?.let { return it.packageName }
        }
        return activeApplicationRoot(app = app)?.packageName?.toString()
    }

    private fun activeHostRoot(expectedWindowId: Int? = null): AccessibilityNodeInfo? {
        if (!history.platformsLoaded) return null
        val enabled = Host.entries.filter { history.isEnabled(it.name) }.map { it.pkg }.toSet()
        if (enabled.isEmpty()) return null
        return activeApplicationRoot(enabled, expectedWindowId)
    }

    private fun hostOf(node: AccessibilityNodeInfo) =
        Host.entries.firstOrNull { it.pkg == node.packageName?.toString() }

    private fun focusedApplicationWindow(): AccessibilityWindowInfo? =
        windows.singleOrNull {
            it.type == AccessibilityWindowInfo.TYPE_APPLICATION && it.isFocused && it.isActive
        }

    private fun focusedApplicationRoot(host: Host): AccessibilityNodeInfo? =
        focusedApplicationWindow()
            ?.takeIf { mayReadFeedWindow(it.id, foregroundHint, setOf(host.pkg)) }
            ?.root?.takeIf { hostOf(it) == host }

    private fun focusedApplicationPackage(): String? {
        val app = focusedApplicationWindow() ?: return null
        return foregroundHint?.takeIf { it.windowId == app.id }?.packageName
            ?: app.root?.packageName?.toString()
    }

    private data class Evidence(
        val surface: Surface,
        val selectedPage: Int?,
        val viewport: Int,
        val aligned: Boolean,
        val feedOverlay: Boolean
    )

    private fun inspect(root: AccessibilityNodeInfo, host: Host): Evidence {
        val queue = ArrayDeque<Pair<AccessibilityNodeInfo, Boolean>>()
        queue.add(root to false)
        val ids = mutableSetOf<String>()
        var viewport = Rect()
        val pages = mutableListOf<Rect>()
        val selected = mutableSetOf<Int>()
        var visited = 0
        var complete = true
        while (queue.isNotEmpty() && visited++ < 256) {
            val (node, insidePager) = queue.removeFirst()
            if (!node.isVisibleToUser || node.packageName?.toString() != host.pkg) continue
            val id = node.viewIdResourceName?.removePrefix("${host.pkg}:id/")
            if (id != null) ids.add(id)
            if (id in host.pager) viewport = Rect().also { node.getBoundsInScreen(it) }
            if (insidePager) pages.add(Rect().also { node.getBoundsInScreen(it) })
            val item = node.collectionItemInfo
            if (insidePager && item != null && (item.isSelected || node.isSelected) && item.rowIndex >= 0)
                selected.add(item.rowIndex)
            if (queue.size + node.childCount > 256) { complete = false; break }
            for (i in 0 until node.childCount) {
                node.getChild(i)?.let { queue.add(it to (id in host.pager)) }
            }
        }
        val full = complete && queue.isEmpty() && selected.size <= 1
        val surface = classify(host, ids, full)
        trace.tree(host, ids, visited, full, selected.singleOrNull(), surface)
        val tolerance = maxOf(4, viewport.height() / 50)
        val aligned = viewport.height() > 0 && pages.count {
            kotlin.math.abs(it.top - viewport.top) <= tolerance &&
                kotlin.math.abs(it.bottom - viewport.bottom) <= tolerance
        } == 1
        if (surface == Surface.FEED) trace.message("geometry/${host.name}",
            "height=${viewport.height()} children=${pages.size} aligned=$aligned")
        return Evidence(surface, selected.singleOrNull(), viewport.height(), aligned, hasFeedOverlay(host, ids))
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        if (!connected || !consent.granted || history.resetting) return
        val type = event.eventType
        val windowEvent = type == AccessibilityEvent.TYPE_WINDOWS_CHANGED ||
            type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED
        val sourceHost = Host.entries.firstOrNull { it.pkg == event.packageName?.toString() }
        if (!windowEvent && (sourceHost == null || !history.isEnabled(sourceHost.name))) return
        if (type == AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED && event.windowId >= 0) {
            verifiedForeground = null
            foregroundHint = event.packageName?.toString()?.let { WindowPackageHint(event.windowId, it) }
        } else if (type == AccessibilityEvent.TYPE_WINDOWS_CHANGED) {
            verifiedForeground = null
            if (android.os.Build.VERSION.SDK_INT >= 28 &&
                event.windowChanges and AccessibilityEvent.WINDOWS_CHANGE_REMOVED != 0 &&
                event.windowId == foregroundHint?.windowId) {
                foregroundHint = null
            }
        }
        if (playback.active) {
            if (windowEvent) playback.foregroundChanged()
            if (playback.active || navigatingFromFeed) return
        }
        if (navigatingFromFeed) return
        if (windowEvent) {
            val previous = visitHost
            if (previous != null) {
                val foreground = focusedApplicationPackage()
                if (foreground != null && foreground != previous.pkg) leave("host")
            }
            appInterventions.onWindowChanged()
        }
        probeFeed(event, windowEvent, sourceHost)
    }

    private fun probeFeed(
        event: AccessibilityEvent? = null,
        windowEvent: Boolean = true,
        sourceHost: Host? = null,
    ) {
        if (history.resetting) return
        if (playback.active || navigatingFromFeed || appInterventions.visible) return
        if (event != null && window != -1 && event.windowId != window && event.windowId >= 0 &&
            (event.windowId == island.windowId || event.windowId == strict.windowId)) return
        val root = activeHostRoot(if (windowEvent) null else event?.windowId)
        if (root == null) {
            if (!windowEvent) return
            // A comment panel can briefly move focus to a separate same-host window.
            val previous = visitHost
            if (windowEvent && previous != null && !resetEntryInGap) {
                val focused = previous.takeIf { history.isEnabled(it.name) }?.let(::focusedApplicationRoot)
                if (focused != null && isCurrentFeedOverlay(previous, inspect(focused, previous))) {
                    return suspendForFeedOverlay()
                }
            }
            return suspendWithoutFeedRoot()
        }
        val host = hostOf(root) ?: return leave()
        if (visitHost?.let { it != host } == true) leave("host")
        if (!windowEvent && (host != sourceHost || event?.windowId != root.windowId)) return
        if (sourceHost == host && event != null && event.windowId == root.windowId) trace.event(host, event)
        val evidence = inspect(root, host)
        if (isCurrentFeedOverlay(host, evidence)) {
            window = root.windowId
            return suspendForFeedOverlay()
        }
        if (feedOverlayOpen) {
            window = root.windowId
            if (evidence.surface == Surface.FEED) resumeAfterFeedOverlay(host, evidence)
            else suspendForEvidence(host, evidence)
            return
        }
        if (evidence.surface != Surface.FEED) {
            if (debug && lastSurface != evidence.surface) Log.d("StoppdoomProbe", "${host.ordinal} -1 ${evidence.surface.ordinal}")
            lastSurface = evidence.surface
            suspendForHostGap(resetEntry = evidence.surface == Surface.OUTSIDE)
            return
        }
        if (window != root.windowId) {
            if (window != -1) {
                if (visitHost == host) suspendForHostGap(resetEntry = true)
                else leave()
            }
            window = root.windowId
        }
        if (strict.visible) return
        if (debug && lastSurface != Surface.FEED) Log.d("StoppdoomProbe", "${host.ordinal} -1 ${Surface.FEED.ordinal}")
        lastSurface = Surface.FEED
        val type = event?.eventType
        val pagerEvent = event?.takeIf {
            type == AccessibilityEvent.TYPE_VIEW_SCROLLED || type == AccessibilityEvent.TYPE_VIEW_SELECTED
        }
        if (pagerEvent != null && pagerEvent.eventTime <= ignoreScrollBefore) return
        val hostPager = pagerEvent?.takeIf {
            sourceHost == host && it.windowId == window &&
                it.source?.viewIdResourceName in host.pager.map { id -> "${host.pkg}:id/$id" }
        }
        val motion = hostPager?.takeIf {
            type == AccessibilityEvent.TYPE_VIEW_SCROLLED &&
                (android.os.Build.VERSION.SDK_INT < 28 || it.scrollDeltaY != 0)
        }
        if (awaitingPagerMotion) {
            val page = if (geometryMode) null else evidence.selectedPage
            if (motion == null && reducer.rebase(host, page)) return
            awaitingPagerMotion = false
        }
        if (android.os.Build.VERSION.SDK_INT >= 28 && evidence.viewport > 0 &&
            (geometryMode || evidence.selectedPage == null)) {
            geometryMode = true
            if (motion != null) snapped.move(motion.scrollDeltaY)
            if (motion != null || (evidence.aligned && observing == null && geometryHost == null)) {
                geometryHost = host
                handler.removeCallbacks(settleGeometry)
                handler.postDelayed(settleGeometry, 240)
            }
            return
        }
        var page = evidence.selectedPage
        if (hostPager != null) {
            val reported = if (type == AccessibilityEvent.TYPE_VIEW_SELECTED) hostPager.currentItemIndex
                else if (hostPager.fromIndex == hostPager.toIndex) hostPager.fromIndex else -1
            if (reported < 0 || (page != null && reported != page)) return suspendProbe()
            page = reported
        }
        if (page == null) return
        if (!reducer.propose(host, page, observing != null)) return
        handler.removeCallbacks(settle)
        handler.postDelayed(settle, 180)
    }

    private val settleGeometry = Runnable {
        if (strict.visible || appInterventions.visible) return@Runnable
        val host = geometryHost ?: return@Runnable
        geometryHost = null
        val root = activeHostRoot() ?: return@Runnable suspendWithoutFeedRoot()
        if (window != root.windowId || hostOf(root) != host) return@Runnable probeFeed()
        val evidence = inspect(root, host)
        if (evidence.surface != Surface.FEED) {
            return@Runnable suspendForEvidence(host, evidence)
        }
        if (!evidence.aligned) return@Runnable
        val page = snapped.settle(evidence.viewport)
        reducer.propose(host, page, observing != null)
        confirm(host, page)
    }

    private val settle = Runnable {
        if (strict.visible || appInterventions.visible) return@Runnable
        val (host, page) = reducer.pending ?: return@Runnable
        val root = activeHostRoot() ?: return@Runnable suspendWithoutFeedRoot()
        if (window != root.windowId || hostOf(root) != host) return@Runnable probeFeed()
        val evidence = inspect(root, host)
        if (evidence.surface != Surface.FEED) {
            return@Runnable suspendForEvidence(host, evidence)
        }
        if (evidence.selectedPage != null && evidence.selectedPage != page) return@Runnable suspendProbe()
        confirm(host, page)
    }

    private fun confirm(host: Host, page: Int) {
        val previous = reducer.count
        reducer.confirm()
        if (observing == host && previous == reducer.count) return
        checkReconnect = false
        visitHost = host
        observing = host
        persist(host, if (previous != reducer.count) page else null)
        scheduleHeartbeat()
    }

    private fun scheduleHeartbeat() {
        val now = ZonedDateTime.now()
        val midnight = now.toLocalDate().plusDays(1).atStartOfDay(now.zone).toInstant()
        val untilMidnight = midnight.toEpochMilli() - now.toInstant().toEpochMilli()
        handler.removeCallbacks(heartbeat)
        handler.postDelayed(heartbeat, untilMidnight.coerceIn(1, HEARTBEAT_MS))
    }

    private fun persist(host: Host, page: Int? = null) {
        cancelHostGap()
        val ticket = generation
        val preferences = preferencesGeneration
        val count = reducer.count
        pendingQuotaCount = count
        history.observe(host.name, count, unavailable = {
            if (generation == ticket) suspendProbe()
        }) { observation ->
            if (debug && page != null) Log.d("StoppdoomProbe", "${host.ordinal} $page ${observation.sequence}")
            if (generation != ticket || observing != host) return@observe
            if (pendingQuotaCount == count) pendingQuotaCount = null
            if (preferencesGeneration != preferences) return@observe
            val quota = observation.quota
            if (quota?.date != LocalDate.now()) return@observe
            observation.cue?.let { if (qualified(host)) audio.play(it) }
            if (observation.notifyBudget && qualified(host)) {
                com.stoppdoom.stoppdoom.setup.BudgetNotifications.show(this, host.name)
            }
            if (reducer.count == count) applyQuota(host, quota)
        }
    }

    private fun qualified(host: Host): Boolean {
        val root = activeHostRoot() ?: return false
        return root.windowId == window && hostOf(root) == host && inspect(root, host).surface == Surface.FEED
    }

    private fun canExpandIsland(): Boolean = observing?.let(::qualified) == true

    private fun refreshFeed() {
        if (playback.active) return
        val host = observing ?: return
        if (!qualified(host)) return suspendProbe()
        val ticket = generation
        val preferences = preferencesGeneration
        history.feedQuota(host.name) { quota ->
            if (generation == ticket && preferencesGeneration == preferences && observing == host) {
                if (quota == null) suspendProbe()
                else if (quota.date == LocalDate.now()) applyQuota(host, quota)
            }
        }
    }

    private fun applyQuota(host: Host, quota: FeedQuota) {
        if (playback.active || navigatingFromFeed) return
        if (needsScrollQuota(quota)) {
            if (!qualified(host)) return suspendProbe()
            if (scrollQuota == quota && strict.visible) return
            val wasVisible = strict.visible
            hideFeedPanel(resumeAppTimer = false)
            appInterventions.countPanelStarted()
            val app = runCatching { packageManager.getApplicationInfo(host.pkg, 0).loadLabel(packageManager).toString() }
                .getOrDefault(if (host == Host.REELS) "Instagram" else "YouTube")
            val pause = MindfulPause.Quota(host.pkg, "$app ${host.feedName}", quota.stats.watched,
                quota.stats.budget.toLong(), host)
            if (showFeedPanel(host, pause)) {
                scrollQuota = quota
                pauseGate.handled(quota)
                if (!wasVisible) pauseFeedTiming()
                val now = ZonedDateTime.now()
                val midnight = now.toLocalDate().plusDays(1).atStartOfDay(now.zone)
                handler.postDelayed(quotaExpiry, (midnight.toInstant().toEpochMilli() -
                    now.toInstant().toEpochMilli()).coerceAtLeast(1))
                return
            }
            appInterventions.countPanelEnded()
            if (wasVisible) persist(host)
            return
        }
        if (scrollQuota != null) {
            hideFeedPanel()
            if (!qualified(host)) return suspendProbe()
            persist(host)
        }
        val currentPause = visiblePause
        if (currentPause != null) {
            val stillEnabled = when (currentPause.first) {
                FeedPause.ENTRY -> quota.pauseOnEntry
                FeedPause.INTERVAL -> quota.pauseEvery == currentPause.second
            }
            if (stillEnabled) return
            hideFeedPanel()
            if (!qualified(host)) return suspendProbe()
            persist(host)
        }
        val due = pauseGate.due(quota)
        if (due != null && !appInterventions.visible) {
            val ticket = generation
            val preferences = preferencesGeneration
            val count = reducer.count
            appInterventions.beforeFeedPause(host.pkg) {
                if (generation != ticket || preferencesGeneration != preferences || observing != host ||
                    reducer.count != count || quota.date != LocalDate.now() || strict.visible ||
                    appInterventions.visible || playback.active || !qualified(host)) return@beforeFeedPause
                val pause = when (due) {
                    FeedPause.ENTRY -> MindfulPause.Entry(host)
                    FeedPause.INTERVAL -> MindfulPause.Scroll(requireNotNull(quota.pauseEvery), host.feedName.lowercase())
                }
                if (showFeedPanel(host, pause)) {
                    appInterventions.countPanelStarted()
                    if (!playback.active) appInterventions.checkQuotaBehindOverlay()
                    visiblePause = due to quota.pauseEvery
                    pauseGate.handled(quota)
                    pauseFeedTiming()
                }
            }
        }
        if (!strict.visible && !appInterventions.visible && quota.islandEnabled) {
            island.show(quota.stats, history.theme)
        } else {
            island.hide()
        }
    }

    private fun showFeedPanel(host: Host, pause: MindfulPause) =
        strict.showMindfulness(pause, history.mindfulness, activityRotation, history.theme,
            host.pkg, onAbandon = { abandonIntervention(host.pkg) }, leaveInHost = true,
            canOverlay = { qualified(host) }, onOverlayShown = {
                if (pause !is MindfulPause.Quota) appInterventions.checkQuotaBehindOverlay()
            }) {
            dismissFeedPanel(host, it)
        }

    private fun pauseFeedTiming() {
        island.hide()
        handler.removeCallbacks(settle)
        handler.removeCallbacks(settleGeometry)
        geometryHost = null
        pendingQuotaCount = null
        snapped.cancelMotion()
        reducer.suspendObservation()
        audio.stop(preview = false)
        history.stop(null)
    }

    private fun hideFeedPanel(resumeAppTimer: Boolean = true) {
        val wasVisible = strict.visible
        strict.hide()
        visiblePause = null
        scrollQuota = null
        handler.removeCallbacks(quotaExpiry)
        if (wasVisible && resumeAppTimer) appInterventions.countPanelEnded()
    }

    private fun dismissFeedPanel(host: Host, leaveFeed: Boolean) {
        if (!strict.visible) return
        hideFeedPanel(resumeAppTimer = !leaveFeed)
        if (!qualified(host)) {
            val root = activeApplicationRoot(setOf(host.pkg))
            if (root != null && hostOf(root) == host && inspect(root, host).surface == Surface.OUTSIDE) {
                if (leaveFeed) leave() else suspendForHostGap(resetEntry = true)
            } else if (leaveFeed && root != null && hostOf(root) == host) {
                leave()
                performGlobalAction(GLOBAL_ACTION_HOME)
            } else suspendProbe()
            return
        }
        if (leaveFeed) {
            navigatingFromFeed = true
            handler.removeCallbacks(heartbeat)
            performGlobalAction(GLOBAL_ACTION_BACK)
            val ticket = generation
            handler.postDelayed({
                if (!navigatingFromFeed || generation != ticket) return@postDelayed
                navigatingFromFeed = false
                val root = activeApplicationRoot(setOf(host.pkg))
                if (root != null && hostOf(root) == host && inspect(root, host).surface != Surface.OUTSIDE) {
                    performGlobalAction(GLOBAL_ACTION_HOME)
                }
                leave()
                appInterventions.onWindowChanged()
                appInterventions.countPanelEnded()
            }, 400)
        } else {
            prepareHostReturn(host.pkg)
            if (observing != host) suspendProbe()
        }
    }

    private fun abandonIntervention(packageId: String) {
        val host = Host.entries.firstOrNull { it.pkg == packageId } ?: return suspendProbe()
        val root = activeApplicationRoot(setOf(packageId)) ?: return suspendProbe()
        when (inspect(root, host).surface) {
            Surface.OUTSIDE -> suspendForHostGap(resetEntry = true)
            Surface.FEED -> {
                hideFeedPanel()
                prepareHostReturn(packageId)
            }
            else -> suspendProbe()
        }
    }

    private fun prepareHostReturn(packageId: String) {
        ignoreScrollBefore = SystemClock.uptimeMillis()
        val host = Host.entries.firstOrNull { it.pkg == packageId } ?: return
        val root = activeHostRoot()?.takeIf { hostOf(it) == host } ?: return
        val evidence = inspect(root, host)
        if (evidence.surface != Surface.FEED) return
        window = root.windowId
        awaitingPagerMotion = reducer.rebase(host, evidence.selectedPage)
        if (!awaitingPagerMotion) {
            handler.post { probeFeed() }
            return
        }
        snapped.cancelMotion()
        if (!strict.visible) {
            observing = host
            persist(host)
            scheduleHeartbeat()
        }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        if (playback.active) return
        if (!appInterventions.optionalVisible) appInterventions.refresh()
        if (visiblePause == null) {
            hideFeedPanel()
            refreshFeed()
        }
    }

    private fun suspendProbe() {
        if (observing != null) history.stop(null)
        observing = null
        generation++
        handler.removeCallbacks(heartbeat)
        geometryHost = null
        pendingQuotaCount = null
        snapped.cancelMotion()
        handler.removeCallbacks(settleGeometry)
        reducer.suspendObservation()
        handler.removeCallbacks(settle)
        hideFeedPanel()
        island.hide()
        audio.stop(preview = false)
    }

    private fun suspendForHostGap(resetEntry: Boolean = false) {
        if (visitHost == null || (!resetEntry && strict.visible)) return suspendProbe()
        if (resetEntry) feedOverlayOpen = false
        if (!inHostGap || (resetEntry && !resetEntryInGap)) {
            history.pauseForHostGap(Observation.now(), resetEntry)
            if (!inHostGap) handler.postDelayed(hostGapExpiry, SCROLL_SESSION_GRACE_MS)
            inHostGap = true
            if (resetEntry) {
                resetEntryInGap = true
                resetFeedDetection()
            }
        }
        // The repository has already stopped timing this segment.
        observing = null
        suspendProbe()
    }

    private fun isCurrentFeedOverlay(host: Host, evidence: Evidence): Boolean =
        evidence.feedOverlay && visitHost == host && !resetEntryInGap

    private fun suspendForEvidence(host: Host, evidence: Evidence) {
        if (isCurrentFeedOverlay(host, evidence)) suspendForFeedOverlay()
        else suspendForHostGap(resetEntry = evidence.surface == Surface.OUTSIDE)
    }

    private fun suspendWithoutFeedRoot() {
        if (feedOverlayOpen) suspendProbe() else suspendForHostGap()
    }

    private fun suspendForFeedOverlay() {
        if (!feedOverlayOpen || inHostGap) history.pauseForFeedOverlay()
        feedOverlayOpen = true
        cancelHostGap()
        observing = null
        suspendProbe()
    }

    private fun resumeAfterFeedOverlay(host: Host, evidence: Evidence) {
        feedOverlayOpen = false
        ignoreScrollBefore = SystemClock.uptimeMillis()
        // The pager may report a different index after the overlay relayout.
        val page = when {
            geometryMode -> null
            android.os.Build.VERSION.SDK_INT >= 28 && evidence.selectedPage == null && evidence.viewport > 0 -> {
                geometryMode = true
                snapped.settle(evidence.viewport)
            }
            else -> evidence.selectedPage
        }
        awaitingPagerMotion = reducer.rebase(host, page)
        observing = host
        persist(host)
        scheduleHeartbeat()
    }

    private fun cancelHostGap() {
        if (!inHostGap) return
        inHostGap = false
        resetEntryInGap = false
        handler.removeCallbacks(hostGapExpiry)
    }

    private fun leave(reason: String = "exit") {
        if (visitHost != null || (checkReconnect && reason != "disconnect")) history.stop(reason)
        cancelHostGap()
        feedOverlayOpen = false
        checkReconnect = false
        visitHost = null
        observing = null
        suspendProbe()
        resetFeedDetection()
        navigatingFromFeed = false
        window = -1
    }

    private fun resetFeedDetection() {
        geometryMode = false
        awaitingPagerMotion = false
        snapped.reset()
        reducer.exit()
    }

    override fun onInterrupt() {
        appInterventions.reset()
        suspendProbe()
    }

    private fun disconnect() {
        val wasConnected = connected
        connected = false
        foregroundHint = null
        verifiedForeground = null
        if (wasConnected) consent.preferences.unregisterOnSharedPreferenceChangeListener(consentListener)
        appInterventions.disconnected()
        history.onFeedPreferencesChanged = null
        history.beforeHistoryReset = null
        history.afterHistoryReset = null
        leave("disconnect")
        if (wasConnected) history.trackingServiceDisconnected()
        if (registered) unregisterReceiver(screenOff)
        registered = false
    }

    override fun onUnbind(intent: Intent): Boolean {
        disconnect()
        consent.clearIfSystemDisabled()
        return super.onUnbind(intent)
    }
    override fun onDestroy() { disconnect(); super.onDestroy() }
}
