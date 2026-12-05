package com.stoppdoom.stoppdoom.overlay

import android.accessibilityservice.AccessibilityService
import android.animation.ValueAnimator
import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Insets
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Build
import android.util.DisplayMetrics
import android.util.Log
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowInsets
import android.view.WindowManager
import android.animation.TimeInterpolator
import android.widget.Button
import com.stoppdoom.stoppdoom.MascotAccents
import com.stoppdoom.stoppdoom.R
import com.stoppdoom.stoppdoom.data.IslandStats
import com.stoppdoom.stoppdoom.data.MascotMood
import kotlin.math.roundToInt

internal class DoomIsland(
    private val service: AccessibilityService,
    private val canExpand: () -> Boolean
) {
    private val wm = service.getSystemService(WindowManager::class.java)
    private val debug = service.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
    private var view: IslandView? = null
    private var params: WindowManager.LayoutParams? = null
    private var placement: IslandPlacement? = null
    private var animation: ValueAnimator? = null
    private var fraction = 0f
    private var expanded = false

    private var attachedId: Int? = null
    private var lastInsetsTrace: List<Int>? = null
    val windowId: Int?
        get() = attachedId ?: view?.createAccessibilityNodeInfo()?.windowId?.takeIf { it >= 0 }
            ?.also { attachedId = it }

    fun show(stats: IslandStats, appearance: String) {
        val island = view ?: IslandView(service).apply {
            setOnClickListener { toggle() }
            onOutside = { if (expanded) expand(false) }
        }
        val next = placement(island.compactTextWidth(stats))
        if (next == null) return hide()
        island.bind(stats, next, MascotAccents.isDark(service, appearance))
        if (view == null) {
            val attributes = WindowManager.LayoutParams(
                next.compact.width, next.compact.height,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY, flags(),
                PixelFormat.TRANSLUCENT
            ).apply {
                gravity = Gravity.TOP or Gravity.LEFT
                x = next.compact.x
                y = next.compact.y
                if (Build.VERSION.SDK_INT >= 30) {
                    setFitInsetsTypes(0)
                    layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS
                }
            }
            try {
                attributes.setTitle("Stoppdoom Island")
                wm.addView(island, attributes)
            } catch (_: WindowManager.BadTokenException) {
                return
            } catch (_: WindowManager.InvalidDisplayException) {
                return
            }
            view = island
            params = attributes
            if (debug) Log.d("StoppdoomIsland", "1 ${if (next.wraps) 1 else 0} ${attributes.x} ${attributes.y} ${attributes.width} ${attributes.height}")
        }
        if (placement != next) {
            placement = next
            layout()
        }
    }

    private fun toggle() {
        if (expanded) expand(false)
        else if (canExpand()) expand(true)
    }

    private fun expand(value: Boolean) {
        val island = view ?: return
        expanded = value
        island.setExpanded(value)
        animation?.cancel()
        val end = if (value) 1f else 0f
        if (debug) Log.d("StoppdoomIsland", "2 ${if (value) 1 else 0}")
        if (Build.VERSION.SDK_INT >= 26 && !ValueAnimator.areAnimatorsEnabled()) {
            fraction = end
            layout()
            return
        }
        animation = ValueAnimator.ofFloat(fraction, end).apply {
            duration = 300
            interpolator = TimeInterpolator { input ->
                val damping = .85
                val frequency = 12.0
                val dampedFrequency = frequency * kotlin.math.sqrt(1 - damping * damping)
                val envelope = kotlin.math.exp(-damping * frequency * input)
                val response = 1 - envelope * (
                    kotlin.math.cos(dampedFrequency * input) +
                        damping / kotlin.math.sqrt(1 - damping * damping) *
                        kotlin.math.sin(dampedFrequency * input)
                    )
                response.toFloat()
            }
            addUpdateListener {
                fraction = it.animatedValue as Float
                layout()
            }
            start()
        }
    }

    private fun layout() {
        val island = view ?: return
        val attributes = params ?: return
        val (compact, expandedBox) = placement ?: return
        fun interpolate(first: Int, last: Int) = (first + (last - first) * fraction).roundToInt()
        val x = interpolate(compact.x, expandedBox.x)
        val width = interpolate(compact.width, expandedBox.width)
        val height = interpolate(compact.height, expandedBox.height)
        val flags = flags()
        island.fraction = fraction
        if (attributes.x == x && attributes.y == compact.y && attributes.width == width &&
            attributes.height == height && attributes.flags == flags) return
        attributes.x = x
        attributes.y = compact.y
        attributes.width = width
        attributes.height = height
        attributes.flags = flags
        try {
            wm.updateViewLayout(island, attributes)
        } catch (_: IllegalArgumentException) {
            hide()
        } catch (_: WindowManager.BadTokenException) {
            hide()
        }
    }

    fun hide() {
        animation?.cancel()
        animation = null
        val island = view
        view = null
        attachedId = null
        params = null
        placement = null
        fraction = 0f
        expanded = false
        if (island != null) {
            try {
                wm.removeViewImmediate(island)
            } catch (_: IllegalArgumentException) {
                // Android can detach service windows before disconnect is delivered.
            }
            if (debug) Log.d("StoppdoomIsland", "0")
        }
    }

    private fun flags() = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
        WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
        if (expanded || fraction > 0f) WindowManager.LayoutParams.FLAG_WATCH_OUTSIDE_TOUCH else 0

    private fun placement(textWidth: Int): IslandPlacement? {
        val config = service.resources.configuration
        val density = service.resources.displayMetrics.density
        val portrait = config.orientation == Configuration.ORIENTATION_PORTRAIT
        if (Build.VERSION.SDK_INT >= 30) {
            val metrics = wm.maximumWindowMetrics
            val bounds = metrics.bounds
            val full = Box(bounds.left, bounds.top, bounds.width(), bounds.height())
            val windowInsets = metrics.windowInsets
            val insets = Insets.max(
                windowInsets.getInsetsIgnoringVisibility(WindowInsets.Type.systemBars() or WindowInsets.Type.displayCutout()),
                windowInsets.getInsets(WindowInsets.Type.systemGestures())
            )
            val safe = Box(full.x + insets.left, full.y + insets.top,
                full.width - insets.left - insets.right, full.height - insets.top - insets.bottom)
            val cutout = windowInsets.displayCutout?.boundingRects?.singleOrNull()?.let {
                Box(full.x + it.left, full.y + it.top, it.width(), it.height())
            }
            if (debug) {
                val geometry = listOf(safe.y, cutout?.x ?: -1, cutout?.y ?: -1,
                    cutout?.width ?: -1, cutout?.height ?: -1, (config.fontScale * 100).roundToInt())
                if (lastInsetsTrace != geometry) {
                    lastInsetsTrace = geometry
                    Log.d("StoppdoomIsland", "3 ${geometry.joinToString(" ")}")
                }
            }
            return placeIsland(full, safe, cutout, portrait, density, config.fontScale, textWidth)
        }
        @Suppress("DEPRECATION")
        val full = DisplayMetrics().also { wm.defaultDisplay.getRealMetrics(it) }
        val display = Box(0, 0, full.widthPixels, full.heightPixels)
        // Legacy metrics don't provide reliable inset geometry before a window is attached.
        val padding = (64 * density).roundToInt()
        val safe = Box(padding, padding, display.width - 2 * padding, display.height - 2 * padding)
        return placeIsland(display, safe, null, portrait, density, config.fontScale, textWidth)
    }
}

internal class IslandView(context: Context) : View(context) {
    private var dark = true
    private val ink get() = MascotAccents.ink(dark)
    private val muted get() = colors.secondaryText
    private var colors = MascotAccents.neutral(dark)
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val rect = RectF()
    private val panel = Path()
    private val mascotBounds = Rect()
    private val outline = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
    }
    private val density = resources.displayMetrics.density
    private val font = runCatching {
        Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/Inter.ttf")
    }.getOrDefault(Typeface.DEFAULT)
    private val bold = Typeface.create(font, Typeface.BOLD)
    private var paletteAnimation: ValueAnimator? = null
    private var stats: IslandStats? = null
    private var placement: IslandPlacement? = null
    private var mascot: Bitmap? = null
    private var expanded = false
    var onOutside: (() -> Unit)? = null
    var fraction = 0f
        set(value) {
            if (field != value) {
                field = value
                invalidate()
            }
        }

    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_YES
        isFocusable = true
    }

    fun compactTextWidth(value: IslandStats): Int {
        paint.typeface = bold
        paint.textSize = sp(16f)
        return kotlin.math.ceil(paint.measureText(value.watched.toString())).toInt()
    }

    fun bind(value: IslandStats, bounds: IslandPlacement, dark: Boolean) {
        val moodChanged = stats?.mood != value.mood
        val brightnessChanged = this.dark != dark
        if (moodChanged || brightnessChanged) {
            this.dark = dark
            val target = MascotAccents.colors(context, value.mood, dark)
            paletteAnimation?.cancel()
            val reducedMotion = Build.VERSION.SDK_INT >= 26 && !ValueAnimator.areAnimatorsEnabled()
            if (isAttachedToWindow && !brightnessChanged && !reducedMotion && colors != target) {
                val from = colors
                paletteAnimation = ValueAnimator.ofFloat(0f, 1f).apply {
                    duration = 250
                    addUpdateListener {
                        colors = from.blendTo(target, it.animatedValue as Float)
                        invalidate()
                    }
                    start()
                }
            } else {
                colors = target
            }
        }
        if (moodChanged) {
            val image = when (value.mood) {
                MascotMood.HAPPY -> R.drawable.island_happy
                MascotMood.TIRED -> R.drawable.island_tired
                MascotMood.EXHAUSTED -> R.drawable.island_exhausted
                MascotMood.DEAD -> R.drawable.island_dead
            }
            mascot = BitmapFactory.decodeResource(resources, image).also { bitmap ->
                mascotBounds.setEmpty()
                if (bitmap != null) {
                    val row = IntArray(bitmap.width)
                    for (y in 0 until bitmap.height) {
                        bitmap.getPixels(row, 0, row.size, 0, y, row.size, 1)
                        val first = row.indexOfFirst { it ushr 24 != 0 }
                        if (first >= 0) {
                            val last = row.indexOfLast { it ushr 24 != 0 }
                            mascotBounds.union(first, y, last + 1, y + 1)
                        }
                    }
                }
            }
        }
        if (stats == value && placement == bounds && !brightnessChanged) return
        stats = value
        placement = bounds
        describe()
        invalidate()
    }

    fun setExpanded(value: Boolean) {
        expanded = value
        describe()
    }

    override fun onDetachedFromWindow() {
        paletteAnimation?.cancel()
        paletteAnimation = null
        super.onDetachedFromWindow()
    }

    private fun describe() {
        val data = stats ?: return
        val label = if (data.platform == "REELS") "Reels" else "Shorts"
        val watched = "${data.watched} $label watched today"
        val description = if (expanded) {
            "$watched. ${data.remaining} left. Daily limit ${data.budget}. Session ${duration(data.sessionMs)}. Collapse Doom Island."
        } else "$watched. Expand Doom Island."
        if (contentDescription != description) contentDescription = description
    }

    override fun getAccessibilityClassName(): CharSequence = Button::class.java.name

    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (event.actionMasked == MotionEvent.ACTION_OUTSIDE) {
            onOutside?.invoke()
            return false
        }
        return super.onTouchEvent(event)
    }

    override fun onDraw(canvas: Canvas) {
        val data = stats ?: return
        val frame = placement ?: return
        paint.color = colors.cardSurface
        // Draw the pill separately from the lower touch area reserved for wrapped placement.
        val compactHeight = frame.compactVisualHeight.toFloat()
        val panelHeight = (compactHeight + (frame.expanded.height - compactHeight) * fraction)
            .coerceAtMost(height.toFloat())
        val radius = compactHeight / 2f * (1f - fraction) + dp(28f) * fraction
        panel.rewind()
        panel.addRoundRect(0f, 0f, width.toFloat(), panelHeight, radius, radius, Path.Direction.CW)
        canvas.drawPath(panel, paint)

        outline.strokeWidth = dp(.75f)
        outline.color = colors.divider
        val border = outline.strokeWidth / 2f
        canvas.drawRoundRect(border, border, width - border, panelHeight - border,
            radius - border, radius - border, outline)
        canvas.save()
        canvas.clipPath(panel)
        if (fraction < .55f) {
            val alpha = (255 * (1f - fraction / .55f)).roundToInt()
            val centerY = compactHeight / 2f
            val gap = frame.cutoutGap.toFloat()
            val centerX = width / 2f
            val iconX = if (frame.wraps) (centerX - gap / 2) / 2 else dp(10f) + dp(14f)
            val textX = if (frame.wraps) centerX + gap / 2 + (centerX - gap / 2) / 2
                else (dp(42f) + width) / 2
            val iconSize = dp(25f)
            bitmap(canvas, iconX - iconSize / 2, centerY - iconSize / 2, iconSize, alpha)
            text(canvas, data.watched.toString(), textX, centerY, 16f, ink, true,
                if (frame.wraps) centerX - gap / 2 - dp(4f) else width - dp(46f), alpha, centered = true)
        }
        if (fraction > .35f) {
            val alpha = (255 * ((fraction - .35f) / .65f)).roundToInt()
            canvas.translate((width - frame.expanded.width) / 2f, 0f)
            drawExpanded(canvas, data, frame, alpha)
        }
        canvas.restore()
    }

    private fun drawExpanded(canvas: Canvas, data: IslandStats, frame: IslandPlacement, alpha: Int) {
        val panelWidth = frame.expanded.width.toFloat()
        val side = dp(18f)
        val right = panelWidth - side
        val top = frame.expandedContentTop.toFloat()
        val contentHeight = frame.expanded.height - top
        val fontScale = resources.configuration.fontScale.coerceIn(1f, 2f)
        val textScale = (contentHeight / dp(160f + 88f * (fontScale - 1f))).coerceAtMost(1f)
        val split = panelWidth * .34f
        val metrics = split + dp(14f)
        val metricWidth = right - metrics
        val sectionTop = top + contentHeight * .16f
        val footer = top + contentHeight * .73f
        val footerY = (footer + frame.expanded.height) / 2f

        paint.color = colors.divider
        paint.alpha = alpha
        val center = panelWidth / 2f
        canvas.drawRoundRect(center - dp(21f), top, center + dp(21f), top + dp(6f), dp(3f), dp(3f), paint)
        paint.strokeWidth = dp(1f)
        canvas.drawLine(split, sectionTop, split, top + contentHeight * .65f, paint)
        canvas.drawLine(side, footer, right, footer, paint)

        val mascotSize = minOf(dp(58f), split - side - dp(8f), contentHeight * .37f)
        bitmap(canvas, (side + split - mascotSize) / 2f,
            top + contentHeight * .40f - mascotSize / 2f, mascotSize, alpha)

        text(canvas, "TODAY’S SCROLLS", metrics, sectionTop + sp(9f * textScale), 10f * textScale, muted,
            true, metricWidth, alpha)
        pairedText(canvas, data.watched.toString(), " / ${data.budget}", metrics,
            top + contentHeight * .42f, 25f * textScale, 16f * textScale, metricWidth, alpha)
        val barCenter = top + contentHeight * .52f
        val barRadius = dp(3.5f)
        paint.color = colors.track
        paint.alpha = alpha
        canvas.drawRoundRect(metrics, barCenter - barRadius, right, barCenter + barRadius,
            barRadius, barRadius, paint)
        if (data.progress > 0) {
            paint.color = colors.progress
            paint.alpha = alpha
            canvas.drawRoundRect(metrics, barCenter - barRadius, metrics + metricWidth * data.progress,
                barCenter + barRadius, barRadius, barRadius, paint)
        }
        val remaining = if (data.remaining == 1L) "1 scroll remaining" else "${data.remaining} scrolls remaining"
        text(canvas, remaining, metrics, top + contentHeight * .63f, 12f * textScale,
            colors.progress, false, metricWidth, alpha)

        val icon = side + dp(8f)
        val radius = dp(7f)
        paint.color = ink
        paint.alpha = alpha
        paint.strokeWidth = dp(1.4f)
        paint.strokeCap = Paint.Cap.ROUND
        paint.style = Paint.Style.STROKE
        canvas.drawCircle(icon, footerY, radius, paint)
        canvas.drawLine(icon, footerY - dp(3f), icon, footerY, paint)
        canvas.drawLine(icon, footerY, icon + dp(2.5f), footerY + dp(1.5f), paint)
        val chevron = right - dp(8f)
        canvas.drawLine(chevron - dp(4f), footerY + dp(2f), chevron, footerY - dp(2f), paint)
        canvas.drawLine(chevron, footerY - dp(2f), chevron + dp(4f), footerY + dp(2f), paint)
        paint.style = Paint.Style.FILL
        paint.strokeCap = Paint.Cap.BUTT
        val sessionX = side + dp(28f)
        pairedText(canvas, duration(data.sessionMs, compact = false), " this session", sessionX,
            footerY + sp(4f * textScale), 14f * textScale, 12f * textScale,
            chevron - dp(13f) - sessionX, alpha)
    }

    private fun pairedText(canvas: Canvas, first: String, second: String, x: Float, baseline: Float,
                           firstSize: Float, secondSize: Float, space: Float, alpha: Int) {
        paint.typeface = bold
        paint.textSize = sp(firstSize)
        val firstWidth = paint.measureText(first)
        paint.typeface = font
        paint.textSize = sp(secondSize)
        val scale = (space / (firstWidth + paint.measureText(second))).coerceIn(0f, 1f)
        text(canvas, first, x, baseline, firstSize * scale, ink, true, space, alpha)
        val offset = firstWidth * scale
        text(canvas, second, x + offset, baseline, secondSize * scale, muted, false, space - offset, alpha)
    }

    private fun bitmap(canvas: Canvas, x: Float, y: Float, size: Float, alpha: Int) {
        val image = mascot ?: return
        if (mascotBounds.isEmpty) return
        val scale = size / maxOf(mascotBounds.width(), mascotBounds.height())
        val horizontalInset = (size - mascotBounds.width() * scale) / 2
        val verticalInset = (size - mascotBounds.height() * scale) / 2
        paint.alpha = alpha
        rect.set(x + horizontalInset, y + verticalInset, x + size - horizontalInset, y + size - verticalInset)
        canvas.drawBitmap(image, mascotBounds, rect, paint)
    }

    private fun text(canvas: Canvas, value: String, x: Float, y: Float, size: Float,
                     color: Int, strong: Boolean, space: Float, alpha: Int, centered: Boolean = false) {
        if (space <= 0f) return
        paint.color = color
        paint.alpha = alpha
        paint.typeface = if (strong) bold else font
        paint.textSize = sp(size)
        paint.textAlign = if (centered) Paint.Align.CENTER else Paint.Align.LEFT
        val measured = paint.measureText(value)
        if (measured > space) paint.textSize *= space / measured
        val baseline = if (centered) y - (paint.ascent() + paint.descent()) / 2 else y
        canvas.drawText(value, x, baseline, paint)
    }

    private fun duration(ms: Long, compact: Boolean = true): String {
        val seconds = ms / 1000
        val minutes = seconds / 60
        if (!compact) return when {
            seconds < 60 -> "$seconds sec"
            minutes < 60 -> "$minutes min"
            minutes % 60 == 0L -> "${minutes / 60} hr"
            else -> "${minutes / 60} hr ${minutes % 60} min"
        }
        return when {
            seconds < 60 -> "${seconds}s"
            minutes < 60 -> "${minutes}m"
            else -> "${minutes / 60}h ${minutes % 60}m"
        }
    }

    private fun sp(value: Float) = dp(value * resources.configuration.fontScale.coerceAtMost(2f))
    private fun dp(value: Float) = value * density
}
