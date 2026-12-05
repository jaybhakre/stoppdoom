package com.stoppdoom.stoppdoom.data

import java.time.LocalDate

internal enum class EnforcementMode(val key: String) {
    AWARENESS("awareness"), DISCIPLINE("discipline"), STRICT("strict");

    companion object {
        fun fromKey(key: String?) = entries.firstOrNull { it.key == key }
    }
}

internal data class FeedQuota(
    val visitId: String,
    val date: LocalDate,
    val stats: IslandStats,
    val mode: EnforcementMode,
    val islandEnabled: Boolean,
    val confirmed: Boolean,
    val sequence: Int = 0,
    val freshEntry: Boolean = true,
    val pauseOnEntry: Boolean = false,
    val pauseEvery: Int? = null
) {
    val atLimit get() = confirmed && stats.watched >= stats.budget
}

internal data class FeedObservation(
    val sequence: Int, val quota: FeedQuota?, val cue: SoundCue?, val notifyBudget: Boolean = false,
    val viewRecorded: Boolean = false
)

internal data class SoundPreferences(
    val enabled: Boolean,
    val id: String,
    val volume: Int,
    val random: Boolean,
    val haptics: Boolean
)

internal data class SoundCue(val asset: SoundAsset?, val volume: Int, val haptics: Boolean)

internal val bundledSounds = listOf(
    SoundAsset("tap", "Soft tap", "bundled", "tap", 240),
    SoundAsset("chime", "Two-note chime", "bundled", "chime", 420)
)
