package com.stoppdoom.stoppdoom.sound

import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import com.stoppdoom.stoppdoom.R
import com.stoppdoom.stoppdoom.data.SoundCue

/** Main-thread owner shared by the service and foreground previews. */
internal class DoomAudio private constructor(private val context: Context) {
    companion object {
        private var shared: DoomAudio? = null
        fun get(context: Context) = shared ?: DoomAudio(context.applicationContext).also { shared = it }
    }

    private val manager = context.getSystemService(AudioManager::class.java)
    private val notifications = context.getSystemService(NotificationManager::class.java)
    private val main = Handler(Looper.getMainLooper())
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
    private var player: MediaPlayer? = null
    private var releaseFocus: (() -> Unit)? = null
    private var timeout: Runnable? = null
    private var currentPreview: Boolean? = null
    private var focusGeneration = 0L

    fun play(cue: SoundCue, preview: Boolean = false): Boolean {
        stop()
        val audible = manager.ringerMode == AudioManager.RINGER_MODE_NORMAL && allowsInterruption()
        val vibrated = if (!preview && cue.haptics && allowsInterruption() &&
            manager.ringerMode != AudioManager.RINGER_MODE_SILENT) vibrate() else false
        val asset = cue.asset ?: return vibrated
        if (!audible || cue.volume == 0 || !runCatching { requestFocus() }.getOrDefault(false)) return vibrated
        currentPreview = preview
        return try {
            val next = MediaPlayer()
            player = next
            next.setAudioAttributes(attributes)
            val volume = cue.volume / 100f
            next.setVolume(volume, volume)
            if (asset.source == "bundled") {
                val res = if (asset.id == "chime") R.raw.doom_chime else R.raw.doom_tap
                context.resources.openRawResourceFd(res).use {
                    next.setDataSource(it.fileDescriptor, it.startOffset, it.length)
                }
            } else {
                next.setDataSource(SoundFiles(context).localFile(asset).path)
            }
            val expiry = Runnable { if (player === next) stop() }
            timeout = expiry
            main.postDelayed(expiry, 1_000)
            next.setOnPreparedListener {
                if (player === it) {
                    main.removeCallbacks(expiry)
                    main.postDelayed(expiry, asset.durationMs + 500)
                    runCatching { it.start() }.onFailure { stop() }
                }
            }
            next.setOnCompletionListener { if (player === it) stop() }
            next.setOnErrorListener { failed, _, _ ->
                if (player === failed) stop()
                true
            }
            next.prepareAsync()
            true
        } catch (_: Exception) {
            stop()
            vibrated
        }
    }

    @Suppress("DEPRECATION")
    private fun requestFocus(): Boolean {
        val generation = ++focusGeneration
        val listener = AudioManager.OnAudioFocusChangeListener {
            if (it < 0 && focusGeneration == generation) stop()
        }
        return if (Build.VERSION.SDK_INT >= 26) {
            val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                .setAudioAttributes(attributes).setOnAudioFocusChangeListener(listener, main)
                .setWillPauseWhenDucked(true).build()
            if (manager.requestAudioFocus(request) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) false
            else {
                releaseFocus = { manager.abandonAudioFocusRequest(request) }
                true
            }
        } else {
            if (manager.requestAudioFocus(listener, AudioManager.STREAM_MUSIC,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) false
            else {
                releaseFocus = { manager.abandonAudioFocus(listener) }
                true
            }
        }
    }

    fun stop(preview: Boolean? = null) {
        if (preview != null && currentPreview != preview) return
        focusGeneration++
        timeout?.let(main::removeCallbacks)
        timeout = null
        val old = player
        player = null
        currentPreview = null
        old?.release()
        val abandon = releaseFocus
        releaseFocus = null
        abandon?.invoke()
    }

    private fun allowsInterruption() = runCatching {
        notifications.currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL
    }.getOrDefault(false)

    @Suppress("DEPRECATION")
    private fun vibrate(): Boolean = runCatching {
        val vibrator = context.getSystemService(Vibrator::class.java)
        if (!vibrator.hasVibrator()) false else {
            if (Build.VERSION.SDK_INT >= 26) {
                vibrator.vibrate(VibrationEffect.createOneShot(85, VibrationEffect.DEFAULT_AMPLITUDE), attributes)
            } else {
                vibrator.vibrate(85)
            }
            true
        }
    }.getOrDefault(false)
}
