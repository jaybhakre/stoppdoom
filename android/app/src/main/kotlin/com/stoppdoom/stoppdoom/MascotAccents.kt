package com.stoppdoom.stoppdoom

import android.animation.ArgbEvaluator
import android.content.Context
import android.content.res.Configuration
import android.graphics.Color
import com.stoppdoom.stoppdoom.data.MascotMood
import org.json.JSONObject

internal data class MascotAccent(
    val background: Int,
    val cardSurface: Int,
    val secondaryText: Int,
    val divider: Int,
    val progress: Int,
    val track: Int
) {
    fun blendTo(target: MascotAccent, fraction: Float): MascotAccent {
        fun blend(from: Int, to: Int) = argb.evaluate(fraction, from, to) as Int
        return MascotAccent(
            blend(background, target.background),
            blend(cardSurface, target.cardSurface),
            blend(secondaryText, target.secondaryText),
            blend(divider, target.divider),
            blend(progress, target.progress),
            blend(track, target.track)
        )
    }

    private companion object {
        val argb = ArgbEvaluator()
    }
}

internal object MascotAccents {
    private var palette: JSONObject? = null

    fun isDark(context: Context, appearance: String): Boolean = when (appearance) {
        "dark" -> true
        "light" -> false
        else -> context.resources.configuration.uiMode and
            Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
    }

    fun ink(dark: Boolean): Int = if (dark) 0xfff5f5f5.toInt() else 0xff171717.toInt()
    fun paper(dark: Boolean): Int = if (dark) 0xff101010.toInt() else 0xfffafafa.toInt()

    fun neutral(dark: Boolean) = MascotAccent(
        background = paper(dark),
        cardSurface = if (dark) 0xff222222.toInt() else 0xffeeeeee.toInt(),
        secondaryText = if (dark) 0xffb8b8b8.toInt() else 0xff555555.toInt(),
        divider = if (dark) 0xff525252.toInt() else 0xffb2b2b2.toInt(),
        progress = ink(dark),
        track = if (dark) 0xff6d6d6d.toInt() else 0xff858585.toInt()
    )

    fun colors(context: Context, mood: MascotMood?, dark: Boolean): MascotAccent = runCatching {
        val entries = palette ?: context.assets.open("flutter_assets/assets/mascot_accents.json")
            .bufferedReader().use { JSONObject(it.readText()) }.also { palette = it }
        val roles = entries.getJSONObject((mood ?: MascotMood.HAPPY).paletteKey)
            .getJSONObject(if (dark) "dark" else "light")
        fun color(name: String) = Color.parseColor(roles.getString(name))
        MascotAccent(
            color("background"),
            color("cardSurface"),
            color("secondaryText"),
            color("divider"),
            color("progress"),
            color("track")
        )
    }.getOrElse { neutral(dark) }
}
