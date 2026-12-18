package com.loctandev.sakuraguitar.core.audio

import com.loctandev.sakuraguitar.ui.localized
import com.loctandev.sakuraguitar.core.model.GuitarInstrument
import com.loctandev.sakuraguitar.core.model.Pitch
import kotlin.math.abs

typealias Tuning = GuitarTuning

enum class GuitarTuning(
    val title: String,
    val pitches: List<Int>
) {
    STANDARD(localized("Chuẩn", "Standard"), listOf(40, 45, 50, 55, 59, 64)),
    DROP_D("Drop D", listOf(38, 45, 50, 55, 59, 64)),
    HALF_STEP_DOWN(localized("Hạ nửa cung", "Half step down"), listOf(39, 44, 49, 54, 58, 63)),
    OPEN_G("Open G", listOf(38, 43, 50, 55, 59, 62)),
    OPEN_D("Open D", listOf(38, 45, 50, 54, 57, 62)),
    DADGAD("DADGAD", listOf(38, 45, 50, 55, 57, 62)),
    DROP_DG("Drop D·G", listOf(38, 43, 50, 55, 59, 64));

    val noteLetters: String
        get() = pitches.joinToString(" ") { Pitch.letter(it) }

    fun midiForString(string: Int): Int {
        val idx = (6 - string).coerceIn(0, 5)
        return pitches[idx]
    }

    fun midi(string: Int): Int = midiForString(string)

    fun nearestString(frequency: Double, reference: Int = 440): Int? {
        if (frequency <= 0.0 || !frequency.isFinite()) return null
        val best = (1..6).minByOrNull { s ->
            abs(Pitch.cents(frequency, from = Pitch.frequency(midiForString(s), reference)))
        } ?: return null
        val centsOff = abs(Pitch.cents(frequency, from = Pitch.frequency(midiForString(best), reference)))
        return if (centsOff <= MAX_AUTO_DETECT_CENTS) best else null
    }

    companion object {
        private const val MAX_AUTO_DETECT_CENTS = 400.0
        fun tuningsForInstrument(instrument: GuitarInstrument): List<GuitarInstrumentTuning> =
            forInstrument(instrument).map { GuitarInstrumentTuning(it, it.title, it.noteLetters) }

        fun forInstrument(instrument: GuitarInstrument): List<GuitarTuning> {
            return when (instrument) {
                GuitarInstrument.CLASSICAL -> listOf(STANDARD, DROP_D, DROP_DG, HALF_STEP_DOWN)
                GuitarInstrument.ACOUSTIC -> listOf(STANDARD, DROP_D, HALF_STEP_DOWN, OPEN_G, OPEN_D, DADGAD)
            }
        }
    }
}

data class GuitarInstrumentTuning(
    val tuning: GuitarTuning,
    val title: String,
    val noteLetters: String
)
