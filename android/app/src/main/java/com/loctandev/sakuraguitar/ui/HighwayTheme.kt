package com.loctandev.sakuraguitar.ui

import android.content.Context
import androidx.compose.ui.graphics.Color

enum class HighwayTheme(val sky: List<Color>, val ink: Color = GuitarTheme.ink) {
    MEADOW(listOf(GuitarTheme.meadowTop, GuitarTheme.meadowMid, GuitarTheme.meadowBottom)),
    SAKURA(listOf(Color(0xFFF3BACA), Color(0xFFF9D8DF), Color(0xFFFFEDE6))),
    NIGHT(listOf(Color(0xFF12223D), Color(0xFF213A5F), Color(0xFF395679)), Color.White);

    val title: String get() = when (this) {
        MEADOW -> localized("Đồng cỏ", "Meadow")
        SAKURA -> localized("Hoa anh đào", "Cherry blossom")
        NIGHT -> localized("Đêm xanh", "Midnight")
    }

    fun save(context: Context) {
        preferences(context).edit().putString(KEY, name).apply()
    }

    companion object {
        private const val KEY = "playAlong.highwayTheme"
        private fun preferences(context: Context) =
            context.getSharedPreferences("sakura_guitar_ui_prefs", Context.MODE_PRIVATE)

        fun load(context: Context): HighwayTheme {
            val key = preferences(context).getString(KEY, null)
            return entries.firstOrNull { it.name == key } ?: MEADOW
        }
    }
}
