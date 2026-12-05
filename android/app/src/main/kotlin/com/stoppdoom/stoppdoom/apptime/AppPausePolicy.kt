package com.stoppdoom.stoppdoom.apptime

internal enum class AppPrompt { STRICT, ENTRY, SESSION }

internal class AppVisitPolicy(started: Long) {
    private var entryHandled = false
    private var sessionStart = started

    fun due(config: AppTracking, dailyMs: Long?, elapsed: Long, strictOnly: Boolean = false): AppPrompt? {
        if (strictDelay(config, dailyMs)?.let { it <= 0 } == true) return AppPrompt.STRICT
        if (strictOnly) return null
        if (config.activeEntryPause && !entryHandled) return AppPrompt.ENTRY
        if (sessionDelay(config, elapsed)?.let { it <= 0 } == true) return AppPrompt.SESSION
        return null
    }

    fun handled() {
        entryHandled = true
    }

    fun resume(elapsed: Long) {
        sessionStart = elapsed
    }

    fun strictDelay(config: AppTracking, dailyMs: Long?): Long? =
        dailyMs?.let { used -> config.limitMinutes?.takeIf { config.strict }?.let { it * 60_000L - used } }

    fun sessionDelay(config: AppTracking, elapsed: Long): Long? =
        config.activeSessionPauseMinutes?.let { it * 60_000L - (elapsed - sessionStart) }
}
