package com.stoppdoom.stoppdoom.apptime

import android.app.Activity
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import com.stoppdoom.stoppdoom.tracking.ProbeService
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

internal class AppTimeChannel(private val activity: Activity) {
    private val repository = AppTimeRepository.get(activity)
    private val catalog = AppCatalog(activity.applicationContext)
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "apps", "summary" -> repository.refresh { response ->
                response.fold({ snapshot ->
                    catalogTask(result) {
                        val configs = snapshot.settings.associateBy { it.packageId }
                        val today = snapshot.today.associate { it.packageId to it.elapsedMs }
                        val apps = catalog.list().filter {
                            call.method == "apps" || configs[it.id]?.selectedSince != null
                        }
                        mapOf("supported" to snapshot.supported, "permission" to snapshot.usageAccess,
                            "sourceReady" to snapshot.sourceReady, "accessibility" to ProbeService.connected,
                            "apps" to apps.map { it.model(configs[it.id], today[it.id] ?: 0) })
                    }
                }, { result.error("storage", "App usage is unavailable.", null) })
            }
            "openUsageAccess" -> {
                try {
                    activity.startActivity(Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS))
                    result.success(null)
                } catch (_: android.content.ActivityNotFoundException) {
                    result.error("unavailable", "Usage Access settings are unavailable.", null)
                }
            }
            "icon" -> {
                val id = call.arguments as? String
                if (id == null) result.success(null) else catalogTask(result) { catalog.icon(id) }
            }
            "select", "limit", "pauses", "configure" -> change(call, result)
            else -> result.notImplemented()
        }
    }

    private fun change(call: MethodCall, result: MethodChannel.Result) {
        val id = call.argument<String>("packageId")
        val selected = call.argument<Boolean>("selected")
        val minutes = call.argument<Int>("minutes")
        val flag = call.argument<Boolean>("enabled")
        val selection = call.method == "select"
        val configure = call.method == "configure"
        val limit = if (configure) call.argument<Int>("limitMinutes") else minutes.takeIf { call.method == "limit" }
        val strict = if (configure) call.argument<Boolean>("strict") else flag.takeIf { call.method == "limit" }
        val entry = if (configure) call.argument<Boolean>("entryPause") else flag.takeIf { call.method == "pauses" }
        val session = if (configure) call.argument<Int>("sessionPauseMinutes") else minutes.takeIf { call.method == "pauses" }
        val pausePoints = if (configure) call.argument<Any>("pausePointsEnabled") else null
        if (id.isNullOrBlank() || (selection && selected == null) ||
            (configure && (strict == null || entry == null)) ||
            (pausePoints != null && pausePoints !is Boolean) ||
            (!selection && !configure && flag == null) ||
            (limit != null && limit !in 1..1440) || (session != null && session !in 1..1440)) {
            result.error("invalid", "Check the app and duration.", null)
            return
        }
        worker.execute {
            val app = runCatching { catalog.app(id) }.getOrNull()
            main.post {
                if (app == null || (!app.canIntervene &&
                        (strict == true || pausePoints == true || entry == true || session != null))) {
                    result.error("unavailable", "This app does not support that setting.", null)
                    return@post
                }
                repository.change(id, { old ->
                    when (call.method) {
                        "select" -> old.copy(selectedSince =
                            if (selected == true) old.selectedSince ?: System.currentTimeMillis() else null)
                        "limit" -> old.copy(limitMinutes = limit, strict = strict == true && limit != null)
                        "pauses" -> old.copy(entryPause = entry == true, sessionPauseMinutes = session,
                            pausePointsEnabled = null)
                        else -> if (app.canIntervene) {
                            old.copy(limitMinutes = limit, strict = strict == true && limit != null,
                                entryPause = entry == true, sessionPauseMinutes = session,
                                pausePointsEnabled = pausePoints as? Boolean)
                        } else {
                            old.copy(limitMinutes = limit, strict = false)
                        }
                    }
                }) {
                    if (it.isSuccess) result.success(null)
                    else result.error("storage", "Could not save the app setting.", null)
                }
            }
        }
    }

    private fun LaunchableApp.model(settings: AppTracking?, usage: Long) = mapOf(
        "packageId" to id, "name" to label, "canIntervene" to canIntervene,
        "selected" to (settings?.selectedSince != null), "usageMs" to usage,
        "limitMinutes" to settings?.limitMinutes, "strict" to (settings?.strict == true),
        "entryPause" to (settings?.entryPause == true), "sessionPauseMinutes" to settings?.sessionPauseMinutes,
        "pausePointsEnabled" to settings?.pausePointsEnabled)

    private fun catalogTask(result: MethodChannel.Result, task: () -> Any?) {
        if (worker.isShutdown) return
        worker.execute {
            val value = runCatching(task)
            main.post {
                value.fold(result::success, { result.error("unavailable", "App details are unavailable.", null) })
            }
        }
    }

    fun dispose() {
        worker.shutdown()
    }
}
