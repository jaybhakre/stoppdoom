package com.stoppdoom.stoppdoom.data

internal data class IslandStats(
    val platform: String,
    val watched: Long,
    val budget: Int,
    val sessionMs: Long
) {
    val remaining: Long get() = (budget - watched).coerceAtLeast(0)
    val progress: Float get() = (watched.toDouble() / budget).coerceIn(0.0, 1.0).toFloat()
    val mood: MascotMood get() = MascotMood.forUsage(watched, budget.toLong())
}

internal enum class MascotMood(val paletteKey: String) {
    HAPPY("healthy"), TIRED("tired"), EXHAUSTED("exhausted"), DEAD("wilted");

    companion object {
        fun forUsage(watched: Long, budget: Long): MascotMood = when {
            watched >= budget -> DEAD
            watched * 10 >= budget * 7L -> EXHAUSTED
            watched * 2 >= budget -> TIRED
            else -> HAPPY
        }
    }
}
