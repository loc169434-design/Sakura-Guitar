package com.locnguyen.sakuraguitar.core.audio

import com.locnguyen.sakuraguitar.core.model.Pitch
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.ln
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sqrt

enum class StrumDirection(val strokeCode: String) {
    DOWN("d"),
    UP("u"),
    UNKNOWN("");

    companion object {
        fun fromStroke(stroke: String?): StrumDirection? {
            return when (stroke?.trim()?.lowercase()) {
                "d" -> DOWN
                "u" -> UP
                else -> null
            }
        }
    }
}

class ChromaFrame(
    val bins: FloatArray,
    val detectedStroke: String?,
    val confidence: Float
) {
    constructor(
        bins: List<Float>,
        detectedStroke: String?,
        confidence: Float
    ) : this(bins.toFloatArray(), detectedStroke, confidence)

    val binsList: List<Float>
        get() = bins.toList()

    fun toFloatArray(): FloatArray = bins.copyOf()

    override fun equals(other: Any?): Boolean {
        if (this === other) return true
        if (other !is ChromaFrame) return false
        return bins.contentEquals(other.bins) &&
            detectedStroke == other.detectedStroke &&
            confidence == other.confidence
    }

    override fun hashCode(): Int {
        var result = bins.contentHashCode()
        result = 31 * result + (detectedStroke?.hashCode() ?: 0)
        result = 31 * result + confidence.hashCode()
        return result
    }
}

data class ChordMatchResult(
    val matched: Boolean,
    val score: Float
)

data class NamedChordMatch(
    val name: String,
    val score: Float
)

data class NoteEnergyAnalysis(
    val chroma: ChromaFrame,
    val midiEnergies: Map<Int, Float>
)

object ChordRecognizer {
    const val MIDI_LOW = 40
    const val MIDI_HIGH = 76
    private const val MIN_POWER = 0.000_004f
    private const val MIN_PEAK = 0.002f

    private val HARMONIC_SUPPRESSION = listOf(
        12 to 0.55,
        19 to 0.62,
        24 to 0.35,
        28 to 0.35
    )

    fun analyze(
        samples: FloatArray,
        sampleRate: Double,
        reference: Int = 440
    ): ChromaFrame? {
        if (!sampleRate.isFinite() || sampleRate < 4_000.0 || samples.size < 256) return null

        var sumSq = 0.0
        var peak = 0.0f
        for (s in samples) {
            sumSq += (s * s).toDouble()
            val a = abs(s)
            if (a > peak) peak = a
        }
        val power = (sumSq / samples.size.toDouble()).toFloat()
        if (!power.isFinite() || power <= MIN_POWER || peak <= MIN_PEAK) return null

        val onsetThreshold = peak * 0.05f
        var onset = 0
        for (i in samples.indices) {
            if (abs(samples[i]) >= onsetThreshold) {
                onset = i
                break
            }
        }
        if (samples.size - onset < 256) onset = 0

        val maxAnalysisFrames = (sampleRate * 0.28).roundToInt()
        val analysisEnd = minOf(samples.size, onset + maxOf(256, maxAnalysisFrames))
        val slice = samples.copyOfRange(onset, analysisEnd)

        val mag = FftDsp.realMagnitudeSpectrum(slice, minFftSize = 4_096, maxFftSize = 16_384) ?: return null
        val fftSize = mag.size * 2
        val hzPerBin = sampleRate / fftSize.toDouble()
        val noteCount = MIDI_HIGH - MIDI_LOW + 1
        val noteEnergy = DoubleArray(noteCount)

        for (idx in 0 until noteCount) {
            val midi = MIDI_LOW + idx
            val freq = Pitch.frequency(midi, reference = reference)
            val lowHz = freq * 2.0.pow(-0.42 / 12.0)
            val highHz = freq * 2.0.pow(0.42 / 12.0)
            val binLo = maxOf(1, floor(lowHz / hzPerBin).toInt())
            val binHi = minOf(mag.size - 1, ceil(highHz / hzPerBin).toInt())
            if (binLo > binHi) continue
            var localMax = 0.0
            for (b in binLo..binHi) {
                val m = mag[b].toDouble()
                if (m > localMax) localMax = m
            }
            noteEnergy[idx] = localMax
        }

        val cleaned = noteEnergy.copyOf()
        for (idx in 0 until noteCount) {
            val base = cleaned[idx]
            if (base <= 0.0) continue
            for ((offset, weight) in HARMONIC_SUPPRESSION) {
                val target = idx + offset
                if (target < noteCount) {
                    cleaned[target] = maxOf(0.0, cleaned[target] - weight * base)
                }
            }
        }

        val sortedEnergy = cleaned.sortedArrayDescending()
        val totalEnergy = sortedEnergy.sum()
        if (totalEnergy <= 1e-6) return null
        val topMean = (sortedEnergy[0] + sortedEnergy[1] + sortedEnergy[2] + sortedEnergy[3]) / 4.0
        val medianEnergy = sortedEnergy[noteCount / 2]
        val peakyEnough = if (medianEnergy == 0.0) topMean > 0.01 else (topMean / medianEnergy) > 2.2
        if (!peakyEnough) return null

        val bins = FloatArray(12)
        for (idx in 0 until noteCount) {
            val midi = MIDI_LOW + idx
            val pc = ((midi % 12) + 12) % 12
            val e = cleaned[idx].pow(0.85)
            bins[pc] += e.toFloat()
        }

        var binNormSq = 0.0f
        for (v in bins) binNormSq += v * v
        val norm = sqrt(binNormSq)
        if (norm <= 1e-6f) return null
        for (i in bins.indices) {
            bins[i] /= norm
        }

        val sortedBins = bins.sortedDescending()
        val top4Energy = sortedBins.take(4).fold(0.0f) { acc, v -> acc + v * v }
        if (top4Energy <= 0.56f || sortedBins[0] <= 0.32f) return null

        val stroke = detectStroke(samples = samples, onset = onset, sampleRate = sampleRate)
        val confidence = ((top4Energy - 0.50f) / 0.45f).coerceIn(0.0f, 1.0f)
        return ChromaFrame(
            bins = bins,
            detectedStroke = stroke,
            confidence = confidence
        )
    }

    fun analyze(
        samples: List<Float>,
        sampleRate: Double,
        reference: Int = 440
    ): ChromaFrame? = analyze(samples.toFloatArray(), sampleRate, reference)

    /**
     * Multi-harmonic per-MIDI (40..76) fundamental energy analyzer for real-time mistake pinpointing.
     * Separates true plucked strings from octave/twelfth overtone shadows (e.g. C4 on D2·P1 vs 2nd
     * harmonic of C3 on D5·P3) and recovers Helmholtz-attenuated low bass fundamentals (MIDI 40..44).
     */
    fun analyzeWithNoteEnergies(
        samples: FloatArray,
        sampleRate: Double,
        reference: Int = 440
    ): NoteEnergyAnalysis? {
        if (!sampleRate.isFinite() || sampleRate < 4_000.0 || samples.size < 256) return null

        var sumSq = 0.0
        var peak = 0.0f
        for (s in samples) {
            sumSq += (s * s).toDouble()
            val a = abs(s)
            if (a > peak) peak = a
        }
        val power = (sumSq / samples.size.toDouble()).toFloat()
        if (!power.isFinite() || power <= MIN_POWER || peak <= MIN_PEAK) return null

        val onsetThreshold = peak * 0.05f
        var onset = 0
        for (i in samples.indices) {
            if (abs(samples[i]) >= onsetThreshold) {
                onset = i
                break
            }
        }
        if (samples.size - onset < 256) onset = 0

        val maxAnalysisFrames = (sampleRate * 0.28).roundToInt()
        val analysisEnd = minOf(samples.size, onset + maxOf(256, maxAnalysisFrames))
        val slice = samples.copyOfRange(onset, analysisEnd)

        val mag = FftDsp.realMagnitudeSpectrum(slice, minFftSize = 4_096, maxFftSize = 16_384) ?: return null
        val fftSize = mag.size * 2
        val hzPerBin = sampleRate / fftSize.toDouble()
        val nyquistLimit = sampleRate * 0.46
        val loFactor = 2.0.pow(-0.38 / 12.0)
        val hiFactor = 2.0.pow(0.38 / 12.0)
        val noteCount = MIDI_HIGH - MIDI_LOW + 1

        fun peakAt(freqHz: Double): Double {
            if (freqHz <= 20.0 || freqHz >= nyquistLimit) return 0.0
            val binLo = maxOf(1, floor(freqHz * loFactor / hzPerBin).toInt())
            val binHi = minOf(mag.size - 1, ceil(freqHz * hiFactor / hzPerBin).toInt())
            if (binLo > binHi) return 0.0
            var localMax = 0.0
            for (b in binLo..binHi) {
                val m = mag[b].toDouble()
                if (m > localMax) localMax = m
            }
            return localMax
        }

        val partials = Array(noteCount) { DoubleArray(10) }
        val gatedBase = DoubleArray(noteCount)
        var maxH1 = 0.0

        for (idx in 0 until noteCount) {
            val f0 = Pitch.frequency(MIDI_LOW + idx, reference = reference)
            for (k in 1..9) {
                partials[idx][k] = peakAt(f0 * k.toDouble())
            }
            val p1 = partials[idx][1]
            val p2 = partials[idx][2]
            val p3 = partials[idx][3]
            if (p1 > maxH1) maxH1 = p1
            gatedBase[idx] = sqrt(p1 * (p1 + 0.55 * p2 + 0.45 * p3))
        }
        if (maxH1 <= 1e-6) return null

        // Build standard 12-bin ChromaFrame (falling back cleanly on sparse partial chords)
        val standardChroma = analyze(samples = samples, sampleRate = sampleRate, reference = reference)
        val chromaFrame = standardChroma ?: run {
            val cleaned = DoubleArray(noteCount) { idx -> partials[idx][1] }
            for (idx in 0 until noteCount) {
                val base = cleaned[idx]
                if (base <= 0.0) continue
                for ((offset, weight) in HARMONIC_SUPPRESSION) {
                    val target = idx + offset
                    if (target < noteCount) {
                        cleaned[target] = maxOf(0.0, cleaned[target] - weight * base)
                    }
                }
            }
            val bins = FloatArray(12)
            for (idx in 0 until noteCount) {
                val midi = MIDI_LOW + idx
                val pc = ((midi % 12) + 12) % 12
                bins[pc] += cleaned[idx].pow(0.85).toFloat()
            }
            var binNormSq = 0.0f
            for (v in bins) binNormSq += v * v
            val norm = sqrt(binNormSq)
            if (norm <= 1e-6f) return null
            for (i in bins.indices) bins[i] /= norm
            val stroke = detectStroke(samples = samples, onset = onset, sampleRate = sampleRate)
            ChromaFrame(bins = bins, detectedStroke = stroke, confidence = 0.45f)
        }

        val maxGated = maxOf(1e-6, gatedBase.maxOrNull() ?: 1.0)
        val rawEnergies = DoubleArray(noteCount)

        for (idx in 0 until noteCount) {
            val midi = MIDI_LOW + idx
            var p1 = partials[idx][1]
            var p2 = partials[idx][2]
            val p3 = partials[idx][3]
            val p4 = partials[idx][4]

            // Cancel 12th overtone (m - 19): its h3 -> p1, h6 -> p2
            if (idx >= 19 && gatedBase[idx - 19] > 0.12 * maxGated) {
                val sub19 = partials[idx - 19]
                val estH3 = maxOf(0.72 * sub19[1], 0.52 * (sub19[2] + sub19[4]))
                val estH6 = 0.52 * (sub19[5] + sub19[7])
                p1 = maxOf(0.0, p1 - estH3)
                p2 = maxOf(0.0, p2 - estH6)
            }

            // Cancel double-octave overtone (m - 24): its h4 -> p1, h8 -> p2
            if (idx >= 24 && gatedBase[idx - 24] > 0.12 * maxGated) {
                val sub24 = partials[idx - 24]
                val estH4 = 0.52 * (sub24[3] + sub24[5])
                val estH8 = 0.52 * (sub24[7] + sub24[9])
                p1 = maxOf(0.0, p1 - estH4)
                p2 = maxOf(0.0, p2 - estH8)
            }

            // Cancel lower-octave overtone (m - 12) using sub's uncontaminated odd harmonics (1, 3, 5, 7, 9),
            // clamping sub[5..9] by natural string rolloff so major-10th chord tones (+28st) never inflate sub[5]
            if (idx >= 12 && gatedBase[idx - 12] > 0.12 * maxGated) {
                val sub = partials[idx - 12]
                val s1 = sub[1]
                val s3 = minOf(sub[3], 1.35 * maxOf(s1, 0.25 * sub[2]))
                val s5 = minOf(sub[5], 0.68 * s3)
                val s7 = minOf(sub[7], 0.35 * s5)
                val s9 = minOf(sub[9], 0.90 * s7)

                val estH2 = 1.04 * s1 + 0.90 * s3
                val estH4 = 0.60 * s3 + 0.72 * s5
                val estH6 = 0.68 * s5 + 0.68 * s7
                val estH8 = 0.52 * s7 + 0.52 * s9

                val c1 = maxOf(0.0, p1 - estH2)
                val c2 = maxOf(0.0, p2 - estH4)
                val c3 = maxOf(0.0, p3 - estH6)
                val c4 = maxOf(0.0, p4 - estH8)
                rawEnergies[idx] = 0.55 * c1 + 0.75 * c2 + 0.90 * c3 + 1.10 * c4
            } else {
                // Fundamental-gated energy prevents upper-octave notes from leaking downward into silent bass strings
                val base = sqrt(p1 * (p1 + 0.55 * p2 + 0.45 * p3 + 0.25 * p4))
                // Compensate acoustic top-plate rolloff below ~105 Hz Helmholtz port (E2..G#2) when p1 is genuinely present
                rawEnergies[idx] = if (midi <= 44) base * 2.85 else base
            }
        }

        val maxEnergy = rawEnergies.maxOrNull() ?: 0.0
        val energyMap = LinkedHashMap<Int, Float>(noteCount)
        if (maxEnergy <= 1e-6) {
            for (idx in 0 until noteCount) {
                energyMap[MIDI_LOW + idx] = 0.0f
            }
        } else {
            for (idx in 0 until noteCount) {
                energyMap[MIDI_LOW + idx] = (rawEnergies[idx] / maxEnergy).toFloat().coerceIn(0.0f, 1.0f)
            }
        }
        return NoteEnergyAnalysis(
            chroma = chromaFrame,
            midiEnergies = energyMap
        )
    }

    fun analyzeWithNoteEnergies(
        samples: List<Float>,
        sampleRate: Double,
        reference: Int = 440
    ): NoteEnergyAnalysis? = analyzeWithNoteEnergies(samples.toFloatArray(), sampleRate, reference)

    fun analyzeNoteEnergies(
        samples: FloatArray,
        sampleRate: Double,
        reference: Int = 440
    ): NoteEnergyAnalysis? = analyzeWithNoteEnergies(samples, sampleRate, reference)

    fun pitchClasses(
        frets: List<Int?>,
        tuning: List<Int> = GuitarTuning.STANDARD.pitches
    ): Set<Int> {
        val result = linkedSetOf<Int>()
        for (index in frets.indices) {
            if (index >= tuning.size) break
            val fret = frets[index] ?: continue
            if (fret < 0) continue
            val midi = tuning[index] + fret
            result.add(((midi % 12) + 12) % 12)
        }
        return result
    }

    fun score(chroma: List<Float>, pitchClasses: Set<Int>): Float {
        if (chroma.size != 12 || pitchClasses.isEmpty()) return 0.0f
        var normSq = 0.0f
        for (v in chroma) normSq += v * v
        val norm = sqrt(normSq)
        if (norm <= 1e-6f) return 0.0f

        var matchedSum = 0.0f
        var minTone = 1.0f
        for (pc in pitchClasses) {
            if (pc !in 0..11) continue
            val value = maxOf(0.0f, chroma[pc]) / norm
            matchedSum += value
            if (value < minTone) minTone = value
        }
        val templateNorm = sqrt(pitchClasses.size.toFloat())
        val cosine = matchedSum / templateNorm
        val expectedTone = 1.0f / templateNorm
        val coverage = minOf(1.0f, minTone / (0.35f * expectedTone))
        val combined = cosine * (0.55f + 0.45f * coverage)
        return combined.coerceIn(0.0f, 1.0f)
    }

    fun score(chroma: FloatArray, pitchClasses: Set<Int>): Float =
        score(chroma.toList(), pitchClasses)

    fun matches(
        chroma: List<Float>,
        pitchClasses: Set<Int>,
        threshold: Float = 0.50f
    ): ChordMatchResult {
        val s = score(chroma, pitchClasses)
        return ChordMatchResult(matched = s >= threshold, score = s)
    }

    fun matches(
        chroma: FloatArray,
        pitchClasses: Set<Int>,
        threshold: Float = 0.50f
    ): ChordMatchResult = matches(chroma.toList(), pitchClasses, threshold)

    fun bestMatch(
        chroma: List<Float>,
        candidates: List<Pair<String, Set<Int>>>,
        threshold: Float = 0.50f
    ): NamedChordMatch? {
        var best: NamedChordMatch? = null
        for ((name, pcs) in candidates) {
            val s = score(chroma, pcs)
            if (s >= threshold && (best == null || s > best.score)) {
                best = NamedChordMatch(name = name, score = s)
            }
        }
        return best
    }

    fun detectStroke(
        samples: FloatArray,
        onset: Int = 0,
        sampleRate: Double
    ): String? {
        val safeOnset = onset.coerceAtLeast(0)
        val subLen = (sampleRate * 0.028).roundToInt()
        if (subLen < 64 || samples.size - safeOnset < subLen * 2) return null

        val sub1 = samples.copyOfRange(safeOnset, safeOnset + subLen)
        val sub2 = samples.copyOfRange(safeOnset + subLen, safeOnset + subLen * 2)

        val mag1 = FftDsp.realMagnitudeSpectrum(sub1, minFftSize = 1_024, maxFftSize = 4_096) ?: return null
        val mag2 = FftDsp.realMagnitudeSpectrum(sub2, minFftSize = 1_024, maxFftSize = 4_096) ?: return null

        val hzPerBin1 = sampleRate / (mag1.size * 2).toDouble()
        val hzPerBin2 = sampleRate / (mag2.size * 2).toDouble()

        fun bandEnergies(mag: FloatArray, hzPerBin: Double): Pair<Double, Double> {
            val lowLo = maxOf(1, floor(70.0 / hzPerBin).toInt())
            val lowHi = minOf(mag.size - 1, ceil(185.0 / hzPerBin).toInt())
            val highLo = maxOf(1, floor(245.0 / hzPerBin).toInt())
            val highHi = minOf(mag.size - 1, ceil(2_200.0 / hzPerBin).toInt())
            var lowE = 0.0
            if (lowLo <= lowHi) {
                for (b in lowLo..lowHi) {
                    val m = mag[b].toDouble()
                    lowE += m * m
                }
            }
            var highE = 0.0
            if (highLo <= highHi) {
                for (b in highLo..highHi) {
                    val m = mag[b].toDouble()
                    highE += m * m
                }
            }
            return lowE to highE
        }

        val (low1, high1) = bandEnergies(mag1, hzPerBin1)
        val (low2, high2) = bandEnergies(mag2, hzPerBin2)
        if (low1 + high1 <= 1e-6 || low2 + high2 <= 1e-6) return null

        val eps = 1e-6
        val logOdds1 = ln((high1 + eps) / (low1 + eps))
        val logOdds2 = ln((high2 + eps) / (low2 + eps))
        val slope = logOdds2 - logOdds1
        return when {
            slope > 0.25 -> "d"
            slope < -0.25 -> "u"
            else -> null
        }
    }

    fun detectStroke(previousBins: FloatArray?, currentBins: FloatArray): String? {
        if (previousBins == null || previousBins.size != 12 || currentBins.size != 12) return null
        // Bass guitar open strings E(4), A(9), D(2) vs treble G(7), B(11), high-E/C/F#(0, 6)
        val bassPcs = intArrayOf(4, 9, 2)
        val treblePcs = intArrayOf(7, 11, 0, 6)
        var prevBass = 0.0
        var currBass = 0.0
        for (pc in bassPcs) {
            prevBass += previousBins[pc].toDouble()
            currBass += currentBins[pc].toDouble()
        }
        var prevTreble = 0.0
        var currTreble = 0.0
        for (pc in treblePcs) {
            prevTreble += previousBins[pc].toDouble()
            currTreble += currentBins[pc].toDouble()
        }
        val eps = 1e-4
        val prevRatio = ln((prevTreble + eps) / (prevBass + eps))
        val currRatio = ln((currTreble + eps) / (currBass + eps))
        val delta = currRatio - prevRatio
        return when {
            delta > 0.12 -> "d"
            delta < -0.12 -> "u"
            else -> null
        }
    }
}
