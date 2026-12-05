package com.stoppdoom.stoppdoom.mindfulness

import com.stoppdoom.stoppdoom.tracking.Host
import kotlin.random.Random

internal data class ActivityPhase(val title: String, val seconds: Int)

internal enum class MindfulActivity(
    val key: String, val label: String, val instruction: String, vararg val phases: ActivityPhase
) {
    BREATHING("breathing", "Guided breathing", "Follow one slow breath.",
        ActivityPhase("Inhale", 4), ActivityPhase("Hold", 4), ActivityPhase("Exhale", 4)),
    LOOK_AWAY("lookAway", "Look away", "Rest your eyes on something in the distance.",
        ActivityPhase("Look away", 20)),
    STRETCH("stretch", "Micro stretch", "Move gently and stay within a comfortable range.",
        ActivityPhase("Lower your shoulders", 10), ActivityPhase("Relax your jaw", 10),
        ActivityPhase("Gently stretch your neck", 10)),
    GROUNDING("grounding", "Grounding", "Notice what’s around you.",
        ActivityPhase("Find three things you can see", 5), ActivityPhase("Notice two things you can hear", 5),
        ActivityPhase("Notice one thing you can feel", 5)),
    RESET("reset", "Quick reset", "What did you open this app to do?",
        ActivityPhase("Take a moment", 10))
}

internal data class MindfulnessPreferences(
    val enabled: Set<MindfulActivity> = MindfulActivity.entries.toSet(),
    val preferred: MindfulActivity? = null
) {
    fun toMap() = mapOf("enabled" to enabled.map { it.key }, "preferred" to preferred?.key)

    companion object {
        fun parse(enabled: List<*>, preferred: String?): MindfulnessPreferences? {
            val activities = MindfulActivity.entries.filter { it.key in enabled }.toSet()
            if (enabled.any { key -> activities.none { it.key == key } }) return null
            val choice = activities.firstOrNull { it.key == preferred }
            if (preferred != null && choice == null) return null
            return MindfulnessPreferences(activities, choice)
        }
    }
}

internal class ActivityRotation(private val random: Random = Random.Default) {
    private var last: MindfulActivity? = null

    fun choose(prefs: MindfulnessPreferences): MindfulActivity? {
        val enabled = MindfulActivity.entries.filter { it in prefs.enabled }
        val options = enabled.filterNot { it == last }.ifEmpty { enabled }
        return options.randomOrNull(random)
    }

    fun shown(activity: MindfulActivity) {
        last = activity
    }
}

internal sealed class MindfulPause(val heading: String, val supporting: String) {
    open val leaveLabel = "Leave app"

    class Entry private constructor(app: String?, val host: Host?) : MindfulPause(
        if (host == null) "Do you really want to open $app?"
        else "Do you really want to watch ${host.feedName}?",
        when (host) {
            Host.REELS -> "A few minutes can easily turn into an hour."
            Host.SHORTS -> "Quick videos are easy to start, hard to stop."
            null -> "Take a breath and choose what to do next."
        }
    ) {
        constructor(app: String) : this(app, null)
        constructor(host: Host) : this(null, host)

        override val leaveLabel = host?.let { "Leave ${it.feedName}" } ?: super.leaveLabel
        val proceedLabel = host?.let { "Watch ${it.feedName}" } ?: "Open anyway"
    }

    class Quota(
        val packageId: String,
        val app: String,
        val used: Long,
        val limit: Long,
        val host: Host? = null
    ) : MindfulPause(
        host?.let { "That’s enough ${it.feedName} for today." } ?: "Time’s up.",
        if (host != null) "You’ve reached your daily scroll limit."
        else "You’ve used your daily time limit on $app."
    ) {
        override val leaveLabel = host?.let { "Leave ${it.feedName}" } ?: super.leaveLabel
        val usageLabel = host?.let { "${it.feedName} watched today" } ?: "Time used today"
        val usedLabel get() = if (host != null) used.toString() else duration(used)
        val limitLabel get() = if (host != null) limit.toString() else duration(limit)

        private fun duration(ms: Long): String {
            val seconds = ms / 1_000
            val minutes = seconds / 60
            val remainder = seconds % 60
            return if (remainder == 0L && ms % 1_000 == 0L) "$minutes min"
            else "$minutes min $remainder sec"
        }
    }

    class Scroll(count: Int, feed: String) : MindfulPause(
        "That’s $count $feed.", "Take a short break before you continue."
    )
    class Time(app: String, minutes: Int) : MindfulPause(
        "You’ve used $app for $minutes ${if (minutes == 1) "minute" else "minutes"}.",
        "Take a short break before you continue."
    )
}

internal val Host.feedName get() = if (this == Host.REELS) "Reels" else "Shorts"

internal val entryPhases = arrayOf(ActivityPhase("A moment to pause", 10))

internal val mindfulnessQuotes = listOf(
    "You can decide what deserves your attention.",
    "Take a breath before you make your next choice.",
    "What would you like to do with this moment?",
    "A pause gives you room to choose."
)

internal data class PhaseProgress(val phase: Int, val secondsLeft: Int, val fraction: Float)

internal fun phaseProgress(phases: Array<out ActivityPhase>, elapsedMs: Long): PhaseProgress? {
    var remaining = elapsedMs.coerceAtLeast(0)
    for ((index, phase) in phases.withIndex()) {
        val duration = phase.seconds * 1_000L
        if (remaining < duration) {
            return PhaseProgress(index, ((duration - remaining + 999) / 1_000).toInt(),
                remaining.toFloat() / duration)
        }
        remaining -= duration
    }
    return null
}
