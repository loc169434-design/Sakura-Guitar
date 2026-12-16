package com.locnguyen.sakuraguitar.feature.playalong

import android.Manifest
import android.app.Activity
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.SwapVert
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.core.content.ContextCompat
import androidx.lifecycle.ViewModel
import com.locnguyen.sakuraguitar.MainActivity
import com.locnguyen.sakuraguitar.core.audio.GuitarAudioEngine
import com.locnguyen.sakuraguitar.core.audio.LiveTutorEngine
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.core.audio.StrumDirection
import com.locnguyen.sakuraguitar.core.audio.TutorDiagnosis
import com.locnguyen.sakuraguitar.core.audio.TutorMistakeKind
import com.locnguyen.sakuraguitar.core.model.ChordShape
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.GuitarLesson
import com.locnguyen.sakuraguitar.core.model.GuitarNote
import com.locnguyen.sakuraguitar.core.model.GuitarUIMode
import com.locnguyen.sakuraguitar.core.model.Hand3DPose
import com.locnguyen.sakuraguitar.core.model.Hand3DPoseEngine
import com.locnguyen.sakuraguitar.core.progression.HitGrade
import com.locnguyen.sakuraguitar.core.progression.PlayAlongResult
import com.locnguyen.sakuraguitar.core.progression.PlayAlongScorer
import com.locnguyen.sakuraguitar.core.progression.PlayNote
import com.locnguyen.sakuraguitar.core.progression.PlayTrack
import com.locnguyen.sakuraguitar.core.progression.TutorScript
import com.locnguyen.sakuraguitar.feature.navigation.VietnameseVoiceTutor
import com.locnguyen.sakuraguitar.gl3d.Hand3DCoachComposable
import com.locnguyen.sakuraguitar.gl3d.Highway3DCanvas
import com.locnguyen.sakuraguitar.ui.ChordDiagramComposable
import com.locnguyen.sakuraguitar.ui.CircleIconButton
import com.locnguyen.sakuraguitar.ui.GuitarBackButton
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.SakuraIcon
import com.locnguyen.sakuraguitar.ui.SakuraIconName
import com.locnguyen.sakuraguitar.ui.StarRow
import com.locnguyen.sakuraguitar.ui.midiNoteLetter
import kotlin.math.abs
import kotlin.math.ln
import kotlin.math.roundToInt
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.isActive

private const val COUNTDOWN_START_VALUE = 3
private const val AUDIO_LATENCY_COMPENSATION_SEC = 0.055
private const val STRUM_FEEDBACK_EXPIRY_MS = 1_500L
private const val LIVE_TUTOR_PILL_EXPIRY_MS = 2_200L
private const val LIVE_TUTOR_DIAGNOSIS_COOLDOWN_MS = 260L
private const val GUIDED_PHRASE_COMFORT_SPEED = 0.75
private const val GUIDED_PHRASE_MASTERY_THRESHOLD = 0.70
private const val MIN_REFERENCE_A4_HZ = 435
private const val MAX_REFERENCE_A4_HZ = 445

enum class LoopSliceOption(val title: String, val shortLabel: String) {
    FULL("Cả bài", "Cả bài"),
    FIRST_TWO_BARS("2 ô đầu", "2 ô"),
    FIRST_HALF("Nửa đầu", "1/2 đầu"),
    SECOND_HALF("Nửa sau", "1/2 sau"),
    WEAK_BARS("Ô nhịp sai", "Ô sai")
}

data class RecordedPlayMistake(
    val barNumber: Int,
    val targetLabel: String,
    val diagnosis: TutorDiagnosis,
    val count: Int = 1
)

sealed interface PlayAlongIntent {
    data object TogglePause : PlayAlongIntent
    data object RestartRun : PlayAlongIntent
    data object CycleSpeed : PlayAlongIntent
    data object ToggleWaitMode : PlayAlongIntent
    data object ToggleLiveHand3D : PlayAlongIntent
    data object ToggleDemoAutoPlay : PlayAlongIntent
    data object ToggleAutoSpeedUp : PlayAlongIntent
    data class SetGuidedPhraseMode(val enabled: Boolean) : PlayAlongIntent
    data class SelectLoopSlice(val slice: LoopSliceOption) : PlayAlongIntent
    data object DrillWeakestBars : PlayAlongIntent
    data class SetCountdown(val value: Int?) : PlayAlongIntent
    data class RecordLiveDiagnosis(
        val diagnosis: TutorDiagnosis,
        val barNumber: Int,
        val targetLabel: String
    ) : PlayAlongIntent
    data object ClearLiveDiagnosis : PlayAlongIntent
    data class TickClock(
        val currentBeat: Double,
        val results: Map<Int, HitGrade>,
        val combo: Int,
        val strumMatched: Boolean?,
        val summary: PlayAlongResult?
    ) : PlayAlongIntent
    data object DismissResultDialog : PlayAlongIntent
}

data class PlayAlongUiState(
    val activeTrack: PlayTrack,
    val loopSlice: LoopSliceOption = LoopSliceOption.FULL,
    val isGuidedPhraseMode: Boolean = false,
    val guidedPhraseIndex: Int = 0,
    val totalGuidedPhrases: Int = 1,
    val activeBarOffset: Int = 0,
    val isAutoSpeedUp: Boolean = false,
    val speedMultiplier: Double = 1.0,
    val isWaitMode: Boolean = false,
    val shouldShowLiveHand3D: Boolean = true,
    val isDemoAutoPlay: Boolean = false,
    val countdown: Int? = COUNTDOWN_START_VALUE,
    val isPaused: Boolean = false,
    val currentBeat: Double = 0.0,
    val results: Map<Int, HitGrade> = emptyMap(),
    val combo: Int = 0,
    val lastStrumDirectionMatched: Boolean? = null,
    val activeDiagnosis: TutorDiagnosis? = null,
    val problemFlashToken: Int = 0,
    val isDemoDiagnosisPinned: Boolean = false,
    val recordedMistakes: List<RecordedPlayMistake> = emptyList(),
    val completedResult: PlayAlongResult? = null,
    val runGeneration: Int = 0
)

class PlayAlongViewModel(
    private val lesson: GuitarLesson,
    private val allChords: List<ChordShape>,
    initialDemoMode: Boolean,
    initialGuidedPhraseMode: Boolean = false,
    initialDebugDemoKind: TutorMistakeKind? = null
) : ViewModel() {

    private val fullTrack = PlayTrack.fromLesson(lesson)

    private val totalBarCount: Int = (fullTrack.totalBeats / fullTrack.beatsPerBar.coerceAtLeast(1.0))
        .roundToInt()
        .coerceAtLeast(1)

    private val phraseCount: Int = ((totalBarCount + 1) / 2).coerceAtLeast(1)

    private val _uiState = MutableStateFlow(
        buildInitialState(
            initialDemoMode = initialDemoMode,
            initialGuidedMode = initialGuidedPhraseMode || initialDebugDemoKind != null,
            debugDemoKind = initialDebugDemoKind
        )
    )
    val uiState: StateFlow<PlayAlongUiState> = _uiState.asStateFlow()

    fun barCount(): Int = totalBarCount

    private fun buildInitialState(
        initialDemoMode: Boolean,
        initialGuidedMode: Boolean,
        debugDemoKind: TutorMistakeKind?
    ): PlayAlongUiState {
        val useGuided = initialGuidedMode && phraseCount >= 1
        val initialTrack = if (useGuided) {
            phraseTrackForIndex(0)
        } else {
            fullTrack
        }
        val firstBeat = initialTrack.notes.firstOrNull()?.beat ?: 0.0
        val firstNotes = initialTrack.notes.filter { abs(it.beat - firstBeat) < 0.05 }
        val firstPose = buildPendingHandPose(
            pendingNotes = firstNotes,
            track = initialTrack,
            chords = allChords,
            fallbackTitle = lesson.title
        )
        val firstChordShape = firstNotes.firstOrNull()?.chordID
            ?.let { initialTrack.chords[it]?.name }
            ?.let { name -> allChords.firstOrNull { it.name == name } }

        val demoDiag = debugDemoKind?.let { kind ->
            LiveTutorEngine.demoDiagnosis(
                kind = kind,
                pose = firstPose,
                chordShape = firstChordShape
            )
        }

        return PlayAlongUiState(
            activeTrack = initialTrack,
            isGuidedPhraseMode = useGuided,
            guidedPhraseIndex = 0,
            totalGuidedPhrases = phraseCount,
            activeBarOffset = 0,
            speedMultiplier = if (useGuided) GUIDED_PHRASE_COMFORT_SPEED else 1.0,
            isWaitMode = useGuided,
            isDemoAutoPlay = initialDemoMode && debugDemoKind == null,
            countdown = if (demoDiag != null) null else COUNTDOWN_START_VALUE,
            isPaused = demoDiag != null,
            currentBeat = if (demoDiag != null) firstBeat else 0.0,
            activeDiagnosis = demoDiag,
            problemFlashToken = if (demoDiag != null) 1 else 0,
            isDemoDiagnosisPinned = demoDiag != null,
            recordedMistakes = if (demoDiag != null) {
                listOf(
                    RecordedPlayMistake(
                        barNumber = 1,
                        targetLabel = firstChordShape?.name ?: firstPose.title,
                        diagnosis = demoDiag,
                        count = 1
                    )
                )
            } else {
                emptyList()
            }
        )
    }

    private fun phraseTrackForIndex(index: Int): PlayTrack {
        val clamped = index.coerceIn(0, phraseCount - 1)
        val startBar = clamped * 2
        val endBar = minOf(totalBarCount - 1, startBar + 1)
        return fullTrack.sliced(startBar..endBar)
    }

    fun handleIntent(intent: PlayAlongIntent) {
        when (intent) {
            PlayAlongIntent.TogglePause -> {
                _uiState.update {
                    it.copy(
                        isPaused = !it.isPaused,
                        isDemoDiagnosisPinned = false
                    )
                }
            }
            PlayAlongIntent.RestartRun -> {
                _uiState.update { state ->
                    state.copy(
                        countdown = COUNTDOWN_START_VALUE,
                        isPaused = false,
                        currentBeat = 0.0,
                        results = emptyMap(),
                        combo = 0,
                        lastStrumDirectionMatched = null,
                        activeDiagnosis = null,
                        isDemoDiagnosisPinned = false,
                        recordedMistakes = if (state.guidedPhraseIndex == 0) emptyList() else state.recordedMistakes,
                        completedResult = null,
                        runGeneration = state.runGeneration + 1
                    )
                }
            }
            PlayAlongIntent.CycleSpeed -> {
                _uiState.update { state ->
                    val nextSpeed = when {
                        state.speedMultiplier >= 0.99 -> 0.5
                        state.speedMultiplier < 0.6 -> 0.75
                        else -> 1.0
                    }
                    state.copy(speedMultiplier = nextSpeed)
                }
            }
            PlayAlongIntent.ToggleWaitMode -> {
                _uiState.update { it.copy(isWaitMode = !it.isWaitMode) }
            }
            PlayAlongIntent.ToggleLiveHand3D -> {
                _uiState.update { it.copy(shouldShowLiveHand3D = !it.shouldShowLiveHand3D) }
            }
            PlayAlongIntent.ToggleDemoAutoPlay -> {
                _uiState.update {
                    it.copy(
                        isDemoAutoPlay = !it.isDemoAutoPlay,
                        isDemoDiagnosisPinned = false
                    )
                }
            }
            PlayAlongIntent.ToggleAutoSpeedUp -> {
                _uiState.update { state ->
                    val nextAuto = !state.isAutoSpeedUp
                    val nextSpeed = if (nextAuto && state.speedMultiplier >= 0.99) 0.5 else state.speedMultiplier
                    state.copy(isAutoSpeedUp = nextAuto, speedMultiplier = nextSpeed)
                }
            }
            is PlayAlongIntent.SetGuidedPhraseMode -> {
                _uiState.update { state ->
                    if (state.isGuidedPhraseMode == intent.enabled) return@update state
                    if (intent.enabled) {
                        state.copy(
                            isGuidedPhraseMode = true,
                            guidedPhraseIndex = 0,
                            totalGuidedPhrases = phraseCount,
                            activeBarOffset = 0,
                            loopSlice = LoopSliceOption.FULL,
                            activeTrack = phraseTrackForIndex(0),
                            speedMultiplier = GUIDED_PHRASE_COMFORT_SPEED,
                            isWaitMode = true,
                            countdown = COUNTDOWN_START_VALUE,
                            isPaused = false,
                            currentBeat = 0.0,
                            results = emptyMap(),
                            combo = 0,
                            lastStrumDirectionMatched = null,
                            activeDiagnosis = null,
                            isDemoDiagnosisPinned = false,
                            recordedMistakes = emptyList(),
                            completedResult = null,
                            runGeneration = state.runGeneration + 1
                        )
                    } else {
                        state.copy(
                            isGuidedPhraseMode = false,
                            guidedPhraseIndex = 0,
                            activeBarOffset = 0,
                            loopSlice = LoopSliceOption.FULL,
                            activeTrack = fullTrack,
                            speedMultiplier = 1.0,
                            isWaitMode = false,
                            countdown = COUNTDOWN_START_VALUE,
                            isPaused = false,
                            currentBeat = 0.0,
                            results = emptyMap(),
                            combo = 0,
                            lastStrumDirectionMatched = null,
                            activeDiagnosis = null,
                            isDemoDiagnosisPinned = false,
                            recordedMistakes = emptyList(),
                            completedResult = null,
                            runGeneration = state.runGeneration + 1
                        )
                    }
                }
            }
            is PlayAlongIntent.SelectLoopSlice -> {
                val (sliced, startBar) = sliceTrackWithOffset(intent.slice)
                _uiState.update { state ->
                    state.copy(
                        isGuidedPhraseMode = false,
                        loopSlice = intent.slice,
                        activeBarOffset = startBar,
                        activeTrack = sliced,
                        countdown = COUNTDOWN_START_VALUE,
                        isPaused = false,
                        currentBeat = 0.0,
                        results = emptyMap(),
                        combo = 0,
                        lastStrumDirectionMatched = null,
                        activeDiagnosis = null,
                        isDemoDiagnosisPinned = false,
                        recordedMistakes = emptyList(),
                        completedResult = null,
                        runGeneration = state.runGeneration + 1
                    )
                }
            }
            PlayAlongIntent.DrillWeakestBars -> {
                _uiState.update { state ->
                    val topFaultBar = state.recordedMistakes
                        .maxByOrNull { it.count }
                        ?.barNumber
                        ?.let { (it - 1).coerceIn(0, (totalBarCount - 1).coerceAtLeast(0)) }
                        ?: 0
                    val endBar = minOf((totalBarCount - 1).coerceAtLeast(0), topFaultBar + 1)
                    val drillTrack = fullTrack.sliced(topFaultBar..endBar)
                    state.copy(
                        isGuidedPhraseMode = false,
                        loopSlice = LoopSliceOption.WEAK_BARS,
                        activeBarOffset = topFaultBar,
                        activeTrack = drillTrack,
                        speedMultiplier = GUIDED_PHRASE_COMFORT_SPEED,
                        isWaitMode = true,
                        countdown = COUNTDOWN_START_VALUE,
                        isPaused = false,
                        currentBeat = 0.0,
                        results = emptyMap(),
                        combo = 0,
                        lastStrumDirectionMatched = null,
                        activeDiagnosis = null,
                        isDemoDiagnosisPinned = false,
                        recordedMistakes = emptyList(),
                        completedResult = null,
                        runGeneration = state.runGeneration + 1
                    )
                }
            }
            is PlayAlongIntent.SetCountdown -> {
                _uiState.update { it.copy(countdown = intent.value) }
            }
            is PlayAlongIntent.RecordLiveDiagnosis -> {
                _uiState.update { state ->
                    val updatedList = state.recordedMistakes.toMutableList()
                    val existingIdx = updatedList.indexOfFirst {
                        it.barNumber == intent.barNumber &&
                            it.diagnosis.kind == intent.diagnosis.kind &&
                            it.diagnosis.problemString == intent.diagnosis.problemString
                    }
                    if (existingIdx >= 0) {
                        val prev = updatedList[existingIdx]
                        updatedList[existingIdx] = prev.copy(
                            diagnosis = intent.diagnosis,
                            count = prev.count + 1
                        )
                    } else {
                        updatedList.add(
                            RecordedPlayMistake(
                                barNumber = intent.barNumber,
                                targetLabel = intent.targetLabel,
                                diagnosis = intent.diagnosis,
                                count = 1
                            )
                        )
                    }
                    state.copy(
                        activeDiagnosis = intent.diagnosis,
                        problemFlashToken = state.problemFlashToken + 1,
                        isDemoDiagnosisPinned = false,
                        recordedMistakes = updatedList
                    )
                }
            }
            PlayAlongIntent.ClearLiveDiagnosis -> {
                _uiState.update { state ->
                    if (state.isDemoDiagnosisPinned || state.activeDiagnosis == null) {
                        state
                    } else {
                        state.copy(activeDiagnosis = null)
                    }
                }
            }
            is PlayAlongIntent.TickClock -> {
                _uiState.update { state ->
                    state.copy(
                        currentBeat = intent.currentBeat,
                        results = intent.results,
                        combo = intent.combo,
                        lastStrumDirectionMatched = intent.strumMatched,
                        completedResult = intent.summary ?: state.completedResult
                    )
                }
            }
            PlayAlongIntent.DismissResultDialog -> {
                _uiState.update { it.copy(completedResult = null) }
            }
        }
    }

    fun handlePhraseOrLoopCompletion(accuracy: Double): Boolean {
        val state = _uiState.value
        if (state.isGuidedPhraseMode) {
            if (accuracy >= GUIDED_PHRASE_MASTERY_THRESHOLD) {
                val nextPhrase = state.guidedPhraseIndex + 1
                if (nextPhrase < state.totalGuidedPhrases) {
                    val startBar = nextPhrase * 2
                    _uiState.update {
                        it.copy(
                            guidedPhraseIndex = nextPhrase,
                            activeBarOffset = startBar,
                            activeTrack = phraseTrackForIndex(nextPhrase),
                            countdown = COUNTDOWN_START_VALUE,
                            isPaused = false,
                            currentBeat = 0.0,
                            results = emptyMap(),
                            combo = 0,
                            lastStrumDirectionMatched = null,
                            activeDiagnosis = null,
                            completedResult = null,
                            runGeneration = it.runGeneration + 1
                        )
                    }
                    return true
                }
                return false
            } else {
                // Repeat current 2-bar guided phrase until mastered (>= 70%)
                _uiState.update {
                    it.copy(
                        countdown = COUNTDOWN_START_VALUE,
                        isPaused = false,
                        currentBeat = 0.0,
                        results = emptyMap(),
                        combo = 0,
                        lastStrumDirectionMatched = null,
                        activeDiagnosis = null,
                        completedResult = null,
                        runGeneration = it.runGeneration + 1
                    )
                }
                return true
            }
        }

        if (state.loopSlice == LoopSliceOption.FULL) return false
        if (state.isAutoSpeedUp && accuracy >= 0.80 && state.speedMultiplier < 0.99) {
            val nextSpeed = if (state.speedMultiplier < 0.6) 0.75 else 1.0
            _uiState.update { it.copy(speedMultiplier = nextSpeed) }
        }
        handleIntent(PlayAlongIntent.RestartRun)
        return true
    }

    private fun sliceTrackWithOffset(slice: LoopSliceOption): Pair<PlayTrack, Int> {
        val bars = totalBarCount
        return when (slice) {
            LoopSliceOption.FULL -> fullTrack to 0
            LoopSliceOption.FIRST_TWO_BARS, LoopSliceOption.WEAK_BARS ->
                fullTrack.sliced(0..minOf(1, bars - 1)) to 0
            LoopSliceOption.FIRST_HALF -> {
                val half = maxOf(1, bars / 2)
                fullTrack.sliced(0 until half) to 0
            }
            LoopSliceOption.SECOND_HALF -> {
                val half = maxOf(1, bars / 2)
                fullTrack.sliced(half until bars) to half
            }
        }
    }
}

@Composable
fun PlayAlongScreen(
    lesson: GuitarLesson,
    chords: List<ChordShape>,
    soundEngine: PracticeSoundEngine,
    audioEngine: GuitarAudioEngine,
    instrument: GuitarInstrument,
    uiMode: GuitarUIMode,
    capoFret: Int,
    onCapoChange: (Int) -> Unit,
    onToggleUiMode: () -> Unit,
    voiceTutor: VietnameseVoiceTutor,
    onFinishResult: (PlayAlongResult) -> Unit,
    onClose: () -> Unit,
    forceDemoAutoPlay: Boolean = false,
    initialGuidedPhraseMode: Boolean = false,
    referenceA4Hz: Int = 440,
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val safeReferenceA4 = referenceA4Hz.coerceIn(MIN_REFERENCE_A4_HZ, MAX_REFERENCE_A4_HZ)
    val hasMicPermissionInitially = remember {
        ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
    }
    var hasMicPermission by remember { mutableStateOf(hasMicPermissionInitially) }

    val debugDemoKind = remember(context) {
        val raw = (context as? Activity)?.intent?.getStringExtra(MainActivity.EXTRA_DEBUG_TUTOR_DEMO)
        TutorMistakeKind.fromDebugDemoKey(raw)
    }

    val viewModel = remember(lesson.id, forceDemoAutoPlay, initialGuidedPhraseMode, debugDemoKind) {
        PlayAlongViewModel(
            lesson = lesson,
            allChords = chords,
            initialDemoMode = forceDemoAutoPlay,
            initialGuidedPhraseMode = initialGuidedPhraseMode,
            initialDebugDemoKind = debugDemoKind
        )
    }
    val uiState by viewModel.uiState.collectAsState()
    val permissionDenied by audioEngine.permissionDenied.collectAsState()
    val isAudioListening by audioEngine.isListening.collectAsState()
    val audioError by audioEngine.errorMessage.collectAsState()
    val liveReading by audioEngine.reading.collectAsState()
    val liveChroma by audioEngine.chroma.collectAsState()
    val onsetCounter by audioEngine.onsetCounter.collectAsState()

    val isViewOnly = !uiState.isDemoAutoPlay &&
        !uiState.isDemoDiagnosisPinned &&
        (!hasMicPermission || permissionDenied || (!isAudioListening && audioError != null))

    LaunchedEffect(safeReferenceA4) {
        audioEngine.referenceA4 = safeReferenceA4
        soundEngine.referenceA4 = safeReferenceA4
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) { granted ->
        hasMicPermission = granted
        if (granted) {
            audioEngine.startListening()
        }
    }

    LaunchedEffect(lesson.id) {
        voiceTutor.stop()
        if (debugDemoKind != null) {
            return@LaunchedEffect
        }
        if (hasMicPermission) {
            audioEngine.startListening()
        } else {
            permissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
        }
    }

    DisposableEffect(lesson.id) {
        onDispose {
            audioEngine.stop()
            soundEngine.stop()
        }
    }

    val scorer = remember(uiState.runGeneration, uiState.activeTrack) {
        PlayAlongScorer(uiState.activeTrack).also {
            it.capoFret = capoFret
            it.waitMode = uiState.isWaitMode && !isViewOnly
            it.speed = uiState.speedMultiplier
        }
    }

    LaunchedEffect(capoFret, uiState.isWaitMode, uiState.speedMultiplier, isViewOnly) {
        scorer.capoFret = capoFret
        scorer.waitMode = uiState.isWaitMode && !isViewOnly
        scorer.speed = uiState.speedMultiplier
    }

    // 3-2-1 Countdown before highway rolls (skipped when deterministic debug_tutor_demo starts paused)
    LaunchedEffect(uiState.runGeneration) {
        if (viewModel.uiState.value.countdown == null) return@LaunchedEffect
        for (c in COUNTDOWN_START_VALUE downTo 1) {
            viewModel.handleIntent(PlayAlongIntent.SetCountdown(c))
            soundEngine.playMetronomeTick(accent = c == COUNTDOWN_START_VALUE)
            delay(620)
        }
        viewModel.handleIntent(PlayAlongIntent.SetCountdown(null))
    }

    // Real-time 60 FPS Beat, Scoring & Live Mistake-Pinpointing Loop
    val demoTriggeredBeats = remember(uiState.runGeneration) { mutableSetOf<Int>() }
    var lastObservedOnset by remember(uiState.runGeneration) { mutableStateOf(onsetCounter) }

    LaunchedEffect(
        uiState.runGeneration,
        uiState.countdown,
        uiState.isPaused
    ) {
        if (uiState.countdown != null || uiState.isPaused) return@LaunchedEffect
        var accumulatedBeats = uiState.currentBeat
        var lastFrameNs = 0L
        var lastCheckedStrums = scorer.checkedStrumDirections
        var activeStrumFeedback: Boolean? = uiState.lastStrumDirectionMatched
        var strumFeedbackExpiresAtMs = 0L
        var diagnosisExpiresAtMs = 0L
        var lastDiagnosisEvalMs = 0L

        while (isActive) {
            val frameNs = withFrameNanos { it }
            if (lastFrameNs == 0L) {
                lastFrameNs = frameNs
                continue
            }
            val dtSec = ((frameNs - lastFrameNs) / 1_000_000_000.0).coerceIn(0.0, 0.1)
            lastFrameNs = frameNs

            val stateNow = viewModel.uiState.value
            if (stateNow.isPaused || stateNow.completedResult != null) break

            val isViewOnlyNow = !stateNow.isDemoAutoPlay &&
                (!hasMicPermission || audioEngine.permissionDenied.value ||
                    (!audioEngine.isListening.value && audioEngine.errorMessage.value != null))
            scorer.waitMode = stateNow.isWaitMode && !isViewOnlyNow

            val tempoBpm = stateNow.activeTrack.tempo.coerceAtLeast(30)
            val rawNextBeat = accumulatedBeats + dtSec * (tempoBpm * stateNow.speedMultiplier / 60.0)
            val effectivePendingBeat = if (stateNow.isWaitMode && !stateNow.isDemoAutoPlay && !isViewOnlyNow) {
                scorer.nextPendingBeat
            } else {
                null
            }
            val isWaitingOnPendingBeat = effectivePendingBeat != null && rawNextBeat >= effectivePendingBeat
            val resolvedBeat = if (isWaitingOnPendingBeat) {
                effectivePendingBeat!!
            } else {
                rawNextBeat
            }
            accumulatedBeats = resolvedBeat

            val songTimeSec = resolvedBeat * 60.0 / (tempoBpm * stateNow.speedMultiplier.coerceAtLeast(0.25))
            val nowMs = System.currentTimeMillis()

            // Demo Auto-Play: trigger studio guitar audio & scoring right on the beat!
            if (stateNow.isDemoAutoPlay) {
                val dueNotes = stateNow.activeTrack.notes.filter { note ->
                    !scorer.results.containsKey(note.id) && resolvedBeat >= note.beat - 0.02
                }
                if (dueNotes.isNotEmpty()) {
                    val firstNote = dueNotes.first()
                    val groupKey = firstNote.chordID ?: (-1000 - firstNote.id)
                    if (demoTriggeredBeats.add(groupKey)) {
                        val chordGroup = firstNote.chordID?.let { stateNow.activeTrack.chords[it] }
                        if (chordGroup != null) {
                            val shape = chords.firstOrNull { it.name == chordGroup.name }
                            val frets = shape?.frets ?: listOf(0, 2, 2, 0, 0, 0)
                            val shifted = Hand3DPoseEngine.transposedFrets(frets, capoFret)
                            soundEngine.playChord(
                                frets = shifted,
                                stroke = chordGroup.stroke ?: "d",
                                instrument = instrument
                            )
                            val syntheticChroma = FloatArray(12)
                            chordGroup.pitchClasses.forEach { pc ->
                                val shiftedPc = ((pc + capoFret) % 12 + 12) % 12
                                syntheticChroma[shiftedPc] = 1f
                            }
                            scorer.input(
                                time = scorer.songTimeForBeat(firstNote.beat),
                                midi = firstNote.midi + capoFret,
                                isOnset = true,
                                chroma = syntheticChroma,
                                strumDirection = chordGroup.stroke ?: "d"
                            )
                        } else {
                            soundEngine.playNote(
                                midi = firstNote.midi + capoFret,
                                reference = safeReferenceA4,
                                instrument = instrument
                            )
                            scorer.input(
                                time = scorer.songTimeForBeat(firstNote.beat),
                                midi = firstNote.midi + capoFret,
                                isOnset = true,
                                chroma = null as List<Float>?,
                                strumDirection = StrumDirection.fromStroke(firstNote.stroke)
                            )
                        }
                    }
                }
            } else if (!isViewOnlyNow) {
                val reading = liveReading
                val chroma = liveChroma
                val isNewOnset = onsetCounter != lastObservedOnset
                if (isNewOnset) {
                    lastObservedOnset = onsetCounter
                }
                if (reading != null || isNewOnset) {
                    val pendingBeforeInput = scorer.nextPendingNotes
                    val refHz = safeReferenceA4.toDouble()
                    val detectedMidi = reading?.frequency?.takeIf { it > 40.0 }?.let { freq ->
                        (69.0 + 12.0 * (ln(freq / refHz) / ln(2.0))).roundToInt()
                    }
                    val strokeDir = if (isNewOnset) {
                        StrumDirection.fromStroke(chroma?.detectedStroke)
                    } else {
                        null
                    }
                    val scoringTimeSec = if (isWaitingOnPendingBeat) {
                        scorer.songTimeForBeat(resolvedBeat)
                    } else {
                        (songTimeSec - AUDIO_LATENCY_COMPENSATION_SEC).coerceAtLeast(0.0)
                    }
                    val prevResultsSize = scorer.results.size
                    val hitOutcome = scorer.input(
                        time = scoringTimeSec,
                        midi = detectedMidi,
                        isOnset = isNewOnset,
                        chroma = chroma?.bins?.toList(),
                        strumDirection = strokeDir
                    )

                    if (scorer.results.size > prevResultsSize) {
                        if (scorer.lastStrumDirectionMatched == null) {
                            activeStrumFeedback = null
                            strumFeedbackExpiresAtMs = 0L
                        }
                        val hasStrokeFault = scorer.lastStrumDirectionMatched == false
                        val timingOffset = scorer.lastTimingOffsetMs
                        val hasTimingFault = timingOffset != null &&
                            (timingOffset < LiveTutorEngine.TIMING_EARLY_THRESHOLD_MS ||
                                timingOffset > LiveTutorEngine.TIMING_LATE_THRESHOLD_MS)

                        if (hasStrokeFault || hasTimingFault) {
                            val scoredNotes = if (hitOutcome != null) {
                                val idSet = hitOutcome.hitNoteIds.toHashSet()
                                stateNow.activeTrack.notes.filter { it.id in idSet }
                            } else {
                                pendingBeforeInput
                            }
                            val diag = LiveTutorEngine.diagnosePlayAlongAttempt(
                                track = stateNow.activeTrack,
                                pendingNotes = scoredNotes,
                                capoFret = capoFret,
                                timingOffsetMs = timingOffset,
                                reading = reading,
                                chroma = chroma,
                                samples = audioEngine.recentSamples.value,
                                sampleRate = audioEngine.recentSampleRate.value,
                                overlapProbability = audioEngine.lastOverlapProbability.value,
                                allChords = chords,
                                referenceA4 = safeReferenceA4
                            )
                            if (diag != null) {
                                val bpb = stateNow.activeTrack.beatsPerBar.coerceAtLeast(1.0)
                                val noteBeat = scoredNotes.firstOrNull()?.beat ?: resolvedBeat
                                val barNum = stateNow.activeBarOffset + (noteBeat / bpb).toInt() + 1
                                val lbl = resolveTargetLabel(scoredNotes, stateNow.activeTrack, capoFret, lesson.title)
                                diagnosisExpiresAtMs = nowMs + LIVE_TUTOR_PILL_EXPIRY_MS
                                lastDiagnosisEvalMs = nowMs
                                viewModel.handleIntent(PlayAlongIntent.RecordLiveDiagnosis(diag, barNum, lbl))
                            }
                        } else {
                            // Clean hit ("Tuyệt!" / "Tốt!") immediately clears any active diagnostic pill
                            diagnosisExpiresAtMs = 0L
                            viewModel.handleIntent(PlayAlongIntent.ClearLiveDiagnosis)
                        }
                    } else if (pendingBeforeInput.isNotEmpty() &&
                        (isNewOnset || nowMs - lastDiagnosisEvalMs >= LIVE_TUTOR_DIAGNOSIS_COOLDOWN_MS)
                    ) {
                        val firstPending = pendingBeforeInput.first()
                        val targetTimeSec = scorer.songTimeForBeat(firstPending.beat)
                        val isWithinAttemptWindow = isWaitingOnPendingBeat ||
                            abs(scoringTimeSec - targetTimeSec) <= 0.40
                        if (isWithinAttemptWindow) {
                            val diag = LiveTutorEngine.diagnosePlayAlongAttempt(
                                track = stateNow.activeTrack,
                                pendingNotes = pendingBeforeInput,
                                capoFret = capoFret,
                                timingOffsetMs = null,
                                reading = reading,
                                chroma = chroma,
                                samples = audioEngine.recentSamples.value,
                                sampleRate = audioEngine.recentSampleRate.value,
                                overlapProbability = audioEngine.lastOverlapProbability.value,
                                allChords = chords,
                                referenceA4 = safeReferenceA4
                            )
                            if (diag != null) {
                                val bpb = stateNow.activeTrack.beatsPerBar.coerceAtLeast(1.0)
                                val barNum = stateNow.activeBarOffset + (firstPending.beat / bpb).toInt() + 1
                                val lbl = resolveTargetLabel(pendingBeforeInput, stateNow.activeTrack, capoFret, lesson.title)
                                diagnosisExpiresAtMs = nowMs + LIVE_TUTOR_PILL_EXPIRY_MS
                                lastDiagnosisEvalMs = nowMs
                                viewModel.handleIntent(PlayAlongIntent.RecordLiveDiagnosis(diag, barNum, lbl))
                            }
                        }
                    }
                }
            }

            // Auto-expire Live Tutor Pill after 2.2s
            if (!stateNow.isDemoDiagnosisPinned &&
                stateNow.activeDiagnosis != null &&
                diagnosisExpiresAtMs > 0L &&
                nowMs >= diagnosisExpiresAtMs
            ) {
                diagnosisExpiresAtMs = 0L
                viewModel.handleIntent(PlayAlongIntent.ClearLiveDiagnosis)
            }

            // Update auto-expiring strum direction feedback pill (1.5s or non-stroke hit)
            if (scorer.checkedStrumDirections > lastCheckedStrums) {
                lastCheckedStrums = scorer.checkedStrumDirections
                activeStrumFeedback = scorer.lastStrumDirectionMatched
                strumFeedbackExpiresAtMs = nowMs + STRUM_FEEDBACK_EXPIRY_MS
            } else if (scorer.lastStrumDirectionMatched == null) {
                activeStrumFeedback = null
                strumFeedbackExpiresAtMs = 0L
            } else if (activeStrumFeedback != null && nowMs >= strumFeedbackExpiresAtMs) {
                activeStrumFeedback = null
            }

            if (!isViewOnlyNow) {
                scorer.advance(songTimeSec)
            }

            val isSongDone = (!isViewOnlyNow && scorer.isFinished) ||
                resolvedBeat >= stateNow.activeTrack.totalBeats + 0.65
            val finalSummary = if (isSongDone) scorer.summary() else null

            val continuedInPhraseOrLoop = if (finalSummary != null) {
                viewModel.handlePhraseOrLoopCompletion(finalSummary.accuracy)
            } else {
                false
            }

            viewModel.handleIntent(
                PlayAlongIntent.TickClock(
                    currentBeat = resolvedBeat,
                    results = scorer.results.toMap(),
                    combo = scorer.combo,
                    strumMatched = activeStrumFeedback,
                    summary = if (continuedInPhraseOrLoop) null else finalSummary
                )
            )

            if (finalSummary != null) {
                if (!continuedInPhraseOrLoop) {
                    audioEngine.stop()
                    if (!isViewOnlyNow) {
                        val topMistakeHint = viewModel.uiState.value.recordedMistakes
                            .maxByOrNull { it.count }
                            ?.diagnosis
                            ?.spokenHint
                        val baseSummary = TutorScript.playAlongSummary(finalSummary.accuracy, finalSummary.stars)
                        val spokenText = if (!topMistakeHint.isNullOrBlank() && finalSummary.stars < 3) {
                            "$baseSummary $topMistakeHint"
                        } else {
                            baseSummary
                        }
                        voiceTutor.say(
                            text = spokenText,
                            isMicListening = false
                        )
                    }
                    onFinishResult(finalSummary)
                }
                break
            }
        }
    }

    val pendingNotes = remember(uiState.results, uiState.activeTrack, isViewOnly, uiState.currentBeat) {
        val candidateNotes = if (isViewOnly) {
            uiState.activeTrack.notes.filter { it.beat >= uiState.currentBeat - 0.12 }
        } else {
            uiState.activeTrack.notes.filter { !uiState.results.containsKey(it.id) }
        }
        val firstBeat = candidateNotes.firstOrNull()?.beat
        if (firstBeat == null) emptyList() else candidateNotes.filter { abs(it.beat - firstBeat) < 0.05 }
    }

    val livePendingPose = remember(pendingNotes, chords, lesson.title) {
        buildPendingHandPose(
            pendingNotes = pendingNotes,
            track = uiState.activeTrack,
            chords = chords,
            fallbackTitle = lesson.title
        )
    }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxSize()
            .background(GuitarTheme.meadowBottom)
    ) {
        val isCompactHeight = maxHeight < GuitarTheme.COMPACT_LANDSCAPE_HEIGHT_DP.dp
        val containerWidth = maxWidth

        // Full-bleed 3D Note Highway Canvas (with coral problemString lane flash)
        Highway3DCanvas(
            track = uiState.activeTrack,
            currentBeat = uiState.currentBeat,
            results = uiState.results,
            combo = uiState.combo,
            capoFret = capoFret,
            problemString = uiState.activeDiagnosis?.problemString,
            problemFlashToken = uiState.problemFlashToken,
            isPaused = uiState.isPaused || uiState.completedResult != null,
            modifier = Modifier.fillMaxSize()
        )

        // Sleek Top-Center US-Clean Live Tutor Pill (auto-clearing after 2.2s or next clean hit)
        val liveDiag = uiState.activeDiagnosis
        if (liveDiag != null && uiState.completedResult == null && uiState.countdown == null) {
            LiveTutorFloatingPill(
                diagnosis = liveDiag,
                isCompact = isCompactHeight,
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .padding(top = if (isCompactHeight) 52.dp else 64.dp)
            )
        }

        // Overlay HUD: Top Control Pills + Status Badges + Live 3D Hand PiP + Bottom Simply Dock
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(
                    horizontal = if (isCompactHeight) 10.dp else 16.dp,
                    vertical = if (isCompactHeight) 4.dp else 10.dp
                )
        ) {
            PlayAlongTopBar(
                lessonTitle = lesson.title,
                barCount = viewModel.barCount(),
                uiState = uiState,
                capoFret = capoFret,
                uiMode = uiMode,
                isViewOnly = isViewOnly,
                isCompact = isCompactHeight || containerWidth < 740.dp,
                onBack = {
                    audioEngine.stop()
                    soundEngine.stop()
                    onClose()
                },
                onTogglePause = { viewModel.handleIntent(PlayAlongIntent.TogglePause) },
                onSetGuidedPhraseMode = { viewModel.handleIntent(PlayAlongIntent.SetGuidedPhraseMode(it)) },
                onSelectLoop = { viewModel.handleIntent(PlayAlongIntent.SelectLoopSlice(it)) },
                onToggleAutoSpeedUp = { viewModel.handleIntent(PlayAlongIntent.ToggleAutoSpeedUp) },
                onCapoChange = onCapoChange,
                onToggleHand3D = { viewModel.handleIntent(PlayAlongIntent.ToggleLiveHand3D) },
                onCycleSpeed = { viewModel.handleIntent(PlayAlongIntent.CycleSpeed) },
                onToggleWaitMode = { viewModel.handleIntent(PlayAlongIntent.ToggleWaitMode) },
                onToggleDemo = { viewModel.handleIntent(PlayAlongIntent.ToggleDemoAutoPlay) },
                onToggleUiMode = onToggleUiMode
            )

            Spacer(modifier = Modifier.height(6.dp))

            // Sub-header status row: Left Guided Phrase Badge + Right Combo / Strum Direction Badges
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.Top,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                if (uiState.isGuidedPhraseMode && uiState.completedResult == null) {
                    val startBar = uiState.activeBarOffset + 1
                    val endBar = minOf(viewModel.barCount(), startBar + 1)
                    val barSpanText = if (startBar == endBar) "Ô $startBar" else "Ô $startBar–$endBar"
                    Row(
                        modifier = Modifier
                            .shadow(1.5.dp, RoundedCornerShape(50))
                            .background(GuitarTheme.surface.copy(alpha = 0.95f), RoundedCornerShape(50))
                            .border(1.dp, GuitarTheme.border, RoundedCornerShape(50))
                            .padding(horizontal = 10.dp, vertical = 4.5.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(5.dp)
                    ) {
                        SakuraIcon(
                            name = SakuraIconName.TargetFront,
                            tint = GuitarTheme.primary,
                            size = 13.dp
                        )
                        Text(
                            text = "Câu ${uiState.guidedPhraseIndex + 1}/${uiState.totalGuidedPhrases} · $barSpanText",
                            style = MaterialTheme.typography.labelSmall,
                            color = GuitarTheme.ink
                        )
                    }
                } else {
                    Spacer(modifier = Modifier.size(1.dp))
                }

                Column(
                    horizontalAlignment = Alignment.End,
                    verticalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    if (uiState.combo >= 5 && uiState.completedResult == null) {
                        val multiplier = when {
                            uiState.combo >= 20 -> "×3"
                            uiState.combo >= 10 -> "×2"
                            else -> null
                        }
                        Row(
                            modifier = Modifier
                                .background(GuitarTheme.surface.copy(alpha = 0.96f), RoundedCornerShape(50))
                                .border(1.dp, GuitarTheme.border, RoundedCornerShape(50))
                                .padding(horizontal = 11.dp, vertical = 5.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(5.dp)
                        ) {
                            SakuraIcon(
                                name = SakuraIconName.Flame,
                                tint = if (uiState.combo >= 20) GuitarTheme.pink else GuitarTheme.gold,
                                size = 16.dp
                            )
                            Text(
                                text = "${uiState.combo}",
                                style = MaterialTheme.typography.titleSmall,
                                color = GuitarTheme.ink
                            )
                            if (multiplier != null) {
                                Text(
                                    text = multiplier,
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.ExtraBold,
                                    color = Color.White,
                                    modifier = Modifier
                                        .background(
                                            if (uiState.combo >= 20) GuitarTheme.pink else GuitarTheme.gold,
                                            RoundedCornerShape(50)
                                        )
                                        .padding(horizontal = 6.dp, vertical = 1.5.dp)
                                )
                            }
                        }
                    }

                    uiState.lastStrumDirectionMatched?.let { matched ->
                        if (uiState.completedResult == null) {
                            Row(
                                modifier = Modifier
                                    .background(
                                        if (matched) GuitarTheme.mint else GuitarTheme.amberDeep,
                                        RoundedCornerShape(50)
                                    )
                                    .padding(horizontal = 10.dp, vertical = 4.5.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp)
                            ) {
                                if (matched) {
                                    SakuraIcon(
                                        name = SakuraIconName.Check,
                                        tint = Color.White,
                                        size = 13.dp
                                    )
                                } else {
                                    Icon(
                                        imageVector = Icons.Rounded.SwapVert,
                                        contentDescription = null,
                                        tint = Color.White,
                                        modifier = Modifier.size(14.dp)
                                    )
                                }
                                Text(
                                    text = if (matched) "↓/↑ Đúng chiều quạt" else "Ngược chiều quạt",
                                    style = MaterialTheme.typography.labelSmall,
                                    color = Color.White
                                )
                            }
                        }
                    }
                }
            }

            Spacer(modifier = Modifier.weight(1f))

            // Floating Live 3D Hand Coach PiP (forwarding problemString & problemFinger in real time)
            if (uiState.shouldShowLiveHand3D && uiState.completedResult == null) {
                val pipWidth = if (isCompactHeight) {
                    (containerWidth * 0.25f).coerceIn(176.dp, 224.dp)
                } else {
                    (containerWidth * 0.27f).coerceIn(236.dp, 296.dp)
                }
                val pipHeight = if (isCompactHeight) 104.dp else 156.dp
                val pipShape = RoundedCornerShape(16.dp)
                val hasFault = uiState.activeDiagnosis?.problemString != null

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(bottom = 6.dp),
                    horizontalArrangement = Arrangement.End
                ) {
                    Box(
                        modifier = Modifier
                            .size(width = pipWidth, height = pipHeight)
                            .shadow(8.dp, pipShape)
                            .clip(pipShape)
                            .clipToBounds()
                            .background(Color(0xFF2B1A12))
                            .border(
                                width = if (hasFault) 2.2.dp else 1.8.dp,
                                color = if (hasFault) GuitarTheme.pink else GuitarTheme.mapleEdge,
                                shape = pipShape
                            )
                    ) {
                        Hand3DCoachComposable(
                            poses = listOf(livePendingPose),
                            soundEngine = soundEngine,
                            audioEngine = null,
                            instrument = instrument,
                            capoFret = capoFret,
                            onCapoChange = onCapoChange,
                            compact = true,
                            minimalOverlay = true,
                            externalDiagnosis = uiState.activeDiagnosis,
                            externalProblemString = uiState.activeDiagnosis?.problemString,
                            modifier = Modifier
                                .fillMaxSize()
                                .clipToBounds()
                        )
                    }
                }
            }

            // Bottom Simply-Guitar-Style Dock (forwarding coral problemString to mini ChordDiagram)
            PlayAlongBottomDock(
                lessonTitle = lesson.title,
                uiState = uiState,
                pendingNotes = pendingNotes,
                chords = chords,
                capoFret = capoFret,
                isCompactHeight = isCompactHeight,
                onTogglePause = { viewModel.handleIntent(PlayAlongIntent.TogglePause) },
                onRestart = { viewModel.handleIntent(PlayAlongIntent.RestartRun) }
            )
        }

        // Center 3-2-1 Countdown Orb
        val countValue = uiState.countdown
        if (countValue != null) {
            Box(
                modifier = Modifier
                    .align(Alignment.Center)
                    .size(108.dp)
                    .shadow(14.dp, CircleShape)
                    .background(GuitarTheme.primary.copy(alpha = 0.95f), CircleShape)
                    .border(3.dp, Color.White, CircleShape),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = "$countValue",
                    fontSize = 58.sp,
                    fontWeight = FontWeight.ExtraBold,
                    color = Color.White
                )
            }
        }
    }

    // 3-Star Result Dialog (+ "Điểm cần sửa" Mistake Chips & 1-Tap "Tập lại ô nhịp sai")
    val result = uiState.completedResult
    if (result != null) {
        val topMistakes = remember(uiState.recordedMistakes) {
            uiState.recordedMistakes.sortedByDescending { it.count }.take(2)
        }
        PlayAlongResultDialog(
            lessonTitle = lesson.title,
            result = result,
            topMistakes = topMistakes,
            onDrillMistakes = {
                if (hasMicPermission) {
                    audioEngine.startListening()
                }
                viewModel.handleIntent(PlayAlongIntent.DrillWeakestBars)
            },
            onReplay = {
                if (hasMicPermission) {
                    audioEngine.startListening()
                }
                viewModel.handleIntent(PlayAlongIntent.RestartRun)
            },
            onDone = {
                viewModel.handleIntent(PlayAlongIntent.DismissResultDialog)
                onClose()
            }
        )
    }
}

@Composable
private fun LiveTutorFloatingPill(
    diagnosis: TutorDiagnosis,
    isCompact: Boolean,
    modifier: Modifier = Modifier
) {
    val pillShape = RoundedCornerShape(50)
    Row(
        modifier = modifier
            .shadow(6.dp, pillShape)
            .clip(pillShape)
            .background(GuitarTheme.surface.copy(alpha = 0.98f))
            .border(1.6.dp, GuitarTheme.pink, pillShape)
            .padding(
                horizontal = if (isCompact) 12.dp else 15.dp,
                vertical = if (isCompact) 5.5.dp else 7.dp
            ),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(7.dp)
    ) {
        SakuraIcon(
            name = SakuraIconName.TargetFront,
            tint = GuitarTheme.pink,
            size = if (isCompact) 14.dp else 16.dp
        )
        Text(
            text = diagnosis.badgeText,
            fontSize = if (isCompact) 12.sp else 13.5.sp,
            fontWeight = FontWeight.ExtraBold,
            color = GuitarTheme.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun GuidedPhraseSegmentedPill(
    isGuidedPhraseMode: Boolean,
    isCompact: Boolean,
    onSelectGuided: (Boolean) -> Unit,
    modifier: Modifier = Modifier
) {
    val outerShape = RoundedCornerShape(50)
    Row(
        modifier = modifier
            .defaultMinSize(minHeight = 44.dp)
            .clip(outerShape)
            .background(GuitarTheme.surface.copy(alpha = 0.94f))
            .border(1.dp, GuitarTheme.border, outerShape)
            .padding(3.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        GuidedModeTabItem(
            label = if (isCompact) "Từng câu" else "Từng câu 2 ô",
            icon = SakuraIconName.TargetFront,
            isSelected = isGuidedPhraseMode,
            isCompact = isCompact,
            onClick = { onSelectGuided(true) }
        )
        GuidedModeTabItem(
            label = "Cả bài",
            icon = SakuraIconName.Songs,
            isSelected = !isGuidedPhraseMode,
            isCompact = isCompact,
            onClick = { onSelectGuided(false) }
        )
    }
}

@Composable
private fun GuidedModeTabItem(
    label: String,
    icon: SakuraIconName,
    isSelected: Boolean,
    isCompact: Boolean,
    onClick: () -> Unit
) {
    val tabShape = RoundedCornerShape(50)
    val bgColor = if (isSelected) GuitarTheme.slateActive else Color.Transparent
    val fgColor = if (isSelected) Color.White else GuitarTheme.slateInactiveFg

    Row(
        modifier = Modifier
            .defaultMinSize(minHeight = 36.dp)
            .clip(tabShape)
            .background(bgColor)
            .clickable(role = Role.Tab, onClick = onClick)
            .padding(horizontal = if (isCompact) 8.5.dp else 11.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.5.dp)
    ) {
        SakuraIcon(
            name = icon,
            size = 13.dp,
            tint = fgColor
        )
        Text(
            text = label,
            fontSize = if (isCompact) 11.sp else 12.sp,
            fontWeight = FontWeight.Bold,
            color = fgColor,
            maxLines = 1
        )
    }
}

@Composable
private fun PlayAlongTopBar(
    lessonTitle: String,
    barCount: Int,
    uiState: PlayAlongUiState,
    capoFret: Int,
    uiMode: GuitarUIMode,
    isViewOnly: Boolean,
    isCompact: Boolean,
    onBack: () -> Unit,
    onTogglePause: () -> Unit,
    onSetGuidedPhraseMode: (Boolean) -> Unit,
    onSelectLoop: (LoopSliceOption) -> Unit,
    onToggleAutoSpeedUp: () -> Unit,
    onCapoChange: (Int) -> Unit,
    onToggleHand3D: () -> Unit,
    onCycleSpeed: () -> Unit,
    onToggleWaitMode: () -> Unit,
    onToggleDemo: () -> Unit,
    onToggleUiMode: () -> Unit
) {
    var showLoopMenu by remember { mutableStateOf(false) }
    var showCapoMenu by remember { mutableStateOf(false) }

    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(if (isCompact) 5.dp else 7.dp)
    ) {
        GuitarBackButton(onClick = onBack)

        if (!isCompact) {
            Text(
                text = lessonTitle,
                style = MaterialTheme.typography.titleSmall,
                color = GuitarTheme.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier
                    .weight(1f)
                    .background(GuitarTheme.surface.copy(alpha = 0.90f), RoundedCornerShape(50))
                    .padding(horizontal = 12.dp, vertical = 6.dp)
            )
        } else {
            Spacer(modifier = Modifier.weight(1f))
        }

        // Segmented Guided Phrase Mode: [Từng câu 2 ô | Cả bài]
        GuidedPhraseSegmentedPill(
            isGuidedPhraseMode = uiState.isGuidedPhraseMode,
            isCompact = isCompact,
            onSelectGuided = onSetGuidedPhraseMode
        )

        if (isViewOnly) {
            CircleIconButton(
                sakuraIcon = SakuraIconName.MicOff,
                contentDescription = "Chưa có micro · Chạm để bật Mẫu tự chơi",
                fill = GuitarTheme.surface,
                foreground = GuitarTheme.gold,
                size = 44.dp,
                onClick = onToggleDemo
            )
        }

        if (uiMode == GuitarUIMode.PRO) {
            CircleIconButton(
                sakuraIcon = if (uiState.isPaused) SakuraIconName.Play else SakuraIconName.Pause,
                contentDescription = if (uiState.isPaused) "Tiếp tục" else "Tạm dừng",
                fill = if (uiState.isPaused) GuitarTheme.primary else GuitarTheme.surface,
                foreground = if (uiState.isPaused) Color.White else GuitarTheme.ink,
                size = 44.dp,
                onClick = onTogglePause
            )
        }

        // Loop slice dropdown pill
        Box {
            val isLoopActive = uiState.loopSlice != LoopSliceOption.FULL || uiState.isAutoSpeedUp
            GuitarPillButton(
                text = if (uiState.loopSlice == LoopSliceOption.FULL) "Lặp" else uiState.loopSlice.shortLabel,
                sakuraIcon = SakuraIconName.Refresh,
                isSelected = isLoopActive,
                activeTint = GuitarTheme.slateActive,
                minHeight = 44.dp,
                contentPadding = PaddingValues(horizontal = 9.dp, vertical = 4.dp),
                onClick = { showLoopMenu = true }
            )
            DropdownMenu(
                expanded = showLoopMenu,
                onDismissRequest = { showLoopMenu = false }
            ) {
                DropdownMenuItem(
                    text = { Text("Cả bài") },
                    onClick = {
                        showLoopMenu = false
                        onSelectLoop(LoopSliceOption.FULL)
                    }
                )
                if (barCount >= 3) {
                    DropdownMenuItem(
                        text = { Text("2 ô đầu") },
                        onClick = {
                            showLoopMenu = false
                            onSelectLoop(LoopSliceOption.FIRST_TWO_BARS)
                        }
                    )
                }
                if (barCount >= 4) {
                    DropdownMenuItem(
                        text = { Text("Nửa đầu") },
                        onClick = {
                            showLoopMenu = false
                            onSelectLoop(LoopSliceOption.FIRST_HALF)
                        }
                    )
                    DropdownMenuItem(
                        text = { Text("Nửa sau") },
                        onClick = {
                            showLoopMenu = false
                            onSelectLoop(LoopSliceOption.SECOND_HALF)
                        }
                    )
                }
                HorizontalDivider()
                DropdownMenuItem(
                    text = { Text("Tự tăng tốc (50% → 75% → 100%)") },
                    leadingIcon = if (uiState.isAutoSpeedUp) {
                        { SakuraIcon(name = SakuraIconName.Check, size = 15.dp, tint = GuitarTheme.mint) }
                    } else null,
                    onClick = {
                        showLoopMenu = false
                        onToggleAutoSpeedUp()
                    }
                )
                DropdownMenuItem(
                    text = { Text("Chờ nốt (đợi gảy đúng)") },
                    leadingIcon = if (uiState.isWaitMode) {
                        { SakuraIcon(name = SakuraIconName.Check, size = 15.dp, tint = GuitarTheme.mint) }
                    } else null,
                    onClick = {
                        showLoopMenu = false
                        onToggleWaitMode()
                    }
                )
                DropdownMenuItem(
                    text = { Text("Xem mẫu tự chơi") },
                    leadingIcon = if (uiState.isDemoAutoPlay) {
                        { SakuraIcon(name = SakuraIconName.Check, size = 15.dp, tint = GuitarTheme.mint) }
                    } else null,
                    onClick = {
                        showLoopMenu = false
                        onToggleDemo()
                    }
                )
            }
        }

        // Capo 0..7 dropdown pill
        Box {
            GuitarPillButton(
                text = if (capoFret > 0) "Capo $capoFret" else "Capo",
                sakuraIcon = SakuraIconName.Capo,
                isSelected = capoFret > 0,
                activeTint = GuitarTheme.slateActive,
                minHeight = 44.dp,
                contentPadding = PaddingValues(horizontal = 9.dp, vertical = 4.dp),
                onClick = { showCapoMenu = true }
            )
            DropdownMenu(
                expanded = showCapoMenu,
                onDismissRequest = { showCapoMenu = false }
            ) {
                DropdownMenuItem(
                    text = { Text("Không kẹp Capo (Phím 0)") },
                    leadingIcon = if (capoFret == 0) {
                        { SakuraIcon(name = SakuraIconName.Check, size = 15.dp, tint = GuitarTheme.mint) }
                    } else null,
                    onClick = {
                        showCapoMenu = false
                        onCapoChange(0)
                    }
                )
                for (fret in 1..7) {
                    DropdownMenuItem(
                        text = { Text("Capo Phím $fret (+$fret bán âm)") },
                        leadingIcon = if (capoFret == fret) {
                            { SakuraIcon(name = SakuraIconName.Check, size = 15.dp, tint = GuitarTheme.mint) }
                        } else {
                            { SakuraIcon(name = SakuraIconName.Capo, size = 14.dp, tint = GuitarTheme.inkSecondary) }
                        },
                        onClick = {
                            showCapoMenu = false
                            onCapoChange(fret)
                        }
                    )
                }
            }
        }

        // Tay 3D PiP toggle
        GuitarPillButton(
            text = "3D",
            sakuraIcon = SakuraIconName.Hand3d,
            isSelected = uiState.shouldShowLiveHand3D,
            activeTint = GuitarTheme.slateActive,
            minHeight = 44.dp,
            contentPadding = PaddingValues(horizontal = 9.dp, vertical = 4.dp),
            onClick = onToggleHand3D
        )

        // Speed 50 / 75 / 100%
        GuitarPillButton(
            text = "${(uiState.speedMultiplier * 100.0).roundToInt()}%",
            sakuraIcon = SakuraIconName.Speed,
            isSelected = uiState.speedMultiplier < 0.99,
            activeTint = GuitarTheme.slateActive,
            minHeight = 44.dp,
            contentPadding = PaddingValues(horizontal = 9.dp, vertical = 4.dp),
            onClick = onCycleSpeed
        )

        // Chờ / Nhịp
        GuitarPillButton(
            text = if (uiState.isWaitMode) "Chờ" else "Nhịp",
            isSelected = uiState.isWaitMode,
            activeTint = GuitarTheme.primary,
            minHeight = 44.dp,
            contentPadding = PaddingValues(horizontal = 9.dp, vertical = 4.dp),
            onClick = onToggleWaitMode
        )

        // Mẫu (Demo Auto-Play) toggle
        GuitarPillButton(
            text = "Mẫu",
            sakuraIcon = SakuraIconName.Sparkles,
            isSelected = uiState.isDemoAutoPlay,
            activeTint = GuitarTheme.slateActive,
            minHeight = 44.dp,
            contentPadding = PaddingValues(horizontal = 9.dp, vertical = 4.dp),
            onClick = onToggleDemo
        )

        GuitarPillButton(
            text = if (uiMode == GuitarUIMode.EASY) "Dễ" else "Tab",
            sakuraIcon = SakuraIconName.TabStaff,
            minHeight = 44.dp,
            contentPadding = PaddingValues(horizontal = 9.dp, vertical = 4.dp),
            onClick = onToggleUiMode
        )
    }
}

@Composable
private fun PlayAlongBottomDock(
    lessonTitle: String,
    uiState: PlayAlongUiState,
    pendingNotes: List<PlayNote>,
    chords: List<ChordShape>,
    capoFret: Int,
    isCompactHeight: Boolean,
    onTogglePause: () -> Unit,
    onRestart: () -> Unit
) {
    val nextChordName = pendingNotes.firstOrNull()?.chordID
        ?.let { uiState.activeTrack.chords[it]?.name }
        ?.takeIf { it.isNotBlank() }
    val nextChordShape = remember(nextChordName, chords) {
        nextChordName?.let { name -> chords.firstOrNull { it.name == name } }
    }
    val progress = (uiState.currentBeat / uiState.activeTrack.totalBeats.coerceAtLeast(1.0))
        .toFloat()
        .coerceIn(0f, 1f)
    val hitsCount = remember(uiState.results) {
        uiState.results.values.count { it == HitGrade.PERFECT || it == HitGrade.GOOD }
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(6.dp, RoundedCornerShape(22.dp))
            .background(GuitarTheme.surface.copy(alpha = 0.95f), RoundedCornerShape(22.dp))
            .border(1.5.dp, GuitarTheme.border, RoundedCornerShape(22.dp))
            .padding(
                horizontal = if (isCompactHeight) 10.dp else 14.dp,
                vertical = if (isCompactHeight) 6.dp else 9.dp
            ),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(if (isCompactHeight) 10.dp else 14.dp)
    ) {
        CircleIconButton(
            sakuraIcon = if (uiState.isPaused) SakuraIconName.Play else SakuraIconName.Pause,
            contentDescription = if (uiState.isPaused) "Tiếp tục" else "Tạm dừng",
            fill = if (uiState.isPaused) GuitarTheme.primary else GuitarTheme.surfaceMuted,
            foreground = if (uiState.isPaused) Color.White else GuitarTheme.ink,
            size = if (isCompactHeight) 44.dp else 48.dp,
            onClick = onTogglePause
        )

        if (nextChordShape != null) {
            ChordDiagramComposable(
                shape = nextChordShape,
                size = if (isCompactHeight) 36.dp else 46.dp,
                problemString = uiState.activeDiagnosis?.problemString,
                verifiedStrings = uiState.activeDiagnosis?.stringStatuses.orEmpty()
            )
        }

        Column(modifier = Modifier.weight(1f)) {
            val targetLabel = resolveTargetLabel(pendingNotes, uiState.activeTrack, capoFret, lessonTitle)
            Text(
                text = targetLabel,
                style = MaterialTheme.typography.titleSmall,
                color = GuitarTheme.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )

            Spacer(modifier = Modifier.height(5.dp))

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(7.dp)
                    .clip(RoundedCornerShape(50))
                    .background(GuitarTheme.raised)
            ) {
                if (progress > 0f) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth(progress)
                            .fillMaxHeight()
                            .background(GuitarTheme.primary, RoundedCornerShape(50))
                    )
                }
            }
        }

        Text(
            text = "$hitsCount/${uiState.activeTrack.notes.size.coerceAtLeast(1)}",
            style = MaterialTheme.typography.labelLarge,
            color = GuitarTheme.mint
        )

        CircleIconButton(
            sakuraIcon = SakuraIconName.Refresh,
            contentDescription = "Chơi lại",
            fill = GuitarTheme.surfaceMuted,
            foreground = GuitarTheme.ink,
            size = 44.dp,
            onClick = onRestart
        )
    }
}

@Composable
private fun PlayAlongResultDialog(
    lessonTitle: String,
    result: PlayAlongResult,
    topMistakes: List<RecordedPlayMistake>,
    onDrillMistakes: () -> Unit,
    onReplay: () -> Unit,
    onDone: () -> Unit
) {
    val accuracyPct = (result.accuracy * 100.0).roundToInt().coerceIn(0, 100)
    val headline = when (result.stars) {
        3 -> "Xuất sắc! 3 Sao Vàng!"
        2 -> "Tuyệt vời! 2 Sao!"
        1 -> "Hoàn thành! 1 Sao!"
        else -> "Thử lại để đạt Sao nhé!"
    }

    Dialog(onDismissRequest = onDone) {
        GuitarCard(
            modifier = Modifier
                .widthIn(max = 580.dp)
                .fillMaxWidth(),
            padding = 22.dp,
            radius = 26.dp
        ) {
            Column(
                modifier = Modifier.fillMaxWidth(),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                StarRow(filled = result.stars, size = 40.dp)
                Spacer(modifier = Modifier.height(8.dp))
                Text(
                    text = headline,
                    style = MaterialTheme.typography.headlineSmall,
                    color = GuitarTheme.ink
                )
                Text(
                    text = lessonTitle,
                    style = MaterialTheme.typography.bodyMedium,
                    color = GuitarTheme.muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )

                Spacer(modifier = Modifier.height(12.dp))

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    ResultMetricBox(
                        label = "Chính xác",
                        value = "$accuracyPct%",
                        tint = GuitarTheme.primary,
                        modifier = Modifier.weight(1f)
                    )
                    ResultMetricBox(
                        label = "Tuyệt",
                        value = "${result.perfect}",
                        tint = GuitarTheme.mint,
                        modifier = Modifier.weight(1f)
                    )
                    ResultMetricBox(
                        label = "Tốt",
                        value = "${result.good}",
                        tint = GuitarTheme.teal,
                        modifier = Modifier.weight(1f)
                    )
                    ResultMetricBox(
                        label = "Combo",
                        value = "×${result.maxCombo}",
                        tint = GuitarTheme.tangerine,
                        modifier = Modifier.weight(1f)
                    )
                }

                if (result.checkedStrumDirections > 0) {
                    Spacer(modifier = Modifier.height(8.dp))
                    Row(
                        modifier = Modifier
                            .clip(RoundedCornerShape(50))
                            .background(GuitarTheme.teal.copy(alpha = 0.14f))
                            .border(1.dp, GuitarTheme.teal.copy(alpha = 0.42f), RoundedCornerShape(50))
                            .padding(horizontal = 14.dp, vertical = 5.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.SwapVert,
                            contentDescription = null,
                            tint = GuitarTheme.teal,
                            modifier = Modifier.size(15.dp)
                        )
                        Text(
                            text = "Chiều quạt ↓/↑: ${result.matchedStrumDirections}/${result.checkedStrumDirections}",
                            style = MaterialTheme.typography.labelLarge,
                            color = GuitarTheme.teal
                        )
                    }
                }

                if (topMistakes.isNotEmpty()) {
                    Spacer(modifier = Modifier.height(12.dp))
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(GuitarTheme.surfaceSubtle)
                            .border(1.dp, GuitarTheme.border, RoundedCornerShape(16.dp))
                            .padding(12.dp),
                        verticalArrangement = Arrangement.spacedBy(7.dp)
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            SakuraIcon(
                                name = SakuraIconName.TargetFront,
                                tint = GuitarTheme.pink,
                                size = 14.dp
                            )
                            Text(
                                text = "Điểm cần sửa",
                                style = MaterialTheme.typography.labelLarge,
                                color = GuitarTheme.ink
                            )
                        }

                        topMistakes.forEach { mistake ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(50))
                                    .background(GuitarTheme.pink.copy(alpha = 0.10f))
                                    .border(1.dp, GuitarTheme.pink.copy(alpha = 0.38f), RoundedCornerShape(50))
                                    .padding(horizontal = 11.dp, vertical = 6.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                SakuraIcon(
                                    name = SakuraIconName.TargetFront,
                                    tint = GuitarTheme.pink,
                                    size = 13.dp
                                )
                                Text(
                                    text = "Ô nhịp ${mistake.barNumber} · ${mistake.diagnosis.badgeText}",
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = GuitarTheme.ink,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f)
                                )
                            }
                        }

                        GuitarTactileButton(
                            text = "Tập lại ô nhịp sai",
                            sakuraIcon = SakuraIconName.Refresh,
                            isPrimary = false,
                            onClick = onDrillMistakes,
                            minHeight = 44.dp,
                            radius = 12.dp,
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }

                Spacer(modifier = Modifier.height(16.dp))

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    GuitarTactileButton(
                        text = "Chơi lại",
                        sakuraIcon = SakuraIconName.Refresh,
                        isPrimary = false,
                        onClick = onReplay,
                        modifier = Modifier.weight(1f)
                    )
                    GuitarTactileButton(
                        text = "Hoàn thành",
                        onClick = onDone,
                        modifier = Modifier.weight(1f)
                    )
                }
            }
        }
    }
}

@Composable
private fun ResultMetricBox(
    label: String,
    value: String,
    tint: Color,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier
            .background(GuitarTheme.raised, RoundedCornerShape(14.dp))
            .padding(vertical = 10.dp, horizontal = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text(
            text = value,
            style = MaterialTheme.typography.titleMedium,
            color = tint
        )
        Text(
            text = label,
            style = MaterialTheme.typography.labelSmall,
            color = GuitarTheme.muted
        )
    }
}

private fun resolveTargetLabel(
    pendingNotes: List<PlayNote>,
    track: PlayTrack,
    capoFret: Int,
    fallbackTitle: String
): String {
    val nextChordName = pendingNotes.firstOrNull()?.chordID
        ?.let { track.chords[it]?.name }
        ?.takeIf { it.isNotBlank() }
    return when {
        nextChordName != null && capoFret > 0 -> {
            val sounded = Hand3DPoseEngine.transposedChordName(nextChordName, capoFret)
            "$nextChordName → $sounded"
        }
        nextChordName != null -> nextChordName
        pendingNotes.isNotEmpty() -> {
            val n = pendingNotes.first()
            "D${n.string} · P${n.fret} (${midiNoteLetter(n.midi + capoFret)})"
        }
        else -> fallbackTitle
    }
}

private fun buildPendingHandPose(
    pendingNotes: List<PlayNote>,
    track: PlayTrack,
    chords: List<ChordShape>,
    fallbackTitle: String
): Hand3DPose {
    val chordName = pendingNotes.firstOrNull()?.chordID
        ?.let { track.chords[it]?.name }
        ?.takeIf { it.isNotBlank() }
    if (chordName != null) {
        val shape = chords.firstOrNull { it.name == chordName }
        if (shape != null) {
            return Hand3DPoseEngine.poseForChord(shape)
        }
    }
    if (pendingNotes.isNotEmpty()) {
        val guitarNotes = pendingNotes.map { pn ->
            GuitarNote(string = pn.string, fret = pn.fret, finger = pn.finger, pluck = null)
        }
        val first = pendingNotes.first()
        return Hand3DPoseEngine.poseForNotes(guitarNotes, "D${first.string} · P${first.fret}")
    }
    return Hand3DPoseEngine.poseForNotes(emptyList(), fallbackTitle)
}
