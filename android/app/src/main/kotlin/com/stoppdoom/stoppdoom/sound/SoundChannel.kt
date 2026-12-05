package com.stoppdoom.stoppdoom.sound

import android.app.Activity
import android.content.Intent
import android.os.Handler
import android.os.Looper
import com.stoppdoom.stoppdoom.data.HistoryRepository
import com.stoppdoom.stoppdoom.data.SoundAsset
import com.stoppdoom.stoppdoom.data.SoundCue
import com.stoppdoom.stoppdoom.data.SoundPreferences
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

internal class SoundChannel(private val activity: Activity, private val history: HistoryRepository) {
    private val context = activity.applicationContext
    private val files = SoundFiles(context)
    private val audio = DoomAudio.get(context)
    private val worker = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())
    private var pendingImport: MethodChannel.Result? = null
    private var previewRequest = 0L

    fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "soundSettings" -> history.readSounds { snapshot ->
                if (snapshot == null) result.error("storage", "Sound settings unavailable", null)
                else {
                    val (prefs, assets) = snapshot
                    result.success(mapOf("enabled" to prefs.enabled, "id" to prefs.id, "volume" to prefs.volume,
                        "random" to prefs.random, "haptics" to prefs.haptics, "assets" to assets.map { it.forUi() }))
                }
            }
            "configureSounds" -> {
                val enabled = call.argument<Boolean>("enabled")
                val id = call.argument<String>("id")
                val volume = call.argument<Int>("volume")
                val random = call.argument<Boolean>("random")
                val haptics = call.argument<Boolean>("haptics")
                if (enabled == null || id == null || volume == null || volume !in 0..100 || random == null || haptics == null) {
                    result.error("invalid", "Invalid sound settings", null)
                } else {
                    stopPreview()
                    history.saveSounds(SoundPreferences(enabled, id, volume, random, haptics)) {
                        when (it) {
                            true -> result.success(null)
                            false -> result.error("invalid", "Choose an available sound", null)
                            null -> result.error("storage", "Sound settings unavailable", null)
                        }
                    }
                }
            }
            "previewSound" -> {
                val id = call.argument<String>("id")
                val volume = call.argument<Int>("volume")
                if (id == null || volume == null || volume !in 0..100) {
                    result.error("invalid", "Select a sound to preview", null)
                    return
                }
                stopPreview()
                val request = previewRequest
                history.readSounds { snapshot ->
                    val asset = snapshot?.second?.firstOrNull { it.id == id }
                    if (asset == null) result.error("unavailable", "Sound unavailable", null)
                    else result.success(request == previewRequest &&
                        audio.play(SoundCue(asset, volume, false), preview = true))
                }
            }
            "stopSoundPreview" -> {
                stopPreview()
                result.success(null)
            }
            "importSound" -> pick(result)
            "removeImportedSound" -> {
                val id = call.argument<String>("id")
                if (id.isNullOrBlank()) {
                    result.error("invalid", "Select an imported sound to remove", null)
                    return
                }
                stopPreview()
                history.removeImportedSound(id) { asset ->
                    if (asset == null) result.error("unavailable", "Imported sound could not be removed", null)
                    else {
                        files.localFile(asset).delete()
                        result.success(null)
                    }
                }
            }
            else -> result.notImplemented()
        }
    }

    @Suppress("DEPRECATION")
    private fun pick(result: MethodChannel.Result) {
        if (pendingImport != null) {
            result.error("busy", "A sound import is already in progress", null)
            return
        }
        stopPreview()
        pendingImport = result
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "audio/*"
            putExtra(Intent.EXTRA_LOCAL_ONLY, true)
        }
        try {
            activity.startActivityForResult(intent, PICK_SOUND)
        } catch (_: android.content.ActivityNotFoundException) {
            pendingImport = null
            result.error("unavailable", "Local file picker unavailable", null)
        }
    }

    fun onActivityResult(request: Int, status: Int, data: Intent?): Boolean {
        if (request != PICK_SOUND) return false
        val result = pendingImport ?: return true
        val uri = data?.data
        if (status != Activity.RESULT_OK || uri == null) {
            pendingImport = null
            result.success(null)
            return true
        }
        worker.execute {
            val imported = runCatching { files.import(uri) }
            main.post {
                if (pendingImport !== result) {
                    imported.getOrNull()?.let { files.localFile(it).delete() }
                } else if (imported.isFailure) {
                    pendingImport = null
                    val failure = imported.exceptionOrNull()
                    result.error(
                        "invalid",
                        (failure as? SoundImportException)?.message
                            ?: "Unsupported or unreadable audio format. Choose a playable audio file.",
                        null,
                    )
                } else {
                    val asset = imported.getOrThrow()
                    history.addImportedSound(asset) { saved ->
                        if (saved != true) files.localFile(asset).delete()
                        if (pendingImport === result) {
                            pendingImport = null
                            when (saved) {
                                true -> result.success(asset.forUi())
                                false -> result.error("limit", "Up to 12 imported sounds are supported", null)
                                null -> result.error("storage", "Could not save audio file", null)
                            }
                        }
                    }
                }
            }
        }
        return true
    }

    fun stopPreview() {
        previewRequest++
        audio.stop(preview = true)
    }

    fun dispose() {
        stopPreview()
        pendingImport?.success(null)
        pendingImport = null
        worker.shutdown()
    }

    private fun SoundAsset.forUi() = mapOf("id" to id, "name" to displayName,
        "durationMs" to durationMs, "imported" to (source == "private"))

    private companion object {
        const val PICK_SOUND = 2406
    }
}
