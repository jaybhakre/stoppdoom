package com.stoppdoom.stoppdoom

import com.stoppdoom.stoppdoom.data.HistoryRepository
import com.stoppdoom.stoppdoom.apptime.AppTimeChannel
import com.stoppdoom.stoppdoom.data.EnforcementMode
import com.stoppdoom.stoppdoom.sound.SoundChannel
import com.stoppdoom.stoppdoom.setup.SetupChannel
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.DateTimeParseException
import io.flutter.plugin.common.EventChannel
import com.stoppdoom.stoppdoom.mindfulness.MindfulnessPreferences
import android.content.Intent
import android.provider.Settings
import com.stoppdoom.stoppdoom.tracking.AccessibilityConsent
import com.stoppdoom.stoppdoom.tracking.ProbeService
import com.stoppdoom.stoppdoom.widget.WidgetPreviews
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val accessibilityConsent by lazy { AccessibilityConsent(this) }
    private val history by lazy { HistoryRepository.get(this) }
    private var clockChannel: EventChannel? = null
    private var clockEvents: ClockEvents? = null
    private var revisions: EventChannel? = null
    private var trackingChannel: MethodChannel? = null
    private var soundChannel: MethodChannel? = null
    private var sounds: SoundChannel? = null
    private var appTime: AppTimeChannel? = null
    private var appTimeChannel: MethodChannel? = null
    private var setup: SetupChannel? = null
    private var setupChannel: MethodChannel? = null

    private fun preferHighestRefreshRate() {
        val highest = display?.supportedModes?.maxOfOrNull { it.refreshRate } ?: 0f
        val requested = if (highest > 60f) highest else 0f
        val attributes = window.attributes
        if (attributes.preferredRefreshRate != requested) {
            attributes.preferredRefreshRate = requested
            window.attributes = attributes
        }
    }

    override fun onResume() {
        super.onResume()
        accessibilityConsent.clearIfSystemDisabled()
        preferHighestRefreshRate()
        WidgetPreviews.publish(applicationContext)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        setup = SetupChannel(this, history)
        setupChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.stoppdoom.stoppdoom/v1/setup")
            .apply { setMethodCallHandler { call, result -> setup?.handle(call, result) ?: result.notImplemented() } }
        appTime = AppTimeChannel(this)
        appTimeChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.stoppdoom.stoppdoom/v1/app-time")
            .apply { setMethodCallHandler { call, result -> appTime?.handle(call, result) ?: result.notImplemented() } }
        sounds = SoundChannel(this, history)
        soundChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.stoppdoom.stoppdoom/v1/sounds")
            .apply { setMethodCallHandler { call, result -> sounds?.handle(call, result) ?: result.notImplemented() } }
        clockEvents = ClockEvents(applicationContext)
        clockChannel = EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.stoppdoom.stoppdoom/v1/clock")
            .apply { setStreamHandler(clockEvents) }
        revisions = EventChannel(flutterEngine.dartExecutor.binaryMessenger, "com.stoppdoom.stoppdoom/v1/revisions").apply {
            setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
                    history.listener = { revision ->
                        if (revision < 0) sink.error("storage", "Tracking storage unavailable", null)
                        else sink.success(mapOf("revision" to revision, "domains" to listOf("history")))
                    }
                }
                override fun onCancel(arguments: Any?) { history.listener = null }
            })
        }
        trackingChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.stoppdoom.stoppdoom/v1/tracking"
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "trackingReady" -> if (history.failed) result.error("storage", "Tracking storage unavailable", null)
                        else result.success(ProbeService.connected && accessibilityConsent.granted)
                    "historySnapshot" -> {
                        try {
                            val first = LocalDate.parse(call.argument<String>("first") ?: "")
                            val last = LocalDate.parse(call.argument<String>("last") ?: "")
                            if (first > last) result.error("invalid", "Invalid date range", null)
                            else history.snapshot(first, last, call.argument<String>("before")?.let(LocalTime::parse),
                                call.argument<Boolean>("home") == true) { snapshot ->
                                if (snapshot == null) result.error("storage", "Tracking storage unavailable", null)
                                else result.success(snapshot)
                            }
                        } catch (_: DateTimeParseException) { result.error("invalid", "Invalid local date", null) }
                    }
                    "civilClock" -> result.success(civilClock())
                    "setIslandEnabled" -> {
                        val enabled = call.arguments as? Boolean
                        if (enabled == null) result.error("invalid", "Invalid Island preference", null)
                        else history.setIsland(enabled) { saved ->
                            if (saved) result.success(null)
                            else result.error("storage", "Could not save Island preference", null)
                        }
                    }
                    "setDateOfBirth" -> {
                        val dob = call.arguments
                        try {
                            val date = (dob as? String)?.let(LocalDate::parse)
                            if (dob != null && (date == null || date.year !in 1..9999 || date > LocalDate.now())) {
                                result.error("invalid", "Invalid date of birth", null)
                            } else history.setDob(date?.toString()) { saved ->
                                if (saved) result.success(null)
                                else result.error("storage", "Could not save date of birth", null)
                            }
                        } catch (_: DateTimeParseException) {
                            result.error("invalid", "Invalid date of birth", null)
                        }
                    }
                    "setEnforcementMode" -> {
                        val mode = EnforcementMode.fromKey(call.arguments as? String)
                        if (mode == null) result.error("invalid", "Invalid enforcement mode", null)
                        else history.setMode(mode) { saved ->
                            if (saved) result.success(null)
                            else result.error("storage", "Could not save enforcement mode", null)
                        }
                    }
                    "mindfulnessSettings" -> history.readMindfulness { settings ->
                        if (settings == null) result.error("storage", "Could not load activities", null)
                        else result.success(settings.toMap())
                    }
                    "saveMindfulnessSettings" -> {
                        val enabled = call.argument<List<*>>("enabled")
                        val preferred = call.argument<Any>("preferred")
                        val settings = if (preferred == null || preferred is String) {
                            enabled?.let { MindfulnessPreferences.parse(it, preferred as String?) }
                        } else null
                        if (settings == null) result.error("invalid", "Invalid activities", null)
                        else history.saveMindfulness(settings) { saved ->
                            if (saved) result.success(null)
                            else result.error("storage", "Could not save activities", null)
                        }
                    }
                    "setScrollPause" -> {
                        val platform = call.argument<String>("platform")
                        val entry = call.argument<Boolean>("entry")
                        val every = call.argument<Int>("every")
                        if (platform == null || platform !in setOf("REELS", "SHORTS") || entry == null ||
                            (every != null && every !in 1..1000)) {
                            result.error("invalid", "Invalid scroll Pause Points.", null)
                        } else history.setScrollPause(platform, entry, every) { saved ->
                            if (saved) result.success(null)
                            else result.error("storage", "Could not save scroll Pause Points.", null)
                        }
                    }
                    "configureTracking" -> {
                        val platform = call.argument<String>("platform")
                        val budget = call.argument<Int>("budget")
                        val enabled = call.argument<Boolean>("enabled")
                        val theme = call.argument<String>("theme")
                        val valid = if (theme != null) {
                            theme in setOf("system", "light", "dark") && platform == null && budget == null && enabled == null
                        } else {
                            platform in setOf("REELS", "SHORTS") && (budget != null || enabled != null) &&
                                (budget == null || budget > 0)
                        }
                        if (!valid) result.error("invalid", "Invalid tracking preference", null)
                        else history.configure(platform, budget, enabled, theme) { saved ->
                            if (saved) result.success(null)
                            else result.error("storage", "Could not save tracking preference", null)
                        }
                    }
                    "openProbeSettings" -> {
                        val accepted = call.arguments as? Boolean
                        when {
                            accepted == null -> result.error("invalid", "Accessibility action required", null)
                            !accepted && !accessibilityConsent.granted ->
                                result.error("consent", "Review the Accessibility disclosure first", null)
                            accepted && !accessibilityConsent.accept() ->
                                result.error("storage", "Could not save Accessibility consent", null)
                            else -> try {
                                startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                                result.success(null)
                            } catch (_: android.content.ActivityNotFoundException) {
                                accessibilityConsent.clearIfSystemDisabled()
                                result.error("unavailable", "Accessibility settings unavailable", null)
                            }
                        }
                    }
                    "revokeProbeConsent" -> {
                        if (accessibilityConsent.revoke()) result.success(null)
                        else result.error("storage", "Could not withdraw Accessibility consent", null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onPause() {
        sounds?.stopPreview()
        super.onPause()
    }

    @Deprecated("Required by the Android document picker callback")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (setup?.onActivityResult(requestCode, resultCode, data) != true &&
            sounds?.onActivityResult(requestCode, resultCode, data) != true)
            super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        if (setup?.onPermissionResult(requestCode) != true)
            super.onRequestPermissionsResult(requestCode, permissions, grantResults)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        setupChannel?.setMethodCallHandler(null)
        setupChannel = null
        setup?.dispose()
        setup = null
        appTimeChannel?.setMethodCallHandler(null)
        appTimeChannel = null
        appTime?.dispose()
        appTime = null
        sounds?.dispose()
        sounds = null
        soundChannel?.setMethodCallHandler(null)
        soundChannel = null
        clockEvents?.onCancel(null)
        clockEvents = null
        clockChannel?.setStreamHandler(null)
        clockChannel = null
        history.listener = null
        revisions?.setStreamHandler(null)
        revisions = null
        trackingChannel?.setMethodCallHandler(null)
        trackingChannel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
