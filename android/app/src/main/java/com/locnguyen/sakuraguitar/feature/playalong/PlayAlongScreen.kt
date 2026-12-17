package com.locnguyen.sakuraguitar.feature.playalong

import com.locnguyen.sakuraguitar.ui.localized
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
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.graphics.graphicsLayer
import com.locnguyen.sakuraguitar.core.progression.PlayStroke
import com.locnguyen.sakuraguitar.core.progression.PracticeIssue
import com.locnguyen.sakuraguitar.ui.HighwayTheme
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
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.core.content.ContextCompat
import androidx.lifecycle.ViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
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
import com.locnguyen.sakuraguitar.core.progression.AttemptGate
import com.locnguyen.sakuraguitar.core.progression.HitGrade
import com.locnguyen.sakuraguitar.core.progression.PlayAlongResult
import com.locnguyen.sakuraguitar.core.progression.PlayAlongScorer
import com.locnguyen.sakuraguitar.core.progression.PlayNote
import com.locnguyen.sakuraguitar.core.progression.PlayTrack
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
import com.locnguyen.sakuraguitar.ui.TabAndStaffPreviewComposable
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
private const val LIVE_TUTOR_PILL_EXPIRY_MS = 2_200L
private const val GUIDED_PHRASE_COMFORT_SPEED = 0.75
private const val GUIDED_PHRASE_MASTERY_THRESHOLD = 0.70
private const val MIN_REFERENCE_A4_HZ = 435
private const val MAX_REFERENCE_A4_HZ = 445

enum class LoopSliceOption(val title: String, val shortLabel: String) {
    FULL(localized("Cả bài", "Full lesson"), localized("Cả bài", "Full lesson")),
    FIRST_TWO_BARS(localized("2 ô đầu", "First 2 bars"), localized("2 ô", "2 bars")),
    FIRST_HALF(localized("Nửa đầu", "First half"), localized("1/2 đầu", "First half")),
    SECOND_HALF(localized("Nửa sau", "Second half"), localized("1/2 sau", "Second half")),
    WEAK_BARS(localized("Ô nhịp sai", "Missed bars"), localized("Ô sai", "Missed bars"))
}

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
    data class RecordLiveDiagnosis(val diagnosis: TutorDiagnosis) : PlayAlongIntent
    data object ClearLiveDiagnosis : PlayAlongIntent
    data class TickClock(
        val currentBeat: Double,
        val results: Map<Int, HitGrade>,
        val combo: Int,
        val feedback: PlayStroke?,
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
    val feedback: PlayStroke? = null,
    val activeDiagnosis: TutorDiagnosis? = null,
    val problemFlashToken: Int = 0,
    val isDemoDiagnosisPinned: Boolean = false,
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

    private val totalBarCount = fullTrack.barCount
    private val passedPhrases = mutableListOf<PlayAlongResult>()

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
                if (_uiState.value.completedResult != null && _uiState.value.isGuidedPhraseMode) {
                    handleIntent(PlayAlongIntent.SetGuidedPhraseMode(true))
                    return
                }
                _uiState.update { state ->
                    state.copy(
                        countdown = COUNTDOWN_START_VALUE,
                        isPaused = false,
                        currentBeat = 0.0,
                        results = emptyMap(),
                        combo = 0,
                        feedback = null,
                        activeDiagnosis = null,
                        isDemoDiagnosisPinned = false,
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
                // Start a clean take so a demonstration cannot earn progress for a player.
                _uiState.update { it.copy(isDemoAutoPlay = !it.isDemoAutoPlay) }
                if (_uiState.value.isGuidedPhraseMode) handleIntent(PlayAlongIntent.SetGuidedPhraseMode(true))
                else handleIntent(PlayAlongIntent.RestartRun)
            }
            PlayAlongIntent.ToggleAutoSpeedUp -> {
                _uiState.update { state ->
                    val nextAuto = !state.isAutoSpeedUp
                    val nextSpeed = if (nextAuto && state.speedMultiplier >= 0.99) 0.5 else state.speedMultiplier
                    state.copy(isAutoSpeedUp = nextAuto, speedMultiplier = nextSpeed)
                }
            }
            is PlayAlongIntent.SetGuidedPhraseMode -> {
                passedPhrases.clear()
                _uiState.update { state ->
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
                            feedback = null,
                            activeDiagnosis = null,
                            isDemoDiagnosisPinned = false,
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
                            feedback = null,
                            activeDiagnosis = null,
                            isDemoDiagnosisPinned = false,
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
                        feedback = null,
                        activeDiagnosis = null,
                        isDemoDiagnosisPinned = false,
                        completedResult = null,
                        runGeneration = state.runGeneration + 1
                    )
                }
            }
            PlayAlongIntent.DrillWeakestBars -> {
                _uiState.update { state ->
                    val topFaultBar = (state.completedResult?.focusBars?.firstOrNull()?.bar ?: 1) - 1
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
                        feedback = null,
                        activeDiagnosis = null,
                        isDemoDiagnosisPinned = false,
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
                    state.copy(
                        activeDiagnosis = intent.diagnosis,
                        problemFlashToken = state.problemFlashToken + 1,
                        isDemoDiagnosisPinned = false,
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
                        feedback = intent.feedback,
                        completedResult = intent.summary ?: state.completedResult
                    )
                }
            }
            PlayAlongIntent.DismissResultDialog -> {
                _uiState.update { it.copy(completedResult = null) }
            }
        }
    }

    fun overallResult(last: PlayAlongResult): PlayAlongResult =
        if (_uiState.value.isGuidedPhraseMode) PlayAlongResult.combine(passedPhrases + last) else last

    fun handlePhraseOrLoopCompletion(result: PlayAlongResult): Boolean {
        val accuracy = result.accuracy
        val state = _uiState.value
        if (state.isGuidedPhraseMode) {
            if (accuracy >= GUIDED_PHRASE_MASTERY_THRESHOLD) {
                val nextPhrase = state.guidedPhraseIndex + 1
                if (nextPhrase < state.totalGuidedPhrases) {
                    passedPhrases.add(result)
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
                            feedback = null,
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
                        feedback = null,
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
    val theme = remember(context) { HighwayTheme.load(context) }
    var screenActive by remember(lesson.id) { mutableStateOf(true) }
    var unclearUntilMs by remember(uiState.runGeneration) { mutableStateOf(0L) }
    val lifecycleOwner = LocalLifecycleOwner.current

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
        // The capture effect below starts only while this screen still wants input.
    }

    LaunchedEffect(lesson.id) {
        voiceTutor.stop()
        if (debugDemoKind != null) {
            return@LaunchedEffect
        }
        if (screenActive && !hasMicPermission && !uiState.isDemoAutoPlay) {
            permissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
        }
    }

    LaunchedEffect(screenActive, hasMicPermission, uiState.countdown, uiState.isPaused, uiState.isDemoAutoPlay) {
        // Warm up the recorder on the final count. The attack gate excludes the count-in click.
        if (screenActive && hasMicPermission && (uiState.countdown == 1 || uiState.countdown == null) &&
            !uiState.isPaused && !uiState.isDemoAutoPlay && debugDemoKind == null
        ) {
            audioEngine.startListening(checkOverlap = uiState.activeTrack.chords.isEmpty())
        } else {
            audioEngine.stop()
        }
    }

    LaunchedEffect(audioError, permissionDenied, isAudioListening) {
        if ((audioError != null || permissionDenied) && uiState.countdown == null &&
            !uiState.isPaused && !uiState.isDemoAutoPlay && !isAudioListening
        ) viewModel.handleIntent(PlayAlongIntent.TogglePause)
    }

    DisposableEffect(lesson.id, lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP) {
                screenActive = false
                audioEngine.stop()
                if (!viewModel.uiState.value.isPaused) viewModel.handleIntent(PlayAlongIntent.TogglePause)
            } else if (event == Lifecycle.Event.ON_START) {
                screenActive = true
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            screenActive = false
            lifecycleOwner.lifecycle.removeObserver(observer)
            audioEngine.stop()
            soundEngine.stop()
        }
    }

    val scorer = remember(uiState.runGeneration, uiState.activeTrack) {
        PlayAlongScorer(uiState.activeTrack, barOffset = uiState.activeBarOffset).also {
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
    LaunchedEffect(
        uiState.runGeneration,
        uiState.countdown,
        uiState.isPaused,
        uiState.isDemoAutoPlay,
        screenActive
    ) {
        if (uiState.countdown != null || uiState.isPaused || !screenActive) return@LaunchedEffect
        val generation = uiState.runGeneration
        scorer.breakTimingSequence()
        val leadIn = if (uiState.currentBeat == 0.0 && scorer.results.isEmpty()) 0.15 else 0.0
        val attempts = AttemptGate().also { it.begin(System.nanoTime() / 1_000_000_000.0 - leadIn) }
        var lastFrameSession: Long? = null
        var lastFrameIndex: Long? = null
        var accumulatedBeats = uiState.currentBeat
        var lastFrameNs = 0L
        var diagnosisExpiresAtMs = 0L
        var finishedAtNs: Long? = null

        while (isActive) {
            val frameNs = withFrameNanos { it }
            if (lastFrameNs == 0L) {
                lastFrameNs = frameNs
                continue
            }
            val dtSec = ((frameNs - lastFrameNs) / 1_000_000_000.0).coerceIn(0.0, 0.1)
            lastFrameNs = frameNs

            val stateNow = viewModel.uiState.value
            if (stateNow.isPaused || stateNow.completedResult != null ||
                stateNow.runGeneration != generation) break

            val isViewOnlyNow = !stateNow.isDemoAutoPlay &&
                (!hasMicPermission || audioEngine.permissionDenied.value ||
                    (!audioEngine.isListening.value && audioEngine.errorMessage.value != null))
            scorer.speed = stateNow.speedMultiplier
            scorer.waitMode = stateNow.isWaitMode && !isViewOnlyNow && !stateNow.isDemoAutoPlay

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

            var hitThisFrame: PlayStroke? = null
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
                            scorer.demoInput(firstNote, scorer.songTimeForBeat(firstNote.beat))
                        } else {
                            soundEngine.playNote(
                                midi = firstNote.midi + capoFret,
                                reference = safeReferenceA4,
                                instrument = instrument
                            )
                            scorer.demoInput(firstNote, scorer.songTimeForBeat(firstNote.beat))
                        }
                    }
                }
            } else if (!isViewOnlyNow && !scorer.isFinished) {
                val frame = audioEngine.analysisFrame.value
                val nowMono = System.nanoTime() / 1_000_000_000.0
                if (frame != null && (frame.sessionId != lastFrameSession || frame.sampleIndex != lastFrameIndex)) {
                    lastFrameSession = frame.sessionId
                    lastFrameIndex = frame.sampleIndex
                    if (nowMono - frame.captureTime in 0.0..AttemptGate.MAXIMUM_EVIDENCE_DELAY &&
                        attempts.canEvaluate(frame.sessionId, frame.attackId, frame.attackTime,
                            frame.captureTime, frame.discontinuity)
                    ) {
                        val attackTime = frame.attackTime!!
                        val attackId = frame.attackId!!
                        val reading = frame.reading
                        val chroma = frame.chroma
                        val detectedMidi = reading?.frequency?.takeIf { it > 40.0 }?.let { freq ->
                            (69.0 + 12.0 * (ln(freq / frame.referenceA4) / ln(2.0))).roundToInt()
                        }
                        val scoringTime = if (isWaitingOnPendingBeat) {
                            scorer.songTimeForBeat(resolvedBeat)
                        } else {
                            songTimeSec + attackTime - nowMono
                        }
                        val hitOutcome = scorer.input(
                            time = scoringTime,
                            midi = detectedMidi,
                            isOnset = true,
                            chroma = chroma?.bins?.toList(),
                            strumDirection = StrumDirection.fromStroke(chroma?.detectedStroke)
                        )
                        if (hitOutcome != null) {
                            attempts.consume(attackId)
                            unclearUntilMs = 0L
                            hitThisFrame = scorer.latestStroke
                            val timingOffset = hitThisFrame?.offsetMs
                            val hasTimingFault = timingOffset != null &&
                                (timingOffset < LiveTutorEngine.TIMING_EARLY_THRESHOLD_MS - 1e-7 ||
                                    timingOffset > LiveTutorEngine.TIMING_LATE_THRESHOLD_MS + 1e-7)
                            if (scorer.lastStrumDirectionMatched == false || hasTimingFault) {
                                val ids = hitOutcome.hitNoteIds.toHashSet()
                                val scoredNotes = stateNow.activeTrack.notes.filter { it.id in ids }
                                val diag = LiveTutorEngine.diagnosePlayAlongAttempt(
                                    track = stateNow.activeTrack, pendingNotes = scoredNotes,
                                    capoFret = capoFret, timingOffsetMs = timingOffset,
                                    reading = reading, chroma = chroma,
                                    overlapProbability = frame.overlapProbability,
                                    allChords = chords, referenceA4 = frame.referenceA4
                                )
                                if (diag != null) {
                                    diagnosisExpiresAtMs = nowMs + LIVE_TUTOR_PILL_EXPIRY_MS
                                    viewModel.handleIntent(PlayAlongIntent.RecordLiveDiagnosis(diag))
                                }
                            } else {
                                diagnosisExpiresAtMs = 0L
                                viewModel.handleIntent(PlayAlongIntent.ClearLiveDiagnosis)
                            }
                        } else if (!scorer.isFinished && frame.captureTime - attackTime >= 0.18) {
                            unclearUntilMs = nowMs + 1_200L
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

            if (!isViewOnlyNow) {
                val expired = scorer.advance(songTimeSec - if (stateNow.isDemoAutoPlay) 0.0 else AttemptGate.MAXIMUM_EVIDENCE_DELAY)
                if (expired.isNotEmpty()) unclearUntilMs = 0L
            }

            // A short final note can finish before delayed microphone evidence arrives.
            val atEnd = resolvedBeat >= stateNow.activeTrack.totalBeats + 0.65
            if (scorer.isFinished && finishedAtNs == null) finishedAtNs = frameNs
            // Give the last label time to appear before the report opens.
            val isSongDone = when {
                isViewOnlyNow || stateNow.activeTrack.notes.isEmpty() -> atEnd
                stateNow.isDemoAutoPlay -> scorer.isFinished
                else -> finishedAtNs?.let { frameNs - it >= 420_000_000L } == true
            }
            val summary = if (isSongDone) scorer.summary(!isViewOnlyNow && !stateNow.isDemoAutoPlay) else null
            if (summary != null && !isViewOnlyNow && summary.noteCount > 0 && viewModel.handlePhraseOrLoopCompletion(summary)) {
                // The next phrase owns a new clock. Do not overwrite it with this frame.
                break
            }
            val finalSummary = summary?.let(viewModel::overallResult)
            viewModel.handleIntent(
                PlayAlongIntent.TickClock(
                    currentBeat = resolvedBeat,
                    results = scorer.results,
                    combo = scorer.combo,
                    feedback = when {
                        stateNow.isDemoAutoPlay || isViewOnlyNow -> null
                        hitThisFrame != null -> hitThisFrame
                        scorer.results.size == stateNow.results.size -> stateNow.feedback
                        else -> scorer.latestStroke
                    },
                    summary = finalSummary
                )
            )

            if (finalSummary != null) {
                audioEngine.stop()
                if (finalSummary.isScored) {
                    val focus = finalSummary.focusBars.firstOrNull()
                    val percent = (finalSummary.accuracy * 100).roundToInt()
                    val spoken = if (focus != null) {
                        localized("Ô nhịp ${focus.bar}. ", "Bar ${focus.bar}. ") + focus.issue.tip()
                    } else localized("Chính xác $percent phần trăm.", "$percent percent accuracy.")
                    voiceTutor.say(text = spoken, isMicListening = false)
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
            .background(if (uiMode == GuitarUIMode.EASY) theme.sky.last() else GuitarTheme.background)
    ) {
        val isCompactHeight = maxHeight < GuitarTheme.COMPACT_LANDSCAPE_HEIGHT_DP.dp
        val containerWidth = maxWidth

        // Full-bleed 3D Note Highway Canvas (with coral problemString lane flash)
        if (uiMode == GuitarUIMode.EASY) Highway3DCanvas(
            track = uiState.activeTrack,
            theme = theme,
            barOffset = uiState.activeBarOffset,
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
        if (liveDiag != null && uiState.isDemoDiagnosisPinned && uiState.completedResult == null && uiState.countdown == null) {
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
                onRetryMic = {
                    if (hasMicPermission) {
                        if (uiState.isPaused) viewModel.handleIntent(PlayAlongIntent.TogglePause)
                        audioEngine.stop()
                        audioEngine.startListening(checkOverlap = uiState.activeTrack.chords.isEmpty())
                    } else if (screenActive) permissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                },
                onSetGuidedPhraseMode = {
                    if (it != uiState.isGuidedPhraseMode) viewModel.handleIntent(PlayAlongIntent.SetGuidedPhraseMode(it))
                },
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

            // Keep the feedback slot stable even as consecutive grades replace one another.
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.Top,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                if (uiState.isGuidedPhraseMode && uiState.completedResult == null) {
                    val startBar = uiState.activeBarOffset + 1
                    val endBar = minOf(viewModel.barCount(), startBar + 1)
                    val barSpanText = if (startBar == endBar) localized("Ô $startBar", "Bar $startBar") else localized("Ô $startBar–$endBar", "Bars $startBar–$endBar")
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
                            text = localized("Câu ${uiState.guidedPhraseIndex + 1}/${uiState.totalGuidedPhrases} · $barSpanText", "Phrase ${uiState.guidedPhraseIndex + 1}/${uiState.totalGuidedPhrases} · $barSpanText"),
                            style = MaterialTheme.typography.labelSmall,
                            color = GuitarTheme.ink
                        )
                    }
                }
                Box(
                    Modifier.weight(1f).height(28.dp),
                    contentAlignment = if (uiState.isGuidedPhraseMode) Alignment.Center
                        else androidx.compose.ui.BiasAlignment(-0.40f, 0f)
                ) {
                    if (uiState.completedResult == null && uiState.countdown == null && !uiState.isDemoAutoPlay && !isViewOnly) {
                        StrokeLabel(uiState.feedback, unclearUntilMs > System.currentTimeMillis())
                    }
                }
                Column(
                    horizontalAlignment = Alignment.End,
                    verticalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    if (!uiState.isDemoAutoPlay && uiState.combo >= 5 && uiState.completedResult == null) {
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

                }
            }

            if (uiMode == GuitarUIMode.PRO) {
                val tick = uiState.activeBarOffset * lesson.ticksPerBar +
                    (uiState.currentBeat.coerceAtLeast(0.0) * lesson.ticksPerBeat).toInt()
                val bar = (tick / lesson.ticksPerBar).coerceIn(0, lesson.barCount - 1)
                val event = lesson.eventAtOrBefore(tick)
                val highlight = event?.takeIf {
                    it.startTick / lesson.ticksPerBar == bar && tick < it.startTick + it.durationTick
                }?.startTick
                Row(
                    Modifier.weight(1f).fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    TabAndStaffPreviewComposable(
                        lesson = lesson, modifier = Modifier.weight(1f),
                        barIndex = bar, highlightedTick = highlight, scrollThrough = true
                    )
                    if (isCompactHeight && uiState.shouldShowLiveHand3D && uiState.completedResult == null) {
                        PlayAlongHandPreview(livePendingPose, soundEngine, instrument, capoFret,
                            onCapoChange, uiState.activeDiagnosis, containerWidth, true)
                    }
                }
            } else {
                Spacer(modifier = Modifier.weight(1f))
            }

            // Floating Live 3D Hand Coach PiP (forwarding problemString & problemFinger in real time)
            if (uiState.shouldShowLiveHand3D && uiState.completedResult == null &&
                !(uiMode == GuitarUIMode.PRO && isCompactHeight)) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(bottom = 6.dp),
                    horizontalArrangement = Arrangement.End
                ) {
                    PlayAlongHandPreview(livePendingPose, soundEngine, instrument, capoFret,
                        onCapoChange, uiState.activeDiagnosis, containerWidth, isCompactHeight)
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

    uiState.completedResult?.let { result ->
        PlayAlongResultDialog(
            lessonTitle = lesson.title,
            result = result,
            demo = uiState.isDemoAutoPlay,
            onDrillMistakes = { viewModel.handleIntent(PlayAlongIntent.DrillWeakestBars) },
            onReplay = { viewModel.handleIntent(PlayAlongIntent.RestartRun) },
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
            label = if (isCompact) localized("Từng câu", "By phrase") else localized("Từng câu 2 ô", "2-bar phrases"),
            icon = SakuraIconName.TargetFront,
            isSelected = isGuidedPhraseMode,
            isCompact = isCompact,
            onClick = { onSelectGuided(true) }
        )
        GuidedModeTabItem(
            label = localized("Cả bài", "Full lesson"),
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
private fun PlayAlongHandPreview(
    pose: Hand3DPose,
    sound: PracticeSoundEngine,
    instrument: GuitarInstrument,
    capo: Int,
    onCapoChange: (Int) -> Unit,
    diagnosis: TutorDiagnosis?,
    containerWidth: Dp,
    compact: Boolean
) {
    val width = if (compact) (containerWidth * 0.25f).coerceIn(176.dp, 224.dp)
        else (containerWidth * 0.27f).coerceIn(236.dp, 296.dp)
    val shape = RoundedCornerShape(16.dp)
    val hasFault = diagnosis?.problemString != null
    Box(
        Modifier.size(width = width, height = if (compact) 104.dp else 156.dp)
            .shadow(8.dp, shape).clip(shape).clipToBounds()
            .background(Color(0xFF2B1A12))
            .border(if (hasFault) 2.2.dp else 1.8.dp,
                if (hasFault) GuitarTheme.pink else GuitarTheme.mapleEdge, shape)
    ) {
        Hand3DCoachComposable(
            poses = listOf(pose), soundEngine = sound, audioEngine = null,
            instrument = instrument, capoFret = capo, onCapoChange = onCapoChange,
            compact = true, minimalOverlay = true, externalDiagnosis = diagnosis,
            externalProblemString = diagnosis?.problemString,
            modifier = Modifier.fillMaxSize().clipToBounds()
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
    onRetryMic: () -> Unit,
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
                sakuraIcon = SakuraIconName.Mic,
                contentDescription = localized("Thử lại micro", "Retry microphone"),
                fill = GuitarTheme.surface,
                foreground = GuitarTheme.ink,
                size = 44.dp,
                onClick = onRetryMic
            )
            CircleIconButton(
                sakuraIcon = SakuraIconName.MicOff,
                contentDescription = localized("Chưa có micro · Chạm để bật Mẫu tự chơi", "No microphone · Play demo"),
                fill = GuitarTheme.surface,
                foreground = GuitarTheme.gold,
                size = 44.dp,
                onClick = onToggleDemo
            )
        }

        if (uiMode == GuitarUIMode.PRO) {
            CircleIconButton(
                sakuraIcon = if (uiState.isPaused) SakuraIconName.Play else SakuraIconName.Pause,
                contentDescription = if (uiState.isPaused) localized("Tiếp tục", "Resume") else localized("Tạm dừng", "Pause"),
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
                text = if (uiState.loopSlice == LoopSliceOption.FULL) localized("Lặp", "Loop") else uiState.loopSlice.shortLabel,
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
                    text = { Text(localized("Cả bài", "Full lesson")) },
                    onClick = {
                        showLoopMenu = false
                        onSelectLoop(LoopSliceOption.FULL)
                    }
                )
                if (barCount >= 3) {
                    DropdownMenuItem(
                        text = { Text(localized("2 ô đầu", "First 2 bars")) },
                        onClick = {
                            showLoopMenu = false
                            onSelectLoop(LoopSliceOption.FIRST_TWO_BARS)
                        }
                    )
                }
                if (barCount >= 4) {
                    DropdownMenuItem(
                        text = { Text(localized("Nửa đầu", "First half")) },
                        onClick = {
                            showLoopMenu = false
                            onSelectLoop(LoopSliceOption.FIRST_HALF)
                        }
                    )
                    DropdownMenuItem(
                        text = { Text(localized("Nửa sau", "Second half")) },
                        onClick = {
                            showLoopMenu = false
                            onSelectLoop(LoopSliceOption.SECOND_HALF)
                        }
                    )
                }
                HorizontalDivider()
                DropdownMenuItem(
                    text = { Text(localized("Tự tăng tốc (50% → 75% → 100%)", "Auto speed (50% → 75% → 100%)")) },
                    leadingIcon = if (uiState.isAutoSpeedUp) {
                        { SakuraIcon(name = SakuraIconName.Check, size = 15.dp, tint = GuitarTheme.mint) }
                    } else null,
                    onClick = {
                        showLoopMenu = false
                        onToggleAutoSpeedUp()
                    }
                )
                DropdownMenuItem(
                    text = { Text(localized("Chờ nốt (đợi gảy đúng)", "Wait for the correct note")) },
                    leadingIcon = if (uiState.isWaitMode) {
                        { SakuraIcon(name = SakuraIconName.Check, size = 15.dp, tint = GuitarTheme.mint) }
                    } else null,
                    onClick = {
                        showLoopMenu = false
                        onToggleWaitMode()
                    }
                )
                DropdownMenuItem(
                    text = { Text(localized("Xem mẫu tự chơi", "Play demo")) },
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
                    text = { Text(localized("Không kẹp Capo (Phím 0)", "No capo (fret 0)")) },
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
                        text = { Text(localized("Capo Phím $fret (+$fret bán âm)", "Capo fret $fret (+$fret semitones)")) },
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
            text = if (uiState.isWaitMode) localized("Chờ", "Wait") else localized("Nhịp", "Rhythm"),
            isSelected = uiState.isWaitMode,
            activeTint = GuitarTheme.primary,
            minHeight = 44.dp,
            contentPadding = PaddingValues(horizontal = 9.dp, vertical = 4.dp),
            onClick = onToggleWaitMode
        )

        // Mẫu (Demo Auto-Play) toggle
        GuitarPillButton(
            text = localized("Mẫu", "Demo"),
            sakuraIcon = SakuraIconName.Sparkles,
            isSelected = uiState.isDemoAutoPlay,
            activeTint = GuitarTheme.slateActive,
            minHeight = 44.dp,
            contentPadding = PaddingValues(horizontal = 9.dp, vertical = 4.dp),
            onClick = onToggleDemo
        )

        GuitarPillButton(
            text = if (uiMode == GuitarUIMode.EASY) localized("Dễ", "Easy") else "Tab",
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
    val targets = remember(uiState.activeTrack) {
        uiState.activeTrack.notes.filter { note ->
            note.chordId == null || uiState.activeTrack.chords[note.chordId]?.noteIds?.first() == note.id
        }
    }
    val hitsCount = remember(uiState.results, targets) {
        targets.count { note -> uiState.results[note.id]?.let { it != HitGrade.MISS } == true }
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
            contentDescription = if (uiState.isPaused) localized("Tiếp tục", "Resume") else localized("Tạm dừng", "Pause"),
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
            text = "$hitsCount/${targets.size}",
            style = MaterialTheme.typography.labelLarge,
            color = GuitarTheme.mint
        )

        CircleIconButton(
            sakuraIcon = SakuraIconName.Refresh,
            contentDescription = localized("Chơi lại", "Replay"),
            fill = GuitarTheme.surfaceMuted,
            foreground = GuitarTheme.ink,
            size = 44.dp,
            onClick = onRestart
        )
    }
}

private fun HitGrade.title() = when (this) {
    HitGrade.PERFECT -> localized("Chuẩn", "Perfect")
    HitGrade.GOOD -> localized("Tốt", "Good")
    HitGrade.NEAR_MISS -> localized("Suýt đúng", "Near Miss")
    HitGrade.MISS -> localized("Trượt", "Miss")
}

private val HitGrade.ink: Color
    get() = when (this) {
        HitGrade.PERFECT -> Color(0xFF166534)
        HitGrade.GOOD -> Color(0xFF1E40AF)
        HitGrade.NEAR_MISS -> Color(0xFF92400E)
        HitGrade.MISS -> Color(0xFF9F1239)
    }

@Composable
private fun StrokeLabel(stroke: PlayStroke?, unclear: Boolean) {
    val opacity = remember { Animatable(0f) }
    LaunchedEffect(stroke, unclear) {
        if (stroke == null && !unclear) return@LaunchedEffect
        opacity.snapTo(1f)
        if (!unclear) {
            delay(420)
            opacity.animateTo(0f, tween(180))
        }
    }
    val label = when {
        unclear -> localized("Chưa nghe rõ", "Unclear sound")
        stroke == null -> return
        stroke.directionMatched == false -> (if (stroke.offsetMs == null) "" else stroke.grade.title() + " · ") +
            localized("đảo chiều", "reverse strum")
        stroke.grade == HitGrade.MISS -> stroke.grade.title()
        stroke.offsetMs == null -> localized("Đúng", "Matched")
        stroke.timingIssue == PracticeIssue.EARLY -> stroke.grade.title() + localized(" · sớm", " · early")
        stroke.timingIssue == PracticeIssue.LATE -> stroke.grade.title() + localized(" · trễ", " · late")
        else -> stroke.grade.title()
    }
    val ink = if (unclear || stroke?.directionMatched == false) HitGrade.NEAR_MISS.ink
        else stroke?.grade?.ink ?: GuitarTheme.ink
    Text(
        text = label, color = ink, style = MaterialTheme.typography.labelLarge,
        fontWeight = FontWeight.Bold, maxLines = 1,
        modifier = Modifier.graphicsLayer { alpha = opacity.value }
            .background(Color.White, CircleShape)
            .border(1.dp, ink.copy(alpha = 0.35f), CircleShape)
            .padding(horizontal = 13.dp, vertical = 3.dp)
    )
}

private fun PracticeIssue.label() = when (this) {
    PracticeIssue.MISSED -> localized("trượt", "missed")
    PracticeIssue.EARLY -> localized("sớm", "early")
    PracticeIssue.LATE -> localized("trễ", "late")
    PracticeIssue.STRUM -> localized("ngược chiều", "wrong direction")
}

private fun PracticeIssue.tip() = when (this) {
    PracticeIssue.MISSED -> localized("Hạ tốc độ, gảy rõ từng phách.", "Slow down and play each beat clearly.")
    PracticeIssue.EARLY -> localized("Đợi nốt chạm vạch rồi gảy.", "Wait for the note to reach the line.")
    PracticeIssue.LATE -> localized("Chuẩn bị tay trước khi nốt tới vạch.", "Get ready before the note reaches the line.")
    PracticeIssue.STRUM -> localized("Theo mũi tên lên, xuống khi quạt.", "Follow the up and down arrows.")
}

@Composable
private fun PlayAlongResultDialog(
    lessonTitle: String,
    result: PlayAlongResult,
    demo: Boolean,
    onDrillMistakes: () -> Unit,
    onReplay: () -> Unit,
    onDone: () -> Unit
) {
    Dialog(onDismissRequest = onDone, properties = androidx.compose.ui.window.DialogProperties(usePlatformDefaultWidth = false)) {
        GuitarCard(
            modifier = Modifier.padding(12.dp).widthIn(max = 530.dp).fillMaxWidth(),
            padding = 16.dp, radius = 20.dp
        ) {
            Column(
                modifier = Modifier.weight(1f, fill = false).verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(lessonTitle, modifier = Modifier.weight(1f), maxLines = 1,
                        overflow = TextOverflow.Ellipsis, style = MaterialTheme.typography.titleMedium,
                        color = GuitarTheme.ink)
                    if (result.isScored) StarRow(filled = result.stars, size = 22.dp)
                }
                if (!result.isScored) {
                    Text(if (demo) localized("Đã phát xong bản mẫu", "Demo finished")
                        else localized("Lượt này không chấm điểm", "Unscored session"),
                        color = GuitarTheme.inkSecondary)
                } else {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        result.smoothness?.let {
                            ResultMetric(localized("Độ mượt", "Smoothness"), "$it/100")
                        }
                        ResultMetric(localized("Chính xác", "Accuracy"), "${(result.accuracy * 100).roundToInt()}%")
                        ResultMetric(localized("Chuỗi dài nhất", "Best streak"), "×${result.maxCombo}")
                    }
                    if (result.smoothness == null) {
                        Text(localized("Cần thêm lượt gảy liên tiếp ở chế độ Nhịp để đo độ mượt.",
                            "Play consecutive notes in Rhythm mode to measure smoothness."),
                            style = MaterialTheme.typography.bodySmall, color = GuitarTheme.inkSecondary)
                    }
                    if (result.waitHits > 0) {
                        Text(localized("Chế độ Chờ · ${result.waitHits} lượt đúng",
                            "Wait mode · ${result.waitHits} matched"), color = GuitarTheme.ink,
                            style = MaterialTheme.typography.bodyMedium)
                    }
                    if (result.waitHits < result.total) Row(Modifier.fillMaxWidth().background(GuitarTheme.raised, RoundedCornerShape(12.dp))
                        .padding(vertical = 9.dp)) {
                        HitGrade.entries.forEach { grade ->
                            val count = when (grade) {
                                HitGrade.PERFECT -> result.perfect
                                HitGrade.GOOD -> result.good
                                HitGrade.NEAR_MISS -> result.nearMiss
                                HitGrade.MISS -> result.miss
                            }
                            ResultMetric(grade.title(), count.toString(), Modifier.weight(1f), grade.ink)
                        }
                    }
                    if (result.checkedStrumDirections > 0) {
                        Text(localized("Quạt đúng chiều", "Correct strums") +
                            "  ${result.matchedStrumDirections}/${result.checkedStrumDirections}",
                            style = MaterialTheme.typography.bodyMedium, color = GuitarTheme.ink)
                    }
                    result.focusBars.forEach { focus ->
                        HorizontalDivider(color = GuitarTheme.border)
                        Column {
                            Text(localized("Ô ${focus.bar}", "Bar ${focus.bar}") +
                                "  ·  ${focus.issue.label()} ${focus.count}/${focus.total}",
                                style = MaterialTheme.typography.titleSmall, color = GuitarTheme.ink)
                            Text(focus.issue.tip(), style = MaterialTheme.typography.bodyMedium,
                                color = GuitarTheme.inkSecondary)
                        }
                    }
                    result.focusBars.firstOrNull()?.let { first ->
                        GuitarTactileButton(
                            text = localized("Tập từ ô ${first.bar}", "Practice from bar ${first.bar}"),
                            isPrimary = false, onClick = onDrillMistakes,
                            minHeight = 42.dp, radius = 12.dp, modifier = Modifier.fillMaxWidth()
                        )
                    }
                }
            }
            Spacer(Modifier.height(12.dp))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                GuitarTactileButton(
                    text = localized("Chơi lại", "Replay"), sakuraIcon = SakuraIconName.Refresh,
                    isPrimary = false, onClick = onReplay, modifier = Modifier.weight(1f)
                )
                GuitarTactileButton(
                    text = localized("Xong", "Done"), onClick = onDone, modifier = Modifier.weight(1f)
                )
            }
        }
    }
}

@Composable
private fun ResultMetric(label: String, value: String, modifier: Modifier = Modifier, ink: Color = GuitarTheme.ink) {
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(value, style = MaterialTheme.typography.titleLarge, color = ink, fontWeight = FontWeight.Bold)
        Text(label, style = MaterialTheme.typography.labelMedium, color = GuitarTheme.ink,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center)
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
            localized("D${n.string} · P${n.fret} (${midiNoteLetter(n.midi + capoFret)})", "S${n.string} · F${n.fret} (${midiNoteLetter(n.midi + capoFret)})")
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
        return Hand3DPoseEngine.poseForNotes(guitarNotes, localized("D${first.string} · P${first.fret}", "S${first.string} · F${first.fret}"))
    }
    return Hand3DPoseEngine.poseForNotes(emptyList(), fallbackTitle)
}
