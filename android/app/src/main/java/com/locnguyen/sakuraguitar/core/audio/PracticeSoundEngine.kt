package com.locnguyen.sakuraguitar.core.audio

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioTrack
import com.locnguyen.sakuraguitar.core.model.ChordShape
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.GuitarLesson
import com.locnguyen.sakuraguitar.core.model.Hand3DPose
import com.locnguyen.sakuraguitar.core.model.Hand3DPoseEngine
import com.locnguyen.sakuraguitar.core.model.Pitch
import com.locnguyen.sakuraguitar.core.model.TabEvent
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

enum class BackingGroove(val title: String) {
    POP("Pop"),
    FOLK("Folk"),
    BALLAD("Ballad"),
    RUMBA("Rumba"),
    BLUES("Blues");

    companion object {
        fun fromRaw(raw: String?): BackingGroove {
            return entries.firstOrNull { it.name.equals(raw, ignoreCase = true) } ?: POP
        }
    }
}

class SplitMix64Random(seed: Long) {
    private var state: ULong = seed.toULong()

    fun nextULong(): ULong {
        state += 0x9E37_79B9_7F4A_7C15uL
        var z = state
        z = (z xor (z shr 30)) * 0xBF58_476D_1CE4_E5B9uL
        z = (z xor (z shr 27)) * 0x94D0_49BB_1331_11EBuL
        return z xor (z shr 31)
    }

    fun nextDouble(): Double {
        return (nextULong() shr 11).toDouble() / (1L shl 53).toDouble()
    }

    fun nextInt(bound: Int): Int {
        if (bound <= 1) return 0
        return (nextULong() % bound.toULong()).toInt()
    }

    fun nextBoolean(): Boolean = (nextULong() and 1uL) == 1uL
}

data class RenderedLessonAudio(
    val samples: FloatArray,
    val window: IntRange,
    val ticksPerSecond: Double
)

object PracticeSound {
    const val SAMPLE_RATE = 44_100.0
    const val SAMPLE_RATE_INT = 44_100

    private class Biquad(
        private val b0: Double,
        private val b1: Double,
        private val b2: Double,
        private val a1: Double,
        private val a2: Double
    ) {
        private var z1 = 0.0
        private var z2 = 0.0

        fun process(x: Double): Double {
            val y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            return y
        }

        companion object {
            fun peaking(freq: Double, q: Double, gainDb: Double, sampleRate: Double): Biquad {
                val a = 10.0.pow(gainDb / 40.0)
                val w0 = 2.0 * PI * freq / sampleRate
                val alpha = sin(w0) / (2.0 * q)
                val cosW0 = cos(w0)
                val a0 = 1.0 + alpha / a
                return Biquad(
                    b0 = (1.0 + alpha * a) / a0,
                    b1 = (-2.0 * cosW0) / a0,
                    b2 = (1.0 - alpha * a) / a0,
                    a1 = (-2.0 * cosW0) / a0,
                    a2 = (1.0 - alpha / a) / a0
                )
            }
        }
    }

    fun guitar(
        midi: Int,
        reference: Int = 440,
        length: Double = 1.4,
        instrument: GuitarInstrument = GuitarInstrument.ACOUSTIC,
        sampleBank: AcousticSampleBank? = AcousticSampleBank.sharedOrNull()
    ): FloatArray {
        sampleBank?.renderNote(
            midi = midi,
            reference = reference,
            length = length,
            instrument = instrument,
            sampleRate = SAMPLE_RATE
        )?.let { return it }

        val totalFrames = (length * SAMPLE_RATE).roundToInt()
        if (totalFrames <= 0) return FloatArray(0)

        val pitch = Pitch.frequency(midi, reference = reference).coerceIn(40.0, SAMPLE_RATE * 0.4)
        val exactPeriod = SAMPLE_RATE / pitch
        val w0 = 2.0 * PI * pitch / SAMPLE_RATE

        val lpWeight = if (instrument == GuitarInstrument.ACOUSTIC) 0.42 else 0.50
        val nylonPole = if (instrument == GuitarInstrument.ACOUSTIC) 0.0 else 0.34

        val phiAvg = atan2(lpWeight * sin(w0), (1.0 - lpWeight) + lpWeight * cos(w0))
        val phiPole = if (nylonPole > 0.0) atan2(nylonPole * sin(w0), 1.0 - nylonPole * cos(w0)) else 0.0
        val lpDelay = (phiAvg + phiPole) / w0

        val delaySamples = maxOf(2, floor(exactPeriod - lpDelay - 0.5).toInt())
        val fracDelay = maxOf(0.25, exactPeriod - lpDelay - delaySamples.toDouble())
        val apCoeff = (1.0 - fracDelay) / (1.0 + fracDelay)

        val instTag = if (instrument == GuitarInstrument.ACOUSTIC) {
            0xA5A5_5A5A_1234_5678uL.toLong()
        } else {
            0x5A5A_A5A5_8765_4321uL.toLong()
        }
        val seed = (midi.toLong() * -7046029254386353131L) xor instTag
        val rng = SplitMix64Random(seed)
        val rawNoise = DoubleArray(delaySamples)
        var sum = 0.0
        for (i in 0 until delaySamples) {
            val v = rng.nextDouble() * 2.0 - 1.0
            rawNoise[i] = v
            sum += v
        }
        val mean = sum / delaySamples.toDouble()
        for (i in 0 until delaySamples) rawNoise[i] -= mean

        if (instrument == GuitarInstrument.CLASSICAL) {
            var prev = 0.0
            for (i in 0 until delaySamples) {
                val s = 0.48 * rawNoise[i] + 0.52 * prev
                prev = rawNoise[i]
                rawNoise[i] = s
            }
        }

        val pickRatio = if (instrument == GuitarInstrument.ACOUSTIC) 0.18 else 0.28
        val combDelay = (pickRatio * exactPeriod).roundToInt().coerceIn(1, delaySamples - 1)
        val ring = DoubleArray(delaySamples) { i ->
            val delayed = if (i >= combDelay) rawNoise[i - combDelay] else rawNoise[i + delaySamples - combDelay]
            rawNoise[i] - 0.85 * delayed
        }

        val decayPerSec = if (instrument == GuitarInstrument.ACOUSTIC) 1.55 else 2.15
        val cycleGain = exp(-decayPerSec / pitch)

        val airBody = Biquad.peaking(
            freq = 102.0,
            q = 3.4,
            gainDb = if (instrument == GuitarInstrument.ACOUSTIC) 4.8 else 5.6,
            sampleRate = SAMPLE_RATE
        )
        val topWood = Biquad.peaking(
            freq = 215.0,
            q = 2.8,
            gainDb = if (instrument == GuitarInstrument.ACOUSTIC) 3.6 else 4.2,
            sampleRate = SAMPLE_RATE
        )
        val presence = Biquad.peaking(
            freq = if (instrument == GuitarInstrument.ACOUSTIC) 2_500.0 else 1_850.0,
            q = 1.6,
            gainDb = if (instrument == GuitarInstrument.ACOUSTIC) 3.5 else -3.8,
            sampleRate = SAMPLE_RATE
        )

        val output = DoubleArray(totalFrames)
        var readIdx = 0
        var prevSample = ring[delaySamples - 1]
        var poleState = 0.0
        var prevApIn = 0.0
        var prevApOut = 0.0
        val attackFrames = if (instrument == GuitarInstrument.ACOUSTIC) 24.0 else 96.0
        var peak = 0.0

        for (frame in 0 until totalFrames) {
            val current = ring[readIdx]
            val avg = (1.0 - lpWeight) * current + lpWeight * prevSample
            prevSample = current

            val filtered = if (nylonPole > 0.0) {
                poleState = (1.0 - nylonPole) * avg + nylonPole * poleState
                poleState
            } else {
                avg
            }

            val apOut = apCoeff * filtered + prevApIn - apCoeff * prevApOut
            prevApIn = filtered
            prevApOut = apOut

            ring[readIdx] = apOut * cycleGain
            readIdx += 1
            if (readIdx == delaySamples) readIdx = 0

            var body = airBody.process(current)
            body = topWood.process(body)
            body = presence.process(body)

            val attack = minOf(1.0, (frame + 1).toDouble() / attackFrames)
            val release = minOf(1.0, (totalFrames - frame).toDouble() / 440.0)
            val sample = body * attack * release
            output[frame] = sample
            val absVal = abs(sample)
            if (absVal > peak) peak = absVal
        }

        val norm = if (peak > 1e-9) 0.70 / peak else 0.0
        return FloatArray(totalFrames) { i -> (output[i] * norm).toFloat() }
    }

    fun chord(
        frets: List<Int?>,
        tuning: List<Int> = GuitarTuning.STANDARD.pitches,
        stroke: String = "d",
        length: Double = 1.6,
        instrument: GuitarInstrument = GuitarInstrument.ACOUSTIC,
        sampleBank: AcousticSampleBank? = AcousticSampleBank.sharedOrNull(),
        reference: Int = 440
    ): FloatArray {
        val totalFrames = (length * SAMPLE_RATE).roundToInt()
        if (totalFrames <= 0) return FloatArray(0)

        val activeStrings = frets.mapIndexedNotNull { idx, fret ->
            if (idx < tuning.size && fret != null && fret >= 0) idx to (tuning[idx] + fret) else null
        }
        if (activeStrings.isEmpty()) return FloatArray(totalFrames)

        val isUp = stroke.equals("u", ignoreCase = true)
        val ordered = if (isUp) activeStrings.asReversed() else activeStrings
        val baseStepMs = 8.5
        val totalSpanMs = minOf(37.0, maxOf(0, ordered.size - 1).toDouble() * baseStepMs)
        val followGapMs = if (ordered.size > 2) (totalSpanMs - baseStepMs) / (ordered.size - 2).toDouble() else baseStepMs
        val bassBrushFrames = (0.022 * SAMPLE_RATE).roundToInt()
        val buffer = FloatArray(totalFrames)
        val baseGain = 0.72f / sqrt(ordered.size.toFloat())

        ordered.forEachIndexed { step, (_, midi) ->
            val startSec = when {
                isUp -> step.toDouble() * baseStepMs * 0.001
                step == 0 -> 0.0
                else -> (baseStepMs + (step - 1).toDouble() * followGapMs) * 0.001
            }
            val start = (startSec * SAMPLE_RATE).roundToInt()
            if (start < totalFrames) {
                val noteLen = (totalFrames - start).toDouble() / SAMPLE_RATE
                val noteSamples = guitar(
                    midi = midi,
                    reference = reference.coerceIn(435, 445),
                    length = noteLen,
                    instrument = instrument,
                    sampleBank = sampleBank
                )
                val count = minOf(noteSamples.size, totalFrames - start)
                val posFrac = if (ordered.size > 1) step.toFloat() / (ordered.size - 1).toFloat() else 0.5f
                val tilt = if (isUp) 0.94f + 0.16f * posFrac else 0.86f + 0.42f * posFrac
                val gain = baseGain * tilt
                val midCut = Biquad.peaking(freq = 420.0, q = 0.65, gainDb = -12.0, sampleRate = SAMPLE_RATE)
                val hiCut = Biquad.peaking(freq = 1_150.0, q = 0.70, gainDb = -12.0, sampleRate = SAMPLE_RATE)
                for (frame in 0 until count) {
                    var s = noteSamples[frame].toDouble()
                    if (!isUp && step < 2 && frame < bassBrushFrames) {
                        val shaped = hiCut.process(midCut.process(s))
                        val w = 1.0 - frame.toDouble() / bassBrushFrames.toDouble()
                        s = shaped * w + s * (1.0 - w)
                    }
                    buffer[start + frame] += (s.toFloat() * gain)
                }
            }
        }
        return peakLimit(buffer, maxPeak = 0.85f)
    }

    fun fretSlide(
        fromFrets: List<Int?>?,
        toFrets: List<Int?>,
        instrument: GuitarInstrument = GuitarInstrument.ACOUSTIC,
        seed: Int = 0,
        sampleBank: AcousticSampleBank? = AcousticSampleBank.sharedOrNull()
    ): FloatArray {
        return sampleBank?.renderFretSqueak(
            fromFrets = fromFrets,
            toFrets = toFrets,
            instrument = instrument,
            seed = seed,
            sampleRate = SAMPLE_RATE
        ) ?: FloatArray(0)
    }

    fun chordWithSlide(
        fromFrets: List<Int?>?,
        toFrets: List<Int?>,
        tuning: List<Int> = GuitarTuning.STANDARD.pitches,
        stroke: String = "d",
        length: Double = 1.6,
        instrument: GuitarInstrument = GuitarInstrument.ACOUSTIC,
        seed: Int = 0,
        sampleBank: AcousticSampleBank? = AcousticSampleBank.sharedOrNull(),
        reference: Int = 440
    ): FloatArray {
        val chordAudio = chord(
            frets = toFrets,
            tuning = tuning,
            stroke = stroke,
            length = length,
            instrument = instrument,
            sampleBank = sampleBank,
            reference = reference
        )
        val slide = fretSlide(
            fromFrets = fromFrets,
            toFrets = toFrets,
            instrument = instrument,
            seed = seed,
            sampleBank = sampleBank
        )
        if (slide.isEmpty()) return chordAudio

        val overlap = minOf(slide.size, (0.022 * SAMPLE_RATE).roundToInt())
        val leadIn = maxOf(0, slide.size - overlap)
        val out = FloatArray(leadIn + chordAudio.size)
        for (i in slide.indices) out[i] += slide[i]
        for (i in chordAudio.indices) out[leadIn + i] += chordAudio[i]
        return peakLimit(out, maxPeak = 0.88f)
    }

    fun interval(
        firstMidi: Int,
        secondMidi: Int,
        harmonic: Boolean = false,
        instrument: GuitarInstrument = GuitarInstrument.ACOUSTIC,
        sampleBank: AcousticSampleBank? = AcousticSampleBank.sharedOrNull(),
        reference: Int = 440
    ): FloatArray {
        val safeRef = reference.coerceIn(435, 445)
        return if (harmonic) {
            val length = 1.5
            val totalFrames = (length * SAMPLE_RATE).roundToInt()
            val buffer = FloatArray(totalFrames)
            val s1 = guitar(firstMidi, safeRef, length, instrument, sampleBank)
            val s2 = guitar(secondMidi, safeRef, length, instrument, sampleBank)
            val offset = (0.012 * SAMPLE_RATE).roundToInt()
            for (i in 0 until minOf(s1.size, totalFrames)) buffer[i] += s1[i] * 0.55f
            for (i in 0 until minOf(s2.size, maxOf(0, totalFrames - offset))) {
                buffer[offset + i] += s2[i] * 0.55f
            }
            peakLimit(buffer, maxPeak = 0.75f)
        } else {
            val gapFrames = (0.72 * SAMPLE_RATE).roundToInt()
            val s1 = guitar(firstMidi, safeRef, 0.85, instrument, sampleBank)
            val s2 = guitar(secondMidi, safeRef, 0.95, instrument, sampleBank)
            val totalFrames = maxOf(s1.size, gapFrames + s2.size)
            val buffer = FloatArray(totalFrames)
            for (i in s1.indices) buffer[i] += s1[i] * 0.85f
            for (i in s2.indices) buffer[gapFrames + i] += s2[i] * 0.85f
            peakLimit(buffer, maxPeak = 0.75f)
        }
    }

    fun woodblockTick(accent: Boolean = false, subdivision: Boolean = false): FloatArray {
        val (freq, amp) = when {
            accent -> 1_560.0 to 0.85f
            subdivision -> 780.0 to 0.34f
            else -> 1_040.0 to 0.62f
        }
        val clickFrames = (0.036 * SAMPLE_RATE).roundToInt()
        return FloatArray(clickFrames) { i ->
            val t = i.toDouble() / SAMPLE_RATE
            val env = exp(-125.0 * t) * minOf(1.0, (i + 1).toDouble() / 16.0)
            val tone = 0.75 * sin(2.0 * PI * freq * t) + 0.25 * sin(2.0 * PI * (freq * 1.52) * t)
            (tone * env).toFloat() * amp
        }
    }

    fun metronomeLoop(
        tempo: Int,
        beatsPerBar: Int = 4,
        subdivision: Int = 1,
        accentFirst: Boolean = true,
        pulseScale: Double = 1.0,
        secondaryAccentBeat: Int? = null
    ): FloatArray {
        val safeTempo = tempo.coerceIn(30, 260)
        val safeBeats = beatsPerBar.coerceIn(1, 12)
        val safeSub = subdivision.coerceIn(1, 6)
        val safePulseScale = pulseScale.coerceIn(0.25, 2.0)
        val barSeconds = safeBeats.toDouble() * (60.0 / safeTempo.toDouble()) * safePulseScale
        val totalFrames = maxOf(1, (barSeconds * SAMPLE_RATE).roundToInt())
        val buffer = FloatArray(totalFrames)

        val accentClick = woodblockTick(accent = true, subdivision = false)
        val secondaryClick = FloatArray(accentClick.size) { i -> accentClick[i] * 0.78f }
        val beatClick = woodblockTick(accent = false, subdivision = false)
        val subClick = woodblockTick(accent = false, subdivision = true)

        val totalTicks = safeBeats * safeSub
        val framesPerTick = totalFrames.toDouble() / totalTicks.toDouble()
        for (tick in 0 until totalTicks) {
            val start = (tick.toDouble() * framesPerTick).roundToInt()
            val isBeat = tick % safeSub == 0
            val beatIndex = tick / safeSub
            val click = when {
                tick == 0 && accentFirst -> accentClick
                isBeat && secondaryAccentBeat != null && beatIndex == secondaryAccentBeat && accentFirst -> secondaryClick
                isBeat -> beatClick
                else -> subClick
            }
            val count = minOf(click.size, totalFrames - start)
            for (i in 0 until count) {
                buffer[start + i] += click[i]
            }
        }
        return peakLimit(buffer, maxPeak = 0.90f)
    }

    fun backingLoop(
        chordsFrets: List<List<Int?>>,
        groove: BackingGroove,
        tempo: Int,
        instrument: GuitarInstrument = GuitarInstrument.ACOUSTIC,
        sampleBank: AcousticSampleBank? = AcousticSampleBank.sharedOrNull(),
        reference: Int = 440
    ): FloatArray {
        if (chordsFrets.isEmpty()) return FloatArray(0)
        val safeRef = reference.coerceIn(435, 445)
        val safeTempo = tempo.coerceIn(40, 220)
        val beatSeconds = 60.0 / safeTempo.toDouble()
        val beatsPerBar = 4.0
        val barFrames = (beatsPerBar * beatSeconds * SAMPLE_RATE).roundToInt()
        val totalFrames = maxOf(1, barFrames * chordsFrets.size)
        val buffer = FloatArray(totalFrames)
        val tones = hashMapOf<Int, FloatArray>()

        fun noteSound(midi: Int): FloatArray {
            return tones.getOrPut(midi) {
                guitar(midi, safeRef, 1.4, instrument, sampleBank)
            }
        }

        fun mixNote(midi: Int, start: Int, maxDuration: Int, gain: Float) {
            val sound = noteSound(midi)
            val count = minOf(sound.size, maxDuration, totalFrames - start)
            if (count <= 0 || start < 0) return
            val fadeFrames = minOf(220, count)
            for (frame in 0 until count) {
                val tailFade = if (frame >= count - fadeFrames) {
                    (count - frame).toFloat() / fadeFrames.toFloat()
                } else {
                    1.0f
                }
                buffer[start + frame] += sound[frame] * gain * tailFade
            }
        }

        val tuning = GuitarTuning.STANDARD.pitches
        val stagger = (0.008 * SAMPLE_RATE).roundToInt()

        fun mixStrum(midis: List<Int>, start: Int, duration: Int, up: Boolean, gain: Float) {
            val ordered = if (up) midis.asReversed() else midis
            val perNote = gain / sqrt(maxOf(1, ordered.size).toFloat())
            ordered.forEachIndexed { i, midi ->
                mixNote(
                    midi = midi,
                    start = start + i * stagger,
                    maxDuration = maxOf(1, duration - i * stagger),
                    gain = perNote
                )
            }
        }

        data class StrumHit(val beat: Double, val dur: Double, val up: Boolean, val gain: Float)
        val framesPerBeat = barFrames.toDouble() / beatsPerBar

        chordsFrets.forEachIndexed { barIndex, frets ->
            val barStart = barIndex * barFrames
            val activeMidis = frets.mapIndexedNotNull { idx, fret ->
                if (idx < tuning.size && fret != null && fret >= 0) tuning[idx] + fret else null
            }
            if (activeMidis.isNotEmpty()) {
                val bassMidi = activeMidis[0]
                val highMidis = if (activeMidis.size >= 3) activeMidis.takeLast(3) else activeMidis

                when (groove) {
                    BackingGroove.POP -> {
                        val hits = listOf(
                            StrumHit(0.0, 1.0, false, 0.72f),
                            StrumHit(1.0, 0.9, false, 0.62f),
                            StrumHit(2.0, 0.5, true, 0.52f),
                            StrumHit(2.5, 0.5, true, 0.58f),
                            StrumHit(3.0, 0.5, false, 0.64f),
                            StrumHit(3.5, 0.5, true, 0.50f)
                        )
                        for (h in hits) {
                            mixStrum(
                                activeMidis,
                                barStart + (h.beat * framesPerBeat).roundToInt(),
                                (h.dur * framesPerBeat).roundToInt(),
                                h.up,
                                h.gain
                            )
                        }
                    }

                    BackingGroove.FOLK -> {
                        mixNote(bassMidi, barStart, (1.5 * framesPerBeat).roundToInt(), 0.72f)
                        val hits = listOf(
                            StrumHit(1.0, 0.9, false, 0.60f),
                            StrumHit(1.5, 0.5, true, 0.46f),
                            StrumHit(2.0, 0.9, false, 0.65f),
                            StrumHit(3.0, 0.5, false, 0.58f),
                            StrumHit(3.5, 0.5, true, 0.48f)
                        )
                        for (h in hits) {
                            mixStrum(
                                highMidis,
                                barStart + (h.beat * framesPerBeat).roundToInt(),
                                (h.dur * framesPerBeat).roundToInt(),
                                h.up,
                                h.gain
                            )
                        }
                    }

                    BackingGroove.BALLAD -> {
                        val last = activeMidis.lastIndex
                        val pickOrder = intArrayOf(
                            0,
                            minOf(1, last),
                            maxOf(0, last - 1),
                            last,
                            maxOf(0, last - 1),
                            minOf(2, last),
                            maxOf(0, last - 1),
                            last
                        )
                        for (step in 0 until 8) {
                            mixNote(
                                midi = activeMidis[pickOrder[step]],
                                start = barStart + (step.toDouble() * 0.5 * framesPerBeat).roundToInt(),
                                maxDuration = (1.2 * framesPerBeat).roundToInt(),
                                gain = if (step == 0) 0.68f else 0.54f
                            )
                        }
                    }

                    BackingGroove.RUMBA -> {
                        val hits = listOf(
                            StrumHit(0.0, 0.75, false, 0.76f),
                            StrumHit(0.75, 0.75, true, 0.56f),
                            StrumHit(1.5, 0.5, false, 0.70f),
                            StrumHit(2.0, 0.75, true, 0.54f),
                            StrumHit(2.75, 0.75, false, 0.66f),
                            StrumHit(3.5, 0.5, true, 0.54f)
                        )
                        for (h in hits) {
                            mixStrum(
                                activeMidis,
                                barStart + (h.beat * framesPerBeat).roundToInt(),
                                (h.dur * framesPerBeat).roundToInt(),
                                h.up,
                                h.gain
                            )
                        }
                    }

                    BackingGroove.BLUES -> {
                        val hits = listOf(
                            StrumHit(0.0, 0.66, false, 0.74f),
                            StrumHit(0.66, 0.34, true, 0.50f),
                            StrumHit(1.0, 0.66, false, 0.66f),
                            StrumHit(1.66, 0.34, true, 0.48f),
                            StrumHit(2.0, 0.66, false, 0.74f),
                            StrumHit(2.66, 0.34, true, 0.50f),
                            StrumHit(3.0, 0.66, false, 0.66f),
                            StrumHit(3.66, 0.34, true, 0.52f)
                        )
                        val lowFour = activeMidis.take(4)
                        for (h in hits) {
                            mixStrum(
                                lowFour,
                                barStart + (h.beat * framesPerBeat).roundToInt(),
                                (h.dur * framesPerBeat).roundToInt(),
                                h.up,
                                h.gain
                            )
                        }
                    }
                }

                val nextFrets = chordsFrets[(barIndex + 1) % chordsFrets.size]
                val slide = fretSlide(frets, nextFrets, instrument, barIndex, sampleBank)
                if (slide.isNotEmpty()) {
                    val barEnd = barStart + barFrames
                    val leadWindow = minOf(slide.size, (0.095 * SAMPLE_RATE).roundToInt())
                    val slideStart = barEnd - leadWindow
                    for (i in slide.indices) {
                        val dst = slideStart + i
                        if (dst in 0 until totalFrames) {
                            buffer[dst] += slide[i]
                        }
                    }
                }
            }
        }

        val loopFade = minOf(128, totalFrames / 8)
        for (i in 0 until loopFade) {
            val ramp = i.toFloat() / maxOf(1, loopFade).toFloat()
            buffer[i] *= ramp
            buffer[totalFrames - 1 - i] *= ramp
        }
        return peakLimit(buffer, maxPeak = 0.85f)
    }

    fun renderLesson(
        lesson: GuitarLesson,
        tempo: Int = lesson.tempo,
        window: IntRange = 0 until (lesson.ticksPerBar * lesson.barCount),
        metronome: Boolean = false,
        instrument: GuitarInstrument = GuitarInstrument.ACOUSTIC,
        capoFret: Int = 0,
        sampleBank: AcousticSampleBank? = AcousticSampleBank.sharedOrNull(),
        reference: Int = 440
    ): RenderedLessonAudio {
        val safeRef = reference.coerceIn(435, 445)
        val safeTempo = tempo.coerceIn(25, 240)
        val ticksPerSecond = (lesson.ticksPerBeat * safeTempo).toDouble() / 60.0
        val framesPerTick = SAMPLE_RATE / ticksPerSecond
        val tickSpan = maxOf(1, window.last - window.first + 1)
        val samples = FloatArray(maxOf(1, (tickSpan.toDouble() * framesPerTick).roundToInt()))
        val tones = hashMapOf<Int, FloatArray>()
        var previousFrettedGrip: List<Int?>? = null
        val shift = capoFret.coerceIn(0, 12)
        val stringOnsets = Array(6) { mutableListOf<Int>() }
        for (event in lesson.events) {
            for (note in event.notes) if (note.string in 1..6) {
                stringOnsets[note.string - 1].add(event.startTick)
            }
        }
        val onsetCursor = IntArray(6)
        val mutedSound = RhythmPractice.mute()

        fun mix(sound: FloatArray, start: Int, duration: Int, gain: Float) {
            val count = minOf(sound.size, duration, samples.size - start)
            if (count <= 0 || start < 0) return
            for (frame in 0 until count) {
                val fade = minOf(1.0f, (count - frame).toFloat() / 220.0f)
                samples[start + frame] += sound[frame] * gain * fade
            }
        }

        val endOffset = (0.014 * SAMPLE_RATE).roundToInt()
        lesson.events.forEachIndexed { eventIdx, event ->
            if (event.startTick in window) {
                val start = ((event.startTick - window.first).toDouble() * framesPerTick).roundToInt()
                val currentGrip = fretsListForEvent(event, shift)
                previousFrettedGrip?.let { prev ->
                    val slide = fretSlide(prev, currentGrip, instrument, eventIdx, sampleBank)
                    if (slide.isNotEmpty()) {
                        val slideStart = start + endOffset - slide.size
                        for (i in slide.indices) {
                            val dst = slideStart + i
                            if (dst in samples.indices) {
                                samples[dst] += slide[i]
                            }
                        }
                    }
                }
                if (currentGrip.any { (it ?: 0) > 0 }) {
                    previousFrettedGrip = currentGrip
                }

                for (note in event.notes) {
                    val stringIndex = note.string - 1
                    while (onsetCursor[stringIndex] < stringOnsets[stringIndex].size &&
                        stringOnsets[stringIndex][onsetCursor[stringIndex]] <= event.startTick) {
                        onsetCursor[stringIndex]++
                    }
                    val nextTick = stringOnsets[stringIndex].getOrNull(onsetCursor[stringIndex]) ?: (window.last + 1)
                    val tone = if (note.isMuted) mutedSound else {
                        val midi = note.midi(lesson.tuningMidiByStringFromSixToOne) + shift
                        tones.getOrPut(midi) { guitar(midi, safeRef, 1.8, instrument, sampleBank) }
                    }
                    val strumOffset = if (event.chord == null) {
                        0
                    } else {
                        val order = if (event.stroke == "u") note.string - 1 else 6 - note.string
                        order * (SAMPLE_RATE * 0.006).toInt()
                    }
                    val endTick = if (lesson.isFingerstyle) nextTick else event.startTick + event.durationTick
                    val duration = ((endTick - event.startTick).toDouble() * framesPerTick).toInt() - strumOffset
                    val gain = 0.64f / sqrt(maxOf(1, event.notes.size).toFloat())
                    mix(
                        sound = tone,
                        start = start + strumOffset,
                        duration = duration,
                        gain = gain
                    )
                    if (note.technique == com.locnguyen.sakuraguitar.core.model.TabTechnique.SLAP) {
                        mix(mutedSound, start + strumOffset, duration, gain * 0.45f)
                    }
                }
            }
        }

        if (metronome) {
            val den = lesson.meter.getOrElse(1) { 4 }.coerceAtLeast(1)
            val pulse = maxOf(1, lesson.ticksPerBeat * 4 / den)
            val normalClick = FloatArray(1_100) { i ->
                val t = i.toDouble() / SAMPLE_RATE
                (sin(2.0 * PI * 880.0 * t) * exp(-230.0 * t) * minOf(1.0, i.toDouble() / 32.0)).toFloat()
            }
            val accentClick = FloatArray(1_100) { i ->
                val t = i.toDouble() / SAMPLE_RATE
                (sin(2.0 * PI * 1_320.0 * t) * exp(-230.0 * t) * minOf(1.0, i.toDouble() / 32.0)).toFloat()
            }
            var tick = window.first
            while (tick <= window.last) {
                val start = ((tick - window.first).toDouble() * framesPerTick).roundToInt()
                val click = if (tick % lesson.ticksPerBar == 0) accentClick else normalClick
                mix(click, start, 1_100, 0.22f)
                tick += pulse
            }
        }

        return RenderedLessonAudio(
            samples = applySmallRoomReverb(samples, wetMix = 0.10f),
            window = window,
            ticksPerSecond = ticksPerSecond
        )
    }

    /**
     * Warm small-room early reflection + Schroeder comb ambience matching iOS AVAudioUnitReverb(.smallRoom, 10%).
     */
    fun applySmallRoomReverb(input: FloatArray, wetMix: Float = 0.10f): FloatArray {
        if (input.isEmpty() || wetMix <= 0.001f) return input
        val out = FloatArray(input.size)
        val d1 = 613 // ~13.9 ms
        val d2 = 1019 // ~23.1 ms
        val d3 = 1493 // ~33.8 ms
        val comb1 = FloatArray(d1)
        val comb2 = FloatArray(d2)
        val comb3 = FloatArray(d3)
        var i1 = 0
        var i2 = 0
        var i3 = 0
        val dry = 1.0f - wetMix * 0.35f

        for (i in input.indices) {
            val x = input[i]
            val c1 = comb1[i1]
            val c2 = comb2[i2]
            val c3 = comb3[i3]
            comb1[i1] = x + c1 * 0.42f
            comb2[i2] = x + c2 * 0.38f
            comb3[i3] = x + c3 * 0.33f
            i1 = if (i1 + 1 == d1) 0 else i1 + 1
            i2 = if (i2 + 1 == d2) 0 else i2 + 1
            i3 = if (i3 + 1 == d3) 0 else i3 + 1
            val wet = (c1 + c2 + c3) * 0.333f
            out[i] = (x * dry + wet * wetMix).coerceIn(-0.98f, 0.98f)
        }
        return out
    }

    private fun fretsListForEvent(event: TabEvent, capoShift: Int): List<Int?> {
        val frets = MutableList<Int?>(6) { null }
        for (note in event.notes) {
            if (note.string in 1..6 && !note.isMuted) {
                frets[6 - note.string] = note.fret + capoShift
            }
        }
        return frets
    }

    internal fun peakLimit(samples: FloatArray, maxPeak: Float): FloatArray {
        var peak = 0.0f
        for (s in samples) {
            val a = abs(s)
            if (a > peak) peak = a
        }
        if (peak <= maxPeak || peak <= 0.0f) return samples
        val scale = maxPeak / peak
        return FloatArray(samples.size) { i -> samples[i] * scale }
    }
}

class PracticeSoundEngine(context: Context? = null) {
    private val sampleBank: AcousticSampleBank? = context?.let { AcousticSampleBank.loadFromAssets(it) }
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val trackLock = Any()
    private val overlayLock = Any()

    private var activeTrack: AudioTrack? = null
    private var playbackJob: Job? = null
    private val overlayTracks = ArrayDeque<AudioTrack>()

    fun playbackFrames(): Long = synchronized(trackLock) {
        activeTrack?.playbackHeadPosition?.toLong()?.and(0xffffffffL) ?: 0L
    }

    var defaultInstrument: GuitarInstrument = GuitarInstrument.ACOUSTIC
    var referenceA4: Int = 440

    private val _isPlaying = MutableStateFlow(false)
    val isPlaying: StateFlow<Boolean> = _isPlaying.asStateFlow()

    private val _previewTick = MutableStateFlow<Int?>(null)
    val previewTick: StateFlow<Int?> = _previewTick.asStateFlow()

    fun playNote(
        midi: Int,
        reference: Int = referenceA4,
        length: Double = 1.25,
        instrument: GuitarInstrument = defaultInstrument
    ) {
        scope.launch {
            val raw = PracticeSound.guitar(
                midi = midi,
                reference = reference,
                length = length,
                instrument = instrument,
                sampleBank = sampleBank
            )
            playPcmInternal(PracticeSound.applySmallRoomReverb(raw), loop = false, timeline = null)
        }
    }

    fun playNote(
        string: Int,
        fret: Int,
        capoFret: Int = 0,
        reference: Int = referenceA4,
        length: Double = 1.15,
        instrument: GuitarInstrument = defaultInstrument,
        tuning: List<Int> = GuitarTuning.STANDARD.pitches
    ) {
        val idx = (6 - string).coerceIn(0, tuning.lastIndex)
        val midi = tuning[idx] + fret + capoFret.coerceAtLeast(0)
        playNote(midi = midi, reference = reference, length = length, instrument = instrument)
    }

    fun playOverlayChord(
        chord: ChordShape,
        stroke: String = "d",
        instrument: GuitarInstrument = defaultInstrument,
        capoFret: Int = 0,
        length: Double = 1.45
    ) {
        scope.launch {
            val shifted = Hand3DPoseEngine.transposedFrets(chord.frets, capoFret = capoFret)
            val raw = PracticeSound.chord(
                frets = shifted,
                stroke = stroke,
                length = length,
                instrument = instrument,
                sampleBank = sampleBank,
                reference = referenceA4
            )
            playOverlaySamplesInternal(PracticeSound.applySmallRoomReverb(raw))
        }
    }

    fun playChord(
        frets: List<Int?>,
        stroke: String = "d",
        instrument: GuitarInstrument = defaultInstrument,
        capoFret: Int = 0,
        tuning: List<Int> = GuitarTuning.STANDARD.pitches,
        length: Double = 1.55
    ) {
        scope.launch {
            val shifted = Hand3DPoseEngine.transposedFrets(frets, capoFret = capoFret)
            val raw = PracticeSound.chord(
                frets = shifted,
                tuning = tuning,
                stroke = stroke,
                length = length,
                instrument = instrument,
                sampleBank = sampleBank,
                reference = referenceA4
            )
            playPcmInternal(PracticeSound.applySmallRoomReverb(raw), loop = false, timeline = null)
        }
    }

    fun playChord(
        chord: ChordShape,
        stroke: String = "d",
        instrument: GuitarInstrument = defaultInstrument,
        capoFret: Int = 0,
        length: Double = 1.55
    ) {
        playChord(
            frets = chord.frets,
            stroke = stroke,
            instrument = instrument,
            capoFret = capoFret,
            length = length
        )
    }

    fun playPose(
        pose: Hand3DPose,
        stroke: String = "d",
        instrument: GuitarInstrument = defaultInstrument,
        capoFret: Int = 0
    ) {
        playChord(
            frets = Hand3DPoseEngine.fretsForPose(pose),
            stroke = stroke,
            instrument = instrument,
            capoFret = capoFret
        )
    }

    fun playChordWithSlide(
        fromFrets: List<Int?>?,
        toFrets: List<Int?>,
        stroke: String = "d",
        instrument: GuitarInstrument = defaultInstrument,
        capoFret: Int = 0,
        tuning: List<Int> = GuitarTuning.STANDARD.pitches,
        length: Double = 1.55,
        seed: Int = 0
    ) {
        scope.launch {
            val shiftedFrom = fromFrets?.let { Hand3DPoseEngine.transposedFrets(it, capoFret = capoFret) }
            val shiftedTo = Hand3DPoseEngine.transposedFrets(toFrets, capoFret = capoFret)
            val raw = PracticeSound.chordWithSlide(
                fromFrets = shiftedFrom,
                toFrets = shiftedTo,
                tuning = tuning,
                stroke = stroke,
                length = length,
                instrument = instrument,
                seed = seed,
                sampleBank = sampleBank,
                reference = referenceA4
            )
            playPcmInternal(PracticeSound.applySmallRoomReverb(raw), loop = false, timeline = null)
        }
    }

    fun playInterval(
        firstMidi: Int,
        secondMidi: Int,
        harmonic: Boolean = false,
        instrument: GuitarInstrument = defaultInstrument
    ) {
        scope.launch {
            val raw = PracticeSound.interval(
                firstMidi = firstMidi,
                secondMidi = secondMidi,
                harmonic = harmonic,
                instrument = instrument,
                sampleBank = sampleBank,
                reference = referenceA4
            )
            playPcmInternal(PracticeSound.applySmallRoomReverb(raw), loop = false, timeline = null)
        }
    }

    fun playLessonPreview(
        lesson: GuitarLesson,
        instrument: GuitarInstrument
    ) {
        playLessonPreview(
            lesson = lesson,
            tempo = lesson.tempo,
            window = 0 until (lesson.ticksPerBar * lesson.barCount),
            loop = false,
            metronome = false,
            instrument = instrument,
            capoFret = 0
        )
    }

    fun playLessonPreview(
        lesson: GuitarLesson,
        tempo: Int = lesson.tempo,
        window: IntRange = 0 until (lesson.ticksPerBar * lesson.barCount),
        loop: Boolean = false,
        metronome: Boolean = false,
        instrument: GuitarInstrument = defaultInstrument,
        capoFret: Int = 0
    ) {
        stop()
        playbackJob = scope.launch {
            val rendered = PracticeSound.renderLesson(
                lesson = lesson,
                tempo = tempo,
                window = window,
                metronome = metronome,
                instrument = instrument,
                capoFret = capoFret,
                sampleBank = sampleBank,
                reference = referenceA4
            )
            if (isActive) {
                playPcmInternal(rendered.samples, loop = loop, timeline = rendered)
            }
        }
    }

    fun playMetronomeTick(accent: Boolean = false, subdivision: Boolean = false) {
        scope.launch {
            val tickSamples = PracticeSound.woodblockTick(accent = accent, subdivision = subdivision)
            playPcmInternal(tickSamples, loop = false, timeline = null)
        }
    }

    fun startMetronomeLoop(
        tempo: Int,
        beatsPerBar: Int = 4,
        subdivision: Int = 1,
        accentFirst: Boolean = true,
        pulseScale: Double = 1.0,
        secondaryAccentBeat: Int? = null
    ) {
        stop()
        playbackJob = scope.launch {
            val loopSamples = PracticeSound.metronomeLoop(
                tempo = tempo,
                beatsPerBar = beatsPerBar,
                subdivision = subdivision,
                accentFirst = accentFirst,
                pulseScale = pulseScale,
                secondaryAccentBeat = secondaryAccentBeat
            )
            if (isActive) {
                playPcmInternal(loopSamples, loop = true, timeline = null)
            }
        }
    }

    fun playBackingChord(
        frets: List<Int?>,
        groove: BackingGroove = BackingGroove.POP,
        tempo: Int = 96,
        instrument: GuitarInstrument = defaultInstrument,
        loop: Boolean = false
    ) {
        stop()
        playbackJob = scope.launch {
            val samples = PracticeSound.backingLoop(
                chordsFrets = listOf(frets),
                groove = groove,
                tempo = tempo,
                instrument = instrument,
                sampleBank = sampleBank,
                reference = referenceA4
            )
            if (isActive) {
                playPcmInternal(PracticeSound.applySmallRoomReverb(samples), loop = loop, timeline = null)
            }
        }
    }

    fun startBackingLoop(
        chordsFrets: List<List<Int?>>,
        groove: BackingGroove = BackingGroove.POP,
        tempo: Int = 96,
        instrument: GuitarInstrument = defaultInstrument
    ) {
        stop()
        playbackJob = scope.launch {
            val samples = PracticeSound.backingLoop(
                chordsFrets = chordsFrets,
                groove = groove,
                tempo = tempo,
                instrument = instrument,
                sampleBank = sampleBank,
                reference = referenceA4
            )
            if (isActive) {
                playPcmInternal(PracticeSound.applySmallRoomReverb(samples), loop = true, timeline = null)
            }
        }
    }

    fun playSamples(samples: FloatArray, loop: Boolean = false) {
        if (samples.isEmpty()) {
            stop()
            return
        }
        stop()
        playbackJob = scope.launch {
            playPcmInternal(samples, loop = loop, timeline = null)
        }
    }

    fun playSamples(samples: List<Float>, loop: Boolean = false) {
        playSamples(samples.toFloatArray(), loop = loop)
    }

    fun stop() {
        playbackJob?.cancel()
        playbackJob = null
        releaseActiveTrack()
        releaseOverlayTracks()
        _isPlaying.value = false
        _previewTick.value = null
    }

    fun release() {
        stop()
        scope.cancel()
    }

    private suspend fun playPcmInternal(
        samples: FloatArray,
        loop: Boolean,
        timeline: RenderedLessonAudio?
    ) {
        if (samples.isEmpty()) return
        val pcm16 = ShortArray(samples.size) { i ->
            (samples[i].coerceIn(-1.0f, 1.0f) * 32767.0f).toInt().toShort()
        }

        val minBufBytes = AudioTrack.getMinBufferSize(
            PracticeSound.SAMPLE_RATE_INT,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        ).coerceAtLeast(4096)

        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
            .build()
        val format = AudioFormat.Builder()
            .setSampleRate(PracticeSound.SAMPLE_RATE_INT)
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .build()

        if (!loop && pcm16.size * 2 <= MAX_STATIC_BUFFER_BYTES) {
            val staticBytes = maxOf(minBufBytes, pcm16.size * 2)
            val track = runCatching {
                AudioTrack.Builder()
                    .setAudioAttributes(attributes)
                    .setAudioFormat(format)
                    .setBufferSizeInBytes(staticBytes)
                    .setTransferMode(AudioTrack.MODE_STATIC)
                    .build()
            }.getOrNull() ?: return

            synchronized(trackLock) {
                releaseActiveTrackLocked()
                activeTrack = track
            }

            track.write(pcm16, 0, pcm16.size)
            track.play()
            _isPlaying.value = true
            timeline?.let { _previewTick.value = it.window.first }

            val durationMs = ((pcm16.size.toDouble() / PracticeSound.SAMPLE_RATE) * 1000.0).toLong()
            val startTimeMs = System.currentTimeMillis()
            while (System.currentTimeMillis() - startTimeMs < durationMs + 40L) {
                val current = synchronized(trackLock) { activeTrack }
                if (current !== track) return
                if (timeline != null) {
                    val elapsedSec = (System.currentTimeMillis() - startTimeMs).toDouble() / 1000.0
                    val tickOffset = (elapsedSec * timeline.ticksPerSecond).toInt()
                    _previewTick.value = (timeline.window.first + tickOffset).coerceAtMost(timeline.window.last)
                }
                delay(28L)
            }
            synchronized(trackLock) {
                if (activeTrack === track) {
                    releaseActiveTrackLocked()
                    _isPlaying.value = false
                    _previewTick.value = null
                }
            }
        } else {
            val streamBufBytes = maxOf(minBufBytes, 8192)
            val track = runCatching {
                AudioTrack.Builder()
                    .setAudioAttributes(attributes)
                    .setAudioFormat(format)
                    .setBufferSizeInBytes(streamBufBytes)
                    .setTransferMode(AudioTrack.MODE_STREAM)
                    .build()
            }.getOrNull() ?: return

            synchronized(trackLock) {
                releaseActiveTrackLocked()
                activeTrack = track
            }

            track.play()
            _isPlaying.value = true
            val chunkShorts = 2048
            playback@ do {
                var cursor = 0
                while (cursor < pcm16.size) {
                    val current = synchronized(trackLock) { activeTrack }
                    if (current !== track) return
                    val toWrite = minOf(chunkShorts, pcm16.size - cursor)
                    val written = track.write(pcm16, cursor, toWrite)
                    if (written <= 0) break@playback
                    cursor += written
                    if (timeline != null) {
                        val posSec = cursor.toDouble() / PracticeSound.SAMPLE_RATE
                        val tickOffset = (posSec * timeline.ticksPerSecond).toInt()
                        _previewTick.value = (timeline.window.first + tickOffset).coerceAtMost(timeline.window.last)
                    }
                }
            } while (loop && synchronized(trackLock) { activeTrack === track })

            synchronized(trackLock) {
                if (activeTrack === track) {
                    releaseActiveTrackLocked()
                    _isPlaying.value = false
                    _previewTick.value = null
                }
            }
        }
    }

    private suspend fun playOverlaySamplesInternal(samples: FloatArray) {
        if (samples.isEmpty()) return
        val cappedSize = minOf(samples.size, MAX_STATIC_BUFFER_BYTES / 2)
        val pcm16 = ShortArray(cappedSize) { i ->
            (samples[i].coerceIn(-1.0f, 1.0f) * 32767.0f).toInt().toShort()
        }
        val minBufBytes = AudioTrack.getMinBufferSize(
            PracticeSound.SAMPLE_RATE_INT,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        ).coerceAtLeast(4096)
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
            .build()
        val format = AudioFormat.Builder()
            .setSampleRate(PracticeSound.SAMPLE_RATE_INT)
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .build()
        val staticBytes = maxOf(minBufBytes, pcm16.size * 2)
        val track = runCatching {
            AudioTrack.Builder()
                .setAudioAttributes(attributes)
                .setAudioFormat(format)
                .setBufferSizeInBytes(staticBytes)
                .setTransferMode(AudioTrack.MODE_STATIC)
                .build()
        }.getOrNull() ?: return

        if (track.write(pcm16, 0, pcm16.size) != pcm16.size) {
            safeReleaseTrack(track)
            return
        }
        val evicted = synchronized(overlayLock) {
            val old = if (overlayTracks.size >= MAX_OVERLAY_TRACKS) overlayTracks.removeFirst() else null
            overlayTracks.addLast(track)
            track.play()
            old
        }
        evicted?.let(::safeReleaseTrack)
        try {
            delay(pcm16.size * 1000L / PracticeSound.SAMPLE_RATE_INT + 40L)
        } finally {
            if (synchronized(overlayLock) { overlayTracks.remove(track) }) safeReleaseTrack(track)
        }
    }

    private fun releaseOverlayTracks() {
        val snapshot = synchronized(overlayLock) {
            val copy = overlayTracks.toList()
            overlayTracks.clear()
            copy
        }
        snapshot.forEach { safeReleaseTrack(it) }
    }

    private fun safeReleaseTrack(track: AudioTrack) {
        runCatching {
            if (track.playState == AudioTrack.PLAYSTATE_PLAYING) {
                track.pause()
                track.flush()
            }
            track.stop()
        }
        runCatching { track.release() }
    }

    private fun releaseActiveTrack() {
        synchronized(trackLock) {
            releaseActiveTrackLocked()
        }
    }

    private fun releaseActiveTrackLocked() {
        val existing = activeTrack ?: return
        activeTrack = null
        safeReleaseTrack(existing)
    }

    companion object {
        private const val MAX_STATIC_BUFFER_BYTES = 4 * 1024 * 1024
        private const val MAX_OVERLAY_TRACKS = 4
    }
}
