package com.stoppdoom.stoppdoom.widget

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PathMeasure
import com.stoppdoom.stoppdoom.MascotAccent
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

internal fun drawWidgetRing(
    canvas: Canvas,
    paint: Paint,
    centerX: Float,
    centerY: Float,
    radius: Float,
    fraction: Double,
    palette: MascotAccent,
) {
    val ring = Path()
    for (step in 0..480) {
        val angle = 2 * PI * step / 480
        val r = radius + 4.3 * cos(10 * angle)
        val x = centerX + (r * sin(angle)).toFloat()
        val y = centerY - (r * cos(angle)).toFloat()
        if (step == 0) ring.moveTo(x, y) else ring.lineTo(x, y)
    }
    ring.close()
    paint.style = Paint.Style.STROKE
    paint.strokeJoin = Paint.Join.ROUND
    paint.strokeCap = Paint.Cap.ROUND
    paint.strokeWidth = 18f
    paint.color = palette.track
    canvas.drawPath(ring, paint)
    paint.color = palette.progress
    if (fraction >= 1) {
        canvas.drawPath(ring, paint)
    } else if (fraction > 0) {
        val measure = PathMeasure(ring, true)
        val progress = Path()
        measure.getSegment(0f, (measure.length * fraction).toFloat(), progress, true)
        canvas.drawPath(progress, paint)
    }
    paint.style = Paint.Style.FILL
}
