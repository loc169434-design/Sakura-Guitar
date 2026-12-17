package com.locnguyen.sakuraguitar.core.audio

import com.locnguyen.sakuraguitar.ui.localized

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.AudioTimestamp
import android.media.MediaRecorder
import androidx.core.content.ContextCompat
import com.locnguyen.sakuraguitar.core.model.Pitch
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.joinAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlin.math.abs
import kotlin.math.sqrt

class GuitarAudioEngine(context: Context) {
    private val appContext = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val coachModel: CoachAudioModel? by lazy { CoachAudioModel.loadFromAssets(appContext) }
    private val lifecycle = Mutex()
    private val stateLock = Any()
    @Volatile private var generation = 0L
    private var requestedOverlap: Boolean? = null
    private var released = false
    // Accessed only while holding lifecycle.
    private var session: Session? = null

    private val _isListening = MutableStateFlow(false)
    val isListening: StateFlow<Boolean> = _isListening.asStateFlow()
    private val _reading = MutableStateFlow<PitchReading?>(null)
    val reading: StateFlow<PitchReading?> = _reading.asStateFlow()
    private val _chroma = MutableStateFlow<ChromaFrame?>(null)
    val chroma: StateFlow<ChromaFrame?> = _chroma.asStateFlow()
    private val _analysisFrame = MutableStateFlow<CaptureAnalysisFrame?>(null)
    val analysisFrame: StateFlow<CaptureAnalysisFrame?> = _analysisFrame.asStateFlow()
    private val _level = MutableStateFlow(0.0f)
    val level: StateFlow<Float> = _level.asStateFlow()
    private val _onsetCounter = MutableStateFlow(0)
    val onsetCounter: StateFlow<Int> = _onsetCounter.asStateFlow()
    val onsets: StateFlow<Int> get() = onsetCounter
    private val _lastOnsetTime = MutableStateFlow<Double?>(null)
    val lastOnsetTime: StateFlow<Double?> = _lastOnsetTime.asStateFlow()
    private val _permissionDenied = MutableStateFlow(false)
    val permissionDenied: StateFlow<Boolean> = _permissionDenied.asStateFlow()
    private val _lastStrumDirection = MutableStateFlow<StrumDirection?>(null)
    val lastStrumDirection: StateFlow<StrumDirection?> = _lastStrumDirection.asStateFlow()
    private val _hearsOverlap = MutableStateFlow(false)
    val hearsOverlap: StateFlow<Boolean> = _hearsOverlap.asStateFlow()
    private val _lastOverlapProbability = MutableStateFlow<Float?>(null)
    val lastOverlapProbability: StateFlow<Float?> = _lastOverlapProbability.asStateFlow()
    private val _recentSamples = MutableStateFlow(FloatArray(0))
    val recentSamples: StateFlow<FloatArray> = _recentSamples.asStateFlow()
    private val _recentSampleRate = MutableStateFlow(CapturePipeline.RATE.toDouble())
    val recentSampleRate: StateFlow<Double> = _recentSampleRate.asStateFlow()
    private val _errorMessage = MutableStateFlow<String?>(null)
    val errorMessage: StateFlow<String?> = _errorMessage.asStateFlow()

    @Volatile var referenceA4: Int = 440
    var onListeningStarted: (() -> Unit)? = null
    private val analysisHistory = ArrayDeque<PitchReading>(4)
    private var publishedAttack: Long? = null

    fun hasRecordPermission(): Boolean = ContextCompat.checkSelfPermission(
        appContext, Manifest.permission.RECORD_AUDIO
    ) == PackageManager.PERMISSION_GRANTED

    fun onPermissionResult(granted: Boolean) {
        if (granted) {
            startListening()
        } else {
            stopListening()
            _permissionDenied.value = true
            _errorMessage.value = localized("Hãy bật micro trong Cài đặt để đo cao độ.", "Enable microphone access in Settings to detect pitch.")
        }
    }

    fun listen(checkOverlap: Boolean = false) = startListening(checkOverlap)

    @SuppressLint("MissingPermission")
    fun startListening(checkOverlap: Boolean = false) {
        val token: Long
        synchronized(stateLock) {
            if (released || requestedOverlap == checkOverlap) return
            invalidateLocked()
            if (!hasRecordPermission()) {
                _permissionDenied.value = true
                _errorMessage.value = localized("Hãy bật micro trong Cài đặt để đo cao độ.", "Enable microphone access in Settings to detect pitch.")
                return
            }
            requestedOverlap = checkOverlap
            _permissionDenied.value = false
            _errorMessage.value = null
            token = generation
        }
        // Stop any guide speech or playback before opening the input.
        onListeningStarted?.invoke()
        scope.launch(Dispatchers.IO) {
            lifecycle.withLock {
                if (generation != token) return@withLock
                closeSession()
                if (generation != token) return@withLock
                val minBytes = runCatching {
                    AudioRecord.getMinBufferSize(
                        CAPTURE_SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT
                    )
                }.getOrDefault(-1)
                if (minBytes <= 0) {
                    failSession(token, localized("Thiết bị chưa có đầu vào micro. Bạn vẫn có thể nghe âm mẫu.", "No microphone input is available. You can still play reference audio."))
                    return@withLock
                }
                val record = createAudioRecord(maxOf(minBytes * 2, 8192))
                if (record == null) {
                    failSession(token, localized("Không mở được micro. Thử lại hoặc dùng âm mẫu.", "Could not open the microphone. Try again or use reference audio."))
                    return@withLock
                }
                try {
                    record.startRecording()
                    check(record.recordingState == AudioRecord.RECORDSTATE_RECORDING)
                } catch (_: Exception) {
                    runCatching { record.release() }
                    failSession(token, localized("Không mở được micro. Thử lại hoặc dùng âm mẫu.", "Could not open the microphone. Try again or use reference audio."))
                    return@withLock
                }
                val active = Session(token, record, record.sampleRate, checkOverlap)
                session = active
                synchronized(stateLock) {
                    if (generation == token) _isListening.value = true
                }
                if (generation != token) {
                    closeSession()
                    return@withLock
                }
                active.reader = scope.launch(Dispatchers.IO) {
                    try {
                        readInput(active)
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (_: Exception) {
                        failSession(active.token, localized("Micro bị gián đoạn. Thử lại hoặc dùng âm mẫu.", "Microphone interrupted. Try again or use reference audio."))
                    }
                }
                active.analysis = scope.launch(Dispatchers.Default) {
                    try {
                        analyzeInput(active)
                    } catch (cancelled: CancellationException) {
                        throw cancelled
                    } catch (_: Exception) {
                        failSession(active.token, localized("Không phân tích được âm thanh. Thử lại hoặc dùng âm mẫu.", "Could not analyze audio. Try again or use reference audio."))
                    }
                }
            }
        }
    }

    fun stop() = stopListening()

    fun stopListening() {
        synchronized(stateLock) { invalidateLocked() }
        scope.launch(Dispatchers.IO) {
            lifecycle.withLock {
                // A newer start may already have acquired the device.
                val active = session
                if (active != null && active.token < generation) closeSession()
            }
        }
    }

    fun release() {
        synchronized(stateLock) {
            if (released) return
            released = true
            invalidateLocked()
        }
        scope.launch(Dispatchers.IO) {
            lifecycle.withLock { closeSession() }
            scope.cancel()
        }
    }

    /** Called with stateLock held. Invalidates publications immediately. */
    private fun invalidateLocked() {
        generation++
        requestedOverlap = null
        _isListening.value = false
        _analysisFrame.value = null
        _reading.value = null
        _chroma.value = null
        _hearsOverlap.value = false
        _lastOverlapProbability.value = null
        _recentSamples.value = FloatArray(0)
        _recentSampleRate.value = CapturePipeline.RATE.toDouble()
        _level.value = 0f
        _lastStrumDirection.value = null
        _lastOnsetTime.value = null
        analysisHistory.clear()
        publishedAttack = null
    }

    private fun failSession(token: Long, message: String) {
        synchronized(stateLock) {
            if (generation != token) return
            invalidateLocked()
            _errorMessage.value = message
        }
        scope.launch(Dispatchers.IO) {
            lifecycle.withLock {
                if (session?.token == token) closeSession()
            }
        }
    }

    /** Stop unblocks read; release happens after both workers have exited. */
    private suspend fun closeSession() {
        val active = session ?: return
        session = null
        runCatching {
            if (active.record.recordingState == AudioRecord.RECORDSTATE_RECORDING) active.record.stop()
        }
        active.reader?.cancel()
        active.analysis?.cancel()
        listOfNotNull(active.reader, active.analysis).joinAll()
        active.wake.close()
        runCatching { active.record.release() }
    }

    private class Session(
        val token: Long, val record: AudioRecord, val rate: Int, val checkOverlap: Boolean
    ) {
        val ring = PcmRing()
        val wake = Channel<Unit>(Channel.CONFLATED)
        var reader: Job? = null
        var analysis: Job? = null
        @Volatile var clockOrigin = 0.0
    }

    /** Single producer, single consumer. Absolute indices reveal overwritten input. */
    private class PcmRing {
        private val data = ShortArray(131_072)
        private var written = 0L

        @Synchronized fun write(source: ShortArray, count: Int) {
            for (i in 0 until count) data[(written++ % data.size).toInt()] = source[i]
        }

        data class Chunk(val start: Long, val count: Int, val gap: Boolean)

        @Synchronized fun read(cursor: Long, target: FloatArray): Chunk {
            val oldest = maxOf(0L, written - data.size)
            val start = maxOf(cursor, oldest)
            val count = minOf(target.size.toLong(), written - start).toInt()
            for (i in 0 until count) target[i] = data[((start + i) % data.size).toInt()] / 32768f
            return Chunk(start, count, start != cursor)
        }
    }

    private suspend fun readInput(active: Session) {
        val buffer = ShortArray(2048)
        val timestamp = AudioTimestamp()
        var written = 0L
        var originReady = false
        var zeroReads = 0
        while (kotlin.coroutines.coroutineContext.isActive && generation == active.token) {
            val count = runCatching { active.record.read(buffer, 0, buffer.size) }.getOrDefault(-1)
            if (count < 0) {
                if (generation == active.token) failSession(active.token, localized("Micro bị gián đoạn. Thử lại hoặc dùng âm mẫu.", "Microphone interrupted. Try again or use reference audio."))
                return
            }
            if (count == 0) {
                if (++zeroReads >= 50) {
                    failSession(active.token, localized("Micro không trả tín hiệu. Thử lại hoặc dùng âm mẫu.", "The microphone returned no signal. Try again or use reference audio."))
                    return
                }
                delay(10)
                continue
            }
            zeroReads = 0
            if (!originReady) {
                val result = runCatching {
                    active.record.getTimestamp(timestamp, AudioTimestamp.TIMEBASE_MONOTONIC)
                }.getOrDefault(AudioRecord.ERROR)
                active.clockOrigin = if (result == AudioRecord.SUCCESS && timestamp.framePosition >= 0) {
                    timestamp.nanoTime / 1e9 - timestamp.framePosition.toDouble() / active.rate
                } else {
                    System.nanoTime() / 1e9 - (written + count).toDouble() / active.rate
                }
                originReady = true
            }
            active.ring.write(buffer, count)
            written += count
            active.wake.trySend(Unit)
        }
    }

    private suspend fun analyzeInput(active: Session) {
        val pipeline = CapturePipeline(active.rate, active.token)
        val buffer = FloatArray(1024)
        var cursor = 0L
        var initialized = false
        val model = coachModel
        while (kotlin.coroutines.coroutineContext.isActive && generation == active.token) {
            active.wake.receiveCatching().getOrNull() ?: return
            while (kotlin.coroutines.coroutineContext.isActive && generation == active.token) {
                val chunk = active.ring.read(cursor, buffer)
                if (chunk.count == 0) break
                if (!initialized || chunk.gap) {
                    pipeline.reset(chunk.start, active.clockOrigin)
                    initialized = true
                }
                pipeline.process(buffer, chunk.count) { window ->
                    val reference = referenceA4.coerceIn(435, 445)
                    val probability = model?.overlapProbability(window.pitchSamples)
                    val overlap = active.checkOverlap && (model?.isOverlap(probability) ?: false)
                    val pitch = if (overlap) null else PitchDetector.estimate(window.pitchSamples, CapturePipeline.RATE.toDouble())
                    val chroma = ChordRecognizer.analyze(window.chromaSamples, CapturePipeline.RATE.toDouble(), reference)
                    var power = 0f
                    for (sample in window.pitchSamples) power += sample * sample
                    val rms = sqrt(power / window.pitchSamples.size)
                    val frame = pipeline.frame(window, reference, pitch, chroma, probability)
                    synchronized(stateLock) {
                        if (generation == active.token && _isListening.value) {
                            _level.value = rms
                            _hearsOverlap.value = overlap
                            _lastOverlapProbability.value = probability
                            _recentSamples.value = window.chromaSamples
                            _recentSampleRate.value = CapturePipeline.RATE.toDouble()
                            _chroma.value = chroma
                            StrumDirection.fromStroke(chroma?.detectedStroke)?.let {
                                if (it != StrumDirection.UNKNOWN) _lastStrumDirection.value = it
                            }
                            if (frame.attackId != null && frame.attackId != publishedAttack) {
                                publishedAttack = frame.attackId
                                _onsetCounter.value++
                                _lastOnsetTime.value = frame.attackTime
                            }
                            acceptReading(pitch)
                            _analysisFrame.value = frame
                        }
                    }
                }
                cursor = chunk.start + chunk.count
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun createAudioRecord(bufferSizeBytes: Int): AudioRecord? {
        val sources = intArrayOf(
            MediaRecorder.AudioSource.UNPROCESSED,
            MediaRecorder.AudioSource.VOICE_RECOGNITION,
            MediaRecorder.AudioSource.MIC
        )
        for (source in sources) {
            val candidate = runCatching {
                AudioRecord(source, CAPTURE_SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT, bufferSizeBytes)
            }.getOrNull()
            if (candidate != null && candidate.state == AudioRecord.STATE_INITIALIZED) return candidate
            runCatching { candidate?.release() }
        }
        return null
    }

    private fun acceptReading(result: PitchReading?) {
        if (result == null) {
            analysisHistory.clear()
            _reading.value = null
            return
        }
        val last = analysisHistory.lastOrNull()
        if (last != null && abs(Pitch.cents(result.frequency, from = last.frequency)) > 40.0) {
            analysisHistory.clear()
            _reading.value = null
        }
        analysisHistory.addLast(result)
        while (analysisHistory.size > 3) analysisHistory.removeFirst()
        if (analysisHistory.size >= 2) {
            val avgFreq = analysisHistory.sumOf { it.frequency } / analysisHistory.size.toDouble()
            _reading.value = PitchReading(frequency = avgFreq, confidence = result.confidence)
        }
    }

    companion object {
        const val CAPTURE_SAMPLE_RATE = 44_100
    }
}
