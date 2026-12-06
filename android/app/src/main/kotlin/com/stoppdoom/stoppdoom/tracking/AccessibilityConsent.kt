package com.stoppdoom.stoppdoom.tracking

import android.content.ComponentName
import android.content.Context
import android.provider.Settings

/** Consent applies to this disclosure and is separate from Android's service switch. */
internal class AccessibilityConsent(private val context: Context) {
    val preferences = context.getSharedPreferences("probe", Context.MODE_PRIVATE)
    val granted get() = preferences.getInt(VERSION_KEY, 0) == DISCLOSURE_VERSION

    fun accept(): Boolean = preferences.edit().putInt(VERSION_KEY, DISCLOSURE_VERSION).commit()

    fun revoke(): Boolean = preferences.edit().remove(VERSION_KEY).commit()

    fun clearIfSystemDisabled() {
        if (granted && !systemEnabled()) revoke()
    }

    private fun systemEnabled(): Boolean {
        val component = ComponentName(context, ProbeService::class.java)
        return Settings.Secure.getString(context.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES)
            .orEmpty().split(':').any { ComponentName.unflattenFromString(it) == component }
    }

    companion object {
        const val VERSION_KEY = "accessibilityDisclosureVersion"
        private const val DISCLOSURE_VERSION = 2
    }
}
