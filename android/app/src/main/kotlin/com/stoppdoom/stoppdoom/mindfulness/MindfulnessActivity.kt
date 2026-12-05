package com.stoppdoom.stoppdoom.mindfulness

import android.app.Activity
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.WindowInsets
import android.view.WindowInsetsController

/** A separate opaque task lets Android background the host while keeping its task in place. */
class MindfulnessActivity : Activity() {
    companion object {
        internal var request: MindfulnessPlayback.Session? = null
    }

    private var session: MindfulnessPlayback.Session? = null
    private val audio by lazy { getSystemService(AudioManager::class.java) }
    private var releaseFocus: (() -> Unit)? = null
    private var focusAttempted = false

    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        val pending = request?.takeIf { it.id == intent.getLongExtra("pause", -1L) }
        if (pending == null || !pending.attach(this)) {
            finish()
            return
        }
        session = pending
        val view = pending.render(this, pending::choose)
        setContentView(view)
        configureInsets(view)
    }

    @Suppress("DEPRECATION")
    private fun configureInsets(view: MindfulnessView) {
        window.statusBarColor = view.surfaceColor
        window.navigationBarColor = view.surfaceColor
        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false)
            val bars = WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS or
                WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS
            window.decorView.windowInsetsController?.setSystemBarsAppearance(if (view.dark) 0 else bars, bars)
            view.setOnApplyWindowInsetsListener { root, insets ->
                val safe = insets.getInsets(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout())
                root.setPadding(safe.left, safe.top, safe.right, safe.bottom)
                insets
            }
            view.requestApplyInsets()
        } else {
            window.decorView.systemUiVisibility = if (view.dark) 0 else View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR or
                (if (Build.VERSION.SDK_INT >= 26) View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR else 0)
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus && !isFinishing && session != null && !focusAttempted) {
            focusAttempted = true
            if (audio.isMusicActive) runCatching { acquireFocus() }
        } else if (!hasFocus) releaseAudioFocus()
    }

    @Suppress("DEPRECATION")
    private fun acquireFocus() {
        val listener = AudioManager.OnAudioFocusChangeListener { }
        val gain = AudioManager.AUDIOFOCUS_GAIN_TRANSIENT
        if (Build.VERSION.SDK_INT >= 26) {
            val request = AudioFocusRequest.Builder(gain)
                .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_MEDIA).build())
                .setOnAudioFocusChangeListener(listener)
                .build()
            if (audio.requestAudioFocus(request) == AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
                releaseFocus = { audio.abandonAudioFocusRequest(request) }
            }
        } else if (audio.requestAudioFocus(listener, AudioManager.STREAM_MUSIC, gain) ==
            AudioManager.AUDIOFOCUS_REQUEST_GRANTED) {
            releaseFocus = { audio.abandonAudioFocus(listener) }
        }
    }

    @Deprecated("Activity opts out of predictive back so Back can leave the host safely")
    override fun onBackPressed() {
        session?.choose(true) ?: finish()
    }

    internal fun close() {
        releaseAudioFocus()
        finish()
    }

    override fun onStop() {
        super.onStop()
        releaseAudioFocus()
        session?.stopped(this)
    }

    override fun onDestroy() {
        releaseAudioFocus()
        super.onDestroy()
    }

    private fun releaseAudioFocus() {
        releaseFocus?.invoke()
        releaseFocus = null
        focusAttempted = false
    }
}
