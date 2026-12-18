package com.loctandev.sakuraguitar

import com.loctandev.sakuraguitar.core.audio.CapturePipeline
import com.loctandev.sakuraguitar.core.audio.CaptureResampler
import com.loctandev.sakuraguitar.core.audio.CoachAudioModel
import com.loctandev.sakuraguitar.core.audio.PitchDetector
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.log2
import kotlin.math.log10
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

class CapturePipelineTest {
    private fun root(): File = generateSequence(File(System.getProperty("user.dir")).absoluteFile) { it.parentFile }
        .first { File(it, "shared/fixtures/phase26/capture.json").isFile }

    private fun fixture(): JSONObject = JSONObject(File(root(), "shared/fixtures/phase26/capture.json").readText())

    @Test fun resamplingIsIndependentOfBlockBoundariesAndPreservesClock() {
        val data = fixture()
        val rates = data.getJSONArray("inputRates")
        val chunks = data.getJSONArray("chunks")
        for (r in 0 until rates.length()) {
            val rate = rates.getInt(r)
            val input = FloatArray(rate / 5) { index ->
                val t = index.toDouble() / rate
                (0.2 * sin(2 * PI * 110 * t) + 0.1 * sin(2 * PI * 987 * t)).toFloat()
            }
            val resampler = CaptureResampler(rate)
            fun convert(sizes: IntArray): FloatArray {
                resampler.reset()
                val result = ArrayList<Float>()
                var cursor = 0
                var part = 0
                while (cursor < input.size) {
                    val end = minOf(input.size, cursor + sizes[part++ % sizes.size])
                    resampler.process(input.copyOfRange(cursor, end)) { value, index ->
                        assertEquals(result.size.toLong(), index)
                        result.add(value)
                    }
                    cursor = end
                }
                return result.toFloatArray()
            }
            val baseline = convert(intArrayOf(input.size))
            val sizes = (0 until chunks.length()).map { intArrayOf(chunks.getInt(it)) } +
                listOf(intArrayOf(31, 2048, 3, 127, 511))
            for (size in sizes) {
                val actual = convert(size)
                assertEquals(baseline.size, actual.size)
                assertTrue(actual.indices.all { abs(actual[it] - baseline[it]) <= 0.00001f })
            }

            // Check clock phase at an absolute index ten minutes into capture.
            val start = rate * 600L + 17
            resampler.reset(start)
            var next = (start * 12_000 + rate - 1) / rate
            resampler.process(FloatArray(4096)) { _, index -> assertEquals(next++, index) }
            assertEquals(((start + 4096) * 12_000 + rate - 1) / rate, next)
        }
    }

    @Test fun stopbandAttenuation() {
        val data = fixture()
        val rates = data.getJSONArray("inputRates")
        val frequencies = data.getJSONArray("stopbandHz")
        for (r in 0 until rates.length()) {
            val rate = rates.getInt(r)
            val resampler = CaptureResampler(rate)
            for (f in 0 until frequencies.length()) {
                val frequency = frequencies.getInt(f)
                val signal = FloatArray(rate / 10) { sin(2 * PI * frequency * it / rate).toFloat() }
                var power = 0.0
                var count = 0
                resampler.reset()
                resampler.process(signal) { value, index ->
                    if (index > 200) {
                        power += (value * value).toDouble()
                        count++
                    }
                }
                val attenuation = 20 * log10(maxOf(1e-12, sqrt(power / count) * sqrt(2.0)))
                assertTrue("Stopband at ${frequency} Hz: ${attenuation} dB", attenuation < -60)
            }
        }
    }

    @Test fun pitchAndModelUseTheSame840SampleWindow() {
        val data = fixture()
        val references = data.getJSONArray("referenceA4")
        val midis = data.getJSONArray("openMidi")
        val offsets = data.getJSONArray("centOffsets")
        for (a in 0 until references.length()) for (m in 0 until midis.length()) for (c in 0 until offsets.length()) {
            val frequency = references.getInt(a) * 2.0.pow((midis.getInt(m) - 69 + offsets.getDouble(c) / 100) / 12)
            val samples = FloatArray(840) { index ->
                val phase = 2 * PI * frequency * index / 12_000
                (0.2 * (sin(phase) + 0.55 * sin(2 * phase))).toFloat()
            }
            val pitch = PitchDetector.estimate(samples, 12_000.0)
            assertTrue("Missing pitch for $frequency", pitch != null)
            assertTrue(abs(1200 * log2(pitch!!.frequency / frequency)) <= 5)
        }
        assertNull(PitchDetector.estimate(FloatArray(840), 12_000.0))
        val model = CoachAudioModel.loadFromJson(File(root(), "android/app/src/main/assets/coach-model.json").readText())!!
        val cases = data.getJSONArray("modelCases")
        for (c in 0 until cases.length()) {
            val case = cases.getJSONObject(c)
            val tones = case.getJSONArray("tonesHz")
            val harmonic = case.getDouble("harmonic")
            val samples = FloatArray(840) { index ->
                var sum = 0.0
                for (t in 0 until tones.length()) {
                    val phase = 2 * PI * tones.getDouble(t) * index / 12_000
                    sum += sin(phase) + harmonic * sin(2 * phase)
                }
                (0.25 * sum / tones.length()).toFloat()
            }
            assertTrue(abs((model.overlapProbability(samples) ?: -1f) - case.getDouble("probability")) <= 0.001)
        }
        assertNull(model.overlapProbability(FloatArray(840)))
    }

    @Test fun repeatedAttacksAndDiscontinuity() {
        val rate = 48_000
        val samples = FloatArray(rate * 7 / 10) { index ->
            val t = index.toDouble() / rate
            val onset = if (t < 0.04) null else if (t < 0.36) 0.04 else 0.36
            if (onset == null) 0f else {
                val elapsed = t - onset
                (0.25 * exp(-elapsed / 0.16) * sin(2 * PI * 110 * elapsed)).toFloat()
            }
        }
        val pipeline = CapturePipeline(rate, 7)
        pipeline.reset(0, 100.0)
        val attacks = mutableMapOf<Long, Double>()
        var first = true
        pipeline.process(samples) { window ->
            assertEquals(first, window.discontinuity)
            first = false
            if (window.attackId != null && window.attackTime != null) attacks[window.attackId] = window.attackTime
            assertEquals(840, window.pitchSamples.size)
            assertTrue(window.chromaSamples.size <= 3120)
        }
        val times = attacks.values.sorted()
        assertEquals(2, times.size)
        assertTrue(abs(times[0] - 100.04) < 0.02 && abs(times[1] - 100.36) < 0.02)
        pipeline.reset(samples.size.toLong(), 100.0)
        var gapSeen = false
        pipeline.process(samples) { window ->
            if (!gapSeen) { assertTrue(window.discontinuity); gapSeen = true }
        }
        assertTrue(gapSeen)
    }
}
