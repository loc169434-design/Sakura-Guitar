package com.locnguyen.sakuraguitar.core.audio

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin

internal object FftDsp {
    /**
     * Pure Kotlin radix-2 Cooley-Tukey FFT returning half-spectrum magnitudes (size = fftSize / 2)
     * with Hann windowing, matching Apple Accelerate vDSP_hann_window + vDSP_fft_zrip.
     */
    fun realMagnitudeSpectrum(
        input: FloatArray,
        minFftSize: Int,
        maxFftSize: Int
    ): FloatArray? {
        val count = input.size
        if (count < 64) return null

        var fftSize = minFftSize
        while (fftSize < count * 2 && fftSize < maxFftSize) {
            fftSize *= 2
        }
        fftSize = fftSize.coerceIn(minFftSize, maxFftSize)
        if (fftSize and (fftSize - 1) != 0) return null

        val real = FloatArray(fftSize)
        val imag = FloatArray(fftSize)
        val copyCount = minOf(count, fftSize)

        // Normalized Hann window matching vDSP_HANN_NORM (~0.5 * (1 - cos(2*pi*n/N)) * sqrt(8/3) or standard Hann;
        // note all downstream chroma/stroke metrics use relative ratios & L2 normalization, so scale cancels cleanly)
        val denom = count.toDouble()
        for (i in 0 until copyCount) {
            val hann = (0.5 * (1.0 - cos(2.0 * PI * i.toDouble() / denom))).toFloat()
            real[i] = input[i] * hann
        }

        fftInPlace(real, imag)

        val halfN = fftSize / 2
        val magnitudes = FloatArray(halfN)
        magnitudes[0] = kotlin.math.abs(real[0])
        for (k in 1 until halfN) {
            magnitudes[k] = hypot(real[k].toDouble(), imag[k].toDouble()).toFloat()
        }
        return magnitudes
    }

    fun powerHalfSpectrum(real: FloatArray, imag: FloatArray): FloatArray {
        fftInPlace(real, imag)
        val halfN = real.size / 2
        val power = FloatArray(halfN)
        for (k in 0 until halfN) {
            val re = real[k]
            val im = imag[k]
            power[k] = re * re + im * im
        }
        return power
    }

    fun fftInPlace(real: FloatArray, imag: FloatArray) {
        val n = real.size
        if (n <= 1) return

        var j = 0
        for (i in 1 until n) {
            var bit = n shr 1
            while (j and bit != 0) {
                j = j xor bit
                bit = bit shr 1
            }
            j = j xor bit
            if (i < j) {
                val tr = real[i]
                real[i] = real[j]
                real[j] = tr
                val ti = imag[i]
                imag[i] = imag[j]
                imag[j] = ti
            }
        }

        var len = 2
        while (len <= n) {
            val halfLen = len shr 1
            val angle = -2.0 * PI / len.toDouble()
            val wLenCos = cos(angle).toFloat()
            val wLenSin = sin(angle).toFloat()

            var i = 0
            while (i < n) {
                var wCos = 1.0f
                var wSin = 0.0f
                for (k in 0 until halfLen) {
                    val evenIdx = i + k
                    val oddIdx = evenIdx + halfLen
                    val uR = real[evenIdx]
                    val uI = imag[evenIdx]
                    val oR = real[oddIdx]
                    val oI = imag[oddIdx]
                    val vR = oR * wCos - oI * wSin
                    val vI = oR * wSin + oI * wCos

                    real[evenIdx] = uR + vR
                    imag[evenIdx] = uI + vI
                    real[oddIdx] = uR - vR
                    imag[oddIdx] = uI - vI

                    val nextCos = wCos * wLenCos - wSin * wLenSin
                    wSin = wCos * wLenSin + wSin * wLenCos
                    wCos = nextCos
                }
                i += len
            }
            len = len shl 1
        }
    }
}
