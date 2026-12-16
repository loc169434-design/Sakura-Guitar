package com.locnguyen.sakuraguitar.core.audio

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import android.os.SystemClock
import androidx.core.content.ContextCompat
import com.locnguyen.sakuraguitar.core.model.Pitch
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.math.abs
import kotlin.math.sqrt

class GuitarAudioEngine(private val context: Context) {
    private val appContext = context.applicationContext
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val coachModel: CoachAudioModel? by lazy { CoachAudioModel.loadFromAssets(appContext) }

    private var captureJob: Job? = null
    private var audioRecord: AudioRecord? = null

    private val _isListening = MutableStateFlow(false)
    val isListening: StateFlow<Boolean> = _isListening.asStateFlow()

    private val _reading = MutableStateFlow<PitchReading?>(null)
    val reading: StateFlow<PitchReading?> = _reading.asStateFlow()

    private val _chroma = MutableStateFlow<ChromaFrame?>(null)
    val chroma: StateFlow<ChromaFrame?> = _chroma.asStateFlow()

    private val _level = MutableStateFlow(0.0f)
    val level: StateFlow<Float> = _level.asStateFlow()

    private val _onsetCounter = MutableStateFlow(0)
    val onsetCounter: StateFlow<Int> = _onsetCounter.asStateFlow()
    val onsets: StateFlow<Int>
        get() = onsetCounter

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

    private val _recentSampleRate = MutableStateFlow(CAPTURE_SAMPLE_RATE.toDouble())
    val recentSampleRate: StateFlow<Double> = _recentSampleRate.asStateFlow()

    private val _errorMessage = MutableStateFlow<String?>(null)
    val errorMessage: StateFlow<String?> = _errorMessage.asStateFlow()

    var referenceA4: Int = 440
    var onListeningStarted: (() -> Unit)? = null

    private val analysisHistory = ArrayDeque<PitchReading>(4)
    private var noiseFloor = 0.005f
    private var previousRms = 0.0f
    private var lastOnsetTimestampSec = 0.0

    fun hasRecordPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            appContext,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }

    fun onPermissionResult(granted: Boolean) {
        if (granted) {
            _permissionDenied.value = false
            _errorMessage.value = null
            startListening()
        } else {
            stopListening()
            _permissionDenied.value = true
            _errorMessage.value = "Hãy bật micro trong Cài đặt để đo cao độ."
        }
    }

    fun listen(checkOverlap: Boolean = false) = startListening(checkOverlap)

    @SuppressLint("MissingPermission")
    fun startListening(checkOverlap: Boolean = false) {
        onListeningStarted?.invoke()
        if (!hasRecordPermission()) {
            stopListening()
            _permissionDenied.value = true
            _errorMessage.value = "Hãy bật micro trong Cài đặt để đo cao độ."
            return
        }

        stopListening()
        _permissionDenied.value = false
        _errorMessage.value = null

        val minBufBytes = AudioRecord.getMinBufferSize(
            CAPTURE_SAMPLE_RATE,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        )
        if (minBufBytes <= 0) {
            _errorMessage.value = "Thiết bị chưa có đầu vào micro. Bạn vẫn có thể nghe âm mẫu."
            return
        }

        val bufferSizeBytes = maxOf(minBufBytes * 2, 8192)
        val record = createAudioRecord(bufferSizeBytes)
        if (record == null || record.state != AudioRecord.STATE_INITIALIZED) {
            runCatching { record?.release() }
            _errorMessage.value = "Không mở được micro. Thử lại hoặc dùng âm mẫu."
            return
        }

        audioRecord = record
        runCatching { record.startRecording() }.onFailure {
            runCatching { record.release() }
            audioRecord = null
            _errorMessage.value = "Không mở được micro. Thử lại hoặc dùng âm mẫu."
            return
        }

        _isListening.value = true
        val activeCoachModel = coachModel

        captureJob = scope.launch {
            val shortChunk = ShortArray(2048)
            val stride = maxOf(1, CAPTURE_SAMPLE_RATE / 12_000) // 44100 / 3 = 14700 Hz
            val effectiveRate = CAPTURE_SAMPLE_RATE.toDouble() / stride.toDouble()
            val pitchWindowSize = (effectiveRate * 0.085).toInt().coerceAtLeast(1024)
            val chromaWindowSize = (effectiveRate * 0.24).toInt().coerceAtLeast(2048)
            val stepInterval = (effectiveRate * 0.045).toInt().coerceAtLeast(256)

            val decimatedRing = FloatArray(chromaWindowSize)
            var ringCount = 0
            var framesSinceAnalysis = 0

            while (isActive && _isListening.value) {
                val readCount = runCatching { record.read(shortChunk, 0, shortChunk.size) }.getOrDefault(-1)
                if (readCount <= 0) continue

                var idx = 0
                while (idx + stride <= readCount) {
                    var sum = 0.0f
                    for (k in 0 until stride) {
                        sum += shortChunk[idx + k].toFloat() * SHORT_TO_FLOAT
                    }
                    val avg = sum / stride.toFloat()
                    if (ringCount < chromaWindowSize) {
                        decimatedRing[ringCount] = avg
                        ringCount += 1
                    } else {
                        System.arraycopy(decimatedRing, 1, decimatedRing, 0, chromaWindowSize - 1)
                        decimatedRing[chromaWindowSize - 1] = avg
                    }
                    framesSinceAnalysis += 1
                    idx += stride
                }

                if (ringCount >= pitchWindowSize && framesSinceAnalysis >= stepInterval) {
                    framesSinceAnalysis = 0
                    val pitchSliceStart = ringCount - pitchWindowSize
                    val pitchSlice = decimatedRing.copyOfRange(pitchSliceStart, ringCount)

                    var meanSq = 0.0f
                    for (s in pitchSlice) meanSq += s * s
                    val rms = sqrt(meanSq / pitchSlice.size.toFloat())

                    val overlapProb = activeCoachModel?.overlapProbability(pitchSlice)
                    val overlap = if (checkOverlap) {
                        activeCoachModel?.hearsOverlap(pitchSlice) ?: false
                    } else {
                        false
                    }
                    val rawPitch = if (overlap) null else PitchDetector.estimate(pitchSlice, effectiveRate)
                    val chromaSlice = decimatedRing.copyOfRange(0, ringCount)
                    val safeReference = referenceA4.coerceIn(435, 445)
                    val chromaResult = ChordRecognizer.analyze(
                        samples = chromaSlice,
                        sampleRate = effectiveRate,
                        reference = safeReference
                    )
                    val detectedStrum = StrumDirection.fromStroke(chromaResult?.detectedStroke)

                    processLevel(rms)
                    _hearsOverlap.value = overlap
                    _lastOverlapProbability.value = overlapProb
                    _recentSamples.value = chromaSlice
                    _recentSampleRate.value = effectiveRate
                    _chroma.value = chromaResult
                    if (detectedStrum != null && detectedStrum != StrumDirection.UNKNOWN) {
                        _lastStrumDirection.value = detectedStrum
                    }
                    acceptReading(rawPitch)
                }
            }
        }
    }

    fun stop() = stopListening()

    fun stopListening() {
        _isListening.value = false
        captureJob?.cancel()
        captureJob = null

        val existing = audioRecord
        audioRecord = null
        if (existing != null) {
            runCatching {
                if (existing.recordingState == AudioRecord.RECORDSTATE_RECORDING) {
                    existing.stop()
                }
            }
            runCatching { existing.release() }
        }

        _reading.value = null
        _chroma.value = null
        _hearsOverlap.value = false
        _lastOverlapProbability.value = null
        _recentSamples.value = FloatArray(0)
        _level.value = 0.0f
        _lastStrumDirection.value = null
        noiseFloor = 0.005f
        previousRms = 0.0f
        lastOnsetTimestampSec = 0.0
        synchronized(analysisHistory) {
            analysisHistory.clear()
        }
    }

    fun release() {
        stopListening()
        scope.cancel()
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
                AudioRecord(
                    source,
                    CAPTURE_SAMPLE_RATE,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    bufferSizeBytes
                )
            }.getOrNull()
            if (candidate != null && candidate.state == AudioRecord.STATE_INITIALIZED) {
                return candidate
            }
            runCatching { candidate?.release() }
        }
        return null
    }

    private fun processLevel(rms: Float) {
        _level.value = rms
        val threshold = maxOf(0.015f, noiseFloor * 3.0f)
        if (rms < threshold) {
            noiseFloor = noiseFloor * 0.95f + rms * 0.05f
        }
        val nowSec = SystemClock.elapsedRealtime().toDouble() / 1000.0
        if (rms > threshold && previousRms < 0.6f * threshold && (nowSec - lastOnsetTimestampSec) > 0.12) {
            lastOnsetTimestampSec = nowSec
            _onsetCounter.value += 1
        }
        previousRms = rms
    }

    private fun acceptReading(result: PitchReading?) {
        synchronized(analysisHistory) {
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
            while (analysisHistory.size > 3) {
                analysisHistory.removeFirst()
            }
            if (analysisHistory.size >= 2) {
                val avgFreq = analysisHistory.sumOf { it.frequency } / analysisHistory.size.toDouble()
                _reading.value = PitchReading(frequency = avgFreq, confidence = result.confidence)
            }
        }
    }

    companion object {
        const val CAPTURE_SAMPLE_RATE = 44_100
        private const val SHORT_TO_FLOAT = 1.0f / 32768.0f
    }
}
