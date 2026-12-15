package com.locnguyen.sakuraguitar.core.audio

import android.content.Context
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.Pitch
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.exp
import kotlin.math.floor
import kotlin.math.pow
import kotlin.math.roundToInt
import kotlin.math.sin

class AcousticSampleBank(bytes: ByteArray) {
    data class Zone(
        val instrument: Int,
        val keyLow: Int,
        val keyHigh: Int,
        val loopMode: Int,
        val sampleRate: Int,
        val pcmOffset: Int,
        val frameCount: Int,
        val loopStart: Int,
        val loopEnd: Int,
        val rootMidi: Float,
        val decaySec: Float,
        val gainScale: Float,
        val attackOffset: Int
    )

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

    val zones: List<Zone>
    val pcm: FloatArray

    val zoneCount: Int
        get() = zones.size

    val acousticZoneCount: Int
        get() = zones.count { it.instrument == 0 }

    val classicalZoneCount: Int
        get() = zones.count { it.instrument == 1 }

    val squeakZoneCount: Int
        get() = zones.count { it.instrument == 2 }

    init {
        require(bytes.size >= 16) { "Invalid SGAB sample bank: too short (${bytes.size} bytes)" }
        require(
            bytes[0] == 0x53.toByte() &&
                bytes[1] == 0x47.toByte() &&
                bytes[2] == 0x41.toByte() &&
                bytes[3] == 0x42.toByte()
        ) { "Invalid SGAB magic header" }

        val buffer = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
        val version = buffer.getShort(4).toInt() and 0xFFFF
        val zCount = buffer.getShort(6).toInt() and 0xFFFF
        val pcmFrames = buffer.getInt(8)
        require(version == 1 && zCount > 0 && pcmFrames > 0) {
            "Unsupported SGAB header: version=$version zones=$zCount frames=$pcmFrames"
        }

        val tableOffset = 16
        val pcmByteOffset = tableOffset + zCount * ZONE_ENTRY_BYTES
        require(pcmByteOffset + pcmFrames * 2 <= bytes.size) {
            "Truncated SGAB PCM payload"
        }

        val parsedZones = ArrayList<Zone>(zCount)
        for (i in 0 until zCount) {
            val base = tableOffset + i * ZONE_ENTRY_BYTES
            val instrument = bytes[base].toInt() and 0xFF
            val keyLow = bytes[base + 1].toInt() and 0xFF
            val keyHigh = bytes[base + 2].toInt() and 0xFF
            val loopMode = bytes[base + 3].toInt() and 0xFF
            val sampleRate = buffer.getInt(base + 4)
            val pcmOffset = buffer.getInt(base + 8)
            val frameCount = buffer.getInt(base + 12)
            val loopStart = buffer.getInt(base + 16)
            val loopEnd = buffer.getInt(base + 20)
            val rootMidi = buffer.getFloat(base + 24)
            val decaySec = buffer.getFloat(base + 28)
            val gainScale = buffer.getFloat(base + 32)
            require(pcmOffset >= 0 && frameCount >= 0 && pcmOffset + frameCount <= pcmFrames) {
                "Invalid SGAB zone #$i bounds"
            }
            parsedZones.add(
                Zone(
                    instrument = instrument,
                    keyLow = keyLow,
                    keyHigh = keyHigh,
                    loopMode = loopMode,
                    sampleRate = sampleRate,
                    pcmOffset = pcmOffset,
                    frameCount = frameCount,
                    loopStart = loopStart,
                    loopEnd = loopEnd,
                    rootMidi = rootMidi,
                    decaySec = decaySec,
                    gainScale = gainScale,
                    attackOffset = 0
                )
            )
        }

        val floatSamples = FloatArray(pcmFrames)
        val scale = 1.0f / 32768.0f
        var byteCursor = pcmByteOffset
        for (i in 0 until pcmFrames) {
            val rawShort = buffer.getShort(byteCursor)
            floatSamples[i] = rawShort.toFloat() * scale
            byteCursor += 2
        }

        this.zones = parsedZones.map { z ->
            if (z.loopMode != 1 || z.instrument == 2) {
                z
            } else {
                val off = z.pcmOffset
                val cnt = z.frameCount
                val limit = minOf(cnt, maxOf(1, z.loopStart))
                var peak = 0.0f
                for (idx in 0 until cnt) {
                    val a = abs(floatSamples[off + idx])
                    if (a > peak) peak = a
                }
                val thresh = peak * 0.10f
                var firstHit = 0
                for (idx in 0 until limit) {
                    if (abs(floatSamples[off + idx]) >= thresh) {
                        firstHit = idx
                        break
                    }
                }
                val leadIn = maxOf(0, (0.001 * z.sampleRate.toDouble()).roundToInt())
                val trim = (firstHit - leadIn).coerceIn(0, maxOf(0, limit - 8))
                z.copy(attackOffset = trim)
            }
        }
        this.pcm = floatSamples
    }

    fun renderNote(
        midi: Int,
        reference: Int = 440,
        length: Double = 1.4,
        instrument: GuitarInstrument = GuitarInstrument.ACOUSTIC,
        sampleRate: Double = PracticeSound.SAMPLE_RATE
    ): FloatArray? {
        val totalFrames = (length * sampleRate).roundToInt()
        if (totalFrames <= 0) return FloatArray(0)

        val instId = if (instrument == GuitarInstrument.ACOUSTIC) 0 else 1
        val lookupKey = midi.coerceIn(0, 108)
        val zone = selectZone(instrument = instId, key = lookupKey) ?: return null

        val offset = zone.pcmOffset
        val frameCount = zone.frameCount
        if (frameCount <= 1) return null

        val loopStart = zone.loopStart.coerceIn(0, frameCount - 2)
        val loopEnd = zone.loopEnd.coerceIn(loopStart + 1, frameCount)
        val hasLoop = zone.loopMode == 1 && loopEnd > loopStart + 8
        val loopLen = maxOf(1, loopEnd - loopStart)

        val targetHz = Pitch.frequency(midi, reference = reference).coerceIn(35.0, sampleRate * 0.42)
        val rootHz = 440.0 * 2.0.pow((zone.rootMidi.toDouble() - 69.0) / 12.0)
        val step = (zone.sampleRate.toDouble() / sampleRate) * (targetHz / rootHz)

        val effectiveTau = maxOf(
            0.25,
            zone.decaySec.toDouble() * 2.0.pow(-maxOf(0, midi - 52).toDouble() / 28.0)
        )
        val airBody = Biquad.peaking(freq = 105.0, q = 2.2, gainDb = 1.6, sampleRate = sampleRate)
        val topWood = Biquad.peaking(freq = 220.0, q = 2.0, gainDb = 1.2, sampleRate = sampleRate)
        val sparkle = Biquad.peaking(
            freq = if (instrument == GuitarInstrument.ACOUSTIC) 3_100.0 else 2_600.0,
            q = 1.4,
            gainDb = if (instrument == GuitarInstrument.ACOUSTIC) 1.8 else -1.8,
            sampleRate = sampleRate
        )

        val gain = zone.gainScale.toDouble() * 0.64
        val output = DoubleArray(totalFrames)
        var pos = zone.attackOffset.toDouble()
        var inLoop = false
        var loopEntryFrame = -1
        var peak = 0.0

        fun sampleAt(relIdx: Int, wrapInLoop: Boolean): Double {
            return if (wrapInLoop) {
                val delta = relIdx - loopStart
                val wrapped = loopStart + ((delta % loopLen) + loopLen) % loopLen
                pcm[offset + wrapped].toDouble()
            } else {
                val clamped = relIdx.coerceIn(0, frameCount - 1)
                pcm[offset + clamped].toDouble()
            }
        }

        for (frame in 0 until totalFrames) {
            if (hasLoop && pos >= loopEnd.toDouble()) {
                if (!inLoop) {
                    inLoop = true
                    loopEntryFrame = frame
                }
                val rem = (pos - loopStart.toDouble()) % loopLen.toDouble()
                pos = loopStart.toDouble() + (if (rem < 0.0) rem + loopLen.toDouble() else rem)
            } else if (!hasLoop && pos >= (frameCount - 2).toDouble()) {
                break
            }

            val idx = floor(pos).toInt()
            val t = pos - idx.toDouble()
            val t2 = t * t
            val t3 = t2 * t

            val y0 = sampleAt(idx - 1, inLoop)
            val y1 = sampleAt(idx, inLoop)
            val y2 = sampleAt(idx + 1, inLoop)
            val y3 = sampleAt(idx + 2, inLoop)

            val interp = 0.5 * (
                (2.0 * y1) +
                    (-y0 + y2) * t +
                    (2.0 * y0 - 5.0 * y1 + 4.0 * y2 - y3) * t2 +
                    (-y0 + 3.0 * y1 - 3.0 * y2 + y3) * t3
                )

            var env = minOf(1.0, (frame + 1).toDouble() / 20.0)
            if (inLoop && loopEntryFrame >= 0) {
                val loopTimeSec = (frame - loopEntryFrame).toDouble() / sampleRate
                env *= exp(-loopTimeSec / effectiveTau)
            }
            val release = minOf(1.0, (totalFrames - frame).toDouble() / 480.0)
            env *= release

            var polished = airBody.process(interp * env * gain)
            polished = topWood.process(polished)
            polished = sparkle.process(polished)

            output[frame] = polished
            val a = abs(polished)
            if (a > peak) peak = a

            pos += step
        }

        val norm = if (peak > 0.72) 0.72 / peak else 1.0
        return FloatArray(totalFrames) { i -> (output[i] * norm).toFloat() }
    }

    fun renderFretSqueak(
        fromFrets: List<Int?>?,
        toFrets: List<Int?>,
        instrument: GuitarInstrument,
        seed: Int = 0,
        sampleRate: Double = PracticeSound.SAMPLE_RATE
    ): FloatArray {
        if (fromFrets == null || fromFrets.size != 6 || toFrets.size != 6 || fromFrets == toFrets) {
            return FloatArray(0)
        }

        val woundRange = if (instrument == GuitarInstrument.ACOUSTIC) 0..3 else 0..2
        val fromFretted = woundRange.mapNotNull { idx ->
            val fret = fromFrets[idx]
            if (fret != null && fret > 0) idx to fret else null
        }
        val toFretted = woundRange.mapNotNull { idx ->
            val fret = toFrets[idx]
            if (fret != null && fret > 0) idx to fret else null
        }
        if (fromFretted.isEmpty() || toFretted.isEmpty()) return FloatArray(0)

        val fromWoundSet = fromFretted.mapTo(hashSetOf()) { "${it.first}:${it.second}" }
        val toWoundSet = toFretted.mapTo(hashSetOf()) { "${it.first}:${it.second}" }
        if (fromWoundSet == toWoundSet) return FloatArray(0)

        val avgFrom = fromFretted.map { it.second }.average()
        val avgTo = toFretted.map { it.second }.average()
        val delta = abs(avgTo - avgFrom)
        val effectiveShift = maxOf(delta, 1.4)
        if (effectiveShift < 0.5) return FloatArray(0)

        val avgStringIndex = (fromFretted.sumOf { it.first } + toFretted.sumOf { it.first }).toDouble() /
            (fromFretted.size + toFretted.size).toDouble()

        val pool = when {
            delta < 1.1 && effectiveShift <= 1.55 -> intArrayOf(4, 5)
            avgStringIndex <= 1.35 -> intArrayOf(0, 1, 4)
            else -> intArrayOf(2, 3, 4)
        }
        val selectedKey = pool[abs(seed) % pool.size]
        val zone = selectZone(instrument = 2, key = selectedKey) ?: return FloatArray(0)

        val offset = zone.pcmOffset
        val frameCount = zone.frameCount
        if (frameCount <= 16) return FloatArray(0)

        val speed = if (avgTo > avgFrom) 1.05 else 0.94
        val step = (zone.sampleRate.toDouble() / sampleRate) * speed

        val durationSec = (0.080 + 0.016 * minOf(4.5, effectiveShift)).coerceIn(0.080, 0.150)
        val maxAvailable = maxOf(1, floor((frameCount - 2).toDouble() / step).toInt())
        val totalFrames = minOf(maxOf(1, (durationSec * sampleRate).roundToInt()), maxAvailable)

        val fadeInFrames = maxOf(1, (0.010 * sampleRate).roundToInt())
        val fadeOutFrames = maxOf(1, (0.020 * sampleRate).roundToInt())

        val buf = DoubleArray(totalFrames)
        var pos = 0.0
        var peak = 0.0

        for (frame in 0 until totalFrames) {
            val idx = floor(pos).toInt().coerceIn(0, frameCount - 2)
            val t = pos - idx.toDouble()
            val t2 = t * t
            val t3 = t2 * t
            val y0 = pcm[offset + maxOf(0, idx - 1)].toDouble()
            val y1 = pcm[offset + idx].toDouble()
            val y2 = pcm[offset + minOf(frameCount - 1, idx + 1)].toDouble()
            val y3 = pcm[offset + minOf(frameCount - 1, idx + 2)].toDouble()
            val interp = 0.5 * (
                (2.0 * y1) +
                    (-y0 + y2) * t +
                    (2.0 * y0 - 5.0 * y1 + 4.0 * y2 - y3) * t2 +
                    (-y0 + 3.0 * y1 - 3.0 * y2 + y3) * t3
                )

            val inEnv = minOf(1.0, (frame + 1).toDouble() / fadeInFrames.toDouble())
            val outEnv = minOf(1.0, (totalFrames - frame).toDouble() / fadeOutFrames.toDouble())
            val v = interp * inEnv * outEnv
            buf[frame] = v
            val a = abs(v)
            if (a > peak) peak = a
            pos += step
        }

        val targetPeak = if (instrument == GuitarInstrument.ACOUSTIC) {
            minOf(0.26, 0.16 + 0.025 * minOf(4.0, effectiveShift))
        } else {
            minOf(0.15, 0.10 + 0.015 * minOf(4.0, effectiveShift))
        }
        val scale = if (peak > 1e-6) targetPeak / peak else 0.0
        return FloatArray(totalFrames) { i -> (buf[i] * scale).toFloat() }
    }

    private fun selectZone(instrument: Int, key: Int): Zone? {
        zones.firstOrNull { it.instrument == instrument && key in it.keyLow..it.keyHigh }?.let {
            return it
        }
        return zones
            .filter { it.instrument == instrument }
            .minByOrNull { z ->
                if (key < z.keyLow) z.keyLow - key else maxOf(0, key - z.keyHigh)
            }
    }

    companion object {
        const val ASSET_FILE_NAME = "acoustic-guitar-bank.bin"
        private const val ZONE_ENTRY_BYTES = 36

        @Volatile
        private var cached: AcousticSampleBank? = null

        fun sharedOrNull(): AcousticSampleBank? = cached

        fun installShared(bank: AcousticSampleBank?) {
            cached = bank
        }

        fun loadFromAssets(context: Context): AcousticSampleBank? {
            cached?.let { return it }
            return synchronized(this) {
                cached?.let { return@synchronized it }
                val loaded = runCatching {
                    val bytes = context.assets.open(ASSET_FILE_NAME).use { it.readBytes() }
                    AcousticSampleBank(bytes)
                }.getOrNull()
                cached = loaded
                loaded
            }
        }

        fun loadFromBytes(bytes: ByteArray): AcousticSampleBank = AcousticSampleBank(bytes)

        fun loadFromFile(file: File): AcousticSampleBank = AcousticSampleBank(file.readBytes())
    }
}
