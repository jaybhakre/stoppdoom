package com.stoppdoom.stoppdoom.apptime

import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.graphics.Bitmap
import android.graphics.Canvas
import android.telecom.TelecomManager
import java.io.ByteArrayOutputStream
import java.util.Locale

internal data class LaunchableApp(val id: String, val label: String, val canIntervene: Boolean)

internal class AppCatalog(private val context: Context) {
    private val manager = context.packageManager

    @Suppress("DEPRECATION")
    private fun launchable(id: String? = null) =
        manager.queryIntentActivities(Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
            .setPackage(id), 0).map { it.activityInfo.applicationInfo }
            .filter { it.enabled && it.packageName != context.packageName }
            .distinctBy { it.packageName }

    fun list(): List<LaunchableApp> {
        val protected = protectedApps()
        return launchable().map { it.model(protected) }.sortedWith(
            compareBy<LaunchableApp> { it.label.lowercase(Locale.getDefault()) }.thenBy { it.id })
    }

    fun app(id: String): LaunchableApp? = launchable(id).firstOrNull()?.model(protectedApps())

    fun icon(id: String): ByteArray? {
        val info = launchable(id).firstOrNull() ?: return null
        val drawable = manager.getApplicationIcon(info)
        val pixels = 96
        val bitmap = Bitmap.createBitmap(pixels, pixels, Bitmap.Config.ARGB_8888)
        return try {
            drawable.setBounds(0, 0, pixels, pixels)
            drawable.draw(Canvas(bitmap))
            ByteArrayOutputStream().use { output ->
                bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
                output.toByteArray()
            }
        } finally {
            bitmap.recycle()
        }
    }

    private fun ApplicationInfo.model(protected: Set<String>) =
        LaunchableApp(packageName, manager.getApplicationLabel(this).toString(), packageName !in protected)

    @Suppress("DEPRECATION")
    private fun protectedApps(): Set<String> {
        val telecom = context.getSystemService(TelecomManager::class.java)
        return buildSet {
            addAll(listOf("android", "com.android.settings", "com.android.systemui", "com.android.emergency",
                "com.google.android.apps.safetyhub", "com.android.phone", "com.android.permissioncontroller",
                "com.google.android.permissioncontroller", context.packageName))
            runCatching { telecom?.defaultDialerPackage }.getOrNull()?.let(::add)
            val home = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_HOME)
            for (entry in manager.queryIntentActivities(home, 0)) add(entry.activityInfo.packageName)
            for (entry in manager.queryIntentActivities(Intent(Intent.ACTION_DIAL), 0)) add(entry.activityInfo.packageName)
        }
    }
}
