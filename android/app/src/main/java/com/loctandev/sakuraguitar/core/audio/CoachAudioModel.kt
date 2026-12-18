package com.loctandev.sakuraguitar.core.audio

import android.content.Context
import org.json.JSONObject
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.sqrt

/**
 * Compact MLP model trained by Tools/train_coach.py (`coach-model.json`)
 * that detects overlapping multi-string acoustic guitar resonances.
 */
class CoachAudioModel private constructor(
    private val threshold: Float,
    private val bands: IntArray,
    private val layers: List<Layer>
) {
    private class Layer(
        val weights: Array<FloatArray>,
        val biases: FloatArray
    )

    fun hearsOverlap(samples: FloatArray): Boolean {
        return isOverlap(overlapProbability(samples))
    }

    /** Reuse the probability computed for this analysis window. */
    fun isOverlap(probability: Float?): Boolean = probability != null && probability >= threshold

    fun overlapProbability(samples: FloatArray): Float? {
        if (samples.size < 2) return null
        var sumSq = 0.0
        for (s in samples) sumSq += (s * s).toDouble()
        val power = (sumSq / samples.size.toDouble()).toFloat()
        if (power <= 0.000_004f) return null

        val real = FloatArray(FFT_SIZE)
        val imag = FloatArray(FFT_SIZE)
        val scale = (samples.size - 1).toFloat() / (FRAMES - 1).toFloat()
        for (index in 0 until FRAMES) {
            val position = index.toFloat() * scale
            val left = position.toInt().coerceAtMost(samples.size - 1)
            val right = (left + 1).coerceAtMost(samples.size - 1)
            val value = samples[left] + (samples[right] - samples[left]) * (position - left.toFloat())
            real[index] = value * HANN_WINDOW[index]
        }

        val energies = FftDsp.powerHalfSpectrum(real, imag)
        val numBands = bands.size - 1
        val peaks = FloatArray(numBands)
        var maxPeak = 1e-10f
        for (b in 0 until numBands) {
            val lo = bands[b]
            val hi = maxOf(lo + 1, bands[b + 1]).coerceAtMost(energies.size)
            var localMax = 0.0f
            for (k in lo until hi) {
                if (energies[k] > localMax) localMax = energies[k]
            }
            peaks[b] = localMax
            if (localMax > maxPeak) maxPeak = localMax
        }

        val normDenom = ln(21.0).toFloat()
        var values = FloatArray(numBands) { idx ->
            (ln(1.0 + 20.0 * sqrt((peaks[idx] / maxPeak).toDouble())).toFloat()) / normDenom
        }

        layers.forEachIndexed { layerIdx, layer ->
            val prev = values
            val isOutput = layerIdx == layers.lastIndex
            val next = FloatArray(layer.biases.size)
            for (rowIdx in layer.biases.indices) {
                val row = layer.weights[rowIdx]
                var dot = layer.biases[rowIdx]
                for (c in row.indices) {
                    dot += row[c] * prev[c]
                }
                next[rowIdx] = if (isOutput) {
                    (1.0 / (1.0 + exp(-dot.toDouble()))).toFloat()
                } else {
                    maxOf(0.0f, dot)
                }
            }
            values = next
        }
        return values.firstOrNull()
    }

    companion object {
        const val ASSET_FILE_NAME = "coach-model.json"
        private const val FRAMES = 840
        private const val FFT_SIZE = 2048
        private val EXPECTED_DIMENSIONS = intArrayOf(96, 64, 24, 1)

        private val HANN_WINDOW = FloatArray(FRAMES) { index ->
            (0.5 - 0.5 * cos(2.0 * PI * index.toDouble() / (FRAMES - 1).toDouble())).toFloat()
        }

        fun loadFromAssets(context: Context): CoachAudioModel? {
            return runCatching {
                val text = context.assets.open(ASSET_FILE_NAME).bufferedReader(Charsets.UTF_8).use {
                    it.readText()
                }
                loadFromJson(text)
            }.getOrNull()
        }

        fun loadFromJson(jsonText: String): CoachAudioModel? {
            return runCatching {
                val root = JSONObject(jsonText)
                if (root.optInt("schemaVersion") != 1) return null
                val threshold = root.getDouble("threshold").toFloat()
                if (threshold !in 0.5f..1.0f) return null

                val bandsArr = root.getJSONArray("bands")
                if (bandsArr.length() != 97) return null
                val bands = IntArray(97) { bandsArr.getInt(it) }
                for (i in bands.indices) {
                    if (bands[i] !in 0 until 1024) return null
                    if (i > 0 && bands[i] < bands[i - 1]) return null
                }

                val layersArr = root.getJSONArray("layers")
                if (layersArr.length() != 3) return null
                val parsedLayers = ArrayList<Layer>(3)
                for (idx in 0 until 3) {
                    val lObj = layersArr.getJSONObject(idx)
                    val bArr = lObj.getJSONArray("biases")
                    val wArr = lObj.getJSONArray("weights")
                    val outDim = EXPECTED_DIMENSIONS[idx + 1]
                    val inDim = EXPECTED_DIMENSIONS[idx]
                    if (bArr.length() != outDim || wArr.length() != outDim) return null
                    val biases = FloatArray(outDim) { bArr.getDouble(it).toFloat() }
                    val weights = Array(outDim) { r ->
                        val rowArr = wArr.getJSONArray(r)
                        if (rowArr.length() != inDim) return null
                        FloatArray(inDim) { c -> rowArr.getDouble(c).toFloat() }
                    }
                    parsedLayers.add(Layer(weights = weights, biases = biases))
                }
                CoachAudioModel(threshold = threshold, bands = bands, layers = parsedLayers)
            }.getOrNull()
        }
    }
}
