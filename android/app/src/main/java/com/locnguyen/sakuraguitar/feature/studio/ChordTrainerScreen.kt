package com.locnguyen.sakuraguitar.feature.studio

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.PanTool
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.PushPin
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import com.locnguyen.sakuraguitar.core.audio.ChordRecognizer
import com.locnguyen.sakuraguitar.core.audio.GuitarAudioEngine
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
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
import com.locnguyen.sakuraguitar.ui.SimpleSegmentedToggle
import com.locnguyen.sakuraguitar.ui.StarRow
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

private const val CHALLENGE_DURATION_SEC = 60
private const val THREE_STAR_CPM = 25
private const val TWO_STAR_CPM = 15
private const val ONE_STAR_CPM = 8
private const val MIC_MATCH_THRESHOLD = 0.48f
private const val MIC_DEBOUNCE_MS = 380L
private val DISTINCT_CHORD_FALLBACKS = listOf("C", "G", "Am", "D", "Em", "A")

data class ChordDrillPreset(
    val id: String,
    val label: String,
    val chordNames: List<String>,
    val isCustom: Boolean = false
)

private val CHORD_DRILL_PRESETS: List<ChordDrillPreset> = listOf(
    ChordDrillPreset("c-am", "C ↔ Am (Ngón trụ)", listOf("C", "Am")),
    ChordDrillPreset("em-am", "Em ↔ Am", listOf("Em", "Am")),
    ChordDrillPreset("c-g", "C ↔ G", listOf("C", "G")),
    ChordDrillPreset("g-cadd9", "G ↔ Cadd9", listOf("G", "Cadd9")),
    ChordDrillPreset("g-d", "G ↔ D", listOf("G", "D")),
    ChordDrillPreset("am-dm", "Am ↔ Dm", listOf("Am", "Dm")),
    ChordDrillPreset("pop-4", "C → G → Am → F", listOf("C", "G", "Am", "F")),
    ChordDrillPreset("custom", "Tuỳ chọn", listOf("D", "A"), isCustom = true)
)

sealed interface ChordTrainerIntent {
    data class SelectPreset(val preset: ChordDrillPreset) : ChordTrainerIntent
    data class SetCustomChordA(val chordName: String) : ChordTrainerIntent
    data class SetCustomChordB(val chordName: String) : ChordTrainerIntent
    data class SetShowHand3D(val shouldShowHand3D: Boolean) : ChordTrainerIntent
    data class SetUseMicrophone(val shouldUseMic: Boolean) : ChordTrainerIntent
    data class SetCapoFret(val capoFret: Int) : ChordTrainerIntent
    data object StartChallenge : ChordTrainerIntent
    data object StopChallenge : ChordTrainerIntent
    data object TickOneSecond : ChordTrainerIntent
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
    val shouldUseMicrophone: Boolean = false,
    val capoFret: Int = 0,
    val isRunning: Boolean = false,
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

    fun handleIntent(intent: ChordTrainerIntent) {
        when (intent) {
            is ChordTrainerIntent.SelectPreset -> {
                _uiState.update { state ->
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
                        currentStepIndex = 0
                    )
                }
            }

            is ChordTrainerIntent.SetCustomChordB -> {
                _uiState.update { state ->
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
                        currentStepIndex = 0
                    )
                }
            }

            is ChordTrainerIntent.SetShowHand3D -> {
                _uiState.update { it.copy(shouldShowHand3D = intent.shouldShowHand3D) }
            }

            is ChordTrainerIntent.SetUseMicrophone -> {
                _uiState.update { it.copy(shouldUseMicrophone = intent.shouldUseMic, liveMicScore = 0f) }
            }

            is ChordTrainerIntent.SetCapoFret -> {
                _uiState.update { it.copy(capoFret = intent.capoFret.coerceIn(0, 7)) }
            }

            ChordTrainerIntent.StartChallenge -> {
                _uiState.update {
                    it.copy(
                        isRunning = true,
                        isFinished = false,
                        remainingSeconds = CHALLENGE_DURATION_SEC,
                        changeCount = 0,
                        currentStepIndex = 0,
                        liveMicScore = 0f
                    )
                }
            }

            ChordTrainerIntent.StopChallenge -> {
                _uiState.update { it.copy(isRunning = false) }
            }

            ChordTrainerIntent.TickOneSecond -> {
                _uiState.update { state ->
                    if (!state.isRunning) return@update state
                    val nextRem = (state.remainingSeconds - 1).coerceAtLeast(0)
                    if (nextRem == 0) {
                        state.copy(remainingSeconds = 0, isRunning = false, isFinished = true)
                    } else {
                        state.copy(remainingSeconds = nextRem)
                    }
                }
            }

            ChordTrainerIntent.AdvanceChordHit -> {
                _uiState.update { state ->
                    val size = state.activeChordNames.size.coerceAtLeast(1)
                    state.copy(
                        currentStepIndex = (state.currentStepIndex + 1) % size,
                        changeCount = if (state.isRunning) state.changeCount + 1 else state.changeCount,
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
    val liveChroma by audioEngine.chroma.collectAsState()

    var didStartAudioHere by remember { mutableStateOf(false) }
    var lastMicHitEpochMs by remember { mutableStateOf(0L) }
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
    val anchorCoaching = remember(currentChord, nextChord) {
        Hand3DPoseEngine.anchorCoachingText(currentChord, nextChord)
    }

    // 60s countdown loop
    LaunchedEffect(uiState.isRunning) {
        while (uiState.isRunning) {
            delay(1_000L)
            viewModel.handleIntent(ChordTrainerIntent.TickOneSecond)
        }
    }

    // Persist record on finish
    LaunchedEffect(uiState.isFinished, uiState.changeCount) {
        if (uiState.isFinished && uiState.changeCount > 0) {
            onRecordBestCpm(uiState.changeCount)
        }
    }

    val micPermissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) { isGranted ->
        audioEngine.onPermissionResult(isGranted)
        if (isGranted) {
            viewModel.handleIntent(ChordTrainerIntent.SetUseMicrophone(true))
            if (!audioEngine.isListening.value) {
                didStartAudioHere = true
                audioEngine.startListening()
            }
        } else {
            viewModel.handleIntent(ChordTrainerIntent.SetUseMicrophone(false))
        }
    }

    fun setMicMode(enabled: Boolean) {
        if (!enabled) {
            viewModel.handleIntent(ChordTrainerIntent.SetUseMicrophone(false))
            if (didStartAudioHere) {
                audioEngine.stop()
                didStartAudioHere = false
            }
            return
        }
        val hasPerm = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
        if (hasPerm) {
            viewModel.handleIntent(ChordTrainerIntent.SetUseMicrophone(true))
            if (!audioEngine.isListening.value) {
                didStartAudioHere = true
                audioEngine.startListening()
            }
        } else {
            micPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
        }
    }

    // Live 12-bin Chroma chord matching with Capo shift support
    LaunchedEffect(liveChroma, uiState.shouldUseMicrophone, uiState.isRunning, currentChord, uiState.capoFret) {
        if (!uiState.shouldUseMicrophone) return@LaunchedEffect
        val frame = liveChroma ?: return@LaunchedEffect
        val shiftedFrets = Hand3DPoseEngine.transposedFrets(currentChord.frets, uiState.capoFret)
        val targetPcs = ChordRecognizer.pitchClasses(shiftedFrets)
        val match = ChordRecognizer.matches(
            chroma = frame.bins,
            pitchClasses = targetPcs,
            threshold = MIC_MATCH_THRESHOLD
        )
        viewModel.handleIntent(ChordTrainerIntent.UpdateMicMatchScore(match.score))
        val now = System.currentTimeMillis()
        if (match.matched && now - lastMicHitEpochMs >= MIC_DEBOUNCE_MS) {
            lastMicHitEpochMs = now
            viewModel.handleIntent(ChordTrainerIntent.AdvanceChordHit)
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            soundEngine.stop()
            if (didStartAudioHere) {
                audioEngine.stop()
            }
        }
    }

    fun triggerManualChordSwitch() {
        manualTapSeed += 1
        soundEngine.playChordWithSlide(
            fromFrets = currentChord.frets,
            toFrets = nextChord.frets,
            stroke = "d",
            instrument = instrument,
            capoFret = uiState.capoFret,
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
                    text = "Đổi hợp âm 60s",
                    color = GuitarTheme.ink,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.ExtraBold
                )

                CHORD_DRILL_PRESETS.forEach { preset ->
                    GuitarPillButton(
                        text = preset.label,
                        isSelected = uiState.selectedPreset.id == preset.id,
                        accent = GuitarTheme.lavender,
                        onClick = { viewModel.handleIntent(ChordTrainerIntent.SelectPreset(preset)) }
                    )
                }

                if (uiState.selectedPreset.isCustom) {
                    Box {
                        GuitarPillButton(
                            text = "Hợp âm 1: ${uiState.customChordA}",
                            isSelected = true,
                            accent = GuitarTheme.teal,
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
                            text = "Hợp âm 2: ${uiState.customChordB}",
                            isSelected = true,
                            accent = GuitarTheme.pink,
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
                    labelFor = { if (it) "Tay 3D" else "Sơ đồ" },
                    onSelect = { viewModel.handleIntent(ChordTrainerIntent.SetShowHand3D(it)) }
                )

                GuitarPillButton(
                    text = if (uiState.shouldUseMicrophone) "Micro tự chấm" else "Chạm tay",
                    icon = if (uiState.shouldUseMicrophone) Icons.Rounded.Mic else Icons.Rounded.TouchApp,
                    isSelected = uiState.shouldUseMicrophone,
                    accent = GuitarTheme.teal,
                    onClick = { setMicMode(!uiState.shouldUseMicrophone) }
                )
            }

            // Anchor Finger Coaching Banner (Ngón trụ)
            if (anchorCoaching != null) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(10.dp))
                        .background(GuitarTheme.gold.copy(alpha = 0.14f))
                        .border(1.dp, GuitarTheme.gold.copy(alpha = 0.45f), RoundedCornerShape(10.dp))
                        .padding(horizontal = 12.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Icon(
                        imageVector = Icons.Rounded.PushPin,
                        contentDescription = null,
                        tint = Color(0xFFB45309),
                        modifier = Modifier.size(16.dp)
                    )
                    Text(
                        text = anchorCoaching,
                        color = Color(0xFF92400E),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }

            // Main 2-column stage: Left = Live 3D Hand Coach / Chord Diagram, Right = 60s Ring + Next Chord + Controls
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Left 62%: Live 3D Hand Coach or Large 2D Chord Diagram
                GuitarCard(
                    modifier = Modifier
                        .weight(0.60f)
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
                                    Icon(
                                        imageVector = Icons.Rounded.PanTool,
                                        contentDescription = null,
                                        tint = GuitarTheme.lavender,
                                        modifier = Modifier.size(16.dp)
                                    )
                                    Text(
                                        text = "Bấm ngay: ${Hand3DPoseEngine.chordDisplayName(currentChord.name)}",
                                        color = GuitarTheme.ink,
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.ExtraBold
                                    )
                                }
                                if (uiState.capoFret > 0) {
                                    Text(
                                        text = "Vang thực tế: ${Hand3DPoseEngine.transposedChordName(currentChord.name, uiState.capoFret)}",
                                        color = Color(0xFF92400E),
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                }
                            }
                            Hand3DCoachComposable(
                                poses = sequencePoses,
                                soundEngine = soundEngine,
                                audioEngine = audioEngine,
                                instrument = instrument,
                                capoFret = uiState.capoFret,
                                onCapoChange = {
                                    viewModel.handleIntent(ChordTrainerIntent.SetCapoFret(it))
                                },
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
                            Text(
                                text = Hand3DPoseEngine.chordDisplayName(currentChord.name),
                                color = GuitarTheme.ink,
                                fontSize = 18.sp,
                                fontWeight = FontWeight.ExtraBold
                            )
                            Spacer(modifier = Modifier.height(6.dp))
                            ChordDiagramComposable(
                                chord = currentChord,
                                showFingers = true,
                                modifier = Modifier.size(width = 160.dp, height = 190.dp)
                            )
                        }
                    }
                }

                // Right 40%: 60s Countdown Ring + Next Chord Preview + Action Buttons / Celebration Card
                GuitarCard(
                    modifier = Modifier
                        .weight(0.40f)
                        .fillMaxHeight(),
                    padding = if (isCompactHeight) 10.dp else 12.dp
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
                                text = "HOÀN THÀNH 60 GIÂY!",
                                color = GuitarTheme.lavender,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.ExtraBold
                            )
                            StarRow(earned = uiState.earnedStars, max = 3, starSize = 32.dp)
                            Text(
                                text = "${uiState.changeCount} lần đổi / phút",
                                color = GuitarTheme.ink,
                                fontSize = 24.sp,
                                fontWeight = FontWeight.Black
                            )
                            Text(
                                text = "Kỷ lục cá nhân: ${maxOf(bestChordCpm, uiState.changeCount)} CPM",
                                color = GuitarTheme.inkSecondary,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold
                            )
                            GuitarTactileButton(
                                text = "Thử lại 60 giây",
                                icon = Icons.Rounded.Refresh,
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
                            modifier = Modifier
                                .fillMaxSize()
                                .verticalScroll(rememberScrollState()),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.SpaceBetween
                        ) {
                            // Top: 60s Ring + Next Chord Mini Diagram side-by-side
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.SpaceEvenly,
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                // 60s Ring
                                Box(
                                    modifier = Modifier.size(if (isCompactHeight) 82.dp else 98.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    val progress = uiState.remainingSeconds.toFloat() / CHALLENGE_DURATION_SEC.toFloat()
                                    Canvas(modifier = Modifier.fillMaxSize()) {
                                        drawCircle(
                                            color = GuitarTheme.border,
                                            style = Stroke(width = 8.dp.toPx())
                                        )
                                        drawArc(
                                            color = if (uiState.isRunning) GuitarTheme.lavender else GuitarTheme.teal,
                                            startAngle = -90f,
                                            sweepAngle = 360f * progress,
                                            useCenter = false,
                                            style = Stroke(width = 8.dp.toPx(), cap = StrokeCap.Round)
                                        )
                                    }
                                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                        Text(
                                            text = "${uiState.remainingSeconds}s",
                                            color = GuitarTheme.ink,
                                            fontSize = if (isCompactHeight) 18.sp else 22.sp,
                                            fontWeight = FontWeight.Black
                                        )
                                        Text(
                                            text = "${uiState.changeCount} CPM",
                                            color = GuitarTheme.lavender,
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.ExtraBold
                                        )
                                    }
                                }

                                // Next Chord Preview
                                Column(
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(12.dp))
                                        .background(GuitarTheme.surfaceRaised)
                                        .padding(8.dp)
                                ) {
                                    Text(
                                        text = "Tiếp theo: ${nextChord.name}",
                                        color = GuitarTheme.inkSecondary,
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                    ChordDiagramComposable(
                                        chord = nextChord,
                                        showFingers = true,
                                        modifier = Modifier.size(
                                            width = if (isCompactHeight) 62.dp else 72.dp,
                                            height = if (isCompactHeight) 74.dp else 86.dp
                                        )
                                    )
                                }
                            }

                            if (uiState.shouldUseMicrophone) {
                                val pct = (uiState.liveMicScore * 100f).toInt().coerceIn(0, 100)
                                Text(
                                    text = "Độ khớp tiếng đàn Micro (${currentChord.name}): $pct%",
                                    color = if (pct >= 48) GuitarTheme.mint else GuitarTheme.inkSecondary,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            } else if (bestChordCpm > 0) {
                                Text(
                                    text = "Kỷ lục của bạn: $bestChordCpm CPM · Mục tiêu 3 sao: $THREE_STAR_CPM CPM",
                                    color = GuitarTheme.inkMuted,
                                    fontSize = 11.sp
                                )
                            }

                            // Action buttons
                            Column(
                                modifier = Modifier.fillMaxWidth(),
                                verticalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                GuitarTactileButton(
                                    text = "Đã bấm ${currentChord.name} → Đổi sang ${nextChord.name}",
                                    color = GuitarTheme.teal,
                                    lipColor = Color(0xFF0F766E),
                                    onClick = { triggerManualChordSwitch() },
                                    modifier = Modifier.fillMaxWidth()
                                )

                                if (!uiState.isRunning) {
                                    GuitarTactileButton(
                                        text = "Bắt đầu thử thách 60s",
                                        icon = Icons.Rounded.PlayArrow,
                                        color = GuitarTheme.primary,
                                        lipColor = GuitarTheme.primaryLip,
                                        onClick = {
                                            soundEngine.playChord(
                                                chord = currentChord,
                                                instrument = instrument,
                                                capoFret = uiState.capoFret
                                            )
                                            viewModel.handleIntent(ChordTrainerIntent.StartChallenge)
                                        },
                                        modifier = Modifier.fillMaxWidth()
                                    )
                                } else {
                                    GuitarTactileButton(
                                        text = "Dừng lượt tập",
                                        icon = Icons.Rounded.Stop,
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
