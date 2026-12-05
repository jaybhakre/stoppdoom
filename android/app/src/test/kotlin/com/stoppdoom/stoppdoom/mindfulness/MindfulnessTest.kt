package com.stoppdoom.stoppdoom.mindfulness

import org.junit.Assert.*
import org.junit.Test
import kotlin.random.Random

class MindfulnessTest {
    @Test fun entryAndQuickResetRequireTenFullSeconds() {
        for (phases in listOf(entryPhases, MindfulActivity.RESET.phases)) {
            assertEquals(10, phaseProgress(phases, 0)?.secondsLeft)
            assertEquals(1, phaseProgress(phases, 9_999)?.secondsLeft)
            assertNull(phaseProgress(phases, 10_000))
        }
    }

    @Test fun breathingUsesThreeFourSecondPhases() {
        val phases = MindfulActivity.BREATHING.phases
        assertEquals(listOf("Inhale", "Hold", "Exhale"), phases.map { it.title })
        for (i in 0..2) {
            assertEquals(PhaseProgress(i, 4, 0f), phaseProgress(phases, i * 4_000L))
            assertEquals(PhaseProgress(i, 2, 0.5f), phaseProgress(phases, i * 4_000L + 2_000))
        }
        assertNull(phaseProgress(phases, 12_000))
    }

    @Test fun otherExercisesExposeTheirPhasesAndFinishAtTheirOwnDeadline() {
        for ((activity, duration) in listOf(MindfulActivity.LOOK_AWAY to 20_000L,
                MindfulActivity.STRETCH to 30_000L, MindfulActivity.GROUNDING to 15_000L)) {
            assertEquals(1, phaseProgress(activity.phases, duration - 1)?.secondsLeft)
            assertNull(phaseProgress(activity.phases, duration))
        }
    }

    @Test fun selectsRandomEnabledExercisesWithoutConsecutiveRepeats() {
        val enabled = setOf(MindfulActivity.BREATHING, MindfulActivity.LOOK_AWAY, MindfulActivity.RESET)
        val automatic = MindfulnessPreferences(enabled, preferred = MindfulActivity.RESET)
        val rotation = ActivityRotation(Random(14))
        val selections = List(40) { requireNotNull(rotation.choose(automatic)).also(rotation::shown) }
        assertEquals(enabled, selections.toSet())
        assertTrue(selections.zipWithNext().none { (first, next) -> first == next })
        val one = MindfulnessPreferences(setOf(MindfulActivity.RESET))
        assertEquals(MindfulActivity.RESET, rotation.choose(one))
        assertEquals(MindfulActivity.RESET, rotation.choose(one))
        assertNull(rotation.choose(MindfulnessPreferences(emptySet())))
        assertNull(MindfulnessPreferences.parse(listOf("reset"), "stretch"))
        assertNull(MindfulnessPreferences.parse(listOf("invalid"), null))
    }

    @Test fun undisplayedSelectionDoesNotChangeTheLastExercise() {
        val prefs = MindfulnessPreferences(setOf(MindfulActivity.BREATHING, MindfulActivity.RESET))
        val rotation = ActivityRotation(Random(4))
        rotation.shown(MindfulActivity.RESET)
        assertEquals(MindfulActivity.BREATHING, rotation.choose(prefs))
        assertEquals(MindfulActivity.BREATHING, rotation.choose(prefs))
    }

    @Test fun onlyConfirmedReturnToOriginalHostResumesTracking() {
        val host = "com.instagram.android"
        assertEquals(PauseReturn.WAIT, pauseReturn(host, null, left = false, expired = false))
        assertEquals(PauseReturn.RESUME, pauseReturn(host, host, left = false, expired = false))
        assertEquals(PauseReturn.DISCARD, pauseReturn(host, host, left = true, expired = false))
        assertEquals(PauseReturn.DISCARD, pauseReturn(host, "com.google.android.youtube", left = false, expired = false))
        assertEquals(PauseReturn.DISCARD, pauseReturn(host, null, left = false, expired = true))
    }

    @Test fun eachTriggerUsesItsOwnHeading() {
        assertEquals("Do you really want to open Instagram?", MindfulPause.Entry("Instagram").heading)
        assertEquals("That’s 20 reels.", MindfulPause.Scroll(20, "reels").heading)
        assertEquals("That’s 10 shorts.", MindfulPause.Scroll(10, "shorts").heading)
        assertEquals("You’ve used Instagram for 10 minutes.", MindfulPause.Time("Instagram", 10).heading)
        assertEquals("You’ve used Messages for 1 minute.", MindfulPause.Time("Messages", 1).heading)
    }
}
