package com.locnguyen.sakuraguitar.feature.playalong

import android.Manifest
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
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AttachFile
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.MicOff
import androidx.compose.material.icons.rounded.PanTool
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Repeat
import androidx.compose.material.icons.rounded.SmartToy
import androidx.compose.material.icons.rounded.Speed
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.core.content.ContextCompat
import androidx.lifecycle.ViewModel
import com.locnguyen.sakuraguitar.core.audio.ChordRecognizer
import com.locnguyen.sakuraguitar.core.audio.GuitarAudioEngine
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.core.audio.StrumDirection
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
import com.locnguyen.sakuraguitar.ui.StarRow
import com.locnguyen.sakuraguitar.ui.midiNoteLetter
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
private const val MIN_REFERENCE_A4_HZ = 435
private const val MAX_REFERENCE_A4_HZ = 445

enum class LoopSliceOption(val title: String, val shortLabel: String) {
    FULL("Cả bài", "Cả bài"),
    FIRST_TWO_BARS("2 ô đầu", "2 ô"),
    FIRST_HALF("Nửa đầu", "1/2 đầu"),
    SECOND_HALF("Nửa sau", "1/2 sau")
}

sealed interface PlayAlongIntent {
    data object TogglePause : PlayAlongIntent
    data object RestartRun : PlayAlongIntent
    data object CycleSpeed : PlayAlongIntent
    data object ToggleWaitMode : PlayAlongIntent
    data object ToggleLiveHand3D : PlayAlongIntent
    data object ToggleDemoAutoPlay : PlayAlongIntent
    data object ToggleAutoSpeedUp : PlayAlongIntent
    data class SelectLoopSlice(val slice: LoopSliceOption) : PlayAlongIntent
    data class SetCountdown(val value: Int?) : PlayAlongIntent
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
    val completedResult: PlayAlongResult? = null,
    val runGeneration: Int = 0
)

class PlayAlongViewModel(
    private val lesson: GuitarLesson,
    initialDemoMode: Boolean
) : ViewModel() {

    private val fullTrack = PlayTrack.fromLesson(lesson)

    private val _uiState = MutableStateFlow(
        PlayAlongUiState(
            activeTrack = fullTrack,
            isDemoAutoPlay = initialDemoMode
        )
    )
    val uiState: StateFlow<PlayAlongUiState> = _uiState.asStateFlow()

    private val totalBarCount: Int = (fullTrack.totalBeats / fullTrack.beatsPerBar.coerceAtLeast(1.0))
        .roundToInt()
        .coerceAtLeast(1)

    fun barCount(): Int = totalBarCount

    fun handleIntent(intent: PlayAlongIntent) {
        when (intent) {
            PlayAlongIntent.TogglePause -> {
                _uiState.update { it.copy(isPaused = !it.isPaused) }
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
                _uiState.update { it.copy(isDemoAutoPlay = !it.isDemoAutoPlay) }
            }
            PlayAlongIntent.ToggleAutoSpeedUp -> {
                _uiState.update { state ->
                    val nextAuto = !state.isAutoSpeedUp
                    val nextSpeed = if (nextAuto && state.speedMultiplier >= 0.99) 0.5 else state.speedMultiplier
                    state.copy(isAutoSpeedUp = nextAuto, speedMultiplier = nextSpeed)
                }
            }
            is PlayAlongIntent.SelectLoopSlice -> {
                val sliced = sliceTrack(intent.slice)
                _uiState.update { state ->
                    state.copy(
                        loopSlice = intent.slice,
                        activeTrack = sliced,
                        countdown = COUNTDOWN_START_VALUE,
                        isPaused = false,
                        currentBeat = 0.0,
                        results = emptyMap(),
                        combo = 0,
                        lastStrumDirectionMatched = null,
                        completedResult = null,
                        runGeneration = state.runGeneration + 1
                    )
                }
            }
            is PlayAlongIntent.SetCountdown -> {
                _uiState.update { it.copy(countdown = intent.value) }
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

    fun bumpSpeedOnCleanLoopIfNeeded(accuracy: Double): Boolean {
        val state = _uiState.value
        if (state.loopSlice == LoopSliceOption.FULL) return false
        if (state.isAutoSpeedUp && accuracy >= 0.80 && state.speedMultiplier < 0.99) {
            val nextSpeed = if (state.speedMultiplier < 0.6) 0.75 else 1.0
            _uiState.update { it.copy(speedMultiplier = nextSpeed) }
        }
        handleIntent(PlayAlongIntent.RestartRun)
        return true
    }

    private fun sliceTrack(slice: LoopSliceOption): PlayTrack {
        val bars = totalBarCount
        return when (slice) {
            LoopSliceOption.FULL -> fullTrack
            LoopSliceOption.FIRST_TWO_BARS -> fullTrack.sliced(0..minOf(1, bars - 1))
            LoopSliceOption.FIRST_HALF -> {
                val half = maxOf(1, bars / 2)
                fullTrack.sliced(0 until half)
            }
            LoopSliceOption.SECOND_HALF -> {
                val half = maxOf(1, bars / 2)
                fullTrack.sliced(half until bars)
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

    val viewModel = remember(lesson.id, forceDemoAutoPlay) {
        PlayAlongViewModel(
            lesson = lesson,
            initialDemoMode = forceDemoAutoPlay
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

    // 3-2-1 Countdown before highway rolls
    LaunchedEffect(uiState.runGeneration) {
        for (c in COUNTDOWN_START_VALUE downTo 1) {
            viewModel.handleIntent(PlayAlongIntent.SetCountdown(c))
            soundEngine.playMetronomeTick(accent = c == COUNTDOWN_START_VALUE)
            delay(620)
        }
        viewModel.handleIntent(PlayAlongIntent.SetCountdown(null))
    }

    // Real-time 60 FPS Beat & Scoring Loop (supports Live Mic, View-Only & Demo Auto-Play)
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
                    val refHz = safeReferenceA4.toDouble()
                    val detectedMidi = reading?.frequency?.takeIf { it > 40.0 }?.let { freq ->
                        (69.0 + 12.0 * (ln(freq / refHz) / ln(2.0))).roundToInt()
                    }
                    val strokeDir = if (isNewOnset) {
                        StrumDirection.fromStroke(chroma?.detectedStroke)
                    } else {
                        null
                    }
                    // Stationary Wait-Mode 0 ms timing offset: score right at clamped pendingBeat target time
                    val scoringTimeSec = if (isWaitingOnPendingBeat) {
                        scorer.songTimeForBeat(resolvedBeat)
                    } else {
                        (songTimeSec - AUDIO_LATENCY_COMPENSATION_SEC).coerceAtLeast(0.0)
                    }
                    val prevResultsSize = scorer.results.size
                    scorer.input(
                        time = scoringTimeSec,
                        midi = detectedMidi,
                        isOnset = isNewOnset,
                        chroma = chroma?.bins?.toList(),
                        strumDirection = strokeDir
                    )
                    if (scorer.results.size > prevResultsSize && scorer.lastStrumDirectionMatched == null) {
                        activeStrumFeedback = null
                        strumFeedbackExpiresAtMs = 0L
                    }
                }
            }

            // Update auto-expiring strum direction feedback pill (1.5s or non-stroke hit)
            val nowMs = System.currentTimeMillis()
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

            viewModel.handleIntent(
                PlayAlongIntent.TickClock(
                    currentBeat = resolvedBeat,
                    results = scorer.results.toMap(),
                    combo = scorer.combo,
                    strumMatched = activeStrumFeedback,
                    summary = finalSummary
                )
            )

            if (finalSummary != null) {
                val looped = viewModel.bumpSpeedOnCleanLoopIfNeeded(finalSummary.accuracy)
                if (!looped) {
                    audioEngine.stop()
                    if (!isViewOnlyNow) {
                        voiceTutor.say(
                            text = TutorScript.playAlongSummary(finalSummary.accuracy, finalSummary.stars),
                            isMicListening = false
                        )
                    }
                    onFinishResult(finalSummary)
                    break
                }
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
        if (firstBeat == null) emptyList() else candidateNotes.filter { kotlin.math.abs(it.beat - firstBeat) < 0.05 }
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

        // Full-bleed 3D Note Highway Canvas
        Highway3DCanvas(
            track = uiState.activeTrack,
            currentBeat = uiState.currentBeat,
            results = uiState.results,
            combo = uiState.combo,
            capoFret = capoFret,
            isPaused = uiState.isPaused || uiState.completedResult != null,
            modifier = Modifier.fillMaxSize()
        )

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
                isCompact = isCompactHeight || containerWidth < 640.dp,
                onBack = {
                    audioEngine.stop()
                    soundEngine.stop()
                    onClose()
                },
                onTogglePause = { viewModel.handleIntent(PlayAlongIntent.TogglePause) },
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

            // Right-aligned live status badges (Combo + Strum Direction)
            Column(
                modifier = Modifier.fillMaxWidth(),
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
                            .background(GuitarTheme.surface.copy(alpha = 0.95f), RoundedCornerShape(50))
                            .border(1.5.dp, GuitarTheme.border, RoundedCornerShape(50))
                            .padding(horizontal = 11.dp, vertical = 5.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.LocalFireDepartment,
                            contentDescription = null,
                            tint = if (uiState.combo >= 20) GuitarTheme.pink else GuitarTheme.tangerine,
                            modifier = Modifier.size(16.dp)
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
                                color = if (uiState.combo >= 20) Color.White else GuitarTheme.ink,
                                modifier = Modifier
                                    .background(
                                        if (uiState.combo >= 20) GuitarTheme.pink else GuitarTheme.starGold,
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
                                    if (matched) GuitarTheme.mint else GuitarTheme.tangerine,
                                    RoundedCornerShape(50)
                                )
                                .padding(horizontal = 10.dp, vertical = 4.5.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.SwapVert,
                                contentDescription = null,
                                tint = Color.White,
                                modifier = Modifier.size(14.dp)
                            )
                            Text(
                                text = if (matched) "↓/↑ Đúng chiều quạt ✓" else "Ngược chiều quạt",
                                style = MaterialTheme.typography.labelSmall,
                                color = Color.White
                            )
                        }
                    }
                }
            }

            Spacer(modifier = Modifier.weight(1f))

            // Floating Live 3D Hand Coach PiP (tightly clipped to rounded fretboard card frame in Easy & Pro modes)
            if (uiState.shouldShowLiveHand3D && uiState.completedResult == null) {
                val pipWidth = if (isCompactHeight) {
                    (containerWidth * 0.25f).coerceIn(176.dp, 224.dp)
                } else {
                    (containerWidth * 0.27f).coerceIn(236.dp, 296.dp)
                }
                val pipHeight = if (isCompactHeight) 104.dp else 156.dp
                val pipShape = RoundedCornerShape(16.dp)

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
                            .border(1.8.dp, GuitarTheme.mapleEdge, pipShape)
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
                            modifier = Modifier
                                .fillMaxSize()
                                .clipToBounds()
                        )
                    }
                }
            }

            // Bottom Simply-Guitar-Style Dock
            PlayAlongBottomDock(
                lessonTitle = lesson.title,
                uiState = uiState,
                pendingNotes = pendingNotes,
                chords = chords,
                capoFret = capoFret,
                isListening = !isViewOnly,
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

    // 3-Star Result Dialog
    val result = uiState.completedResult
    if (result != null) {
        PlayAlongResultDialog(
            lessonTitle = lesson.title,
            result = result,
            onReplay = {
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
        horizontalArrangement = Arrangement.spacedBy(if (isCompact) 5.dp else 8.dp)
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

        if (isViewOnly) {
            CircleIconButton(
                icon = Icons.Rounded.MicOff,
                contentDescription = "Chưa có micro · Chạm để bật Mẫu tự chơi",
                fill = GuitarTheme.surface,
                foreground = GuitarTheme.gold,
                size = 44.dp,
                onClick = onToggleDemo
            )
        }

        if (uiMode == GuitarUIMode.PRO) {
            CircleIconButton(
                icon = if (uiState.isPaused) Icons.Rounded.PlayArrow else Icons.Rounded.Pause,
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
                icon = Icons.Rounded.Repeat,
                isSelected = isLoopActive,
                minHeight = 44.dp,
                contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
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
                    text = {
                        Text(
                            if (uiState.isAutoSpeedUp) {
                                "✓ Tự tăng tốc (50% → 75% → 100%)"
                            } else {
                                "Tự tăng tốc (50% → 75% → 100%)"
                            }
                        )
                    },
                    onClick = {
                        showLoopMenu = false
                        onToggleAutoSpeedUp()
                    }
                )
                DropdownMenuItem(
                    text = {
                        Text(
                            if (uiState.isWaitMode) {
                                "✓ Chờ nốt (đợi gảy đúng)"
                            } else {
                                "Chờ nốt (đợi gảy đúng)"
                            }
                        )
                    },
                    onClick = {
                        showLoopMenu = false
                        onToggleWaitMode()
                    }
                )
                DropdownMenuItem(
                    text = {
                        Text(
                            if (uiState.isDemoAutoPlay) {
                                "✓ Xem mẫu tự chơi"
                            } else {
                                "Xem mẫu tự chơi"
                            }
                        )
                    },
                    onClick = {
                        showLoopMenu = false
                        onToggleDemo()
                    }
                )
            }
        }

        // 📎 Capo 0..7 dropdown pill
        Box {
            GuitarPillButton(
                text = if (capoFret > 0) "Capo $capoFret" else "Capo",
                icon = Icons.Rounded.AttachFile,
                isSelected = capoFret > 0,
                activeTint = GuitarTheme.gold,
                minHeight = 44.dp,
                contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
                onClick = { showCapoMenu = true }
            )
            DropdownMenu(
                expanded = showCapoMenu,
                onDismissRequest = { showCapoMenu = false }
            ) {
                DropdownMenuItem(
                    text = {
                        Text(
                            if (capoFret == 0) "✓ Không kẹp Capo (Phím 0)" else "Không kẹp Capo (Phím 0)"
                        )
                    },
                    onClick = {
                        showCapoMenu = false
                        onCapoChange(0)
                    }
                )
                for (fret in 1..7) {
                    DropdownMenuItem(
                        text = {
                            Text(
                                if (capoFret == fret) {
                                    "✓ Capo Phím $fret (+$fret bán âm)"
                                } else {
                                    "Capo Phím $fret (+$fret bán âm)"
                                }
                            )
                        },
                        onClick = {
                            showCapoMenu = false
                            onCapoChange(fret)
                        }
                    )
                }
            }
        }

        // 🖐 Tay 3D PiP toggle
        GuitarPillButton(
            text = if (isCompact) "3D" else "Tay 3D",
            icon = Icons.Rounded.PanTool,
            isSelected = uiState.shouldShowLiveHand3D,
            activeTint = GuitarTheme.teal,
            minHeight = 44.dp,
            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
            onClick = onToggleHand3D
        )

        // Speed 50 / 75 / 100%
        GuitarPillButton(
            text = "${(uiState.speedMultiplier * 100.0).roundToInt()}%",
            icon = Icons.Rounded.Speed,
            isSelected = uiState.speedMultiplier < 0.99,
            activeTint = GuitarTheme.gold,
            minHeight = 44.dp,
            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
            onClick = onCycleSpeed
        )

        // Chờ / Nhịp (44dp in both Easy 3D & Pro/Tab modes)
        GuitarPillButton(
            text = if (uiState.isWaitMode) "Chờ" else "Nhịp",
            isSelected = uiState.isWaitMode,
            activeTint = GuitarTheme.primary,
            minHeight = 44.dp,
            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
            onClick = onToggleWaitMode
        )

        // Mẫu (Demo Auto-Play) toggle (44dp in both Easy 3D & Pro/Tab modes)
        GuitarPillButton(
            text = "Mẫu",
            icon = Icons.Rounded.SmartToy,
            isSelected = uiState.isDemoAutoPlay,
            activeTint = GuitarTheme.lavender,
            minHeight = 44.dp,
            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
            onClick = onToggleDemo
        )

        GuitarPillButton(
            text = if (uiMode == GuitarUIMode.EASY) "Dễ" else "Tab",
            minHeight = 44.dp,
            contentPadding = PaddingValues(horizontal = 10.dp, vertical = 4.dp),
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
    isListening: Boolean,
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
            icon = if (uiState.isPaused) Icons.Rounded.PlayArrow else Icons.Rounded.Pause,
            contentDescription = if (uiState.isPaused) "Tiếp tục" else "Tạm dừng",
            fill = if (uiState.isPaused) GuitarTheme.primary else GuitarTheme.raised,
            foreground = if (uiState.isPaused) Color.White else GuitarTheme.ink,
            size = if (isCompactHeight) 44.dp else 48.dp,
            onClick = onTogglePause
        )

        if (nextChordShape != null && !isCompactHeight) {
            ChordDiagramComposable(shape = nextChordShape, size = 46.dp)
        }

        Column(modifier = Modifier.weight(1f)) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                val targetLabel = when {
                    nextChordName != null && capoFret > 0 -> {
                        val sounded = Hand3DPoseEngine.transposedChordName(nextChordName, capoFret)
                        "Hợp âm: $nextChordName → $sounded (Capo $capoFret)"
                    }
                    nextChordName != null -> "Hợp âm: $nextChordName"
                    pendingNotes.isNotEmpty() -> {
                        val n = pendingNotes.first()
                        "Dây ${n.string} · Phím ${n.fret} (${midiNoteLetter(n.midi + capoFret)})"
                    }
                    else -> lessonTitle
                }
                Text(
                    text = targetLabel,
                    style = MaterialTheme.typography.titleSmall,
                    color = GuitarTheme.ink,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )

                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(8.dp)
                            .background(
                                if (isListening) GuitarTheme.primary else GuitarTheme.muted.copy(alpha = 0.4f),
                                CircleShape
                            )
                    )
                    Text(
                        text = if (uiState.isDemoAutoPlay) "Demo tự chơi" else if (isListening) "Đang nghe" else "Chế độ xem",
                        style = MaterialTheme.typography.labelSmall,
                        color = GuitarTheme.muted
                    )
                }
            }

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
            text = "$hitsCount/${uiState.activeTrack.notes.size.coerceAtLeast(1)} nốt",
            style = MaterialTheme.typography.labelLarge,
            color = GuitarTheme.mint
        )

        CircleIconButton(
            icon = Icons.Rounded.Refresh,
            contentDescription = "Chơi lại",
            fill = GuitarTheme.raised,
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
                .widthIn(max = 560.dp)
                .fillMaxWidth(),
            padding = 24.dp,
            radius = 26.dp
        ) {
            Column(
                modifier = Modifier.fillMaxWidth(),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                StarRow(filled = result.stars, size = 42.dp)
                Spacer(modifier = Modifier.height(10.dp))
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

                Spacer(modifier = Modifier.height(14.dp))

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
                    Spacer(modifier = Modifier.height(10.dp))
                    Row(
                        modifier = Modifier
                            .clip(RoundedCornerShape(50))
                            .background(GuitarTheme.teal.copy(alpha = 0.14f))
                            .border(1.dp, GuitarTheme.teal.copy(alpha = 0.42f), RoundedCornerShape(50))
                            .padding(horizontal = 14.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.SwapVert,
                            contentDescription = null,
                            tint = GuitarTheme.teal,
                            modifier = Modifier.size(16.dp)
                        )
                        Text(
                            text = "Chiều quạt ↓/↑: ${result.matchedStrumDirections}/${result.checkedStrumDirections}",
                            style = MaterialTheme.typography.labelLarge,
                            color = GuitarTheme.teal
                        )
                    }
                }

                Spacer(modifier = Modifier.height(18.dp))

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    GuitarTactileButton(
                        text = "Chơi lại",
                        icon = Icons.Rounded.Refresh,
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
