package com.stoppdoom.stoppdoom.overlay

import kotlin.math.abs
import kotlin.math.roundToInt

internal data class Box(val x: Int, val y: Int, val width: Int, val height: Int) {
    val right get() = x + width
    val bottom get() = y + height
    val centerX get() = x + width / 2
    val centerY get() = y + height / 2
}

internal data class IslandPlacement(val compact: Box, val expanded: Box, val wraps: Boolean, val cutoutGap: Int, val compactVisualHeight: Int, val expandedContentTop: Int)

internal fun placeIsland(
    display: Box,
    safe: Box,
    topCutout: Box?,
    portrait: Boolean,
    density: Float,
    fontScale: Float,
    compactTextWidth: Int
): IslandPlacement? {
    fun dp(value: Int) = (value * density).roundToInt()
    val edge = dp(8)
    val available = safe.width - edge * 2
    if (available < dp(128) || safe.height < dp(180)) return null
    val cutout = topCutout?.takeIf {
        portrait && fontScale <= 1.3f && it.y < safe.y && it.bottom <= safe.y &&
            abs(it.centerX - display.centerX) <= dp(8) &&
            it.width in dp(8)..dp(56) && it.height <= dp(58) && safe.y - it.bottom <= dp(24)
    }
    val cameraCenter = cutout?.centerX ?: display.centerX
    val gap = cutout?.let { it.width + dp(14) } ?: 0
    val wrapWidth = maxOf(dp(148), gap + 2 * maxOf(dp(29), compactTextWidth + dp(10)))
    val centeredSpace = 2 * minOf(cameraCenter - safe.x - edge, safe.right - edge - cameraCenter)
    val wraps = cutout != null && wrapWidth <= centeredSpace
    val compactWidth = (if (wraps) wrapWidth else maxOf(dp(100), dp(46) + compactTextWidth))
        .coerceAtMost(available)
    val expandedWidth = minOf(if (wraps) centeredSpace else available, maxOf(compactWidth, dp(292)))
    val center = if (wraps) cameraCenter else safe.centerX
    val visualHeight = dp(36)
    // Reserve a touch area below the status bar separately from the visible pill.
    val top = if (wraps) maxOf(display.y, cutout!!.centerY - visualHeight / 2) else safe.y + edge
    val compactHeight = if (wraps) maxOf(dp(48), safe.y + dp(24) - top) else dp(48)
    val contentTop = if (wraps) safe.y - top + dp(8) else dp(12)
    val extraTextSpace = (dp(88) * (fontScale.coerceIn(1f, 2f) - 1f)).roundToInt()
    val expandedHeight = minOf(safe.bottom - edge - top,
        maxOf(compactHeight, contentTop + dp(160) + extraTextSpace))
    return IslandPlacement(
        Box(center - compactWidth / 2, top, compactWidth, compactHeight),
        Box(center - expandedWidth / 2, top, expandedWidth, expandedHeight),
        wraps,
        if (wraps) gap else 0,
        visualHeight,
        contentTop
    )
}
