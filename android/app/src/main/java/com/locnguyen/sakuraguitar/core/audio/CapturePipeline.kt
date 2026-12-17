package com.locnguyen.sakuraguitar.core.audio

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

/** A frame and its attack use the monotonic clock of the recording device, in seconds. */
data class CaptureAnalysisFrame(
    val sessionId: Long,
    val sampleIndex: Long,
    val captureTime: Double,
    val referenceA4: Int,
    val reading: PitchReading?,
    val chroma: ChromaFrame?,
    val overlapProbability: Float?,
    val attackId: Long?,
    val attackSampleIndex: Long?,
    val attackTime: Double?,
    val discontinuity: Boolean
)

/**
 * Streaming, causal windowed-sinc resampler. The symmetric FIR has a delay of
 * RADIUS input samples. Integer phase accumulation preserves partial blocks.
 */
class CaptureResampler(val inputRate: Int) {
    companion object {
        const val OUTPUT_RATE = 12_000
        const val RADIUS = 96
        private const val TAPS = RADIUS * 2 + 1
        private const val BETA = 8.6
    }

    private val phaseCount = min(1024, OUTPUT_RATE / gcd(inputRate, OUTPUT_RATE))
    private val kernels: Array<FloatArray>
    private val history = FloatArray(TAPS)
    private var historyHead = 0
    private var inputIndex = 0L
    private var nextInputIndex = 0L
    private var phase = 0
    private var outputIndex = 0L

    init {
        require(inputRate in 8_000..192_000)
        val cutoff = min(5_400.0, inputRate * 0.45) / inputRate
        val windowDenominator = besselI0(BETA)
        kernels = Array(phaseCount) { p ->
            val fraction = p.toDouble() / phaseCount
            val kernel = FloatArray(TAPS)
            var sum = 0.0
            for (k in 0 until TAPS) {
                val distance = RADIUS - k - fraction
                val x = distance / RADIUS
                val window = if (abs(x) > 1.0) 0.0 else besselI0(BETA * sqrt(max(0.0, 1.0 - x * x))) / windowDenominator
                val sinc = if (abs(distance) < 1e-12) 2 * cutoff else sin(2 * PI * cutoff * distance) / (PI * distance)
                val value = sinc * window
                kernel[k] = value.toFloat()
                sum += value
            }
            for (k in kernel.indices) kernel[k] = (kernel[k] / sum).toFloat()
            kernel
        }
    }

    /** Start a new contiguous interval at an absolute input sample index. */
    fun reset(startIndex: Long = 0) {
        require(startIndex >= 0)
        history.fill(0f)
        historyHead = 0
        inputIndex = startIndex
        outputIndex = (startIndex * OUTPUT_RATE + inputRate - 1) / inputRate
        val numerator = outputIndex * inputRate
        nextInputIndex = numerator / OUTPUT_RATE
        phase = (numerator % OUTPUT_RATE).toInt()
    }

    fun process(samples: FloatArray, count: Int = samples.size, emit: (Float, Long) -> Unit) {
        require(count in 0..samples.size)
        for (i in 0 until count) {
            history[historyHead] = samples[i]
            while (nextInputIndex == inputIndex) {
                val kernel = kernels[phase * phaseCount / OUTPUT_RATE]
                var value = 0f
                var cursor = historyHead
                for (k in 0 until TAPS) {
                    value += history[cursor] * kernel[k]
                    if (--cursor < 0) cursor = TAPS - 1
                }
                emit(value, outputIndex)
                outputIndex++
                phase += inputRate
                nextInputIndex += phase / OUTPUT_RATE
                phase %= OUTPUT_RATE
            }
            if (++historyHead == TAPS) historyHead = 0
            inputIndex++
        }
    }

    private fun gcd(a: Int, b: Int): Int {
        require(a > 0 && b > 0)
        var x = a
        var y = b
        while (y != 0) { val r = x % y; x = y; y = r }
        return x
    }

    private fun besselI0(x: Double): Double {
        val z = x * x / 4
        var term = 1.0
        var sum = 1.0
        for (k in 1..40) {
            term *= z / (k.toDouble() * k)
            sum += term
            if (term < sum * 1e-15) break
        }
        return sum
    }
}

/**
 * Runs only on the analysis worker. Windows are in 12 kHz samples and are
 * clipped at the latest attack. The input clock origin is monotonic seconds.
 */
class CapturePipeline(private val inputRate: Int, private val sessionId: Long) {
    companion object {
        const val RATE = CaptureResampler.OUTPUT_RATE
        const val MODEL_WINDOW = 840
        const val CHROMA_WINDOW = 3_120
        private const val STEP = 540
        private const val ENVELOPE = 120
    }

    data class Window(
        val sampleIndex: Long,
        val captureTime: Double,
        val pitchSamples: FloatArray,
        val chromaSamples: FloatArray,
        val attackId: Long?,
        val attackSampleIndex: Long?,
        val attackTime: Double?,
        val discontinuity: Boolean
    )

    private val resampler = CaptureResampler(inputRate)
    private val ring = FloatArray(CHROMA_WINDOW)
    private val pitchWindow = FloatArray(MODEL_WINDOW)
    private var head = 0
    private var count = 0
    private var sinceAnalysis = 0
    private var envelopeCount = 0
    private var envelopePower = 0f
    private var previousRms = 0f
    private var noiseFloor = 0.005f
    private var attackId = 0L
    private var attackIndex: Long? = null
    private var origin = 0.0
    private var pendingDiscontinuity = true
    private var firstAttackIndex = 0L

    fun reset(inputStart: Long, clockOrigin: Double) {
        resampler.reset(inputStart)
        head = 0
        count = 0
        sinceAnalysis = 0
        envelopeCount = 0
        envelopePower = 0f
        previousRms = 0f
        noiseFloor = 0.005f
        attackIndex = null
        origin = clockOrigin
        pendingDiscontinuity = true
        firstAttackIndex = (inputStart * RATE + inputRate - 1) / inputRate + 2 * ENVELOPE
    }

    private fun time(index: Long): Double =
        origin + index.toDouble() / RATE - CaptureResampler.RADIUS.toDouble() / inputRate

    private fun copyTail(target: FloatArray, size: Int): FloatArray {
        val start = (head - size + ring.size) % ring.size
        val firstSpan = min(size, ring.size - start)
        System.arraycopy(ring, start, target, 0, firstSpan)
        if (firstSpan < size) {
            System.arraycopy(ring, 0, target, firstSpan, size - firstSpan)
        }
        return target
    }

    fun process(samples: FloatArray, count: Int = samples.size, emit: (Window) -> Unit) {
        resampler.process(samples, count) { sample, index ->
            ring[head] = sample
            head = (head + 1) % ring.size
            if (this.count < ring.size) this.count++
            sinceAnalysis++
            envelopePower += sample * sample
            if (++envelopeCount == ENVELOPE) {
                val rms = sqrt(envelopePower / ENVELOPE)
                val threshold = max(0.012f, noiseFloor * 3)
                if (rms < threshold) noiseFloor = noiseFloor * 0.98f + rms * 0.02f
                val blockStart = index - ENVELOPE + 1
                val last = attackIndex
                if (blockStart >= firstAttackIndex && rms > threshold && rms > max(previousRms * 1.65f, previousRms + 0.006f) &&
                    (last == null || blockStart - last >= RATE * 0.12)) {
                    attackId++
                    attackIndex = blockStart
                }
                previousRms = rms
                envelopeCount = 0
                envelopePower = 0f
            }
            if (this.count >= MODEL_WINDOW && sinceAnalysis >= STEP) {
                val attack = attackIndex
                val available = if (attack == null) this.count else min(this.count.toLong(), index - attack + 1).toInt()
                if (available >= MODEL_WINDOW) {
                    sinceAnalysis = 0
                    val chroma = copyTail(FloatArray(available), available)
                    System.arraycopy(chroma, available - MODEL_WINDOW, pitchWindow, 0, MODEL_WINDOW)
                    emit(Window(index, time(index), pitchWindow, chroma,
                        if (attack == null) null else attackId, attack, attack?.let(::time), pendingDiscontinuity))
                    pendingDiscontinuity = false
                }
            }
        }
    }

    fun frame(window: Window, referenceA4: Int, reading: PitchReading?, chroma: ChromaFrame?, overlap: Float?) =
        CaptureAnalysisFrame(sessionId, window.sampleIndex, window.captureTime, referenceA4, reading, chroma,
            overlap, window.attackId, window.attackSampleIndex, window.attackTime, window.discontinuity)
}
