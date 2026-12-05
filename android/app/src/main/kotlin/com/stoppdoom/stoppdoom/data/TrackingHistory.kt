package com.stoppdoom.stoppdoom.data

import com.stoppdoom.stoppdoom.apptime.AppUsageCursor
import com.stoppdoom.stoppdoom.mindfulness.MindfulnessPreferences
import java.time.Instant
import java.time.LocalTime
import java.time.ZoneId
import java.time.LocalDate
import java.util.UUID
import java.util.concurrent.Callable

internal const val SCROLL_SESSION_GRACE_MS = 90_000L

internal data class DailyWidgetStats(
    val reels: Long,
    val shorts: Long,
    val enabledFeeds: Set<String>,
    val budget: Long,
    val theme: String
) {
    val views get() = (if ("REELS" in enabledFeeds) reels else 0L) +
        (if ("SHORTS" in enabledFeeds) shorts else 0L)
}

internal data class ActivityWidgetStats(
    val daily: DailyWidgetStats,
    val dailyScrollMs: List<Long?>,
    val longestSessionMs: Long,
    val recentSessionMs: List<Long>
)

/** Called only by the repository's serial worker. Publish state after the transaction commits. */
internal class TrackingHistory(private val db: HistoryDb) {
    private data class FeedEntry(val id: String, val platform: String, val offset: Int, val fresh: Boolean)

    private val dao = db.history()
    val trackingDays = TrackingDays(db)
    private var visit: Visit? = null
    private var last: Observation? = null
    private var tail: Segment? = null
    private var baselineHost: String? = null
    private var offset = 0
    private var feedEntry: FeedEntry? = null
    private var graceDeadline: Long? = null

    init {
        db.runInTransaction {
            dao.seed(Preferences())
            dao.seed(PlatformConfig("REELS", true, 60))
            dao.seed(PlatformConfig("SHORTS", true, 40))
            baselineHost = dao.reconnectPlatform()
            for (orphan in dao.openVisits()) {
                baselineHost = orphan.platform
                dao.reconnect(orphan.platform)
                dao.update(orphan.copy(endUtc = orphan.lastUtc, reason = "recovery"))
                dao.advance()
            }
        }
    }

    fun observe(platform: String, count: Int, now: Observation): Int {
        trackingDays.observe(now)
        expireHostGap(now)
        val priorPlatform = visit?.platform ?: feedEntry?.platform
        if (priorPlatform != null && priorPlatform != platform) stop(now, "host")
        val current = visit ?: Visit(UUID.randomUUID().toString(), platform, now.utc, now.utc)
        val reconnecting = visit == null && platform == baselineHost
        val newEntryInSession = visit != null && feedEntry == null
        val shift = when {
            newEntryInSession -> -current.sequence
            reconnecting -> count
            else -> offset
        }
        val sequence = count - shift
        if (sequence < current.sequence || last?.let { now.elapsed < it.elapsed } == true) return current.sequence
        require(sequence <= current.sequence + 1)
        if (visit != null && last == now && sequence == current.sequence) return sequence
        val updated = current.copy(lastUtc = now.utc, sequence = sequence)
        val nextTail = db.runInTransaction(Callable {
            if (baselineHost != null) dao.reconnect(null)
            if (visit == null) dao.insert(current)
            val segment = accrue(current, now)
            if (sequence > current.sequence) dao.insert(Presentation(current.id, sequence, platform,
                now.utc, now.zone.id, now.local.toLocalDate().toString(), now.local.hour))
            dao.update(updated)
            dao.advance()
            segment
        })
        if (feedEntry == null) {
            val entryId = if (newEntryInSession) UUID.randomUUID().toString() else current.id
            feedEntry = FeedEntry(entryId, platform, if (reconnecting) count else 0, !reconnecting)
        }
        graceDeadline = null
        baselineHost = null
        offset = shift
        visit = updated
        last = now
        tail = nextTail
        return sequence
    }

    private fun accrue(current: Visit, now: Observation): Segment? {
        val previous = last ?: return null
        var next = tail
        for (part in exposure(current.id, previous, now)) {
            val old = next
            if (old != null && old.zone == part.zone && old.localDate == part.localDate &&
                old.endUtc == part.startUtc) {
                next = old.copy(endUtc = part.endUtc, elapsedMs = old.elapsedMs + part.elapsedMs)
                dao.update(next)
            } else {
                next = part.copy(id = dao.insert(part))
            }
        }
        // Millisecond sampling jitter is harmless. Never merge across an actual clock change.
        return next?.takeIf { now.zone == previous.zone && kotlin.math.abs(it.endUtc - now.utc) <= 1 }
    }

    fun pauseForHostGap(now: Observation, resetFeedEntry: Boolean) {
        if (visit != null && graceDeadline == null) {
            pauseAtObservedBoundary(now)
            graceDeadline = now.elapsed + SCROLL_SESSION_GRACE_MS
        }
        if (resetFeedEntry) {
            feedEntry = null
            if (visit == null) offset = 0
        }
    }

    fun expireHostGap(now: Observation) {
        val deadline = graceDeadline ?: return
        if (now.elapsed >= deadline) stop(now, "grace_expired", retainFeedEntry = true)
    }

    fun pauseForFeedOverlay(now: Observation) {
        expireHostGap(now)
        graceDeadline = null
        pauseAtObservedBoundary(now)
    }

    private fun pauseAtObservedBoundary(now: Observation) {
        val boundary = last?.takeIf {
            now.elapsed - it.elapsed > HEARTBEAT_MS + 1000
        } ?: now
        stop(boundary, null)
    }

    fun stop(now: Observation, reason: String?, retainFeedEntry: Boolean = false) {
        val current = visit
        if (current != null && (last != null || reason != null)) {
            val end = if (last != null) now.utc else current.lastUtc
            val updated = current.copy(lastUtc = end, endUtc = reason?.let { end }, reason = reason)
            db.runInTransaction {
                if (reason == "disconnect") dao.reconnect(current.platform)
                accrue(current, now)
                dao.update(updated)
                dao.advance()
            }
            visit = if (reason == null) updated else null
        }
        if (reason != null) {
            if (current == null && baselineHost != null) dao.reconnect(null)
            baselineHost = if (reason == "disconnect") current?.platform else null
            graceDeadline = null
            // A loss of evidence can end a session without proving a new video or feed entry.
            if (retainFeedEntry && feedEntry != null && current != null) {
                offset += current.sequence
            } else {
                feedEntry = null
                offset = 0
            }
        }
        last = null
        tail = null
    }

    fun platforms() = dao.platforms()

    fun dailyWidgetStats(date: LocalDate) = db.runInTransaction(Callable { widgetDay(date) })

    private fun widgetDay(date: LocalDate): DailyWidgetStats {
        val key = date.toString()
        val enabled = platforms().filter { it.enabled }
        return DailyWidgetStats(
            dao.dailyViews(key, "REELS"),
            dao.dailyViews(key, "SHORTS"),
            enabled.map { it.platform }.toSet(),
            enabled.sumOf { it.budget.toLong() },
            dao.theme()
        )
    }

    fun activityWidgetStats(date: LocalDate) = db.runInTransaction(Callable {
        val first = date.minusDays(6)
        val totals = dao.scrollingByDate(first.toString(), date.toString())
            .associate { it.localDate to it.elapsedMs }
        val sessions = dao.scrollingSessionsOn(date.toString())
        ActivityWidgetStats(
            widgetDay(date),
            List(7) { totals[first.plusDays(it.toLong()).toString()] },
            sessions.maxOrNull() ?: 0L,
            sessions.takeLast(8)
        )
    })

    fun preferences() = dao.preferences()

    fun finishSetup() = updatePreferences { it.copy(onboarded = true) }

    fun setNotifications(enabled: Boolean) = updatePreferences { it.copy(notifications = enabled) }

    private fun updatePreferences(update: (Preferences) -> Preferences) {
        db.runInTransaction {
            val current = dao.preferences()
            dao.update(update(current).copy(revision = current.revision + 1))
        }
    }

    fun resetHistory(now: Observation, usageBoundary: AppUsageCursor, activeFeed: String?) {
        db.runInTransaction {
            dao.clearViews()
            dao.clearSegments()
            dao.clearVisits()
            dao.clearTrackingDays()
            dao.reconnect(activeFeed)
            db.appTime().apply {
                clearUsage()
                rebaseSelection(now.utc)
                cursor(usageBoundary)
            }
            dao.advance()
        }
        visit = null
        last = null
        tail = null
        baselineHost = activeFeed
        offset = 0
        feedEntry = null
        graceDeadline = null
        trackingDays.clockChanged(now)
    }

    fun configure(platform: String?, budget: Int?, enabled: Boolean?, theme: String?,
                  now: Observation = Observation.now()) {
        trackingDays.observe(now)
        val selectionChanged = enabled != null && platforms().any { it.platform == platform && it.enabled != enabled }
        db.runInTransaction {
            if (platform != null && budget != null) dao.setBudget(platform, budget)
            if (platform != null && enabled != null) dao.setEnabled(platform, enabled)
            if (theme != null) dao.setTheme(theme)
            dao.advance()
        }
        if (selectionChanged) trackingDays.clockChanged(now)
    }

    fun observeFeed(platform: String, count: Int, now: Observation): FeedObservation {
        val previous = visit
        val sequence = observe(platform, count, now)
        val current = visit
        val committed = current != null && sequence > (previous?.takeIf { it.id == current.id }?.sequence ?: 0)
        val quota = feedQuota(platform, now.local.toLocalDate())
        val cue = if (committed && quota?.mode == EnforcementMode.DISCIPLINE && quota.atLimit) {
            soundCue()
        } else null
        val notifyBudget = committed && quota != null &&
            quota.stats.watched == quota.stats.budget.toLong() && dao.preferences().notifications
        return FeedObservation(sequence, quota, cue, notifyBudget, viewRecorded = committed)
    }

    fun feedQuota(platform: String, date: LocalDate): FeedQuota? {
        val session = visit?.takeIf { it.platform == platform } ?: return null
        val entry = feedEntry ?: return null
        val sequence = session.sequence + offset - entry.offset
        val config = dao.enabledPlatform(platform) ?: return null
        val budget = config.budget.takeIf { it > 0 } ?: return null
        val stats = IslandStats(platform, dao.dailyViews(date.toString(), platform), budget, dao.sessionTime(session.id))
        return FeedQuota(entry.id, date, stats, EnforcementMode.fromKey(dao.mode()) ?: EnforcementMode.AWARENESS,
            dao.islandEnabled(), sequence > 0, sequence, entry.fresh,
            config.pauseOnEntry, config.pauseEvery)
    }

    fun islandStats(platform: String, date: LocalDate): IslandStats? =
        feedQuota(platform, date)?.takeIf { it.islandEnabled }?.stats

    fun setScrollPause(platform: String, entry: Boolean, every: Int?) {
        db.runInTransaction {
            dao.setScrollPause(platform, entry, every)
            dao.advance()
        }
    }

    fun setMode(mode: EnforcementMode) {
        db.runInTransaction {
            dao.setMode(mode.key)
            dao.advance()
        }
    }

    fun mindfulness() = dao.preferences().let {
        MindfulnessPreferences.parse(it.mindfulnessEnabled.split(',').filter(String::isNotEmpty),
            it.mindfulnessPreferred) ?: MindfulnessPreferences()
    }

    fun theme() = dao.theme()

    fun saveMindfulness(settings: MindfulnessPreferences) {
        db.runInTransaction {
            dao.update(dao.preferences().copy(
                mindfulnessEnabled = settings.enabled.joinToString(",") { it.key },
                mindfulnessPreferred = settings.preferred?.key))
            dao.advance()
        }
    }

    fun sounds() = bundledSounds + dao.importedSounds()

    fun soundPreferences(): SoundPreferences = dao.preferences().let {
        SoundPreferences(it.sounds, it.soundId, it.soundVolume, it.soundRandom, it.haptics)
    }

    fun saveSoundPreferences(settings: SoundPreferences): Boolean = db.runInTransaction(Callable {
        if (sounds().none { it.id == settings.id } || settings.volume !in 0..100) return@Callable false
        dao.update(dao.preferences().copy(sounds = settings.enabled, soundId = settings.id,
            soundVolume = settings.volume, soundRandom = settings.random, haptics = settings.haptics))
        dao.advance()
        true
    })

    fun addSound(asset: SoundAsset) {
        db.runInTransaction {
            dao.addSound(asset)
            dao.advance()
        }
    }

    fun removeImportedSound(id: String): SoundAsset? = db.runInTransaction(Callable {
        val asset = dao.importedSound(id) ?: return@Callable null
        val prefs = dao.preferences()
        if (prefs.soundId == id) dao.update(prefs.copy(soundId = bundledSounds.first().id))
        if (dao.removeImportedSound(id) != 1) return@Callable null
        dao.advance()
        asset
    })

    private fun soundCue(): SoundCue? {
        val prefs = soundPreferences()
        if (!prefs.enabled && !prefs.haptics) return null
        val asset = if (prefs.enabled) {
            val all = sounds()
            if (prefs.random) all.random() else all.firstOrNull { it.id == prefs.id } ?: bundledSounds.first()
        } else null
        return SoundCue(asset, prefs.volume, prefs.haptics)
    }

    fun setIsland(enabled: Boolean) {
        db.runInTransaction {
            dao.setIsland(enabled)
            dao.advance()
        }
    }

    fun setDob(dob: String?) {
        db.runInTransaction {
            dao.setDob(dob)
            dao.advance()
        }
    }

    fun revision() = dao.revision()

    fun snapshot(first: LocalDate, last: LocalDate, before: LocalTime? = null,
                 homeNow: Observation? = null): Map<String, Any?> {
        require(!first.isAfter(last))
        if (homeNow != null) trackingDays.observe(homeNow)
        return db.runInTransaction(Callable {
            val lastDate = last.toString()
            val bins = if (before == null) dao.bins(first.toString(), lastDate) else {
                val complete = if (first < last) dao.bins(first.toString(), last.minusDays(1).toString()) else emptyList()
                val partial = dao.viewsOn(lastDate).filter {
                    Instant.ofEpochMilli(it.utc).atZone(ZoneId.of(it.zone)).toLocalTime() < before
                }.groupBy { it.platform to it.hour }.map { (key, rows) ->
                    ViewBin(lastDate, key.first, key.second, rows.size.toLong())
                }
                complete + partial
            }
            val sessions = dao.durations(first.toString(), last.toString())
            val peak = bins.groupBy { it.hour }.toSortedMap().maxByOrNull { (_, rows) -> rows.sumOf { it.views } }?.key
            mapOf("revision" to revision(), "views" to bins.sumOf { it.views },
                "elapsedMs" to sessions.sumOf { it.elapsedMs },
                "longestSessionMs" to (sessions.maxOfOrNull { it.elapsedMs } ?: 0L),
                "peakHour" to (peak ?: -1), "mode" to dao.mode(), "theme" to dao.theme(), "dob" to dao.dob(), "island" to dao.islandEnabled(),
                "platforms" to platforms().map {
                    mapOf("platform" to it.platform, "enabled" to it.enabled, "budget" to it.budget,
                        "pauseOnEntry" to it.pauseOnEntry, "pauseEvery" to it.pauseEvery)
                }, "bins" to bins.map {
                    mapOf("date" to it.localDate, "platform" to it.platform, "hour" to it.hour, "views" to it.views)
                }, "sessions" to sessions.map {
                    mapOf("id" to it.sessionId, "platform" to it.platform, "elapsedMs" to it.elapsedMs)
                }, "streak" to homeNow?.let { trackingDays.summary(first, last, it) })
        })
    }
}
