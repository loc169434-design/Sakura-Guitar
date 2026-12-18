package com.loctandev.sakuraguitar.feature.placement

import com.loctandev.sakuraguitar.ui.localized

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
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.SkipNext
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import com.loctandev.sakuraguitar.core.audio.ChordRecognizer
import com.loctandev.sakuraguitar.core.audio.GuitarAudioEngine
import com.loctandev.sakuraguitar.core.audio.PracticeSoundEngine
import com.loctandev.sakuraguitar.core.model.Curriculum
import com.loctandev.sakuraguitar.core.model.DifficultyTier
import com.loctandev.sakuraguitar.core.model.GuitarInstrument
import com.loctandev.sakuraguitar.core.model.Pitch
import com.loctandev.sakuraguitar.core.progression.PlacementFeatures
import com.loctandev.sakuraguitar.core.progression.PlacementModel
import com.loctandev.sakuraguitar.core.progression.PlacementSnapshot
import com.loctandev.sakuraguitar.core.progression.ProgramPlan
import com.loctandev.sakuraguitar.core.progression.QuizEngine
import com.loctandev.sakuraguitar.core.progression.QuizKind
import com.loctandev.sakuraguitar.core.progression.QuizPrompt
import com.loctandev.sakuraguitar.core.progression.QuizQuestion
import com.loctandev.sakuraguitar.core.progression.SkillTracker
import com.loctandev.sakuraguitar.core.progression.WarmupEngine
import com.loctandev.sakuraguitar.feature.warmup.localizedAnswerLabel
import com.loctandev.sakuraguitar.feature.warmup.localizedSkillLabel
import com.loctandev.sakuraguitar.ui.ChordDiagramComposable
import com.loctandev.sakuraguitar.ui.FretboardDiagramComposable
import com.loctandev.sakuraguitar.ui.GuitarBackButton
import com.loctandev.sakuraguitar.ui.GuitarCard
import com.loctandev.sakuraguitar.ui.GuitarTactileButton
import com.loctandev.sakuraguitar.ui.GuitarTheme
import com.loctandev.sakuraguitar.ui.RhythmValuesRowComposable
import com.loctandev.sakuraguitar.ui.SingleStaffNoteComposable
import com.loctandev.sakuraguitar.ui.SingleTabSnippetComposable
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlin.math.abs
import kotlin.math.roundToInt

private const val PLACEMENT_NOTE_TOLERANCE_CENTS = 40.0
private const val PLACEMENT_CHORD_THRESHOLD = 0.48f

enum class PlacementStage {
    INTRO,
    SELF_REPORT,
    QUIZ,
    MIC_CHECK,
    RESULT
}

enum class MicTaskPhase {
    OPEN_STRING,
    FRETTED_NOTE,
    CHORD_STRUM
}

data class PlacementCompletionResult(
    val snapshot: PlacementSnapshot,
    val initialTracker: SkillTracker,
    val recommendedPlan: ProgramPlan
)

sealed interface PlacementIntent {
    data class InitializeQuiz(val curriculum: Curriculum) : PlacementIntent
    data object BeginSelfReport : PlacementIntent
    data class AnswerSelfReport(val stepIndex: Int, val normalizedScore: Double) : PlacementIntent
    data class AnswerQuizQuestion(val optionIndex: Int, val responseSec: Double) : PlacementIntent
    data object BeginMicTaskOrFinish : PlacementIntent
    data class RecordMicPhaseSuccess(
        val phase: MicTaskPhase,
        val placementModel: PlacementModel
    ) : PlacementIntent

    data class SkipMicAndComputeResult(val placementModel: PlacementModel) : PlacementIntent
}

data class PlacementUiState(
    val stage: PlacementStage = PlacementStage.INTRO,
    val selfReportStep: Int = 0, // 0 = experience, 1 = chordsKnown, 2 = readsTab
    val experienceScore: Double = 0.0,
    val chordsKnownScore: Double = 0.0,
    val readsTabScore: Double = 0.0,
    val quizQuestions: List<QuizQuestion> = emptyList(),
    val currentQuizIndex: Int = 0,
    val questionShownMs: Long = System.currentTimeMillis(),
    val categoryHits: Map<QuizKind, Pair<Int, Int>> = emptyMap(),
    val responseTimesSec: List<Double> = emptyList(),
    val micPhase: MicTaskPhase = MicTaskPhase.OPEN_STRING,
    val micOpenScore: Double = 0.0,
    val micFrettedScore: Double = 0.0,
    val micStrumScore: Double = 0.0,
    val computedSnapshot: PlacementSnapshot? = null,
    val computedMastery: SkillTracker = SkillTracker()
)

class PlacementViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(PlacementUiState())
    val uiState: StateFlow<PlacementUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: PlacementIntent) {
        when (intent) {
            is PlacementIntent.InitializeQuiz -> {
                val qs = QuizEngine.placementQuestions(
                    bank = intent.curriculum.placement,
                    chords = intent.curriculum.chords
                )
                _uiState.update { it.copy(quizQuestions = qs) }
            }

            PlacementIntent.BeginSelfReport -> {
                _uiState.update {
                    it.copy(
                        stage = PlacementStage.SELF_REPORT,
                        selfReportStep = 0
                    )
                }
            }

            is PlacementIntent.AnswerSelfReport -> {
                _uiState.update { state ->
                    val nextState = when (intent.stepIndex) {
                        0 -> state.copy(experienceScore = intent.normalizedScore, selfReportStep = 1)
                        1 -> state.copy(chordsKnownScore = intent.normalizedScore, selfReportStep = 2)
                        else -> state.copy(
                            readsTabScore = intent.normalizedScore,
                            stage = if (state.quizQuestions.isNotEmpty()) PlacementStage.QUIZ else PlacementStage.MIC_CHECK,
                            currentQuizIndex = 0,
                            questionShownMs = System.currentTimeMillis()
                        )
                    }
                    nextState
                }
            }

            is PlacementIntent.AnswerQuizQuestion -> {
                _uiState.update { state ->
                    val q = state.quizQuestions.getOrNull(state.currentQuizIndex) ?: return@update state
                    val isCorrect = intent.optionIndex == q.answerIndex
                    val prev = state.categoryHits[q.kind] ?: (0 to 0)
                    val updatedHits = state.categoryHits + (
                        q.kind to ((prev.first + if (isCorrect) 1 else 0) to (prev.second + 1))
                        )
                    val updatedRts = state.responseTimesSec + intent.responseSec.coerceIn(0.3, 12.0)

                    if (state.currentQuizIndex + 1 >= state.quizQuestions.size) {
                        state.copy(
                            categoryHits = updatedHits,
                            responseTimesSec = updatedRts,
                            stage = PlacementStage.MIC_CHECK,
                            micPhase = MicTaskPhase.OPEN_STRING
                        )
                    } else {
                        state.copy(
                            categoryHits = updatedHits,
                            responseTimesSec = updatedRts,
                            currentQuizIndex = state.currentQuizIndex + 1,
                            questionShownMs = System.currentTimeMillis()
                        )
                    }
                }
            }

            PlacementIntent.BeginMicTaskOrFinish -> {
                _uiState.update { it.copy(stage = PlacementStage.MIC_CHECK, micPhase = MicTaskPhase.OPEN_STRING) }
            }

            is PlacementIntent.RecordMicPhaseSuccess -> {
                _uiState.update { state ->
                    when (intent.phase) {
                        MicTaskPhase.OPEN_STRING -> state.copy(
                            micOpenScore = 1.0,
                            micPhase = MicTaskPhase.FRETTED_NOTE
                        )
                        MicTaskPhase.FRETTED_NOTE -> state.copy(
                            micFrettedScore = 1.0,
                            micPhase = MicTaskPhase.CHORD_STRUM
                        )
                        MicTaskPhase.CHORD_STRUM -> finalizeResult(
                            state = state.copy(micStrumScore = 1.0),
                            micTaken = 1.0,
                            model = intent.placementModel
                        )
                    }
                }
            }

            is PlacementIntent.SkipMicAndComputeResult -> {
                _uiState.update { state ->
                    val anyMic = if (state.micOpenScore > 0.0 || state.micFrettedScore > 0.0) 1.0 else 0.0
                    finalizeResult(state = state, micTaken = anyMic, model = intent.placementModel)
                }
            }
        }
    }

    private fun finalizeResult(
        state: PlacementUiState,
        micTaken: Double,
        model: PlacementModel
    ): PlacementUiState {
        fun ratioFor(kind: QuizKind): Double {
            val pair = state.categoryHits[kind] ?: return 0.0
            return if (pair.second <= 0) 0.0 else pair.first.toDouble() / pair.second.toDouble()
        }

        val meanRt = if (state.responseTimesSec.isEmpty()) 2.5 else state.responseTimesSec.average()
        val features = PlacementFeatures(
            experience = state.experienceScore,
            chordsKnown = state.chordsKnownScore,
            readsTab = state.readsTabScore,
            quizFret = ratioFor(QuizKind.FRET_NOTE),
            quizTab = ratioFor(QuizKind.TAB_READ),
            quizStaff = ratioFor(QuizKind.STAFF_NOTE),
            quizChord = ratioFor(QuizKind.CHORD_NAME),
            quizRhythm = ratioFor(QuizKind.RHYTHM_COUNT),
            responseTime = meanRt,
            micOpenStrings = state.micOpenScore,
            micFretted = state.micFrettedScore,
            micMelody = state.micFrettedScore,
            micStrum = state.micStrumScore,
            micTaken = micTaken
        )
        val probs = model.predict(features)
        val level = model.levelFor(features).coerceIn(0, 3)
        val snapshot = PlacementSnapshot(
            features = features,
            level = level,
            probabilities = probs
        )
        val mastery = PlacementModel.initialMastery(features = features, level = level)
        return state.copy(
            stage = PlacementStage.RESULT,
            computedSnapshot = snapshot,
            computedMastery = mastery
        )
    }
}

@Composable
fun PlacementScreen(
    curriculum: Curriculum,
    placementModel: PlacementModel,
    existingPlan: ProgramPlan,
    instrument: GuitarInstrument,
    soundEngine: PracticeSoundEngine,
    audioEngine: GuitarAudioEngine,
    onApplyPlacement: (PlacementCompletionResult) -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    referenceA4Hz: Int = 440,
    viewModel: PlacementViewModel = viewModel()
) {
    val context = LocalContext.current
    val uiState by viewModel.uiState.collectAsState()
    val liveReading by audioEngine.reading.collectAsState()
    val liveChroma by audioEngine.chroma.collectAsState()
    val onsetCounter by audioEngine.onsetCounter.collectAsState()
    val isListening by audioEngine.isListening.collectAsState()

    var didStartMicHere by remember { mutableStateOf(false) }
    var lastStrumOnset by remember { mutableStateOf(onsetCounter) }

    LaunchedEffect(curriculum) {
        viewModel.handleIntent(PlacementIntent.InitializeQuiz(curriculum))
    }

    val micPermLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (uiState.stage == PlacementStage.MIC_CHECK) {
            didStartMicHere = granted
            audioEngine.onPermissionResult(granted)
        }
    }

    fun startMicForPlacement() {
        val hasPerm = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
        if (hasPerm) {
            if (!audioEngine.isListening.value) {
                didStartMicHere = true
                audioEngine.startListening()
            }
        } else {
            micPermLauncher.launch(Manifest.permission.RECORD_AUDIO)
        }
    }

    // Live Mic evaluation during MIC_CHECK stage
    LaunchedEffect(uiState.stage, uiState.micPhase, liveReading, liveChroma, onsetCounter, referenceA4Hz) {
        if (uiState.stage != PlacementStage.MIC_CHECK) return@LaunchedEffect
        val safeReference = referenceA4Hz.coerceIn(435, 445)
        when (uiState.micPhase) {
            MicTaskPhase.OPEN_STRING -> {
                val targetMidi = curriculum.placement.micTasks.openStrings.targets.firstOrNull() ?: 64
                val reading = liveReading ?: return@LaunchedEffect
                val cents = abs(Pitch.cents(reading.frequency, from = Pitch.frequency(targetMidi, reference = safeReference)))
                if (cents <= PLACEMENT_NOTE_TOLERANCE_CENTS) {
                    delay(180L)
                    viewModel.handleIntent(
                        PlacementIntent.RecordMicPhaseSuccess(MicTaskPhase.OPEN_STRING, placementModel)
                    )
                }
            }

            MicTaskPhase.FRETTED_NOTE -> {
                val target = curriculum.placement.micTasks.fretted.targets.firstOrNull()
                val targetMidi = target?.midi ?: 60
                val reading = liveReading ?: return@LaunchedEffect
                val cents = abs(Pitch.cents(reading.frequency, from = Pitch.frequency(targetMidi, reference = safeReference)))
                if (cents <= PLACEMENT_NOTE_TOLERANCE_CENTS) {
                    delay(180L)
                    viewModel.handleIntent(
                        PlacementIntent.RecordMicPhaseSuccess(MicTaskPhase.FRETTED_NOTE, placementModel)
                    )
                }
            }

            MicTaskPhase.CHORD_STRUM -> {
                val chordName = curriculum.placement.micTasks.strum.chords.firstOrNull() ?: "Em"
                val shape = curriculum.chord(chordName) ?: return@LaunchedEffect
                val frame = liveChroma ?: return@LaunchedEffect
                val isNewOnset = onsetCounter > 0 && onsetCounter != lastStrumOnset
                if (isNewOnset) {
                    lastStrumOnset = onsetCounter
                }
                val pcs = ChordRecognizer.pitchClasses(shape.frets)
                if ((isNewOnset || frame.confidence >= 0.35f) &&
                    ChordRecognizer.matches(frame.bins, pcs, threshold = PLACEMENT_CHORD_THRESHOLD).matched
                ) {
                    delay(180L)
                    viewModel.handleIntent(
                        PlacementIntent.RecordMicPhaseSuccess(MicTaskPhase.CHORD_STRUM, placementModel)
                    )
                }
            }
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            soundEngine.stop()
            if (didStartMicHere) {
                audioEngine.stop()
            }
        }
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
            verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 6.dp else 10.dp)
        ) {
            // Header
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                GuitarBackButton(onClick = onBack)
                Column {
                    Text(
                        text = localized("Kiểm tra trình độ AI (Xếp lớp Cấp 1–4)", "AI placement test (Levels 1–4)"),
                        color = GuitarTheme.ink,
                        fontSize = 17.sp,
                        fontWeight = FontWeight.ExtraBold
                    )
                    Text(
                        text = localized("Đánh giá nhanh kinh nghiệm, đọc Tab/Khuông, hợp âm & tiếng đàn thực tế", "Quickly assess experience, TAB and staff reading, chords, and playing"),
                        color = GuitarTheme.inkSecondary,
                        fontSize = 11.sp
                    )
                }
            }

            when (uiState.stage) {
                PlacementStage.INTRO -> {
                    GuitarCard(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f),
                        padding = 18.dp
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxSize()
                                .verticalScroll(rememberScrollState()),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically)
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.AutoAwesome,
                                contentDescription = null,
                                tint = GuitarTheme.sky,
                                modifier = Modifier.size(44.dp)
                            )
                            Text(
                                text = localized("Tìm đúng điểm xuất phát cho riêng bạn", "Find your starting point"),
                                color = GuitarTheme.ink,
                                fontSize = 20.sp,
                                fontWeight = FontWeight.Black,
                                textAlign = TextAlign.Center
                            )
                            Text(
                                text = localized("Bài kiểm tra gồm 3 câu tự đánh giá, ${uiState.quizQuestions.size} câu nhận biết nhanh và phần thử tiếng đàn qua Micro (có thể bỏ qua nếu bạn chưa cầm đàn).", "The test includes 3 self-assessment questions, ${uiState.quizQuestions.size} recognition questions, and an optional microphone playing check."),
                                color = GuitarTheme.inkSecondary,
                                fontSize = 13.sp,
                                textAlign = TextAlign.Center,
                                modifier = Modifier.width(520.dp)
                            )
                            GuitarTactileButton(
                                text = localized("Bắt đầu kiểm tra (2 phút)", "Start test (2 min)"),
                                icon = Icons.AutoMirrored.Rounded.ArrowForward,
                                color = GuitarTheme.primary,
                                lipColor = GuitarTheme.primaryLip,
                                onClick = {
                                    viewModel.handleIntent(PlacementIntent.BeginSelfReport)
                                }
                            )
                        }
                    }
                }

                PlacementStage.SELF_REPORT -> {
                    val sr = curriculum.placement.selfReport
                    val (questionTitle, optionsList) = when (uiState.selfReportStep) {
                        0 -> localized("1/3 · Kinh nghiệm chơi đàn Guitar của bạn hiện tại?", "1/3 · How much guitar experience do you have?") to sr.experience
                        1 -> localized("2/3 · Bạn đã bấm quen bao nhiêu hợp âm mở?", "2/3 · How many open chords can you play comfortably?") to sr.chordsKnown
                        else -> localized("3/3 · Khả năng đọc Tab 6 dây & bản nhạc của bạn?", "3/3 · Can you read six-string TAB and sheet music?") to sr.readsTab
                    }

                    GuitarCard(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f),
                        padding = 16.dp
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxSize()
                                .verticalScroll(rememberScrollState()),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Text(
                                text = questionTitle,
                                color = GuitarTheme.ink,
                                fontSize = 17.sp,
                                fontWeight = FontWeight.ExtraBold
                            )

                            optionsList.forEachIndexed { idx, optText ->
                                val norm = if (optionsList.size <= 1) 0.0
                                else idx.toDouble() / (optionsList.size - 1).toDouble()

                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(14.dp))
                                        .background(GuitarTheme.surfaceRaised)
                                        .border(1.5.dp, GuitarTheme.borderStrong, RoundedCornerShape(14.dp))
                                        .clickable {
                                            viewModel.handleIntent(
                                                PlacementIntent.AnswerSelfReport(
                                                    stepIndex = uiState.selfReportStep,
                                                    normalizedScore = norm
                                                )
                                            )
                                        }
                                        .padding(horizontal = 16.dp, vertical = 13.dp)
                                ) {
                                    Text(
                                        text = localizedAnswerLabel(optText),
                                        color = GuitarTheme.ink,
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                }
                            }
                        }
                    }
                }

                PlacementStage.QUIZ -> {
                    val q = uiState.quizQuestions.getOrNull(uiState.currentQuizIndex)
                    if (q != null) {
                        LinearProgressIndicator(
                            progress = {
                                (uiState.currentQuizIndex + 1).toFloat() /
                                    uiState.quizQuestions.size.coerceAtLeast(1).toFloat()
                            },
                            color = GuitarTheme.sky,
                            trackColor = GuitarTheme.border,
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(6.dp)
                                .clip(CircleShape)
                        )

                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .weight(1f),
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            GuitarCard(
                                modifier = Modifier
                                    .weight(0.46f)
                                    .fillMaxHeight(),
                                padding = 12.dp
                            ) {
                                Column(
                                    modifier = Modifier.fillMaxSize(),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.SpaceEvenly
                                ) {
                                    Text(
                                        text = localized("Câu ${uiState.currentQuizIndex + 1}/${uiState.quizQuestions.size}", "Question ${uiState.currentQuizIndex + 1}/${uiState.quizQuestions.size}"),
                                        color = GuitarTheme.sky,
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.ExtraBold
                                    )

                                    when (val p = q.prompt) {
                                        is QuizPrompt.Fretboard -> {
                                            Text(localized("Vị trí đánh dấu trên cần đàn là nốt gì?", "What note is marked on the fretboard?"), color = GuitarTheme.ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                                            FretboardDiagramComposable(
                                                highlightedNotes = listOf(p.string to p.fret),
                                                maxFret = maxOf(4, p.fret + 1),
                                                modifier = Modifier.fillMaxWidth().height(100.dp)
                                            )
                                        }
                                        is QuizPrompt.Tab -> {
                                            Text(localized("Ký hiệu Tab này ứng với dây & phím nào?", "Which string and fret does this TAB mark show?"), color = GuitarTheme.ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                                            SingleTabSnippetComposable(
                                                string = p.string,
                                                fret = p.fret,
                                                modifier = Modifier.fillMaxWidth().height(100.dp)
                                            )
                                        }
                                        is QuizPrompt.Staff -> {
                                            Text(localized("Nốt trên khuông nhạc này là nốt gì?", "What note is shown on the staff?"), color = GuitarTheme.ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                                            SingleStaffNoteComposable(
                                                writtenMidi = p.writtenMidi,
                                                modifier = Modifier.fillMaxWidth().height(100.dp)
                                            )
                                        }
                                        is QuizPrompt.Chord -> {
                                            Text(localized("Sơ đồ này là hợp âm nào?", "Which chord does this diagram show?"), color = GuitarTheme.ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                                            ChordDiagramComposable(
                                                chord = p.chord,
                                                showFingers = true,
                                                modifier = Modifier.size(100.dp, 118.dp)
                                            )
                                        }
                                        is QuizPrompt.Rhythm -> {
                                            Text(localized("Hình nốt tiết tấu này ngân mấy phách?", "How many beats do these notes last?"), color = GuitarTheme.ink, fontSize = 13.sp, fontWeight = FontWeight.Bold)
                                            RhythmValuesRowComposable(
                                                values = p.values,
                                                modifier = Modifier.fillMaxWidth().height(84.dp)
                                            )
                                        }
                                        else -> {
                                            Text(localized("Chọn đáp án đúng nhất:", "Choose the best answer"), color = GuitarTheme.ink, fontSize = 14.sp, fontWeight = FontWeight.Bold)
                                        }
                                    }
                                }
                            }

                            GuitarCard(
                                modifier = Modifier
                                    .weight(0.54f)
                                    .fillMaxHeight(),
                                padding = 12.dp
                            ) {
                                Column(
                                    modifier = Modifier.fillMaxSize(),
                                    verticalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    q.options.chunked(2).forEachIndexed { rIdx, rowOpts ->
                                        Row(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .weight(1f),
                                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                                        ) {
                                            rowOpts.forEachIndexed { cIdx, optLabel ->
                                                val optIdx = rIdx * 2 + cIdx
                                                Box(
                                                    modifier = Modifier
                                                        .weight(1f)
                                                        .fillMaxHeight()
                                                        .clip(RoundedCornerShape(14.dp))
                                                        .background(GuitarTheme.surfaceRaised)
                                                        .border(1.5.dp, GuitarTheme.borderStrong, RoundedCornerShape(14.dp))
                                                        .clickable {
                                                            val rtSec = (System.currentTimeMillis() - uiState.questionShownMs) / 1000.0
                                                            viewModel.handleIntent(
                                                                PlacementIntent.AnswerQuizQuestion(
                                                                    optionIndex = optIdx,
                                                                    responseSec = rtSec
                                                                )
                                                            )
                                                        }
                                                        .padding(8.dp),
                                                    contentAlignment = Alignment.Center
                                                ) {
                                                    Text(
                                                        text = localizedAnswerLabel(optLabel),
                                                        color = GuitarTheme.ink,
                                                        fontSize = 16.sp,
                                                        fontWeight = FontWeight.ExtraBold,
                                                        textAlign = TextAlign.Center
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

                PlacementStage.MIC_CHECK -> {
                    val promptText = when (uiState.micPhase) {
                        MicTaskPhase.OPEN_STRING -> {
                            val midi = curriculum.placement.micTasks.openStrings.targets.firstOrNull() ?: 64
                            localized("Thử đàn 1/3: Gảy Dây buông ${Pitch.name(midi)} trước Micro", "Playing check 1/3 · Play open ${Pitch.name(midi)} near the microphone")
                        }
                        MicTaskPhase.FRETTED_NOTE -> {
                            val t = curriculum.placement.micTasks.fretted.targets.firstOrNull()
                            localized("Thử đàn 2/3: Bấm Dây ${t?.string ?: 2} · Phím ${t?.fret ?: 1} (${Pitch.name(t?.midi ?: 60)})", "Playing check 2/3 · Play string ${t?.string ?: 2}, fret ${t?.fret ?: 1} (${Pitch.name(t?.midi ?: 60)})")
                        }
                        MicTaskPhase.CHORD_STRUM -> {
                            val ch = curriculum.placement.micTasks.strum.chords.firstOrNull() ?: "Em"
                            localized("Thử đàn 3/3: Quạt vang hợp âm $ch", "Playing check 3/3 · Strum $ch")
                        }
                    }

                    GuitarCard(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f),
                        padding = 16.dp
                    ) {
                        Column(
                            modifier = Modifier
                                .fillMaxSize()
                                .verticalScroll(rememberScrollState()),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterVertically)
                        ) {
                            Text(
                                text = localized("KIỂM TRA TIẾNG ĐÀN THỰC TẾ (TUỲ CHỌN)", "PLAYING CHECK (OPTIONAL)"),
                                color = GuitarTheme.teal,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.ExtraBold
                            )
                            Text(
                                text = promptText,
                                color = GuitarTheme.ink,
                                fontSize = 19.sp,
                                fontWeight = FontWeight.Black,
                                textAlign = TextAlign.Center
                            )
                            Text(
                                text = if (isListening) {
                                    localized("Micro đang lắng nghe tiếng đàn của bạn...", "Listening to your guitar...")
                                } else {
                                    localized("Chạm 'Bật Micro thử đàn' nếu bạn đang cầm sẵn Guitar, hoặc bấm 'Bỏ qua' để nhận kết quả ngay.", "Tap Start mic to play your guitar, or skip to see your results now.")
                                },
                                color = GuitarTheme.inkSecondary,
                                fontSize = 13.sp,
                                textAlign = TextAlign.Center
                            )

                            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                if (!isListening) {
                                    GuitarTactileButton(
                                        text = localized("Bật Micro thử đàn", "Start mic"),
                                        icon = Icons.Rounded.Mic,
                                        color = GuitarTheme.teal,
                                        lipColor = Color(0xFF0F766E),
                                        onClick = { startMicForPlacement() }
                                    )
                                }
                                GuitarTactileButton(
                                    text = localized("Nghe âm mẫu", "Play reference"),
                                    color = GuitarTheme.sky,
                                    lipColor = Color(0xFF0284C7),
                                    onClick = {
                                        when (uiState.micPhase) {
                                            MicTaskPhase.OPEN_STRING -> {
                                                val midi = curriculum.placement.micTasks.openStrings.targets.firstOrNull() ?: 64
                                                soundEngine.playNote(midi = midi, instrument = instrument)
                                            }
                                            MicTaskPhase.FRETTED_NOTE -> {
                                                val t = curriculum.placement.micTasks.fretted.targets.firstOrNull()
                                                soundEngine.playNote(midi = t?.midi ?: 60, instrument = instrument)
                                            }
                                            MicTaskPhase.CHORD_STRUM -> {
                                                val ch = curriculum.placement.micTasks.strum.chords.firstOrNull() ?: "Em"
                                                curriculum.chord(ch)?.let {
                                                    soundEngine.playChord(chord = it, instrument = instrument)
                                                }
                                            }
                                        }
                                    }
                                )
                                GuitarTactileButton(
                                    text = localized("Bỏ qua & Xem kết quả", "Skip and see results"),
                                    icon = Icons.Rounded.SkipNext,
                                    color = GuitarTheme.primary,
                                    lipColor = GuitarTheme.primaryLip,
                                    onClick = {
                                        viewModel.handleIntent(
                                            PlacementIntent.SkipMicAndComputeResult(placementModel)
                                        )
                                    }
                                )
                            }
                        }
                    }
                }

                PlacementStage.RESULT -> {
                    val snapshot = uiState.computedSnapshot
                    if (snapshot != null) {
                        val recommendedTier = DifficultyTier.fromLevel(snapshot.level)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .weight(1f),
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            GuitarCard(
                                modifier = Modifier
                                    .weight(0.48f)
                                    .fillMaxHeight(),
                                padding = 16.dp
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .verticalScroll(rememberScrollState()),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterVertically)
                                ) {
                                    Text(
                                        text = localized("CẤP ĐỘ ĐỀ XUẤT CHO BẠN", "YOUR RECOMMENDED LEVEL"),
                                        color = GuitarTheme.sky,
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.ExtraBold
                                    )
                                    Text(
                                        text = recommendedTier.title,
                                        color = GuitarTheme.ink,
                                        fontSize = 24.sp,
                                        fontWeight = FontWeight.Black,
                                        textAlign = TextAlign.Center
                                    )
                                    Text(
                                        text = recommendedTier.subtitle,
                                        color = GuitarTheme.inkSecondary,
                                        fontSize = 13.sp,
                                        textAlign = TextAlign.Center
                                    )
                                    Text(
                                        text = localized("Bắt đầu từ Chặng ${ProgramPlan.startStageForLevel(snapshot.level)}/12 trong Lộ trình ${existingPlan.length} ngày", "Start at stage ${ProgramPlan.startStageForLevel(snapshot.level)}/12 in your ${existingPlan.length}-day plan"),
                                        color = GuitarTheme.teal,
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                    GuitarTactileButton(
                                        text = localized("Áp dụng lộ trình ${recommendedTier.shortTitle}", "Apply ${recommendedTier.shortTitle} plan"),
                                        icon = Icons.Rounded.Check,
                                        color = GuitarTheme.primary,
                                        lipColor = GuitarTheme.primaryLip,
                                        onClick = {
                                            val updatedPlan = existingPlan.copy(
                                                level = snapshot.level,
                                                startStage = ProgramPlan.startStageForLevel(snapshot.level),
                                                pointer = 0
                                            )
                                            onApplyPlacement(
                                                PlacementCompletionResult(
                                                    snapshot = snapshot,
                                                    initialTracker = uiState.computedMastery,
                                                    recommendedPlan = updatedPlan
                                                )
                                            )
                                        },
                                        modifier = Modifier.fillMaxWidth()
                                    )
                                }
                            }

                            GuitarCard(
                                modifier = Modifier
                                    .weight(0.52f)
                                    .fillMaxHeight(),
                                padding = 14.dp
                            ) {
                                Column(
                                    modifier = Modifier
                                        .fillMaxSize()
                                        .verticalScroll(rememberScrollState()),
                                    verticalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Text(
                                        text = localized("Phân phối xác suất Sakura IRT Model", "Sakura IRT probability distribution"),
                                        color = GuitarTheme.ink,
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.ExtraBold
                                    )
                                    DifficultyTier.entries.forEach { tier ->
                                        val prob = snapshot.probabilities.getOrElse(tier.level) { 0.0 }
                                        val pct = (prob * 100.0).roundToInt()
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                                        ) {
                                            Text(
                                                text = tier.title,
                                                color = GuitarTheme.inkSecondary,
                                                fontSize = 11.sp,
                                                modifier = Modifier.width(128.dp)
                                            )
                                            LinearProgressIndicator(
                                                progress = { prob.toFloat().coerceIn(0f, 1f) },
                                                color = if (tier.level == snapshot.level) GuitarTheme.primary else GuitarTheme.sky,
                                                trackColor = GuitarTheme.border,
                                                modifier = Modifier
                                                    .weight(1f)
                                                    .height(7.dp)
                                                    .clip(CircleShape)
                                            )
                                            Text(
                                                text = "$pct%",
                                                color = GuitarTheme.ink,
                                                fontSize = 11.sp,
                                                fontWeight = FontWeight.Bold,
                                                modifier = Modifier.width(34.dp)
                                            )
                                        }
                                    }

                                    Spacer(modifier = Modifier.height(4.dp))
                                    Text(
                                        text = localized("Hồ sơ kỹ năng khởi tạo:", "Initial skill profile"),
                                        color = GuitarTheme.ink,
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.ExtraBold
                                    )
                                    uiState.computedMastery.mastery.entries.take(6).forEach { (sk, valScore) ->
                                        Text(
                                            text = "• ${localizedSkillLabel(sk)}: ${(valScore * 100.0).roundToInt()}%",
                                            color = GuitarTheme.inkSecondary,
                                            fontSize = 11.sp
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
}
