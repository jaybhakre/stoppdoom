package com.stoppdoom.stoppdoom.setup

import android.Manifest
import android.accessibilityservice.AccessibilityServiceInfo
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.accessibility.AccessibilityManager
import com.stoppdoom.stoppdoom.apptime.AndroidUsageEvents
import com.stoppdoom.stoppdoom.apptime.AppTimeRepository
import com.stoppdoom.stoppdoom.data.HistoryDb
import com.stoppdoom.stoppdoom.data.HistoryRepository
import com.stoppdoom.stoppdoom.tracking.ProbeService
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.time.LocalDate
import java.util.concurrent.Executors

internal class SetupChannel(
    private val activity: Activity,
    private val history: HistoryRepository
) {
    private val context = activity.applicationContext
    private val usage = AndroidUsageEvents(context)
    private val files = Executors.newSingleThreadExecutor()
    private var export: MethodChannel.Result? = null
    private var notificationRequest: MethodChannel.Result? = null

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "status" -> status(result)
            "complete" -> history.finishSetup { result.saved(it) }
            "export" -> chooseDestination(result)
            "reset" -> history.reset(usage.resetBoundary()) { saved ->
                if (saved) BudgetNotifications.clear(context)
                result.saved(saved)
            }
            "notifications" -> setNotifications(call.arguments == true, result)
            "openSupportLink" -> openSettingsLink(call.arguments, result)
            "openNotificationSettings" -> {
                try {
                    activity.startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, context.packageName))
                    result.success(null)
                } catch (_: android.content.ActivityNotFoundException) {
                    result.error("unavailable", "Notification settings are unavailable.", null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun openSettingsLink(link: Any?, result: MethodChannel.Result) {
        val url = when (link) {
            "coffee" -> "https://buymeacoffee.com/stoppdoom"
            "kulhad" -> "https://kulhad.co/stoppdoom"
            "feedback" -> "https://tally.so/r/ArL1Ky"
            "privacy" -> "https://jaybhakre.github.io/stoppdoom/privacy/"
            else -> {
                result.error("invalid", "Unknown Settings link.", null)
                return
            }
        }
        val browser = Intent(Intent.ACTION_VIEW, Uri.parse(url))
            .addCategory(Intent.CATEGORY_BROWSABLE)
        if (runCatching { activity.startActivity(browser) }.isSuccess) result.success(null)
        else result.error("unavailable", "Could not open the link.", null)
    }

    @Suppress("DEPRECATION")
    private fun status(result: MethodChannel.Result) {
        history.setupState { state ->
            if (state == null) {
                result.error("storage", "Setup settings are unavailable.", null)
                return@setupState
            }
            val (preferences, platforms) = state
            val pm = context.packageManager
            val info = pm.getPackageInfo(context.packageName, 0)
            val accessibility = context.getSystemService(AccessibilityManager::class.java)
                .getEnabledAccessibilityServiceList(AccessibilityServiceInfo.FEEDBACK_ALL_MASK)
                .any {
                    val service = it.resolveInfo.serviceInfo
                    service.packageName == context.packageName && service.name == ProbeService::class.java.name
                }
            val packages = mapOf("REELS" to "com.instagram.android", "SHORTS" to "com.google.android.youtube")
            result.success(mapOf(
                "onboarded" to preferences.onboarded,
                "accessibility" to accessibility,
                "connected" to ProbeService.connected,
                "appTimeSupported" to usage.supported,
                "usageAccess" to usage.allowed,
                "version" to info.versionName,
                "notifications" to preferences.notifications,
                "notificationsAllowed" to BudgetNotifications.allowed(context),
                "feeds" to platforms.filter { pm.getLaunchIntentForPackage(packages.getValue(it.platform)) != null }
                    .map {
                        mapOf("key" to it.platform, "enabled" to it.enabled, "budget" to it.budget,
                            "entry" to it.pauseOnEntry, "every" to it.pauseEvery)
                    }
            ))
        }
    }

    private fun setNotifications(enabled: Boolean, result: MethodChannel.Result) {
        if (enabled && Build.VERSION.SDK_INT >= 33 &&
            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            if (notificationRequest != null) {
                result.error("busy", "A permission request is already open.", null)
                return
            }
            notificationRequest = result
            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), NOTIFICATIONS)
        } else saveNotifications(enabled, result)
    }

    fun onPermissionResult(requestCode: Int): Boolean {
        if (requestCode != NOTIFICATIONS) return false
        val result = notificationRequest ?: return true
        notificationRequest = null
        val granted = activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        if (granted) saveNotifications(true, result) else result.success(false)
        return true
    }

    private fun saveNotifications(enabled: Boolean, result: MethodChannel.Result) {
        history.setNotifications(enabled) {
            if (it) {
                if (!enabled) BudgetNotifications.clear(context)
                result.success(enabled)
            } else result.saved(false)
        }
    }

    @Suppress("DEPRECATION")
    private fun chooseDestination(result: MethodChannel.Result) {
        if (export != null) {
            result.error("busy", "An export is already open.", null)
            return
        }
        export = result
        try {
            activity.startActivityForResult(Intent(Intent.ACTION_CREATE_DOCUMENT)
                .addCategory(Intent.CATEGORY_OPENABLE)
                .setType("text/csv")
                .putExtra(Intent.EXTRA_LOCAL_ONLY, true)
                .putExtra(Intent.EXTRA_TITLE, "stoppdoom-history-${LocalDate.now()}.csv"), EXPORT)
        } catch (_: android.content.ActivityNotFoundException) {
            export = null
            result.error("unavailable", "Android's document picker is unavailable.", null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != EXPORT) return false
        val result = export ?: return true
        val destination = data?.data
        if (resultCode != Activity.RESULT_OK || destination == null) {
            export = null
            result.success(false)
            return true
        }
        AppTimeRepository.get(context).refresh { snapshot ->
            if (export !== result) return@refresh
            if (snapshot.isFailure) {
                export = null
                result.error("storage", "App history is unavailable.", null)
                return@refresh
            }
            files.execute {
                val saved = runCatching {
                    val temporary = File.createTempFile("history-", ".csv", context.cacheDir)
                    try {
                        temporary.bufferedWriter(Charsets.UTF_8).use { writeHistoryCsv(HistoryDb.open(context), it) }
                        requireNotNull(context.contentResolver.openOutputStream(destination, "wt")).use { output ->
                            temporary.inputStream().use { it.copyTo(output) }
                        }
                    } finally {
                        temporary.delete()
                    }
                }.isSuccess
                activity.runOnUiThread {
                    if (export === result) {
                        export = null
                        if (saved) result.success(true)
                        else result.error("export", "Could not write the CSV file.", null)
                    }
                }
            }
        }
        return true
    }

    fun dispose() {
        export?.success(false)
        export = null
        notificationRequest?.success(false)
        notificationRequest = null
        files.shutdown()
    }

    private fun MethodChannel.Result.saved(saved: Boolean) {
        if (saved) success(null) else error("storage", "Could not save the change.", null)
    }

    private companion object {
        const val EXPORT = 803
        const val NOTIFICATIONS = 804
    }
}
