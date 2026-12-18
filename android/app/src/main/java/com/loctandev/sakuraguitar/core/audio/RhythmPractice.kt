package com.loctandev.sakuraguitar.core.audio

import com.loctandev.sakuraguitar.core.model.GuitarInstrument
import kotlin.math.exp
import kotlin.math.roundToInt

/** One bar, except Spider Walk which traverses the six strings over six bars. */
enum class PracticePattern(val title: String, val meter: String, val steps: String) {
    SURF("Slow Surf", "6/8", "D..DU."),
    BOLERO("Bolero", "4/4", "D.UDX.U."),
    WALTZ("Waltz", "3/4", "D.D.D."),
    DISCO("Disco", "4/4", "D.XUD.XU"),
    FOX("Fox", "4/4", "D.UDD.U."),
    BALLAD("Ballad", "4/4", "D.DU.UDU"),
    SPIDER("Spider Walk", "4/4", "1234".repeat(6));

    fun clock(bpm: Int) = BeatClock(bpm.coerceIn(50, 160), steps.length, if (this == SPIDER) 1.0 else 0.5)
}

class BeatClock(bpm: Int, val steps: Int, pulse: Double) {
    val frames = (PracticeSound.SAMPLE_RATE * 60.0 * pulse * steps / bpm.coerceIn(30, 260)).roundToInt().coerceAtLeast(1)
    fun start(step: Int) = (frames.toDouble() * step / steps).roundToInt()
    fun stepAt(position: Long): Int {
        val frame = Math.floorMod(position, frames.toLong()).toInt()
        return (steps - 1 downTo 0).first { frame >= start(it) }
    }
}

object RhythmPractice {
    private val cachedMute: FloatArray by lazy {
        val noise = SplitMix64Random(44100L)
        var last = 0.0
        FloatArray(3308) { i ->
            val sample = noise.nextDouble() - 0.5
            val value = (sample - last) * 0.62 * exp(-i / 580.0)
            last = sample
            value.toFloat()
        }
    }

    fun mute(): FloatArray = cachedMute

    fun render(pattern: PracticePattern, bpm: Int, capo: Int, reference: Int, instrument: GuitarInstrument, tuning: GuitarTuning): FloatArray {
        val clock = pattern.clock(bpm)
        val result = FloatArray(clock.frames)
        val shapes = listOf(0, 2, 2, 0, 0, 0).map { it + capo }
        val cache = mutableMapOf<Char, FloatArray>()
        for ((i, action) in pattern.steps.withIndex()) {
            if (action == '.') continue
            val start = clock.start(i)
            val next = (i + 1 until clock.steps).firstOrNull { pattern.steps[it] != '.' } ?: clock.steps
            val available = clock.start(next) - start
            val pcm = if (pattern == PracticePattern.SPIDER) {
                PracticeSound.guitar(tuning.midi(6 - i / 4) + action.digitToInt() + capo,
                    reference, available.toDouble() / PracticeSound.SAMPLE_RATE, instrument)
            } else cache.getOrPut(action) {
                if (action == 'X') mute()
                else PracticeSound.chord(frets = shapes, tuning = tuning.pitches, stroke = action.lowercase(),
                    instrument = instrument, reference = reference, length = 1.65)
            }
            val count = minOf(available, pcm.size)
            for (f in 0 until count) {
                result[start + f] = pcm[f] * minOf(1f, (count - f) / 128f)
            }
        }
        return result
    }
}
