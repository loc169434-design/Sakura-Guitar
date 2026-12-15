package com.locnguyen.sakuraguitar.core.audio

data class PitchReading(
    val frequency: Double,
    val confidence: Double
)

object PitchDetector {
    private const val MIN_SAMPLE_RATE = 4_000.0
    private const val MAX_FREQUENCY_HZ = 1_250.0
    private const val MIN_FREQUENCY_HZ = 65.0
    private const val MIN_SIGNAL_POWER = 0.000_004f
    private const val YIN_THRESHOLD = 0.13f

    /**
     * YIN fundamental pitch estimator with cumulative mean normalized difference
     * and parabolic interpolation around the first local minimum below 0.13.
     */
    fun estimate(samples: FloatArray, sampleRate: Double): PitchReading? {
        if (!sampleRate.isFinite() || sampleRate < MIN_SAMPLE_RATE) return null
        val minLag = (sampleRate / MAX_FREQUENCY_HZ).toInt().coerceAtLeast(2)
        val maxLag = (sampleRate / MIN_FREQUENCY_HZ).toInt()
        val window = samples.size - maxLag - 1
        if (window < maxLag * 2) return null

        var sumSqAll = 0.0
        for (s in samples) {
            sumSqAll += (s * s).toDouble()
        }
        val power = (sumSqAll / samples.size.toDouble()).toFloat()
        if (power <= MIN_SIGNAL_POWER) return null

        val difference = FloatArray(maxLag + 2) { 1.0f }
        var cumulative = 0.0
        for (lag in 1..(maxLag + 1)) {
            var sum = 0.0
            for (i in 0 until window) {
                val delta = samples[i] - samples[i + lag]
                sum += (delta * delta).toDouble()
            }
            cumulative += sum
            if (cumulative > 0.0) {
                difference[lag] = ((sum * lag.toDouble()) / cumulative).toFloat()
            }
        }

        var selectedLag = -1
        for (lag in minLag..maxLag) {
            val curr = difference[lag]
            if (curr < YIN_THRESHOLD && curr <= difference[lag - 1] && curr <= difference[lag + 1]) {
                selectedLag = lag
                break
            }
        }
        if (selectedLag < 0) return null

        val left = difference[selectedLag - 1].toDouble()
        val middle = difference[selectedLag].toDouble()
        val right = difference[selectedLag + 1].toDouble()
        val curvature = left - 2.0 * middle + right
        val correction = if (curvature > 0.0) 0.5 * (left - right) / curvature else 0.0
        val refinedLag = selectedLag.toDouble() + correction
        if (refinedLag <= 0.0) return null

        return PitchReading(
            frequency = sampleRate / refinedLag,
            confidence = (1.0 - middle).coerceIn(0.0, 1.0)
        )
    }

    fun estimate(samples: List<Float>, sampleRate: Double): PitchReading? =
        estimate(samples.toFloatArray(), sampleRate)
}
