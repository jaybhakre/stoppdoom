package com.stoppdoom.stoppdoom.data

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.stoppdoom.stoppdoom.apptime.AppUsageCursor
import com.stoppdoom.stoppdoom.mindfulness.MindfulnessPreferences
import com.stoppdoom.stoppdoom.widget.ActivityWidgetProvider
import com.stoppdoom.stoppdoom.widget.TodayWidget
import java.time.LocalDate
import java.time.LocalTime
import java.util.concurrent.Executors

internal class HistoryRepository private constructor(private val context: Context) {
    companion object {
        @Volatile private var instance: HistoryRepository? = null
        fun get(context: Context): HistoryRepository = instance ?: synchronized(this) {
            instance ?: HistoryRepository(context.applicationContext).also { instance = it }
        }
    }
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private val history by lazy { TrackingHistory(HistoryDb.open(context)) }
    @Volatile var failed = false
        private set
    @Volatile private var enabledHosts: Set<String>? = null
    @Volatile var mindfulness = MindfulnessPreferences()
        private set
    @Volatile var theme = "system"
        private set

    val platformsLoaded get() = enabledHosts != null
    fun isEnabled(host: String) = !failed && enabledHosts?.contains(host) == true

    private fun loadPlatforms() {
        mindfulness = history.mindfulness()
        theme = history.theme()
        enabledHosts = history.platforms().filter { it.enabled }.map { it.platform }.toSet()
    }

    fun initialize() {
        worker.execute {
            if (enabledHosts == null && !failed) {
                try { loadPlatforms() } catch (_: RuntimeException) { failed = true }
            }
        }
    }

    fun trackingServiceConnected(now: Observation = Observation.now()) =
        write({ ActivityWidgetProvider.refresh(context) }) { trackingDays.connected(now) }

    fun trackingServiceDisconnected(now: Observation = Observation.now()) =
        write({ ActivityWidgetProvider.refresh(context) }) { trackingDays.disconnected(now) }

    fun trackingClockChanged(reset: Boolean, now: Observation = Observation.now()) =
        write({ ActivityWidgetProvider.refresh(context) }) {
            if (reset) trackingDays.clockChanged(now) else trackingDays.observe(now)
        }

    fun dailyWidgetStats(done: (DailyWidgetStats?) -> Unit) =
        read(done) { dailyWidgetStats(LocalDate.now()) }

    fun activityWidgetStats(done: (ActivityWidgetStats?) -> Unit) =
        read(done) { activityWidgetStats(LocalDate.now()) }

    var beforeHistoryReset: (() -> String?)? = null
    var afterHistoryReset: (() -> Unit)? = null
    var resetting = false
        private set

    fun setupState(done: (Pair<Preferences, List<PlatformConfig>>?) -> Unit) =
        read(done) { preferences() to platforms() }

    fun finishSetup(done: (Boolean) -> Unit) = savePreference(done) { finishSetup() }

    fun setNotifications(enabled: Boolean, done: (Boolean) -> Unit) =
        savePreference(done) { setNotifications(enabled) }

    fun reset(usageBoundary: AppUsageCursor, done: (Boolean) -> Unit) {
        if (resetting) {
            done(false)
            return
        }
        resetting = true
        val activeFeed = beforeHistoryReset?.invoke()
        fun finish(saved: Boolean) {
            resetting = false
            afterHistoryReset?.invoke()
            if (saved) ActivityWidgetProvider.refresh(context)
            done(saved)
        }
        write({ finish(true) }, { finish(false) }) {
            val now = Observation(usageBoundary.endUtc, usageBoundary.sampledElapsed,
                java.time.ZoneId.of(usageBoundary.zone))
            resetHistory(now, usageBoundary, activeFeed)
        }
    }

    var onFeedPreferencesChanged: (() -> Unit)? = null
    var listener: ((Long) -> Unit)? = null

    private fun <T> write(committed: ((T) -> Unit)? = null, unavailable: (() -> Unit)? = null, action: TrackingHistory.() -> T) {
        worker.execute {
            if (failed) {
                main.post { unavailable?.invoke() }
                return@execute
            }
            try {
                val value = history.action()
                val revision = history.revision()
                main.post { listener?.invoke(revision); committed?.invoke(value) }
            } catch (_: RuntimeException) {
                failed = true
                main.post { listener?.invoke(-1); unavailable?.invoke() }
            }
        }
    }
    fun observe(platform: String, count: Int, now: Observation = Observation.now(),
                unavailable: () -> Unit, committed: (FeedObservation) -> Unit) =
        write({ observation ->
            ActivityWidgetProvider.refresh(context, includeVideos = observation.viewRecorded)
            committed(observation)
        }, unavailable) {
            if (isEnabled(platform)) observeFeed(platform, count, now)
            else FeedObservation(0, null, null)
        }

    fun feedQuota(platform: String, now: Observation = Observation.now(), done: (FeedQuota?) -> Unit) =
        read(done) { feedQuota(platform, now.local.toLocalDate()) }

    fun setScrollPause(platform: String, entry: Boolean, every: Int?, done: (Boolean) -> Unit) =
        savePreference({ saved ->
            onFeedPreferencesChanged?.invoke()
            done(saved)
        }) { setScrollPause(platform, entry, every) }

    fun setMode(mode: EnforcementMode, done: (Boolean) -> Unit) =
        savePreference({ saved ->
            onFeedPreferencesChanged?.invoke()
            done(saved)
        }) { setMode(mode) }

    fun readMindfulness(done: (MindfulnessPreferences?) -> Unit) = read(done) { mindfulness() }

    fun saveMindfulness(settings: MindfulnessPreferences, done: (Boolean) -> Unit) =
        savePreference(done) {
            saveMindfulness(settings)
            mindfulness = settings
        }

    fun readSounds(done: (Pair<SoundPreferences, List<SoundAsset>>?) -> Unit) =
        read(done) { soundPreferences() to sounds() }

    fun saveSounds(settings: SoundPreferences, done: (Boolean?) -> Unit) =
        write({ saved ->
            if (saved) onFeedPreferencesChanged?.invoke()
            done(saved)
        }, { done(null) }) { saveSoundPreferences(settings) }

    fun addImportedSound(asset: SoundAsset, done: (Boolean?) -> Unit) =
        write(done, { done(null) }) {
            if (sounds().size - bundledSounds.size >= 12) false else {
                addSound(asset)
                true
            }
        }

    fun removeImportedSound(id: String, done: (SoundAsset?) -> Unit) =
        write(done, { done(null) }) { removeImportedSound(id) }

    private fun <T> read(done: (T?) -> Unit, action: TrackingHistory.() -> T?) {
        worker.execute {
            val value = try { if (failed) null else history.action() }
                catch (_: RuntimeException) { failed = true; null }
            main.post { done(value) }
        }
    }

    fun stop(reason: String?, now: Observation = Observation.now()) =
        write({ ActivityWidgetProvider.refresh(context, includeVideos = false) }) { stop(now, reason) }

    fun pauseForHostGap(now: Observation, resetFeedEntry: Boolean) =
        write({ ActivityWidgetProvider.refresh(context, includeVideos = false) }) {
            pauseForHostGap(now, resetFeedEntry)
        }

    fun expireHostGap() {
        val now = Observation.now()
        write { expireHostGap(now) }
    }

    fun pauseForFeedOverlay(now: Observation = Observation.now()) =
        write({ ActivityWidgetProvider.refresh(context, includeVideos = false) }) {
            pauseForFeedOverlay(now)
        }

    fun configure(platform: String?, budget: Int?, enabled: Boolean?, theme: String?,
                  now: Observation = Observation.now(), done: (Boolean) -> Unit) =
        savePreference({ saved ->
            onFeedPreferencesChanged?.invoke()
            if (saved) {
                ActivityWidgetProvider.refresh(context)
                TodayWidget.refresh(context)
            }
            done(saved)
        }) {
            configure(platform, budget, enabled, theme, now)
            loadPlatforms()
        }

    fun setIsland(enabled: Boolean, done: (Boolean) -> Unit) =
        savePreference({ saved ->
            onFeedPreferencesChanged?.invoke()
            done(saved)
        }) { setIsland(enabled) }

    fun setDob(dob: String?, done: (Boolean) -> Unit) = savePreference(done) { setDob(dob) }

    private fun savePreference(done: (Boolean) -> Unit, action: TrackingHistory.() -> Unit) {
        worker.execute {
            val revision = try {
                if (failed) null else {
                    history.action()
                    history.revision()
                }
            } catch (_: RuntimeException) {
                failed = true
                null
            }
            main.post {
                listener?.invoke(revision ?: -1)
                done(revision != null)
            }
        }
    }

    fun snapshot(first: LocalDate, last: LocalDate, before: LocalTime?, home: Boolean,
                 done: (Map<String, Any?>?) -> Unit) {
        val homeNow = if (home) Observation.now() else null
        worker.execute {
            val result = try { if (failed) null else history.snapshot(first, last, before, homeNow) }
                catch (_: RuntimeException) { failed = true; null }
            main.post { done(result) }
        }
    }
}
