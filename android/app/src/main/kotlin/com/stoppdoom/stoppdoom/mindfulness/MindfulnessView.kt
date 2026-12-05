package com.stoppdoom.stoppdoom.mindfulness

import android.animation.ValueAnimator
import android.content.Context
import android.content.res.ColorStateList
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.os.Build
import android.os.SystemClock
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.widget.Button
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import com.stoppdoom.stoppdoom.MascotAccents
import com.stoppdoom.stoppdoom.data.MascotMood
import kotlin.math.min
import kotlin.math.roundToInt

/** The service owns the view. No exercise or timer survives detaching its window. */
internal class MindfulnessView(
    context: Context,
    private val pause: MindfulPause,
    initial: MindfulActivity?,
    theme: String,
    private val now: () -> Long = SystemClock::elapsedRealtime,
    private val action: (leave: Boolean) -> Unit
) : FrameLayout(context) {
    val dark = MascotAccents.isDark(context, theme)
    private val entryPause = pause as? MindfulPause.Entry
    private val quota = pause as? MindfulPause.Quota
    private val entry = entryPause != null
    private val mood = when {
        entry -> MascotMood.HAPPY
        quota?.host != null -> MascotMood.DEAD
        quota != null -> MascotMood.EXHAUSTED
        else -> MascotMood.TIRED
    }
    private val palette = MascotAccents.colors(context, mood, dark)
    val surfaceColor = palette.background
    private val ink = MascotAccents.ink(dark)
    private val muted = palette.secondaryText
    private val surface = palette.cardSurface
    private val edge = palette.divider
    private val inter = runCatching {
        Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/Inter.ttf")
    }.getOrDefault(Typeface.DEFAULT)
    private val reduceMotion = if (Build.VERSION.SDK_INT >= 26) !ValueAnimator.areAnimatorsEnabled()
        else Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
    private val selected = initial
    private var started = 0L
    private val phases = if (entry) entryPhases else initial?.phases
    private var closed = false
    private var lastPhase = -1
    private val tick = Runnable { updateTimer() }
    private val instruction = label("", 15, muted)
    private val phaseLabel = label("", 18, ink, bold = true).apply {
        accessibilityLiveRegion = ACCESSIBILITY_LIVE_REGION_POLITE
    }
    private val seconds = label("", 16, muted)
    private val ring = Ring(context)
    private val timerCard = column().apply {
        background = shape(surface, 26)
        setPadding(dp(14), dp(16), dp(14), dp(18))
        gravity = Gravity.CENTER_HORIZONTAL
        addView(FrameLayout(context).apply {
            addView(ring, LayoutParams(dp(124), dp(124), Gravity.CENTER))
            if (!entry) addView(seconds, LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT, Gravity.CENTER))
        }, LinearLayout.LayoutParams(dp(124), dp(124)))
        addView(phaseLabel, rowParams(top = 8))
    }
    private val proceed = button(entryPause?.proceedLabel ?: "Continue", primary = true) {
        if (it.isEnabled) finish(false)
    }
    private val skip = button("Skip exercise") { finish(false) }

    init {
        setBackgroundColor(surfaceColor)
        isClickable = true
        accessibilityPaneTitleCompat()
        val layout = column().apply { setPadding(dp(20), dp(12), dp(20), dp(12)) }
        layout.addView(label("Stoppdoom", 14, ink, bold = true), rowParams(top = 4))
        val content = column().apply {
            gravity = Gravity.CENTER
            setPadding(0, dp(16), 0, dp(20))
            addView(mascot(), LinearLayout.LayoutParams(dp(144), dp(96)))
            addView(label(pause.heading, 28, ink, bold = true).apply {
                if (Build.VERSION.SDK_INT >= 28) isAccessibilityHeading = true
            }, rowParams(top = 8))
            addView(label(pause.supporting, 16, muted), rowParams(top = 8))
            if (quota != null) {
                addView(quotaCard(quota), rowParams(top = 22))
            } else {
                if (entry) addView(entryCard(), rowParams(top = 20))
                if (selected != null) addView(instruction, rowParams(top = 14))
                if (!entry && phases != null) addView(timerCard, rowParams(top = 14))
                addView(label("“${mindfulnessQuotes.random()}”", 16, muted).apply {
                    typeface = Typeface.create(inter, Typeface.ITALIC)
                }, rowParams(top = 18))
            }
        }
        val actions = LinearLayout(context).apply {
            val leave = button(pause.leaveLabel, primary = quota != null) { finish(true) }
            val wide = resources.configuration.screenWidthDp >= 340 &&
                resources.configuration.fontScale <= 1.3f
            when {
                quota != null -> addView(leave, rowParams())
                wide -> {
                    addView(leave, LinearLayout.LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f))
                    addView(proceed, LinearLayout.LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f).apply {
                        marginStart = dp(8)
                    })
                }
                else -> {
                    orientation = LinearLayout.VERTICAL
                    addView(leave, rowParams())
                    addView(proceed, rowParams(top = 6))
                }
            }
        }
        layout.addView(content, LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT,
            LayoutParams.WRAP_CONTENT, 1f))
        if (entry) layout.addView(seconds, rowParams(top = 0).apply { bottomMargin = dp(8) })
        layout.addView(actions, rowParams())
        if (!entry && quota == null && phases != null) layout.addView(skip, rowParams(top = 6))
        addView(ScrollView(context).apply {
            isFillViewport = true
            addView(layout)
        }, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT, Gravity.CENTER))
        updateActivity()
    }

    private fun accessibilityPaneTitleCompat() {
        if (Build.VERSION.SDK_INT >= 28) accessibilityPaneTitle = if (quota == null) "Pause Point" else "Daily quota exhausted"
    }

    override fun onMeasure(widthMeasureSpec: Int, heightMeasureSpec: Int) {
        val available = (MeasureSpec.getSize(widthMeasureSpec) - paddingLeft - paddingRight).coerceAtLeast(0)
        getChildAt(0).layoutParams.width = min(dp(480), available)
        super.onMeasure(widthMeasureSpec, heightMeasureSpec)
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        restartTimer()
    }

    override fun onDetachedFromWindow() {
        removeCallbacks(tick)
        super.onDetachedFromWindow()
    }

    private fun updateActivity() {
        instruction.text = selected?.let { "${it.label}\n${it.instruction}" }.orEmpty()
        timerCard.visibility = if (phases == null) GONE else VISIBLE
        skip.visibility = if (phases == null) GONE else VISIBLE
        proceed.isEnabled = phases == null
    }

    private fun restartTimer() {
        removeCallbacks(tick)
        started = now()
        lastPhase = -1
        updateTimer()
    }

    private fun updateTimer() {
        val schedule = phases ?: return
        if (closed || !isAttachedToWindow) return
        val state = phaseProgress(schedule, now() - started)
        if (state == null) {
            proceed.isEnabled = true
            if (!entry) skip.visibility = INVISIBLE
            phaseLabel.text = if (entry) "Ready to choose" else "Exercise complete"
            seconds.text = if (entry) "Ready to choose" else ""
            ring.update(1f, 1f)
            return
        }
        if (state.phase != lastPhase) {
            lastPhase = state.phase
            phaseLabel.text = schedule[state.phase].title
        }
        val countdown = "${state.secondsLeft}s"
        if (seconds.text != countdown) seconds.text = countdown
        val moving = selected == MindfulActivity.BREATHING && !reduceMotion
        val scale = if (moving) when (state.phase) {
            0 -> 0.76f + 0.24f * state.fraction
            1 -> 1f
            else -> 1f - 0.24f * state.fraction
        } else 1f
        ring.update(state.fraction, scale)
        postDelayed(tick, if (moving) 33 else 125)
    }

    private fun finish(leave: Boolean) {
        if (closed) return
        closed = true
        removeCallbacks(tick)
        action(leave)
    }

    private fun mascot() = ImageView(context).apply {
        scaleType = ImageView.ScaleType.FIT_CENTER
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        colorFilter = ColorMatrixColorFilter(ColorMatrix().apply { setSaturation(0f) })
        runCatching {
            context.assets.open("flutter_assets/assets/mascot/${mood.paletteKey}.png").use(BitmapFactory::decodeStream)
        }.getOrNull()?.let(::setImageBitmap)
    }

    private fun entryCard() = card().apply {
        val prompts = listOf("∞" to "It can wait", "◎" to "Are you on a goal?", "▂▅▇" to "It often leads to more")
        if (resources.configuration.fontScale > 1.3f || resources.configuration.screenWidthDp < 340) {
            prompts.forEach { (_, text) -> addView(label(text, 13, ink), rowParams(top = 2)) }
        } else {
            addView(LinearLayout(context).apply {
                gravity = Gravity.CENTER
                prompts.forEachIndexed { index, (symbol, text) ->
                    if (index > 0) addView(View(context).apply { setBackgroundColor(edge) },
                        LinearLayout.LayoutParams(dp(1), dp(44)))
                    addView(column().apply {
                        setPadding(dp(4), 0, dp(4), 0)
                        addView(label(symbol, 20, ink).apply {
                            importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
                        })
                        addView(label(text, 12, muted), rowParams(top = 2))
                    }, LinearLayout.LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f))
                }
            }, rowParams())
        }
    }

    private fun quotaCard(quota: MindfulPause.Quota) = card().apply {
        addView(LinearLayout(context).apply {
            gravity = Gravity.CENTER
            val icon = runCatching { context.packageManager.getApplicationIcon(quota.packageId) }.getOrNull()
            if (icon != null) {
                addView(ImageView(context).apply {
                    setImageDrawable(icon)
                    colorFilter = ColorMatrixColorFilter(ColorMatrix().apply { setSaturation(0f) })
                    importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
                }, LinearLayout.LayoutParams(dp(24), dp(24)).apply { marginEnd = dp(8) })
            }
            addView(label(quota.app, 15, ink, bold = true),
                LinearLayout.LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT))
        }, rowParams())
        addView(label("${quota.usedLabel} / ${quota.limitLabel}", 26, ink, bold = true), rowParams(top = 10))
        addView(label(quota.usageLabel, 14, muted), rowParams(top = 3))
        addView(View(context).apply {
            background = shape(palette.progress, 12)
            importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        }, LinearLayout.LayoutParams(LayoutParams.MATCH_PARENT, dp(10)).apply { topMargin = dp(12) })
        addView(LinearLayout(context).apply {
            gravity = Gravity.CENTER
            addView(quotaDetail("Daily limit", quota.limitLabel),
                LinearLayout.LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f))
            addView(quotaDetail("Resets at", "Midnight"),
                LinearLayout.LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f))
        }, rowParams(top = 14))
    }

    private fun quotaDetail(title: String, value: String) = column().apply {
        addView(label(title, 13, muted))
        addView(label(value, 15, ink, bold = true), rowParams(top = 2))
    }

    private fun card() = column().apply {
        background = shape(surface, 20)
        setPadding(dp(16), dp(14), dp(16), dp(14))
    }

    private fun column() = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }

    private fun rowParams(top: Int = 0) = LinearLayout.LayoutParams(
        LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT
    ).apply { topMargin = dp(top) }

    private fun label(value: String, size: Int, color: Int, bold: Boolean = false) = TextView(context).apply {
        text = value
        textSize = size.toFloat()
        setTextColor(color)
        typeface = if (bold) Typeface.create(inter, Typeface.BOLD) else inter
        gravity = Gravity.CENTER
    }

    private fun button(value: String, primary: Boolean = false, click: (Button) -> Unit) = Button(context).apply {
        text = value
        textSize = 14f
        minHeight = dp(48)
        minWidth = 0
        isAllCaps = false
        typeface = Typeface.create(inter, Typeface.BOLD)
        stateListAnimator = null
        setPadding(dp(12), dp(9), dp(12), dp(9))
        style(this, primary)
        setOnClickListener { click(this) }
    }

    private fun style(button: Button, primary: Boolean) {
        val foreground = if (primary) MascotAccents.paper(dark) else ink
        button.setTextColor(ColorStateList(
            arrayOf(intArrayOf(-android.R.attr.state_enabled), intArrayOf()),
            intArrayOf(muted, foreground)
        ))
        val fill = if (primary) ink else surface
        val drawable = android.graphics.drawable.StateListDrawable().apply {
            addState(intArrayOf(-android.R.attr.state_enabled), shape(surface, 40))
            addState(intArrayOf(), shape(fill, 40))
        }
        button.background = RippleDrawable(
            ColorStateList.valueOf(if (primary != dark) 0x38ffffff else 0x26000000),
            drawable, shape(ink, 40)
        )
    }

    private fun shape(color: Int, radius: Int) = GradientDrawable().apply {
        setColor(color)
        cornerRadius = dp(radius).toFloat()
    }

    private fun dp(value: Int) = (value * resources.displayMetrics.density).roundToInt()

    private inner class Ring(context: Context) : View(context) {
        private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            strokeWidth = dp(4).toFloat()
            strokeCap = Paint.Cap.ROUND
        }
        private var progress = 0f
        private var scale = 1f

        fun update(fraction: Float, pulse: Float) {
            progress = fraction
            scale = pulse
            invalidate()
        }

        override fun onDraw(canvas: Canvas) {
            val radius = (min(width, height) / 2f - dp(5)) * scale
            val x = width / 2f
            val y = height / 2f
            paint.color = palette.track
            canvas.drawCircle(x, y, radius, paint)
            paint.color = palette.progress
            canvas.drawArc(x - radius, y - radius, x + radius, y + radius, -90f, 360f * progress, false, paint)
        }
    }
}
