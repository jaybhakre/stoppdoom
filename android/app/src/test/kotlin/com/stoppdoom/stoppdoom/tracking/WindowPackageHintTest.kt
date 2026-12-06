package com.stoppdoom.stoppdoom.tracking

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WindowPackageHintTest {
    @Test fun skipsKnownOutOfScopePackageBeforeReadingRoot() {
        val hint = WindowPackageHint(7, "com.example.unrelated")
        val enabled = setOf("com.instagram.android")
        assertFalse(mayReadFeedWindow(7, hint, enabled))
        assertFalse(mayReadFeedWindow(7, WindowPackageHint(7, "com.google.android.youtube"), enabled))
        assertFalse(mayReadFeedWindow(7, null, emptySet()))
    }

    @Test fun unknownOrDifferentWindowMayVerifyRootButCannotUseTheHintAsProof() {
        val enabled = setOf("com.instagram.android")
        assertTrue(mayReadFeedWindow(7, null, enabled))
        assertTrue(mayReadFeedWindow(7, WindowPackageHint(9, "com.example.unrelated"), enabled))
        assertTrue(mayReadFeedWindow(7, WindowPackageHint(7, "com.instagram.android"), enabled))
    }
}
