package com.stoppdoom.stoppdoom.tracking

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

@RunWith(AndroidJUnit4::class)
class AccessibilityConsentTest {
    @Test fun oldConsentRequiresTheNewDisclosureAndRevocationClearsIt() {
        val context = InstrumentationRegistry.getInstrumentation().targetContext
        val consent = AccessibilityConsent(context)
        val prefs = consent.preferences
        val oldValue = prefs.getBoolean("historyConsent", false)
        val oldVersion = prefs.getInt(AccessibilityConsent.VERSION_KEY, 0)
        try {
            assertTrue(consent.revoke())
            prefs.edit().putBoolean("historyConsent", true).commit()
            assertFalse(consent.granted)
            assertTrue(consent.accept())
            assertTrue(AccessibilityConsent(context).granted)
            assertTrue(consent.revoke())
            assertFalse(AccessibilityConsent(context).granted)
        } finally {
            prefs.edit().putBoolean("historyConsent", oldValue)
                .putInt(AccessibilityConsent.VERSION_KEY, oldVersion).commit()
        }
    }
}
