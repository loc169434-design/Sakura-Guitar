package com.locnguyen.sakuraguitar.feature.studio

import com.locnguyen.sakuraguitar.ui.localized
import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.lifecycle.ViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.viewmodel.compose.viewModel
import com.locnguyen.sakuraguitar.core.audio.ChordRecognizer
import com.locnguyen.sakuraguitar.core.progression.TrainerTransition
import com.locnguyen.sakuraguitar.core.progression.TrainerTransitionGate
import com.locnguyen.sakuraguitar.core.audio.GuitarAudioEngine
import com.locnguyen.sakuraguitar.core.audio.GuitarTuning
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.core.model.AnchorFingerKind
import com.locnguyen.sakuraguitar.core.model.AnchorFingerTip
import com.locnguyen.sakuraguitar.core.model.ChordShape
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.Hand3DPoseEngine
import com.locnguyen.sakuraguitar.gl3d.Hand3DCoachComposable
import com.locnguyen.sakuraguitar.ui.ChordDiagramComposable
import com.locnguyen.sakuraguitar.ui.GuitarBackButton
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.SakuraIcon
import com.locnguyen.sakuraguitar.ui.SakuraIconName
import com.locnguyen.sakuraguitar.ui.SimpleSegmentedToggle
import com.locnguyen.sakuraguitar.ui.StarRow
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

private const val CHALLENGE_DURATION_SEC = 60
private const val THREE_STAR_CPM = 40
private const val TWO_STAR_CPM = 25
private const val ONE_STAR_CPM = 15
private val DISTINCT_CHORD_FALLBACKS = listOf("C", "G", "Am", "D", "Em", "A")

data class ChordDrillPreset(
    val id: String,
    val label: String,
    val chordNames: List<String>,
    val isCustom: Boolean = false
)

private val CHORD_DRILL_PRESETS: List<ChordDrillPreset> = listOf(
    ChordDrillPreset("c-am", "C ↔ Am", listOf("C", "Am")),
    ChordDrillPreset("em-am", "Em ↔ Am", listOf("Em", "Am")),
    ChordDrillPreset("c-g", "C ↔ G", listOf("C", "G")),
    ChordDrillPreset("g-cadd9", "G ↔ Cadd9", listOf("G", "Cadd9")),
    ChordDrillPreset("g-d", "G ↔ D", listOf("G", "D")),
    ChordDrillPreset("am-dm", "Am ↔ Dm", listOf("Am", "Dm")),
    ChordDrillPreset("pop-4", "C → G → Am → F", listOf("C", "G", "Am", "F")),
    ChordDrillPreset("custom", localized("Tuỳ chọn", "Custom"), listOf("D", "A"), isCustom = true)
)

private fun circledFingerBadge(finger: Int): String {
    return when (finger) {
        1 -> "①"
        2 -> "②"
        3 -> "③"
        4 -> "④"
        else -> "$finger"
    }
}

private fun formatCompactAnchorChip(tips: List<AnchorFingerTip>): String? {
    if (tips.isEmpty()) return null
    val fixed = tips.filter { it.kind == AnchorFingerKind.FIXED }
    if (fixed.isNotEmpty()) {
        val icons = fixed.joinToString(" ") { circledFingerBadge(it.finger) }
        return localized("Ngón trụ: $icons", "Anchor fingers: $icons")
    }
    val guide = tips.firstOrNull() ?: return null
    return localized("Ngón dẫn: ${circledFingerBadge(guide.finger)} P${guide.fromFret}→P${guide.toFret}", "Guide finger: ${circledFingerBadge(guide.finger)} F${guide.fromFret}→F${guide.toFret}")
}

sealed interface ChordTrainerIntent {
    data class SelectPreset(val preset: ChordDrillPreset) : ChordTrainerIntent
    data class SetCustomChordA(val chordName: String) : ChordTrainerIntent
    data class SetCustomChordB(val chordName: String) : ChordTrainerIntent
    data class SetShowHand3D(val shouldShowHand3D: Boolean) : ChordTrainerIntent
    data class SetUseMicrophone(val shouldUseMic: Boolean) : ChordTrainerIntent
    data class SetCapoFret(val capoFret: Int) : ChordTrainerIntent
    data object StartChallenge : ChordTrainerIntent
    data object StopChallenge : ChordTrainerIntent
    data object BeginMicRound : ChordTrainerIntent
    data object TickOneSecond : ChordTrainerIntent
    data object EstablishChord : ChordTrainerIntent
    data object AdvanceChordHit : ChordTrainerIntent
    data class UpdateMicMatchScore(val score: Float) : ChordTrainerIntent
}

data class ChordTrainerUiState(
    val selectedPreset: ChordDrillPreset = CHORD_DRILL_PRESETS.first(),
    val customChordA: String = "D",
    val customChordB: String = "A",
    val activeChordNames: List<String> = listOf("C", "Am"),
    val currentStepIndex: Int = 0,
    val shouldShowHand3D: Boolean = true,
    val shouldUseMicrophone: Boolean = true,
    val capoFret: Int = 0,
    val isRunning: Boolean = false,
    val roundClockRunning: Boolean = false,
    val isFinished: Boolean = false,
    val remainingSeconds: Int = CHALLENGE_DURATION_SEC,
    val changeCount: Int = 0,
    val liveMicScore: Float = 0f
) {
    val currentChordName: String
        get() = activeChordNames.getOrElse(currentStepIndex % activeChordNames.size.coerceAtLeast(1)) { "C" }

    val nextChordName: String
        get() = activeChordNames.getOrElse((currentStepIndex + 1) % activeChordNames.size.coerceAtLeast(1)) { "Am" }

    val earnedStars: Int
        get() = when {
            changeCount >= THREE_STAR_CPM -> 3
            changeCount >= TWO_STAR_CPM -> 2
            changeCount >= ONE_STAR_CPM -> 1
            else -> 0
        }
}

class ChordTrainerViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(ChordTrainerUiState())
    val uiState: StateFlow<ChordTrainerUiState> = _uiState.asStateFlow()
    private var roundDeadlineNs: Long? = null

    fun isBeforeDeadline(): Boolean = roundDeadlineNs?.let { System.nanoTime() < it } == true

    fun handleIntent(intent: ChordTrainerIntent) {
        when (intent) {
            is ChordTrainerIntent.SelectPreset -> {
                _uiState.update { state ->
                    if (state.isRunning) return@update state
                    val safeB = if (state.customChordA == state.customChordB) {
                        DISTINCT_CHORD_FALLBACKS.first { it != state.customChordA }
                    } else {
                        state.customChordB
                    }
                    val names = if (intent.preset.isCustom) {
                        listOf(state.customChordA, safeB)
                    } else {
                        intent.preset.chordNames
                    }
                    state.copy(
                        selectedPreset = intent.preset,
                        customChordB = safeB,
                        activeChordNames = names,
                        currentStepIndex = 0,
                        isRunning = false,
                        isFinished = false,
                        remainingSeconds = CHALLENGE_DURATION_SEC,
                        changeCount = 0
                    )
                }
            }

            is ChordTrainerIntent.SetCustomChordA -> {
                _uiState.update { state ->
                    if (state.isRunning) return@update state
                    val resolvedB = if (intent.chordName == state.customChordB) {
                        if (state.customChordA != intent.chordName) {
                            state.customChordA
                        } else {
                            DISTINCT_CHORD_FALLBACKS.first { it != intent.chordName }
                        }
                    } else {
                        state.customChordB
                    }
                    val names = listOf(intent.chordName, resolvedB)
                    state.copy(
                        customChordA = intent.chordName,
                        customChordB = resolvedB,
                        activeChordNames = if (state.selectedPreset.isCustom) names else state.activeChordNames,
                        currentStepIndex = 0,
                        isFinished = false,
                        changeCount = 0
                    )
                }
            }

            is ChordTrainerIntent.SetCustomChordB -> {
                _uiState.update { state ->
                    if (state.isRunning) return@update state
                    val resolvedA = if (intent.chordName == state.customChordA) {
                        if (state.customChordB != intent.chordName) {
                            state.customChordB
                        } else {
                            DISTINCT_CHORD_FALLBACKS.first { it != intent.chordName }
                        }
                    } else {
                        state.customChordA
                    }
                    val names = listOf(resolvedA, intent.chordName)
                    state.copy(
                        customChordA = resolvedA,
                        customChordB = intent.chordName,
                        activeChordNames = if (state.selectedPreset.isCustom) names else state.activeChordNames,
                        currentStepIndex = 0,
                        isFinished = false,
                        changeCount = 0
                    )
                }
            }

            is ChordTrainerIntent.SetShowHand3D -> {
                _uiState.update { it.copy(shouldShowHand3D = intent.shouldShowHand3D) }
            }

            is ChordTrainerIntent.SetUseMicrophone -> {
                _uiState.update { if (it.isRunning) it else it.copy(shouldUseMicrophone = intent.shouldUseMic, liveMicScore = 0f) }
            }

            is ChordTrainerIntent.SetCapoFret -> {
                _uiState.update { it.copy(capoFret = intent.capoFret.coerceIn(0, 7)) }
            }

            ChordTrainerIntent.StartChallenge -> {
                roundDeadlineNs = if (_uiState.value.shouldUseMicrophone) null else System.nanoTime() + 60_000_000_000L
                _uiState.update {
                    it.copy(
                        isRunning = true,
                        roundClockRunning = !it.shouldUseMicrophone,
                        isFinished = false,
                        remainingSeconds = CHALLENGE_DURATION_SEC,
                        changeCount = 0,
                        currentStepIndex = 0,
                        liveMicScore = 0f
                    )
                }
            }

            ChordTrainerIntent.StopChallenge -> {
                roundDeadlineNs = null
                _uiState.update { it.copy(isRunning = false, roundClockRunning = false) }
            }

            ChordTrainerIntent.BeginMicRound -> {
                if (_uiState.value.isRunning && _uiState.value.shouldUseMicrophone && roundDeadlineNs == null) {
                    roundDeadlineNs = System.nanoTime() + 60_000_000_000L
                    _uiState.update { it.copy(roundClockRunning = true) }
                }
            }

            ChordTrainerIntent.TickOneSecond -> {
                val deadline = roundDeadlineNs
                _uiState.update { state ->
                    if (!state.isRunning || deadline == null) return@update state
                    val remainingNs = (deadline - System.nanoTime()).coerceAtLeast(0L)
                    val nextRem = ((remainingNs + 999_999_999L) / 1_000_000_000L).toInt()
                    if (remainingNs == 0L) {
                        state.copy(remainingSeconds = 0, isRunning = false, roundClockRunning = false, isFinished = true)
                    } else state.copy(remainingSeconds = nextRem)
                }
            }

            ChordTrainerIntent.EstablishChord -> {
                _uiState.update { state ->
                    if (!state.isRunning) return@update state
                    state.copy(currentStepIndex = (state.currentStepIndex + 1) % state.activeChordNames.size.coerceAtLeast(1))
                }
            }

            ChordTrainerIntent.AdvanceChordHit -> {
                _uiState.update { state ->
                    if (!state.isRunning) return@update state
                    val size = state.activeChordNames.size.coerceAtLeast(1)
                    state.copy(
                        currentStepIndex = (state.currentStepIndex + 1) % size,
                        changeCount = state.changeCount + 1,
                        liveMicScore = 1f
                    )
                }
            }

            is ChordTrainerIntent.UpdateMicMatchScore -> {
                _uiState.update { it.copy(liveMicScore = intent.score) }
            }
        }
    }
}

@Composable
fun ChordTrainerScreen(
    curriculum: Curriculum,
    instrument: GuitarInstrument,
    capoFret: Int,
    onCapoChange: (Int) -> Unit,
    tuning: GuitarTuning,
    bestChordCpm: Int,
    onRecordBestCpm: (Int) -> Unit,
    soundEngine: PracticeSoundEngine,
    audioEngine: GuitarAudioEngine,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    viewModel: ChordTrainerViewModel = viewModel()
) {
    val context = LocalContext.current
    val uiState by viewModel.uiState.collectAsState()
    val analysisFrame by audioEngine.analysisFrame.collectAsState()
    val audioListening by audioEngine.isListening.collectAsState()
    val audioError by audioEngine.errorMessage.collectAsState()

    var didStartAudioHere by remember { mutableStateOf(false) }
    var screenActive by remember { mutableStateOf(true) }
    var hasMicPermission by remember {
        mutableStateOf(ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED)
    }
    val lifecycleOwner = LocalLifecycleOwner.current
    val transitionGate = remember { TrainerTransitionGate() }
    val recordPrefs = remember(context) { context.getSharedPreferences("studio.chordRecords.v2", Context.MODE_PRIVATE) }
    val recordKey = TrainerTransitionGate.recordKey(uiState.activeChordNames)
    var recordRevision by remember { mutableIntStateOf(0) }
    val selectedBest = remember(recordKey, recordRevision) { recordPrefs.getInt(recordKey, 0) }
    var isPickerAExpanded by remember { mutableStateOf(false) }
    var isPickerBExpanded by remember { mutableStateOf(false) }
    var manualTapSeed by remember { mutableIntStateOf(0) }

    val resolvedChords: List<ChordShape> = remember(uiState.activeChordNames, curriculum) {
        uiState.activeChordNames.mapNotNull { curriculum.chord(it) }
            .ifEmpty { curriculum.chords.take(2) }
    }
    val safeStepIdx = uiState.currentStepIndex % resolvedChords.size.coerceAtLeast(1)
    val currentChord = resolvedChords[safeStepIdx]
    val nextChord = resolvedChords[(safeStepIdx + 1) % resolvedChords.size.coerceAtLeast(1)]

    val sequencePoses = remember(resolvedChords) {
        resolvedChords.map { Hand3DPoseEngine.poseForChord(it) }
    }
    val anchorChipLabel = remember(currentChord, nextChord) {
        formatCompactAnchorChip(Hand3DPoseEngine.anchorFingers(currentChord, nextChord))
    }

    LaunchedEffect(uiState.isRunning, uiState.roundClockRunning) {
        while (viewModel.uiState.value.isRunning && viewModel.uiState.value.roundClockRunning) {
            viewModel.handleIntent(ChordTrainerIntent.TickOneSecond)
            delay(100)
        }
    }

    LaunchedEffect(uiState.isFinished) {
        if (uiState.isFinished && uiState.changeCount > 0) {
            val key = TrainerTransitionGate.recordKey(uiState.activeChordNames)
            if (uiState.changeCount > recordPrefs.getInt(key, 0)) {
                recordPrefs.edit().putInt(key, uiState.changeCount).apply()
                recordRevision += 1
            }
            onRecordBestCpm(uiState.changeCount)
        }
    }

    val micPermissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) { granted ->
        hasMicPermission = granted
        audioEngine.onPermissionResult(granted)
        if (!granted && screenActive && viewModel.uiState.value.isRunning) {
            viewModel.handleIntent(ChordTrainerIntent.StopChallenge)
        }
    }

    fun setMicMode(enabled: Boolean) {
        viewModel.handleIntent(ChordTrainerIntent.SetUseMicrophone(enabled))
    }

    LaunchedEffect(screenActive, uiState.isRunning, uiState.shouldUseMicrophone, hasMicPermission) {
        if (screenActive && uiState.isRunning && uiState.shouldUseMicrophone) {
            if (hasMicPermission) {
                didStartAudioHere = true
                audioEngine.startListening()
            } else {
                micPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
            }
        } else {
            transitionGate.invalidate()
            if (didStartAudioHere) {
                audioEngine.stop()
                didStartAudioHere = false
            }
        }
    }

    LaunchedEffect(audioListening, audioError, uiState.isRunning, uiState.shouldUseMicrophone, screenActive) {
        if (screenActive && uiState.isRunning && uiState.shouldUseMicrophone) {
            if (audioListening && !viewModel.uiState.value.roundClockRunning) {
                transitionGate.begin(System.nanoTime() / 1_000_000_000.0)
                viewModel.handleIntent(ChordTrainerIntent.BeginMicRound)
            } else if (!audioListening && audioError != null) {
                transitionGate.invalidate()
                viewModel.handleIntent(ChordTrainerIntent.StopChallenge)
            }
        }
    }

    LaunchedEffect(analysisFrame, uiState.isRunning, uiState.roundClockRunning, uiState.shouldUseMicrophone, currentChord, capoFret, tuning) {
        if (!uiState.isRunning || !uiState.roundClockRunning || !uiState.shouldUseMicrophone ||
            !screenActive || !viewModel.isBeforeDeadline()
        ) return@LaunchedEffect
        val frame = analysisFrame ?: return@LaunchedEffect
        val now = System.nanoTime() / 1_000_000_000.0
        if (now - frame.captureTime !in 0.0..0.30) return@LaunchedEffect
        val target = ChordRecognizer.pitchClasses(Hand3DPoseEngine.transposedFrets(currentChord.frets, capoFret), tuning.pitches)
        val chroma = frame.chroma?.bins?.toList()
        val score = if (chroma != null) ChordRecognizer.score(chroma, target) else 0f
        viewModel.handleIntent(ChordTrainerIntent.UpdateMicMatchScore(score))
        val transition = transitionGate.evaluate(frame.sessionId, frame.attackId, frame.attackTime,
            frame.captureTime, frame.discontinuity, chroma, target)
        if (transition == TrainerTransition.ESTABLISHED) {
            // The first chord establishes the starting position.
            viewModel.handleIntent(ChordTrainerIntent.EstablishChord)
        } else if (transition == TrainerTransition.SWITCHED) {
            viewModel.handleIntent(ChordTrainerIntent.AdvanceChordHit)
        }
    }

    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP) {
                screenActive = false
                transitionGate.invalidate()
                if (viewModel.uiState.value.isRunning) viewModel.handleIntent(ChordTrainerIntent.StopChallenge)
                audioEngine.stop()
            } else if (event == Lifecycle.Event.ON_START) screenActive = true
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            screenActive = false
            transitionGate.invalidate()
            lifecycleOwner.lifecycle.removeObserver(observer)
            soundEngine.stop()
            if (didStartAudioHere) audioEngine.stop()
        }
    }

    fun triggerManualChordSwitch() {
        manualTapSeed += 1
        soundEngine.playChordWithSlide(
            fromFrets = currentChord.frets,
            toFrets = nextChord.frets,
            stroke = "d",
            instrument = instrument,
            capoFret = capoFret,
            tuning = tuning.pitches,
            seed = manualTapSeed
        )
        viewModel.handleIntent(ChordTrainerIntent.AdvanceChordHit)
    }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxSize()
            .background(GuitarTheme.background)
            .padding(horizontal = 16.dp, vertical = 8.dp)
    ) {
        val isCompactHeight = maxHeight < 480.dp

        Column(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 6.dp else 8.dp)
        ) {
            // Top bar: Back + Title + Preset Pills + 3D/Diagram toggle + Mic/Tap toggle
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                GuitarBackButton(onClick = onBack)

                Text(
                    text = localized("Đổi hợp âm 60s", "Chord changes · 60s"),
                    color = GuitarTheme.ink,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.ExtraBold
                )

                CHORD_DRILL_PRESETS.forEach { preset ->
                    GuitarPillButton(
                        text = preset.label,
                        isSelected = uiState.selectedPreset.id == preset.id,
                        activeTint = GuitarTheme.slateActive,
                        minHeight = 44.dp,
                        onClick = { viewModel.handleIntent(ChordTrainerIntent.SelectPreset(preset)) }
                    )
                }

                if (uiState.selectedPreset.isCustom) {
                    Box {
                        GuitarPillButton(
                            text = localized("Hợp âm 1: ${uiState.customChordA}", "Chord 1: ${uiState.customChordA}"),
                            isSelected = false,
                            minHeight = 44.dp,
                            onClick = { isPickerAExpanded = true }
                        )
                        DropdownMenu(
                            expanded = isPickerAExpanded,
                            onDismissRequest = { isPickerAExpanded = false }
                        ) {
                            curriculum.chords.forEach { ch ->
                                DropdownMenuItem(
                                    text = { Text(ch.name) },
                                    onClick = {
                                        isPickerAExpanded = false
                                        viewModel.handleIntent(ChordTrainerIntent.SetCustomChordA(ch.name))
                                    }
                                )
                            }
                        }
                    }
                    Box {
                        GuitarPillButton(
                            text = localized("Hợp âm 2: ${uiState.customChordB}", "Chord 2: ${uiState.customChordB}"),
                            isSelected = false,
                            minHeight = 44.dp,
                            onClick = { isPickerBExpanded = true }
                        )
                        DropdownMenu(
                            expanded = isPickerBExpanded,
                            onDismissRequest = { isPickerBExpanded = false }
                        ) {
                            curriculum.chords.forEach { ch ->
                                DropdownMenuItem(
                                    text = { Text(ch.name) },
                                    onClick = {
                                        isPickerBExpanded = false
                                        viewModel.handleIntent(ChordTrainerIntent.SetCustomChordB(ch.name))
                                    }
                                )
                            }
                        }
                    }
                }

                SimpleSegmentedToggle(
                    options = listOf(true, false),
                    selected = uiState.shouldShowHand3D,
                    labelFor = { if (it) localized("Tay 3D", "3D hand") else localized("Sơ đồ", "Diagram") },
                    iconFor = { if (it) SakuraIconName.Hand3d else SakuraIconName.ChordGrid },
                    onSelect = { viewModel.handleIntent(ChordTrainerIntent.SetShowHand3D(it)) }
                )

                GuitarPillButton(
                    text = if (uiState.shouldUseMicrophone) "Micro" else localized("Chạm", "Tap"),
                    sakuraIcon = if (uiState.shouldUseMicrophone) SakuraIconName.Mic else SakuraIconName.Hand3d,
                    isSelected = uiState.shouldUseMicrophone,
                    activeTint = GuitarTheme.primary,
                    minHeight = 44.dp,
                    onClick = { setMicMode(!uiState.shouldUseMicrophone) }
                )
            }

            // Main 2-column stage: Left = Live 3D Hand Coach / Chord Diagram, Right = 60s Ring + Enlarged Next Chord + Controls
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Left 58%: Live 3D Hand Coach or Large 2D Chord Diagram
                GuitarCard(
                    modifier = Modifier
                        .weight(0.58f)
                        .fillMaxHeight(),
                    padding = 8.dp
                ) {
                    if (uiState.shouldShowHand3D) {
                        Column(modifier = Modifier.fillMaxSize()) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 4.dp, vertical = 2.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    Text(
                                        text = Hand3DPoseEngine.chordDisplayName(currentChord.name),
                                        color = GuitarTheme.ink,
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.ExtraBold
                                    )
                                    if (capoFret > 0) {
                                        Text(
                                            text = "→ ${Hand3DPoseEngine.transposedChordName(currentChord.name, capoFret)}",
                                            color = Color(0xFF92400E),
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            modifier = Modifier
                                                .clip(CircleShape)
                                                .background(GuitarTheme.gold.copy(alpha = 0.22f))
                                                .padding(horizontal = 7.dp, vertical = 2.dp)
                                        )
                                    }
                                }

                                if (anchorChipLabel != null) {
                                    AnchorFingerBadgePill(label = anchorChipLabel)
                                }
                            }
                            Hand3DCoachComposable(
                                poses = sequencePoses,
                                soundEngine = soundEngine,
                                audioEngine = audioEngine,
                                instrument = instrument,
                                capoFret = capoFret,
                                onCapoChange = onCapoChange,
                                tuningPitches = tuning.pitches,
                                compact = true,
                                minimalOverlay = false,
                                externalPoseIndex = safeStepIdx,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .weight(1f)
                            )
                        }
                    } else {
                        Column(
                            modifier = Modifier.fillMaxSize(),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.Center
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Text(
                                    text = Hand3DPoseEngine.chordDisplayName(currentChord.name),
                                    color = GuitarTheme.ink,
                                    fontSize = 18.sp,
                                    fontWeight = FontWeight.ExtraBold
                                )
                                if (anchorChipLabel != null) {
                                    AnchorFingerBadgePill(label = anchorChipLabel)
                                }
                            }
                            Spacer(modifier = Modifier.height(8.dp))
                            ChordDiagramComposable(
                                shape = currentChord,
                                size = if (isCompactHeight) 140.dp else 188.dp
                            )
                        }
                    }
                }

                // Right 42%: 60s Countdown Ring + Enlarged Next Chord Diagram + Crisp Action Buttons
                GuitarCard(
                    modifier = Modifier
                        .weight(0.42f)
                        .fillMaxHeight(),
                    padding = if (isCompactHeight) 10.dp else 14.dp
                ) {
                    if (uiState.isFinished) {
                        // 3-Star Result Celebration
                        Column(
                            modifier = Modifier
                                .fillMaxSize()
                                .verticalScroll(rememberScrollState()),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterVertically)
                        ) {
                            Text(
                                text = localized("60 GIÂY", "60 SECONDS"),
                                color = GuitarTheme.inkSecondary,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.ExtraBold
                            )
                            StarRow(earned = uiState.earnedStars, max = 3, starSize = 32.dp)
                            Text(
                                text = "${uiState.changeCount} CPM",
                                color = GuitarTheme.ink,
                                fontSize = 26.sp,
                                fontWeight = FontWeight.Black
                            )
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(5.dp)
                            ) {
                                SakuraIcon(
                                    name = SakuraIconName.Trophy,
                                    tint = GuitarTheme.gold,
                                    size = 15.dp
                                )
                                Text(
                                    text = "${maxOf(selectedBest, uiState.changeCount)} CPM",
                                    color = GuitarTheme.inkSecondary,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            }
                            GuitarTactileButton(
                                text = localized("Thử lại 60s", "Retry 60s"),
                                sakuraIcon = SakuraIconName.Refresh,
                                color = GuitarTheme.primary,
                                lipColor = GuitarTheme.primaryLip,
                                onClick = {
                                    viewModel.handleIntent(ChordTrainerIntent.StartChallenge)
                                },
                                modifier = Modifier.fillMaxWidth()
                            )
                        }
                    } else {
                        Column(
                            modifier = Modifier.fillMaxSize(),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 8.dp else 12.dp)
                        ) {
                            // Visual Hero Row: 60s Ring + Enlarged Next Chord Diagram filling vertical space
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .weight(1f),
                                horizontalArrangement = Arrangement.spacedBy(12.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                // Left: 60s CPM Ring + Record/Mic Badge
                                Column(
                                    modifier = Modifier.weight(0.46f),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Box(
                                        modifier = Modifier.size(if (isCompactHeight) 90.dp else 126.dp),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        val progress = uiState.remainingSeconds.toFloat() / CHALLENGE_DURATION_SEC.toFloat()
                                        Canvas(modifier = Modifier.fillMaxSize()) {
                                            drawCircle(
                                                color = GuitarTheme.border,
                                                style = Stroke(width = 9.dp.toPx())
                                            )
                                            drawArc(
                                                color = if (uiState.isRunning) GuitarTheme.primary else GuitarTheme.slateActive,
                                                startAngle = -90f,
                                                sweepAngle = 360f * progress,
                                                useCenter = false,
                                                style = Stroke(width = 9.dp.toPx(), cap = StrokeCap.Round)
                                            )
                                        }
                                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                            Text(
                                                text = "${uiState.remainingSeconds}s",
                                                color = GuitarTheme.ink,
                                                fontSize = if (isCompactHeight) 19.sp else 26.sp,
                                                fontWeight = FontWeight.Black
                                            )
                                            Text(
                                                text = "${uiState.changeCount} CPM",
                                                color = GuitarTheme.inkSecondary,
                                                fontSize = if (isCompactHeight) 11.sp else 12.5.sp,
                                                fontWeight = FontWeight.ExtraBold
                                            )
                                        }
                                    }

                                    if (uiState.shouldUseMicrophone) {
                                        val pct = (uiState.liveMicScore * 100f).toInt().coerceIn(0, 100)
                                        val micActiveTint = if (pct >= 48) GuitarTheme.mint else GuitarTheme.inkSecondary
                                        Row(
                                            modifier = Modifier
                                                .clip(CircleShape)
                                                .background(GuitarTheme.surfaceMuted)
                                                .border(1.dp, GuitarTheme.border, CircleShape)
                                                .padding(horizontal = 9.dp, vertical = 3.5.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                                        ) {
                                            SakuraIcon(
                                                name = SakuraIconName.Mic,
                                                size = 12.dp,
                                                tint = micActiveTint
                                            )
                                            Text(
                                                text = "${currentChord.name} · $pct%",
                                                color = micActiveTint,
                                                fontSize = 11.sp,
                                                fontWeight = FontWeight.Bold
                                            )
                                        }
                                    } else if (selectedBest > 0) {
                                        Row(
                                            modifier = Modifier
                                                .clip(CircleShape)
                                                .background(GuitarTheme.surfaceMuted)
                                                .border(1.dp, GuitarTheme.border, CircleShape)
                                                .padding(horizontal = 9.dp, vertical = 3.5.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                                        ) {
                                            SakuraIcon(
                                                name = SakuraIconName.Trophy,
                                                size = 12.dp,
                                                tint = GuitarTheme.gold
                                            )
                                            Text(
                                                text = "$selectedBest CPM",
                                                color = GuitarTheme.inkSecondary,
                                                fontSize = 11.sp,
                                                fontWeight = FontWeight.Bold
                                            )
                                        }
                                    }
                                }

                                // Right: Enlarged Visual Next-Chord Rosewood Diagram
                                Column(
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.spacedBy(4.dp),
                                    modifier = Modifier
                                        .weight(0.54f)
                                        .clip(RoundedCornerShape(16.dp))
                                        .background(GuitarTheme.surfaceSubtle)
                                        .border(1.dp, GuitarTheme.border, RoundedCornerShape(16.dp))
                                        .padding(
                                            horizontal = 8.dp,
                                            vertical = if (isCompactHeight) 6.dp else 10.dp
                                        )
                                ) {
                                    Text(
                                        text = localized("Tiếp → ${nextChord.name}", "Next → ${nextChord.name}"),
                                        color = GuitarTheme.ink,
                                        fontSize = if (isCompactHeight) 11.5.sp else 13.sp,
                                        fontWeight = FontWeight.ExtraBold,
                                        maxLines = 1
                                    )
                                    ChordDiagramComposable(
                                        shape = nextChord,
                                        size = if (isCompactHeight) 88.dp else 132.dp
                                    )
                                }
                            }

                            // Crisp US Action Buttons
                            Column(
                                modifier = Modifier.fillMaxWidth(),
                                verticalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                if (!uiState.shouldUseMicrophone) GuitarTactileButton(
                                    text = localized("Đổi → ${nextChord.name}", "Change → ${nextChord.name}"),
                                    isPrimary = false,
                                    onClick = { triggerManualChordSwitch() },
                                    modifier = Modifier.fillMaxWidth()
                                )

                                if (!uiState.isRunning) {
                                    GuitarTactileButton(
                                        text = localized("Bắt đầu 60s", "Start 60s"),
                                        sakuraIcon = SakuraIconName.Play,
                                        color = GuitarTheme.primary,
                                        lipColor = GuitarTheme.primaryLip,
                                        onClick = {
                                            if (!uiState.shouldUseMicrophone) soundEngine.playChord(
                                                frets = currentChord.frets,
                                                instrument = instrument,
                                                capoFret = capoFret,
                                                tuning = tuning.pitches
                                            )
                                            viewModel.handleIntent(ChordTrainerIntent.StartChallenge)
                                        },
                                        modifier = Modifier.fillMaxWidth()
                                    )
                                } else {
                                    GuitarTactileButton(
                                        text = localized("Dừng", "Stop"),
                                        sakuraIcon = SakuraIconName.Pause,
                                        color = GuitarTheme.coralRose,
                                        lipColor = Color(0xFFBE123C),
                                        onClick = {
                                            viewModel.handleIntent(ChordTrainerIntent.StopChallenge)
                                        },
                                        modifier = Modifier.fillMaxWidth()
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun AnchorFingerBadgePill(
    label: String,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier
            .clip(CircleShape)
            .background(Color(0xFFFFFBEB))
            .border(1.dp, Color(0xFFFDE68A), CircleShape)
            .padding(horizontal = 10.dp, vertical = 3.5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        SakuraIcon(
            name = SakuraIconName.AnchorPin,
            size = 12.dp,
            tint = GuitarTheme.brownAmber
        )
        Text(
            text = label,
            color = GuitarTheme.brownAmber,
            fontSize = 11.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1
        )
    }
}
