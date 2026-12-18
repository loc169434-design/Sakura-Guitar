package com.loctandev.sakuraguitar.feature.sublesson

import com.loctandev.sakuraguitar.ui.localized

import android.app.Activity
import android.graphics.Paint as NativePaint
import android.graphics.Typeface
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ArrowDownward
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import com.loctandev.sakuraguitar.MainActivity
import com.loctandev.sakuraguitar.core.audio.GuitarAudioEngine
import com.loctandev.sakuraguitar.core.audio.GuitarTuning
import com.loctandev.sakuraguitar.core.audio.PracticeSoundEngine
import com.loctandev.sakuraguitar.core.audio.TutorDiagnosis
import com.loctandev.sakuraguitar.core.model.ChordShape
import com.loctandev.sakuraguitar.core.model.Curriculum
import com.loctandev.sakuraguitar.core.model.DifficultyTier
import com.loctandev.sakuraguitar.core.model.Drill
import com.loctandev.sakuraguitar.core.model.GuitarInstrument
import com.loctandev.sakuraguitar.core.model.GuitarLesson
import com.loctandev.sakuraguitar.core.model.GuitarUIMode
import com.loctandev.sakuraguitar.core.model.Hand3DPose
import com.loctandev.sakuraguitar.core.model.Hand3DPoseEngine
import com.loctandev.sakuraguitar.core.model.QuizParams
import com.loctandev.sakuraguitar.core.model.StringPluckState
import com.loctandev.sakuraguitar.core.model.TheoryCard
import com.loctandev.sakuraguitar.core.progression.HeartsState
import com.loctandev.sakuraguitar.core.progression.LessonArtwork
import com.loctandev.sakuraguitar.core.progression.QuizEngine
import com.loctandev.sakuraguitar.core.progression.QuizKind
import com.loctandev.sakuraguitar.core.progression.QuizPrompt
import com.loctandev.sakuraguitar.core.progression.QuizQuestion
import com.loctandev.sakuraguitar.core.progression.StarProgressStore
import com.loctandev.sakuraguitar.core.progression.SubExercise
import com.loctandev.sakuraguitar.core.progression.SubLesson
import com.loctandev.sakuraguitar.core.progression.WarmupEngine
import com.loctandev.sakuraguitar.feature.navigation.VietnameseVoiceTutor
import com.loctandev.sakuraguitar.feature.playalong.PlayAlongScreen
import com.loctandev.sakuraguitar.feature.warmup.localizedAnswerLabel
import com.loctandev.sakuraguitar.gl3d.Hand3DCoachComposable
import com.loctandev.sakuraguitar.ui.ChordDiagramComposable
import com.loctandev.sakuraguitar.ui.FretHighlightUi
import com.loctandev.sakuraguitar.ui.FretboardDiagramComposable
import com.loctandev.sakuraguitar.ui.GuitarBackButton
import com.loctandev.sakuraguitar.ui.GuitarCard
import com.loctandev.sakuraguitar.ui.GuitarPillButton
import com.loctandev.sakuraguitar.ui.GuitarTactileButton
import com.loctandev.sakuraguitar.ui.GuitarTheme
import com.loctandev.sakuraguitar.ui.LessonArtComposable
import com.loctandev.sakuraguitar.ui.RhythmValuesRowComposable
import com.loctandev.sakuraguitar.ui.SakuraIcon
import com.loctandev.sakuraguitar.ui.SakuraIconName
import com.loctandev.sakuraguitar.ui.SimpleSegmentedToggle
import com.loctandev.sakuraguitar.ui.SingleStaffNoteComposable
import com.loctandev.sakuraguitar.ui.SingleTabSnippetComposable
import com.loctandev.sakuraguitar.ui.TabAndStaffPreviewComposable
import com.loctandev.sakuraguitar.ui.midiNoteLetter
import com.loctandev.sakuraguitar.ui.rememberReduceMotionEnabled
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

private const val DEFAULT_FALLBACK_ACCURACY = 0.85
private const val SELF_CHECK_PRACTICE_ACCURACY = 0.82

private fun exerciseStepIcon(exercise: SubExercise): SakuraIconName {
    return when (exercise) {
        is SubExercise.Hand3D -> SakuraIconName.Hand3d
        is SubExercise.Theory -> SakuraIconName.Theory
        is SubExercise.Drill -> SakuraIconName.Quiz
        is SubExercise.Practice -> SakuraIconName.Guitar
        is SubExercise.SpacedReview -> SakuraIconName.Refresh
    }
}

private fun compactTierLabel(tier: DifficultyTier): String {
    return when (tier) {
        DifficultyTier.BEGINNER -> localized("Nhập môn", "First steps")
        DifficultyTier.ELEMENTARY -> localized("Cơ bản", "Basics")
        DifficultyTier.INTERMEDIATE -> localized("Trung cấp", "Intermediate")
        DifficultyTier.ADVANCED -> localized("Nâng cao", "Advanced")
    }
}

sealed interface SubLessonIntent {
    data object MarkMicVerified : SubLessonIntent
    data object CompleteHand3DStep : SubLessonIntent
    data object CompleteTheoryStep : SubLessonIntent
    data class CompleteDrillStep(val accuracy: Double) : SubLessonIntent
    data class OpenEmbeddedPlayAlong(val lesson: GuitarLesson) : SubLessonIntent
    data object CancelEmbeddedPlayAlong : SubLessonIntent
    data class CompletePracticeStep(val accuracy: Double) : SubLessonIntent
    data class CompleteReviewStep(val accuracy: Double) : SubLessonIntent
    data class SelectPracticeVisualTab(val tabIndex: Int) : SubLessonIntent
    data class SetPracticeGuidedMode(val enabled: Boolean) : SubLessonIntent
    data class SetPreviewPlaying(val isPlaying: Boolean) : SubLessonIntent
    data object TriggerHeartShake : SubLessonIntent
    data object ClearHeartShake : SubLessonIntent
    data object ReplaySubLesson : SubLessonIntent
}

data class SubLessonUiState(
    val stepIndex: Int = 0,
    val isHand3DCompleted: Boolean = false,
    val isHand3DMicVerified: Boolean = false,
    val isTheoryCompleted: Boolean = false,
    val stepAccuracies: Map<Int, Double> = emptyMap(),
    val practiceVisualTab: Int = 0,
    val isPracticeGuidedMode: Boolean = true,
    val isPreviewPlaying: Boolean = false,
    val activePlayAlongLesson: GuitarLesson? = null,
    val shouldShakeHeart: Boolean = false,
    val isFinished: Boolean = false,
    val earnedStars: Int = 0,
    val finalPercent: Int = 0,
    val replayGeneration: Int = 0
) {
    fun drillAccuracy(exercises: List<SubExercise>): Double? {
        val values = exercises.indices
            .filter { exercises[it] is SubExercise.Drill }
            .mapNotNull { stepAccuracies[it] }
        return if (values.isEmpty()) null else values.average()
    }

    fun practiceAccuracy(exercises: List<SubExercise>): Double? {
        val values = exercises.indices
            .filter { exercises[it] is SubExercise.Practice }
            .mapNotNull { stepAccuracies[it] }
        return if (values.isEmpty()) null else values.average()
    }

    fun reviewAccuracy(exercises: List<SubExercise>): Double? {
        val values = exercises.indices
            .filter { exercises[it] is SubExercise.SpacedReview }
            .mapNotNull { stepAccuracies[it] }
        return if (values.isEmpty()) null else values.average()
    }
}

class SubLessonViewModel(
    private val subLesson: SubLesson,
    initialStepIndex: Int = 0
) : ViewModel() {

    private val _uiState = MutableStateFlow(
        SubLessonUiState(
            stepIndex = initialStepIndex.coerceIn(0, (subLesson.exercises.size - 1).coerceAtLeast(0)),
            isPracticeGuidedMode = subLesson.tier == DifficultyTier.BEGINNER ||
                subLesson.tier == DifficultyTier.ELEMENTARY
        )
    )
    val uiState: StateFlow<SubLessonUiState> = _uiState.asStateFlow()

    fun handleIntent(
        intent: SubLessonIntent,
        onFinishedCallback: ((accuracy: Double, itemIds: List<String>) -> Unit)? = null
    ) {
        when (intent) {
            SubLessonIntent.MarkMicVerified -> {
                _uiState.update { it.copy(isHand3DMicVerified = true) }
            }
            SubLessonIntent.CompleteHand3DStep -> {
                _uiState.update { state ->
                    val score = if (state.isHand3DMicVerified) 1.0 else 0.92
                    state.copy(
                        isHand3DCompleted = true,
                        stepAccuracies = state.stepAccuracies + (state.stepIndex to score)
                    )
                }
                advanceOrFinish(onFinishedCallback)
            }
            SubLessonIntent.CompleteTheoryStep -> {
                _uiState.update { state ->
                    state.copy(
                        isTheoryCompleted = true,
                        stepAccuracies = state.stepAccuracies + (state.stepIndex to 0.95)
                    )
                }
                advanceOrFinish(onFinishedCallback)
            }
            is SubLessonIntent.CompleteDrillStep -> {
                _uiState.update { state ->
                    state.copy(
                        stepAccuracies = state.stepAccuracies + (state.stepIndex to intent.accuracy.coerceIn(0.0, 1.0))
                    )
                }
                advanceOrFinish(onFinishedCallback)
            }
            is SubLessonIntent.OpenEmbeddedPlayAlong -> {
                _uiState.update {
                    it.copy(
                        isPreviewPlaying = false,
                        activePlayAlongLesson = intent.lesson
                    )
                }
            }
            SubLessonIntent.CancelEmbeddedPlayAlong -> {
                _uiState.update { it.copy(activePlayAlongLesson = null) }
            }
            is SubLessonIntent.CompletePracticeStep -> {
                _uiState.update { state ->
                    state.copy(
                        isPreviewPlaying = false,
                        activePlayAlongLesson = null,
                        stepAccuracies = state.stepAccuracies + (state.stepIndex to intent.accuracy.coerceIn(0.0, 1.0))
                    )
                }
                advanceOrFinish(onFinishedCallback)
            }
            is SubLessonIntent.CompleteReviewStep -> {
                _uiState.update { state ->
                    state.copy(
                        stepAccuracies = state.stepAccuracies + (state.stepIndex to intent.accuracy.coerceIn(0.0, 1.0))
                    )
                }
                advanceOrFinish(onFinishedCallback)
            }
            is SubLessonIntent.SelectPracticeVisualTab -> {
                _uiState.update { it.copy(practiceVisualTab = intent.tabIndex) }
            }
            is SubLessonIntent.SetPracticeGuidedMode -> {
                _uiState.update { it.copy(isPracticeGuidedMode = intent.enabled) }
            }
            is SubLessonIntent.SetPreviewPlaying -> {
                _uiState.update { it.copy(isPreviewPlaying = intent.isPlaying) }
            }
            SubLessonIntent.TriggerHeartShake -> {
                _uiState.update { it.copy(shouldShakeHeart = true) }
            }
            SubLessonIntent.ClearHeartShake -> {
                _uiState.update { it.copy(shouldShakeHeart = false) }
            }
            SubLessonIntent.ReplaySubLesson -> {
                _uiState.update { prev ->
                    SubLessonUiState(replayGeneration = prev.replayGeneration + 1)
                }
            }
        }
    }

    private fun advanceOrFinish(
        onFinishedCallback: ((accuracy: Double, itemIds: List<String>) -> Unit)?
    ) {
        val current = _uiState.value
        val nextIndex = current.stepIndex + 1
        if (nextIndex < subLesson.exercises.size) {
            _uiState.update {
                it.copy(
                    stepIndex = nextIndex,
                    isHand3DMicVerified = false,
                    isPreviewPlaying = false,
                    practiceVisualTab = 0
                )
            }
        } else {
            val scores = current.stepAccuracies.entries
                .sortedBy { it.key }
                .map { it.value }
            val avg = if (scores.isEmpty()) DEFAULT_FALLBACK_ACCURACY else scores.average().coerceIn(0.0, 1.0)
            val stars = StarProgressStore.starsForAccuracy(avg)
            val pct = (avg * 100.0).toInt().coerceIn(0, 100)
            _uiState.update {
                it.copy(
                    isFinished = true,
                    earnedStars = stars,
                    finalPercent = pct,
                    isPreviewPlaying = false,
                    activePlayAlongLesson = null
                )
            }
            val completedItems = if (stars >= 1) subLesson.primaryItemIDs else emptyList()
            onFinishedCallback?.invoke(avg, completedItems)
        }
    }
}

@Composable
fun SubLessonRunnerScreen(
    subLesson: SubLesson,
    curriculum: Curriculum,
    soundEngine: PracticeSoundEngine,
    audioEngine: GuitarAudioEngine,
    instrument: GuitarInstrument,
    capoFret: Int,
    onCapoChange: (Int) -> Unit,
    heartsState: HeartsState,
    starStore: StarProgressStore,
    uiMode: GuitarUIMode,
    onToggleUiMode: () -> Unit,
    voiceTutor: VietnameseVoiceTutor,
    onConsumeHeart: () -> Unit,
    onOpenPaywall: () -> Unit,
    onRecordCompletion: (accuracy: Double, completedItemIds: List<String>) -> Unit,
    onOpenNextSubLesson: () -> Unit,
    onClose: () -> Unit,
    referenceA4Hz: Int = 440,
    onObserveSkills: (skills: List<String>, correct: Int, total: Int, guess: Double) -> Unit = { _, _, _, _ -> },
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val debugTheoryCardId = remember(context) {
        val raw = (context as? Activity)?.intent?.getStringExtra(MainActivity.EXTRA_DEBUG_TUTOR_DEMO)?.trim()
        raw?.takeIf { it.startsWith("th-") }
    }
    val initialStepForSubLesson = remember(subLesson.id, debugTheoryCardId) {
        if (debugTheoryCardId == null) {
            0
        } else {
            val matchedIdx = subLesson.exercises.indexOfFirst {
                it is SubExercise.Theory && it.cardID == debugTheoryCardId
            }
            if (matchedIdx >= 0) matchedIdx else 0
        }
    }
    val viewModel = remember(subLesson.id, initialStepForSubLesson) {
        SubLessonViewModel(subLesson, initialStepIndex = initialStepForSubLesson)
    }
    val uiState by viewModel.uiState.collectAsState()
    val isReduceMotionEnabled = rememberReduceMotionEnabled()

    // A lesson may be read without a microphone. Each listening exercise asks
    // for access when the learner explicitly starts its microphone check.
    var heartOffsetDp by remember { mutableStateOf(0.dp) }
    LaunchedEffect(uiState.shouldShakeHeart, isReduceMotionEnabled) {
        if (uiState.shouldShakeHeart) {
            if (!isReduceMotionEnabled) {
                for (dx in listOf(-7, 7, -4, 4, 0)) {
                    heartOffsetDp = dx.dp
                    delay(55)
                }
            } else {
                heartOffsetDp = 0.dp
            }
            viewModel.handleIntent(SubLessonIntent.ClearHeartShake)
        }
    }

    DisposableEffect(subLesson.id) {
        onDispose {
            audioEngine.stop()
            soundEngine.stop()
            voiceTutor.stop()
        }
    }

    // Embedded Full-Screen PlayAlong stage when launched from Step 4
    val playAlongLesson = uiState.activePlayAlongLesson
    if (playAlongLesson != null) {
        var latestPlayAlongAcc by remember(playAlongLesson.id) { mutableStateOf<Double?>(null) }
        PlayAlongScreen(
            lesson = playAlongLesson,
            chords = curriculum.chords,
            soundEngine = soundEngine,
            audioEngine = audioEngine,
            instrument = instrument,
            uiMode = uiMode,
            capoFret = capoFret,
            referenceA4Hz = referenceA4Hz,
            onCapoChange = onCapoChange,
            onToggleUiMode = onToggleUiMode,
            voiceTutor = voiceTutor,
            initialGuidedPhraseMode = uiState.isPracticeGuidedMode,
            onFinishResult = { result ->
                latestPlayAlongAcc = result.accuracy
            },
            onClose = {
                val acc = latestPlayAlongAcc
                if (acc != null) {
                    val practiceSkills = WarmupEngine.skillsForCurriculumItem(playAlongLesson.id, curriculum)
                    val scaledCorrect = (acc * 10.0).toInt().coerceIn(0, 10)
                    onObserveSkills(practiceSkills, scaledCorrect, 10, 0.15)
                    viewModel.handleIntent(
                        SubLessonIntent.CompletePracticeStep(acc),
                        onRecordCompletion
                    )
                } else {
                    viewModel.handleIntent(SubLessonIntent.CancelEmbeddedPlayAlong)
                }
            }
        )
        return
    }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxSize()
            .background(GuitarTheme.background)
    ) {
        val isCompact = maxHeight < GuitarTheme.COMPACT_LANDSCAPE_HEIGHT_DP.dp
        val hPad = if (isCompact) 14.dp else 24.dp
        val vPad = if (isCompact) 6.dp else 12.dp

        Column(
            modifier = Modifier
                .widthIn(max = 1360.dp)
                .fillMaxSize()
                .align(Alignment.TopCenter)
                .padding(horizontal = hPad, vertical = vPad),
            verticalArrangement = Arrangement.spacedBy(if (isCompact) 8.dp else 12.dp)
        ) {
            // Top Exercise & Hearts Header
            SubLessonTopBar(
                subLesson = subLesson,
                stepIndex = uiState.stepIndex,
                isFinished = uiState.isFinished,
                heartsState = heartsState,
                heartShakeOffset = heartOffsetDp,
                isCompact = isCompact,
                onOpenPaywall = onOpenPaywall,
                onBack = {
                    audioEngine.stop()
                    soundEngine.stop()
                    voiceTutor.stop()
                    onClose()
                }
            )

            Box(modifier = Modifier.weight(1f)) {
                if (uiState.isFinished) {
                    SubLessonVictoryCard(
                        subLesson = subLesson,
                        curriculum = curriculum,
                        starStore = starStore,
                        uiState = uiState,
                        isCompact = isCompact,
                        onNextSubLesson = {
                            if (heartsState.canStartLesson()) {
                                onOpenNextSubLesson()
                            } else {
                                onOpenPaywall()
                            }
                        },
                        onReplay = {
                            if (heartsState.canStartLesson()) {
                                viewModel.handleIntent(SubLessonIntent.ReplaySubLesson)
                            } else {
                                onOpenPaywall()
                            }
                        }
                    )
                } else {
                    val debugOverrideTheory = remember(debugTheoryCardId, subLesson.id, curriculum) {
                        val id = debugTheoryCardId ?: return@remember null
                        val existsInExercises = subLesson.exercises.any {
                            it is SubExercise.Theory && it.cardID == id
                        }
                        if (existsInExercises) null else curriculum.theoryCard(id)
                    }
                    val currentExercise = subLesson.exercises.getOrNull(uiState.stepIndex)
                    if (debugOverrideTheory != null) {
                        TheoryStepStage(
                            card = debugOverrideTheory,
                            curriculum = curriculum,
                            soundEngine = soundEngine,
                            audioEngine = audioEngine,
                            instrument = instrument,
                            capoFret = capoFret,
                            isCompact = isCompact,
                            voiceTutor = voiceTutor,
                            onCapoChange = onCapoChange,
                            onComplete = onClose
                        )
                    } else if (currentExercise != null) {
                        when (currentExercise) {
                            is SubExercise.Hand3D -> Hand3DStepStage(
                                title = currentExercise.title,
                                chordNames = currentExercise.chordNames,
                                lessonId = currentExercise.lessonID,
                                isMicVerified = uiState.isHand3DMicVerified,
                                curriculum = curriculum,
                                soundEngine = soundEngine,
                                audioEngine = audioEngine,
                                instrument = instrument,
                                capoFret = capoFret,
                                isCompact = isCompact,
                                onCapoChange = onCapoChange,
                                onMicVerified = { viewModel.handleIntent(SubLessonIntent.MarkMicVerified) },
                                onContinue = {
                                    audioEngine.stop()
                                    viewModel.handleIntent(
                                        SubLessonIntent.CompleteHand3DStep,
                                        onRecordCompletion
                                    )
                                }
                            )
                            is SubExercise.Theory -> {
                                val card = curriculum.theoryCard(currentExercise.cardID)
                                if (card != null) {
                                    TheoryStepStage(
                                        card = card,
                                        curriculum = curriculum,
                                        soundEngine = soundEngine,
                                        audioEngine = audioEngine,
                                        instrument = instrument,
                                        capoFret = capoFret,
                                        isCompact = isCompact,
                                        voiceTutor = voiceTutor,
                                        onCapoChange = onCapoChange,
                                        onComplete = {
                                            voiceTutor.stop()
                                            viewModel.handleIntent(
                                                SubLessonIntent.CompleteTheoryStep,
                                                onRecordCompletion
                                            )
                                        }
                                    )
                                } else {
                                    FallbackStepStage(
                                        title = localized("Kiến thức nền", "Theory"),
                                        subtitle = subLesson.subtitle,
                                        onContinue = {
                                            viewModel.handleIntent(
                                                SubLessonIntent.CompleteTheoryStep,
                                                onRecordCompletion
                                            )
                                        }
                                    )
                                }
                            }
                            is SubExercise.Drill -> {
                                val drill = curriculum.drill(currentExercise.drillID)
                                if (drill != null) {
                                    val questions = remember(drill.id, uiState.stepIndex, uiState.replayGeneration) {
                                        QuizEngine.make(
                                            drill = drill,
                                            chords = curriculum.chords,
                                            count = 6,
                                            seed = (subLesson.id.hashCode().toLong() and 0xFFFFFFFFL) +
                                                uiState.stepIndex +
                                                uiState.replayGeneration * 97L
                                        )
                                    }
                                    EmbeddedQuizStageComposable(
                                        badgeTitle = localized("Bước ${uiState.stepIndex + 1}/${subLesson.exercises.size} · Kiểm tra nhanh", "Step ${uiState.stepIndex + 1}/${subLesson.exercises.size} · Quick quiz"),
                                        badgeIcon = SakuraIconName.Quiz,
                                        questions = questions,
                                        maxFret = drill.params.maxFret ?: 4,
                                        isCompact = isCompact,
                                        voiceTutor = voiceTutor,
                                        canInteract = heartsState.isSubscriber || heartsState.hearts > 0,
                                        onOpenPaywall = onOpenPaywall,
                                        onMistake = {
                                            onConsumeHeart()
                                            viewModel.handleIntent(SubLessonIntent.TriggerHeartShake)
                                            heartsState.isSubscriber || heartsState.hearts > 1
                                        },
                                        onFinishWithAccuracy = { acc ->
                                            val totalQ = questions.size.coerceAtLeast(1)
                                            val correctQ = (acc * totalQ.toDouble()).toInt().coerceIn(0, totalQ)
                                            onObserveSkills(listOf(drill.skill), correctQ, totalQ, 0.25)
                                            viewModel.handleIntent(
                                                SubLessonIntent.CompleteDrillStep(acc),
                                                onRecordCompletion
                                            )
                                        }
                                    )
                                } else {
                                    FallbackStepStage(
                                        title = localized("Kiểm tra nhanh", "Quick quiz"),
                                        subtitle = subLesson.subtitle,
                                        onContinue = {
                                            viewModel.handleIntent(
                                                SubLessonIntent.CompleteDrillStep(DEFAULT_FALLBACK_ACCURACY),
                                                onRecordCompletion
                                            )
                                        }
                                    )
                                }
                            }
                            is SubExercise.Practice -> {
                                val lesson = curriculum.lesson(currentExercise.lessonID)
                                if (lesson != null) {
                                    PracticeStepStage(
                                        lesson = lesson,
                                        curriculum = curriculum,
                                        soundEngine = soundEngine,
                                        audioEngine = audioEngine,
                                        instrument = instrument,
                                        capoFret = capoFret,
                                        visualTab = uiState.practiceVisualTab,
                                        isGuidedPhraseMode = uiState.isPracticeGuidedMode,
                                        isPreviewPlaying = uiState.isPreviewPlaying,
                                        isCompact = isCompact,
                                        onCapoChange = onCapoChange,
                                        onSelectVisualTab = {
                                            viewModel.handleIntent(SubLessonIntent.SelectPracticeVisualTab(it))
                                        },
                                        onSelectGuidedMode = { enabled ->
                                            viewModel.handleIntent(SubLessonIntent.SetPracticeGuidedMode(enabled))
                                        },
                                        onTogglePreview = {
                                            if (uiState.isPreviewPlaying) {
                                                soundEngine.stop()
                                                viewModel.handleIntent(SubLessonIntent.SetPreviewPlaying(false))
                                            } else {
                                                soundEngine.playLessonPreview(
                                                    lesson = lesson,
                                                    instrument = instrument
                                                )
                                                viewModel.handleIntent(SubLessonIntent.SetPreviewPlaying(true))
                                            }
                                        },
                                        onLaunchPlayAlong = {
                                            soundEngine.stop()
                                            audioEngine.stop()
                                            viewModel.handleIntent(SubLessonIntent.OpenEmbeddedPlayAlong(lesson))
                                        },
                                        onSelfComplete = {
                                            soundEngine.stop()
                                            audioEngine.stop()
                                            val practiceSkills = WarmupEngine.skillsForCurriculumItem(lesson.id, curriculum)
                                            val scaledCorrect = (SELF_CHECK_PRACTICE_ACCURACY * 10.0).toInt().coerceIn(0, 10)
                                            onObserveSkills(practiceSkills, scaledCorrect, 10, 0.15)
                                            viewModel.handleIntent(
                                                SubLessonIntent.CompletePracticeStep(SELF_CHECK_PRACTICE_ACCURACY),
                                                onRecordCompletion
                                            )
                                        }
                                    )
                                } else {
                                    FallbackStepStage(
                                        title = localized("Thực hành đàn", "Guitar practice"),
                                        subtitle = subLesson.subtitle,
                                        onContinue = {
                                            viewModel.handleIntent(
                                                SubLessonIntent.CompletePracticeStep(DEFAULT_FALLBACK_ACCURACY),
                                                onRecordCompletion
                                            )
                                        }
                                    )
                                }
                            }
                            is SubExercise.SpacedReview -> {
                                val reviewQuestions = remember(subLesson.id, uiState.stepIndex, uiState.replayGeneration) {
                                    buildSpacedReviewQuestions(
                                        subLesson = subLesson,
                                        reviewIds = currentExercise.reviewItemIDs,
                                        currentIds = currentExercise.currentItemIDs,
                                        curriculum = curriculum,
                                        seedSalt = uiState.replayGeneration * 131L
                                    )
                                }
                                EmbeddedQuizStageComposable(
                                    badgeTitle = localized("Bước ${uiState.stepIndex + 1}/${subLesson.exercises.size} · Ôn bài cũ & Củng cố", "Step ${uiState.stepIndex + 1}/${subLesson.exercises.size} · Review"),
                                    badgeIcon = SakuraIconName.Refresh,
                                    questions = reviewQuestions,
                                    maxFret = 5,
                                    isCompact = isCompact,
                                    voiceTutor = voiceTutor,
                                    canInteract = heartsState.isSubscriber || heartsState.hearts > 0,
                                    onOpenPaywall = onOpenPaywall,
                                    onMistake = {
                                        onConsumeHeart()
                                        viewModel.handleIntent(SubLessonIntent.TriggerHeartShake)
                                        heartsState.isSubscriber || heartsState.hearts > 1
                                    },
                                    onFinishWithAccuracy = { acc ->
                                        val reviewSkills = (currentExercise.reviewItemIDs + currentExercise.currentItemIDs)
                                            .flatMap { WarmupEngine.skillsForCurriculumItem(it, curriculum) }
                                            .distinct()
                                            .ifEmpty { listOf("fretNotes") }
                                        val totalQ = reviewQuestions.size.coerceAtLeast(1)
                                        val correctQ = (acc * totalQ.toDouble()).toInt().coerceIn(0, totalQ)
                                        onObserveSkills(reviewSkills, correctQ, totalQ, 0.25)
                                        viewModel.handleIntent(
                                            SubLessonIntent.CompleteReviewStep(acc),
                                            onRecordCompletion
                                        )
                                    }
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SubLessonTopBar(
    subLesson: SubLesson,
    stepIndex: Int,
    isFinished: Boolean,
    heartsState: HeartsState,
    heartShakeOffset: androidx.compose.ui.unit.Dp,
    isCompact: Boolean,
    onOpenPaywall: () -> Unit,
    onBack: () -> Unit
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(if (isCompact) 8.dp else 12.dp)
    ) {
        GuitarBackButton(onClick = onBack)

        Row(
            modifier = Modifier.weight(1f),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Text(
                text = compactTierLabel(subLesson.tier),
                fontSize = 10.sp,
                fontWeight = FontWeight.Bold,
                color = GuitarTheme.mint,
                modifier = Modifier
                    .background(GuitarTheme.mintSoft, RoundedCornerShape(50))
                    .padding(horizontal = 7.dp, vertical = 2.dp)
            )
            Text(
                text = subLesson.title,
                style = if (isCompact) {
                    MaterialTheme.typography.titleSmall
                } else {
                    MaterialTheme.typography.titleMedium
                },
                color = GuitarTheme.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }

        // Clean US Step Progress Capsules (1 + SakuraIcon)
        Row(
            horizontalArrangement = Arrangement.spacedBy(5.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            subLesson.exercises.forEachIndexed { idx, ex ->
                val isDone = isFinished || idx < stepIndex
                val isCurrent = !isFinished && idx == stepIndex
                Row(
                    modifier = Modifier
                        .background(
                            color = if (isCurrent) GuitarTheme.surface else GuitarTheme.surfaceMuted,
                            shape = RoundedCornerShape(50)
                        )
                        .border(
                            width = if (isCurrent) 1.5.dp else 1.dp,
                            color = if (isCurrent) GuitarTheme.primary else GuitarTheme.border,
                            shape = RoundedCornerShape(50)
                        )
                        .padding(horizontal = if (isCompact) 7.dp else 8.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(18.dp)
                            .background(
                                when {
                                    isDone -> GuitarTheme.mint
                                    isCurrent -> GuitarTheme.primary
                                    else -> GuitarTheme.surface
                                },
                                CircleShape
                            )
                            .then(
                                if (!isDone && !isCurrent) {
                                    Modifier.border(1.dp, GuitarTheme.border, CircleShape)
                                } else {
                                    Modifier
                                }
                            ),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = "${idx + 1}",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (isDone || isCurrent) Color.White else GuitarTheme.muted
                        )
                    }
                    SakuraIcon(
                        name = exerciseStepIcon(ex),
                        size = 14.dp,
                        tint = when {
                            isCurrent -> GuitarTheme.primary
                            isDone -> GuitarTheme.mint
                            else -> GuitarTheme.inkSecondary
                        }
                    )
                }
            }
        }

        // Hearts Pill (>= 44dp touch target)
        Row(
            modifier = Modifier
                .offset(x = heartShakeOffset)
                .defaultMinSize(minHeight = 44.dp)
                .clip(RoundedCornerShape(50))
                .background(GuitarTheme.surface, RoundedCornerShape(50))
                .border(
                    width = 1.dp,
                    color = when {
                        heartsState.isSubscriber -> GuitarTheme.gold
                        heartsState.hearts <= 1 -> GuitarTheme.pink
                        else -> GuitarTheme.border
                    },
                    shape = RoundedCornerShape(50)
                )
                .clickable(onClick = onOpenPaywall)
                .padding(horizontal = if (isCompact) 10.dp else 13.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp)
        ) {
            SakuraIcon(
                name = when {
                    heartsState.isSubscriber -> SakuraIconName.Crown
                    heartsState.hearts > 0 -> SakuraIconName.HeartFilled
                    else -> SakuraIconName.Heart
                },
                tint = if (heartsState.isSubscriber) GuitarTheme.gold else GuitarTheme.pink,
                size = 14.dp
            )
            Text(
                text = if (heartsState.isSubscriber) "∞ PRO" else "${heartsState.hearts}/${HeartsState.MAX_FREE_HEARTS}",
                style = MaterialTheme.typography.labelMedium,
                color = when {
                    heartsState.isSubscriber -> GuitarTheme.amberDeep
                    heartsState.hearts <= 1 -> GuitarTheme.pink
                    else -> GuitarTheme.ink
                }
            )
        }
    }
}

@Composable
private fun Hand3DStepStage(
    title: String,
    chordNames: List<String>,
    lessonId: String?,
    isMicVerified: Boolean,
    curriculum: Curriculum,
    soundEngine: PracticeSoundEngine,
    audioEngine: GuitarAudioEngine,
    instrument: GuitarInstrument,
    capoFret: Int,
    isCompact: Boolean,
    onCapoChange: (Int) -> Unit,
    onMicVerified: () -> Unit,
    onContinue: () -> Unit
) {
    val resolvedPoses = remember(chordNames, lessonId, title, curriculum) {
        resolveHand3DPoses(chordNames, lessonId, title, curriculum)
    }
    var selectedPoseIndex by remember(resolvedPoses) { mutableIntStateOf(0) }
    var slideSeed by remember(resolvedPoses) { mutableIntStateOf(0) }
    var liveDiagnosis by remember(resolvedPoses) { mutableStateOf<TutorDiagnosis?>(null) }
    var verifiedChordIndices by remember(resolvedPoses) { mutableStateOf(emptySet<Int>()) }
    val clampedIndex = selectedPoseIndex.coerceIn(0, (resolvedPoses.size - 1).coerceAtLeast(0))
    val activePose = resolvedPoses.getOrNull(clampedIndex) ?: resolvedPoses.firstOrNull()
    val activeChordShape = remember(activePose, curriculum) {
        activePose?.chordName?.let { curriculum.chord(it) }
    }
    val verifiedStringsForDiagram = remember(liveDiagnosis, verifiedChordIndices, clampedIndex, activeChordShape) {
        if (clampedIndex in verifiedChordIndices && activeChordShape != null) {
            buildMap {
                for (idx in 0 until minOf(6, activeChordShape.frets.size)) {
                    val fret = activeChordShape.frets[idx]
                    if (fret != null && fret >= 0) {
                        put(6 - idx, true)
                    }
                }
            }
        } else {
            liveDiagnosis?.stringStatuses.orEmpty()
        }
    }
    val heardWrongFretPair = remember(liveDiagnosis) {
        val diag = liveDiagnosis
        if (diag?.problemString != null && diag.problemFret != null &&
            (diag.problemString != diag.targetString || diag.problemFret != diag.targetFret)
        ) {
            diag.problemString to diag.problemFret
        } else {
            null
        }
    }
    val fretboardHighlights = remember(activePose, capoFret) {
        buildPoseFretboardHighlights(activePose, capoFret)
    }
    val fretboardRange = remember(fretboardHighlights) {
        val frettedValues = fretboardHighlights.map { it.fret }.filter { it > 0 }
        val minFret = frettedValues.minOrNull() ?: 0
        val maxFret = frettedValues.maxOrNull() ?: 4
        if (maxFret > 5) {
            val start = (minFret - 1).coerceAtLeast(0)
            start..maxOf(start + 4, maxFret)
        } else {
            0..maxOf(4, maxFret)
        }
    }
    val gap = if (isCompact) 12.dp else 18.dp

    Row(
        modifier = Modifier.fillMaxSize(),
        horizontalArrangement = Arrangement.spacedBy(gap)
    ) {
        GuitarCard(
            modifier = Modifier
                .weight(0.62f)
                .fillMaxHeight(),
            padding = if (isCompact) 6.dp else 10.dp,
            radius = 22.dp
        ) {
            Hand3DCoachComposable(
                poses = resolvedPoses,
                soundEngine = soundEngine,
                audioEngine = audioEngine,
                instrument = instrument,
                capoFret = capoFret,
                onCapoChange = onCapoChange,
                compact = isCompact,
                minimalOverlay = false,
                allChords = curriculum.chords,
                verifiedPoseIndices = verifiedChordIndices,
                externalPoseIndex = if (resolvedPoses.size > 1) clampedIndex else null,
                onMicVerified = {
                    verifiedChordIndices = verifiedChordIndices + clampedIndex
                    liveDiagnosis = null
                    onMicVerified()
                },
                onDiagnosisChanged = { diag -> liveDiagnosis = diag },
                onPoseIndexChanged = { idx ->
                    selectedPoseIndex = idx
                    liveDiagnosis = null
                },
                modifier = Modifier.fillMaxSize()
            )
        }

        GuitarCard(
            modifier = Modifier
                .weight(0.38f)
                .fillMaxHeight(),
            padding = if (isCompact) 10.dp else 16.dp,
            radius = 20.dp
        ) {
            val chordDisplayTitle = activeChordShape?.let {
                localized(Hand3DPoseEngine.chordDisplayName(it.name), curriculum.chordDisplayName(it.name))
            }
                ?: activePose?.title
                ?: title

            // Top row: Chord tabs (C / G / D) + inline chord full name (Đô trưởng) cleanly aligned
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                if (resolvedPoses.size > 1) {
                    Row(
                        modifier = Modifier
                            .weight(1f, fill = false)
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        resolvedPoses.forEachIndexed { idx, pose ->
                            val isSelected = idx == clampedIndex
                            val isChordVerified = idx in verifiedChordIndices
                            GuitarPillButton(
                                text = pose.chordName?.let(::localizedAnswerLabel) ?: "${idx + 1}",
                                isSelected = isSelected || isChordVerified,
                                activeTint = if (isChordVerified && !isSelected) {
                                    GuitarTheme.primary
                                } else {
                                    GuitarTheme.slateActive
                                },
                                sakuraIcon = if (isChordVerified) SakuraIconName.Check else null,
                                minHeight = if (isCompact) 38.dp else 44.dp,
                                contentPadding = PaddingValues(horizontal = 12.dp, vertical = 5.dp),
                                onClick = {
                                    if (idx != clampedIndex) {
                                        val oldFrets = activePose?.let { Hand3DPoseEngine.fretsForPose(it) } ?: emptyList()
                                        val newFrets = Hand3DPoseEngine.fretsForPose(pose)
                                        slideSeed += 1
                                        soundEngine.playChordWithSlide(
                                            fromFrets = Hand3DPoseEngine.transposedFrets(oldFrets, capoFret),
                                            toFrets = Hand3DPoseEngine.transposedFrets(newFrets, capoFret),
                                            stroke = "d",
                                            length = 1.4,
                                            instrument = instrument,
                                            seed = slideSeed
                                        )
                                        selectedPoseIndex = idx
                                    } else {
                                        val frets = Hand3DPoseEngine.transposedFrets(
                                            Hand3DPoseEngine.fretsForPose(pose),
                                            capoFret
                                        )
                                        soundEngine.playChord(
                                            frets = frets,
                                            stroke = "d",
                                            length = 1.4,
                                            instrument = instrument
                                        )
                                    }
                                }
                            )
                        }
                    }
                } else if (activeChordShape != null) {
                    Box(
                        modifier = Modifier
                            .background(GuitarTheme.slateActive, RoundedCornerShape(50))
                            .padding(horizontal = 11.dp, vertical = 4.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = localizedAnswerLabel(activeChordShape.name),
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color.White
                        )
                    }
                }

                Text(
                    text = chordDisplayTitle,
                    style = if (isCompact) {
                        MaterialTheme.typography.labelLarge
                    } else {
                        MaterialTheme.typography.titleSmall
                    },
                    color = if (resolvedPoses.size > 1) GuitarTheme.inkSecondary else GuitarTheme.ink,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )

                if (activeChordShape != null && capoFret > 0) {
                    Text(
                        text = "→ ${Hand3DPoseEngine.transposedChordName(activeChordShape.name, capoFret)}",
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold,
                        color = GuitarTheme.brownAmber,
                        modifier = Modifier
                            .background(Color(0xFFFFFBEB), RoundedCornerShape(50))
                            .border(1.dp, Color(0xFFFDE68A), RoundedCornerShape(50))
                            .padding(horizontal = 8.dp, vertical = 3.dp)
                    )
                }
            }

            Spacer(modifier = Modifier.height(if (isCompact) 8.dp else 12.dp))

            // Centered enlarged ChordDiagramComposable inside subtle #F8FAFC hairline frame
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f)
                    .clip(RoundedCornerShape(16.dp))
                    .background(GuitarTheme.surfaceSubtle)
                    .border(1.dp, GuitarTheme.border, RoundedCornerShape(16.dp))
                    .padding(horizontal = 10.dp, vertical = 6.dp),
                contentAlignment = Alignment.Center
            ) {
                if (activeChordShape != null) {
                    ChordDiagramComposable(
                        shape = activeChordShape,
                        size = if (isCompact) 136.dp else 212.dp,
                        problemString = liveDiagnosis?.problemString,
                        verifiedStrings = verifiedStringsForDiagram,
                        modifier = Modifier.clickable {
                            soundEngine.playChord(
                                chord = activeChordShape,
                                instrument = instrument,
                                capoFret = capoFret
                            )
                        }
                    )
                } else {
                    FretboardDiagramComposable(
                        frets = fretboardRange,
                        highlights = fretboardHighlights,
                        rowHeight = if (isCompact) 22.dp else 34.dp,
                        problemString = liveDiagnosis?.problemString,
                        heardWrongNote = heardWrongFretPair
                    )
                }
            }

            Spacer(modifier = Modifier.height(if (isCompact) 8.dp else 12.dp))

            val diag = liveDiagnosis
            if (diag != null) {
                Row(
                    modifier = Modifier
                        .align(Alignment.CenterHorizontally)
                        .background(GuitarTheme.pink.copy(alpha = 0.12f), RoundedCornerShape(50))
                        .border(1.dp, GuitarTheme.pink.copy(alpha = 0.45f), RoundedCornerShape(50))
                        .padding(horizontal = 10.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    SakuraIcon(
                        name = SakuraIconName.TargetFront,
                        tint = GuitarTheme.pink,
                        size = 13.dp
                    )
                    Text(
                        text = diag.badgeText,
                        style = MaterialTheme.typography.labelSmall,
                        color = GuitarTheme.coralRose,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
                Spacer(modifier = Modifier.height(8.dp))
            } else if (isMicVerified || clampedIndex in verifiedChordIndices) {
                Row(
                    modifier = Modifier
                        .align(Alignment.CenterHorizontally)
                        .background(GuitarTheme.mintSoft, RoundedCornerShape(50))
                        .border(1.dp, GuitarTheme.primary.copy(alpha = 0.25f), RoundedCornerShape(50))
                        .padding(horizontal = 10.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    SakuraIcon(
                        name = SakuraIconName.Check,
                        tint = GuitarTheme.mint,
                        size = 13.dp
                    )
                    Text(
                        text = localized("Chuẩn trên đàn thật", "Verify on your guitar"),
                        style = MaterialTheme.typography.labelSmall,
                        color = GuitarTheme.mint
                    )
                }
                Spacer(modifier = Modifier.height(8.dp))
            }

            GuitarTactileButton(
                text = localized("Tiếp tục →", "Continue →"),
                onClick = onContinue,
                modifier = Modifier.fillMaxWidth(),
                minHeight = if (isCompact) 44.dp else 52.dp,
                radius = 14.dp
            )
        }
    }
}

private fun buildPoseFretboardHighlights(
    pose: Hand3DPose?,
    capoFret: Int
): List<FretHighlightUi> {
    if (pose == null) return emptyList()
    val tuning = GuitarTuning.STANDARD
    val fretted = mutableListOf<FretHighlightUi>()
    val open = mutableListOf<FretHighlightUi>()

    for (idx in 0 until minOf(6, pose.stringStates.size)) {
        val stringNum = 6 - idx
        when (val state = pose.stringStates[idx]) {
            is StringPluckState.Fretted -> {
                fretted.add(
                    FretHighlightUi(
                        string = stringNum,
                        fret = state.fret,
                        label = "${state.finger}",
                        color = GuitarTheme.fingerColor(state.finger),
                        textColor = GuitarTheme.fingerForeground(state.finger)
                    )
                )
            }
            is StringPluckState.Open -> {
                val letter = midiNoteLetter(tuning.midiForString(stringNum) + capoFret)
                open.add(
                    FretHighlightUi(
                        string = stringNum,
                        fret = 0,
                        label = letter,
                        color = GuitarTheme.primary,
                        textColor = Color.White
                    )
                )
            }
            is StringPluckState.Muted -> Unit
        }
    }

    if (fretted.isNotEmpty()) return fretted
    if (open.isNotEmpty()) return open

    return (6 downTo 1).map { s ->
        FretHighlightUi(
            string = s,
            fret = 0,
            label = midiNoteLetter(tuning.midiForString(s) + capoFret),
            color = GuitarTheme.primary,
            textColor = Color.White
        )
    }
}

@Composable
private fun TheoryStepStage(
    card: TheoryCard,
    curriculum: Curriculum,
    soundEngine: PracticeSoundEngine,
    audioEngine: GuitarAudioEngine,
    instrument: GuitarInstrument,
    capoFret: Int,
    isCompact: Boolean,
    voiceTutor: VietnameseVoiceTutor,
    onCapoChange: (Int) -> Unit,
    onComplete: () -> Unit
) {
    var page by remember(card.id) { mutableIntStateOf(0) }
    var showHand3D by remember(card.id) { mutableStateOf(true) }
    val slide = card.slides.getOrNull(page) ?: return

    val hand3DChordNames = remember(card.id) {
        when (card.id) {
            "th-strings" -> listOf("Em", "Am")
            "th-frets" -> listOf("C", "G")
            "th-chord-diagram" -> listOf("Em", "C", "G")
            "th-barre" -> listOf("F·chặn", "Bm")
            "th-barre-power" -> listOf("F·chặn", "Bm", "F#m")
            "th-pima" -> listOf("Am", "Em", "C")
            else -> null
        }
    }

    LaunchedEffect(card.id, page) {
        voiceTutor.say(slide.caption, isMicListening = audioEngine.isListening.value)
    }

    Column(
        modifier = Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(if (isCompact) 6.dp else 10.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text(
                text = card.title,
                style = MaterialTheme.typography.titleMedium,
                color = GuitarTheme.ink
            )
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                if (card.slides.size > 1) {
                    Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                        for (idx in card.slides.indices) {
                            Box(
                                modifier = Modifier
                                    .width(if (idx == page) 20.dp else 8.dp)
                                    .height(8.dp)
                                    .background(
                                        if (idx == page) GuitarTheme.primary else GuitarTheme.lip,
                                        RoundedCornerShape(50)
                                    )
                            )
                        }
                    }
                }
                Text(
                    text = "${page + 1}/${card.slides.size}",
                    style = MaterialTheme.typography.labelMedium,
                    color = GuitarTheme.muted,
                    modifier = Modifier
                        .background(GuitarTheme.surface, RoundedCornerShape(50))
                        .border(1.2.dp, GuitarTheme.border, RoundedCornerShape(50))
                        .padding(horizontal = 10.dp, vertical = 4.dp)
                )
            }
        }

        Row(
            modifier = Modifier.weight(1f),
            horizontalArrangement = Arrangement.spacedBy(if (isCompact) 14.dp else 20.dp)
        ) {
            // Left visual card
            GuitarCard(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight(),
                padding = if (isCompact) 10.dp else 16.dp,
                radius = 22.dp
            ) {
                if (hand3DChordNames != null) {
                    SimpleSegmentedToggle(
                        options = listOf(localized("Tay 3D", "3D hand"), localized("Sơ đồ", "Diagram")),
                        icons = listOf(SakuraIconName.Hand3d, SakuraIconName.ChordGrid),
                        selectedIndex = if (showHand3D) 0 else 1,
                        onSelect = { showHand3D = (it == 0) }
                    )
                    Spacer(modifier = Modifier.height(8.dp))
                    if (showHand3D) {
                        val poses = remember(hand3DChordNames, curriculum) {
                            hand3DChordNames.mapNotNull { name ->
                                curriculum.chord(name)?.let { Hand3DPoseEngine.poseForChord(it) }
                            }
                        }
                        Hand3DCoachComposable(
                            poses = poses,
                            soundEngine = soundEngine,
                            audioEngine = null,
                            instrument = instrument,
                            capoFret = capoFret,
                            onCapoChange = onCapoChange,
                            compact = true,
                            modifier = Modifier.fillMaxSize()
                        )
                    } else {
                        Box(
                            modifier = Modifier.fillMaxSize(),
                            contentAlignment = Alignment.Center
                        ) {
                            TheoryDiagramVisual(
                                visualKey = slide.visual,
                                chords = curriculum.chords,
                                isCompact = isCompact
                            )
                        }
                    }
                } else {
                    Box(
                        modifier = Modifier.fillMaxSize(),
                        contentAlignment = Alignment.Center
                    ) {
                        TheoryDiagramVisual(
                            visualKey = slide.visual,
                            chords = curriculum.chords,
                            isCompact = isCompact
                        )
                    }
                }
            }

            // Right caption & CTA card
            GuitarCard(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight(),
                padding = if (isCompact) 12.dp else 20.dp,
                radius = 22.dp
            ) {
                LessonArtComposable(
                    spec = LessonArtwork.coverSpecForTheory(card),
                    height = if (isCompact) 86.dp else 148.dp,
                    cornerRadius = 15.dp,
                    tint = GuitarTheme.lavender
                )

                Spacer(modifier = Modifier.weight(1f))

                Text(
                    text = slide.caption,
                    style = if (isCompact) {
                        MaterialTheme.typography.titleSmall
                    } else {
                        MaterialTheme.typography.headlineSmall
                    },
                    color = GuitarTheme.ink
                )

                Spacer(modifier = Modifier.weight(1f))

                val isLast = page + 1 >= card.slides.size
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    if (page > 0) {
                        GuitarTactileButton(
                            text = localized("← Slide trước", "← Previous slide"),
                            isPrimary = false,
                            onClick = { page -= 1 },
                            modifier = Modifier.weight(0.42f),
                            minHeight = if (isCompact) 44.dp else 54.dp,
                            radius = 16.dp
                        )
                    }
                    GuitarTactileButton(
                        text = if (isLast) localized("Hiểu rồi", "Got it") else localized("Tiếp theo →", "Next →"),
                        trailingSakuraIcon = if (isLast) SakuraIconName.Check else null,
                        onClick = {
                            if (!isLast) {
                                page += 1
                            } else {
                                onComplete()
                            }
                        },
                        modifier = Modifier.weight(1f),
                        minHeight = if (isCompact) 44.dp else 52.dp,
                        radius = 14.dp
                    )
                }
            }
        }
    }
}

@Composable
private fun TheoryDiagramVisual(
    visualKey: String,
    chords: List<ChordShape>,
    isCompact: Boolean
) {
    when (visualKey) {
        "handPosition" -> FretboardDiagramComposable(
            frets = 0..4,
            rowHeight = if (isCompact) 24.dp else 34.dp,
            highlights = listOf(
                FretHighlightUi(1, 1, "1", GuitarTheme.fingerColor(1), GuitarTheme.fingerForeground(1)),
                FretHighlightUi(1, 2, "2", GuitarTheme.fingerColor(2), GuitarTheme.fingerForeground(2)),
                FretHighlightUi(1, 3, "3", GuitarTheme.fingerColor(3), GuitarTheme.fingerForeground(3)),
                FretHighlightUi(1, 4, "4", GuitarTheme.fingerColor(4), GuitarTheme.fingerForeground(4))
            )
        )
        "fretNumbers" -> FretboardDiagramComposable(
            frets = 0..5,
            rowHeight = if (isCompact) 24.dp else 34.dp,
            highlights = listOf(
                FretHighlightUi(2, 0, "B", GuitarTheme.raised, GuitarTheme.ink),
                FretHighlightUi(2, 1, "C", GuitarTheme.primary, Color.White),
                FretHighlightUi(2, 3, "D", GuitarTheme.primary, Color.White),
                FretHighlightUi(2, 5, "E", GuitarTheme.pink, Color.White)
            )
        )
        "chordDiagramAnatomy", "barre" -> {
            val targetName = if (visualKey == "barre") "F·chặn" else "Am"
            val shape = chords.firstOrNull { it.name == targetName } ?: chords.firstOrNull()
            if (shape != null) {
                ChordDiagramComposable(shape = shape, size = if (isCompact) 118.dp else 168.dp)
            }
        }
        "strumArrows" -> {
            Row(horizontalArrangement = Arrangement.spacedBy(24.dp)) {
                Column(
                    modifier = Modifier
                        .background(GuitarTheme.mintSoft, RoundedCornerShape(18.dp))
                        .padding(18.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Icon(
                        imageVector = Icons.Rounded.ArrowDownward,
                        contentDescription = null,
                        tint = GuitarTheme.mint,
                        modifier = Modifier.size(40.dp)
                    )
                    Text(localized("Quạt xuống", "Downstroke"), style = MaterialTheme.typography.labelMedium, color = GuitarTheme.mint)
                }
                Column(
                    modifier = Modifier
                        .background(GuitarTheme.pink.copy(alpha = 0.14f), RoundedCornerShape(18.dp))
                        .padding(18.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Icon(
                        imageVector = Icons.Rounded.ArrowUpward,
                        contentDescription = null,
                        tint = GuitarTheme.pink,
                        modifier = Modifier.size(40.dp)
                    )
                    Text(localized("Quạt lên", "Upstroke"), style = MaterialTheme.typography.labelMedium, color = GuitarTheme.pink)
                }
            }
        }
        "tabAnatomy", "tabToFretboard" -> SingleTabSnippetComposable(
            events = listOf(listOf(6 to 0), listOf(3 to 2), listOf(2 to 1), listOf(1 to 0))
        )
        "rhythmValues", "beatCount" -> RhythmValuesRowComposable(
            values = listOf("whole", "half", "quarter", "eighthPair")
        )
        "staffAnatomy", "staffToTab" -> SingleStaffNoteComposable(writtenMidi = 67)
        "pentatonicBox" -> FretboardDiagramComposable(
            frets = 4..8,
            rowHeight = if (isCompact) 24.dp else 34.dp,
            highlights = listOf(
                FretHighlightUi(6, 5, "A", GuitarTheme.starGold, GuitarTheme.ink),
                FretHighlightUi(6, 8, "C", GuitarTheme.primary, Color.White),
                FretHighlightUi(5, 5, "D", GuitarTheme.primary, Color.White),
                FretHighlightUi(5, 7, "E", GuitarTheme.primary, Color.White),
                FretHighlightUi(4, 5, "G", GuitarTheme.primary, Color.White),
                FretHighlightUi(4, 7, "A", GuitarTheme.starGold, GuitarTheme.ink),
                FretHighlightUi(3, 5, "C", GuitarTheme.primary, Color.White),
                FretHighlightUi(3, 7, "D", GuitarTheme.primary, Color.White),
                FretHighlightUi(2, 5, "E", GuitarTheme.primary, Color.White),
                FretHighlightUi(2, 8, "G", GuitarTheme.primary, Color.White),
                FretHighlightUi(1, 5, "A", GuitarTheme.starGold, GuitarTheme.ink),
                FretHighlightUi(1, 8, "C", GuitarTheme.primary, Color.White)
            )
        )
        "fingerArchTunnel" -> FingerArchTunnelVisual(isCompact = isCompact)
        "thumbNeckPivot" -> ThumbNeckPivotVisual(isCompact = isCompact)
        "wristStrumArc" -> WristStrumArcVisual(isCompact = isCompact)
        else -> {
            val standardMidis = listOf(64, 59, 55, 50, 45, 40)
            Column(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                for (s in 6 downTo 1) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(24.dp)
                                .background(GuitarTheme.mint, CircleShape),
                            contentAlignment = Alignment.Center
                        ) {
                            Text("$s", fontSize = 11.sp, fontWeight = FontWeight.Bold, color = Color.White)
                        }
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .height((0.8f + s * 0.45f).dp)
                                .background(if (s >= 4) GuitarTheme.bronzeString else GuitarTheme.muted)
                        )
                        Text(
                            text = midiNoteLetter(standardMidis[s - 1]),
                            style = MaterialTheme.typography.titleSmall,
                            color = GuitarTheme.ink
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun FingerArchTunnelVisual(isCompact: Boolean) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(if (isCompact) 10.dp else 14.dp)
    ) {
        ArchTunnelComparisonPanel(
            isCorrect = true,
            isCompact = isCompact,
            modifier = Modifier.weight(1f)
        )
        ArchTunnelComparisonPanel(
            isCorrect = false,
            isCompact = isCompact,
            modifier = Modifier.weight(1f)
        )
    }
}

@Composable
private fun ArchTunnelComparisonPanel(
    isCorrect: Boolean,
    isCompact: Boolean,
    modifier: Modifier = Modifier
) {
    val accent = if (isCorrect) GuitarTheme.primary else GuitarTheme.pink
    val softFill = if (isCorrect) GuitarTheme.mintSoft else GuitarTheme.pink.copy(alpha = 0.12f)

    Column(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(GuitarTheme.surfaceSubtle)
            .border(1.2.dp, accent.copy(alpha = 0.34f), RoundedCornerShape(16.dp))
            .padding(if (isCompact) 8.dp else 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(if (isCompact) 6.dp else 10.dp)
    ) {
        Row(
            modifier = Modifier
                .background(softFill, RoundedCornerShape(50))
                .padding(horizontal = 10.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp)
        ) {
            SakuraIcon(
                name = if (isCorrect) SakuraIconName.Check else SakuraIconName.Close,
                size = 12.dp,
                tint = accent
            )
            Text(
                text = if (isCorrect) localized("Vòm chữ C · Thoáng", "C-shaped fingers · Clear") else localized("Ngón bẹt · Tịt D1", "Flat finger · String 1 muted"),
                fontSize = if (isCompact) 10.5.sp else 12.sp,
                fontWeight = FontWeight.Bold,
                color = accent,
                maxLines = 1
            )
        }

        val rosewoodBrush = remember {
            Brush.verticalGradient(listOf(GuitarTheme.rosewood, GuitarTheme.rosewoodDeep))
        }
        val fingerSkin = Color(0xFFD99B78)
        val fingerOneTint = GuitarTheme.fingerColor(1)
        val labelPaint = remember {
            NativePaint(NativePaint.ANTI_ALIAS_FLAG).apply {
                textAlign = NativePaint.Align.CENTER
                typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
            }
        }

        Canvas(
            modifier = Modifier
                .fillMaxWidth()
                .height(if (isCompact) 114.dp else 148.dp)
        ) {
            val w = size.width
            val h = size.height
            val boardY = h * 0.74f
            val boardH = maxOf(16.dp.toPx(), h * 0.17f)
            val boardLeft = w * 0.08f
            val boardWidth = w * 0.84f

            drawRoundRect(
                brush = rosewoodBrush,
                topLeft = Offset(boardLeft, boardY),
                size = Size(boardWidth, boardH),
                cornerRadius = CornerRadius(6.dp.toPx(), 6.dp.toPx())
            )
            drawRoundRect(
                color = GuitarTheme.mapleEdge,
                topLeft = Offset(boardLeft, boardY),
                size = Size(boardWidth, boardH),
                cornerRadius = CornerRadius(6.dp.toPx(), 6.dp.toPx()),
                style = Stroke(width = 1.4.dp.toPx())
            )

            val s3X = w * 0.24f
            val s2X = w * 0.50f
            val s1X = w * 0.76f
            val stringY = boardY - 3.dp.toPx()

            if (isCorrect) {
                // Dashed emerald tunnel clearance arc over D1
                val tunnelR = (s1X - s2X) * 0.62f
                val tunnelCenter = Offset((s2X + s1X) * 0.5f + 4.dp.toPx(), stringY)
                drawArc(
                    color = GuitarTheme.primary.copy(alpha = 0.48f),
                    startAngle = 185f,
                    sweepAngle = 170f,
                    useCenter = false,
                    topLeft = Offset(tunnelCenter.x - tunnelR, tunnelCenter.y - tunnelR),
                    size = Size(tunnelR * 2f, tunnelR * 2f),
                    style = Stroke(
                        width = 2.dp.toPx(),
                        pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 7f), 0f)
                    )
                )

                // Arched C-curve finger pressing D2 cleanly at ~85 deg
                val fingerPath = Path().apply {
                    moveTo(w * 0.88f, h * 0.22f)
                    cubicTo(
                        w * 0.72f, h * 0.06f,
                        s2X + 2.dp.toPx(), h * 0.18f,
                        s2X, stringY - 2.dp.toPx()
                    )
                }
                drawPath(
                    path = fingerPath,
                    color = fingerSkin,
                    style = Stroke(
                        width = (if (isCompact) 12.dp else 15.dp).toPx(),
                        cap = StrokeCap.Round,
                        join = StrokeJoin.Round
                    )
                )
            } else {
                // Collapsed flat finger belly muting D1
                val fingerPath = Path().apply {
                    moveTo(w * 0.90f, h * 0.54f)
                    cubicTo(
                        w * 0.78f, h * 0.64f,
                        s2X + 18.dp.toPx(), stringY - 1.dp.toPx(),
                        s2X, stringY - 1.dp.toPx()
                    )
                }
                drawPath(
                    path = fingerPath,
                    color = fingerSkin,
                    style = Stroke(
                        width = (if (isCompact) 12.dp else 15.dp).toPx(),
                        cap = StrokeCap.Round,
                        join = StrokeJoin.Round
                    )
                )

                val haloR = 11.dp.toPx()
                drawCircle(
                    color = GuitarTheme.pink.copy(alpha = 0.22f),
                    radius = haloR,
                    center = Offset(s1X, stringY)
                )
                drawCircle(
                    color = GuitarTheme.pink,
                    radius = haloR,
                    center = Offset(s1X, stringY),
                    style = Stroke(width = 1.6.dp.toPx())
                )
            }

            labelPaint.textSize = 10.sp.toPx()
            labelPaint.color = Color.White.copy(alpha = 0.94f).toArgb()
            val specs = listOf(
                Triple(s3X, "D3", GuitarTheme.bronzeString),
                Triple(s2X, "D2", fingerOneTint),
                Triple(s1X, "D1", if (isCorrect) GuitarTheme.primary else GuitarTheme.pink)
            )
            for ((sx, label, dotCol) in specs) {
                val r = (if (sx == s2X) 5.5.dp else 4.8.dp).toPx()
                drawCircle(color = dotCol, radius = r, center = Offset(sx, stringY))
                drawCircle(
                    color = Color.White,
                    radius = r,
                    center = Offset(sx, stringY),
                    style = Stroke(width = 1.2.dp.toPx())
                )

                if (sx == s1X && isCorrect) {
                    for (waveDp in listOf(9.dp, 13.dp)) {
                        val wr = waveDp.toPx()
                        drawArc(
                            color = GuitarTheme.primary.copy(alpha = 0.68f),
                            startAngle = 215f,
                            sweepAngle = 110f,
                            useCenter = false,
                            topLeft = Offset(sx - wr, stringY - 1.dp.toPx() - wr),
                            size = Size(wr * 2f, wr * 2f),
                            style = Stroke(width = 1.4.dp.toPx(), cap = StrokeCap.Round)
                        )
                    }
                }

                drawContext.canvas.nativeCanvas.drawText(
                    label,
                    sx,
                    boardY + boardH * 0.66f,
                    labelPaint
                )
            }
        }
    }
}

@Composable
private fun ThumbNeckPivotVisual(isCompact: Boolean) {
    Column(
        modifier = Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(if (isCompact) 8.dp else 12.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(if (isCompact) 10.dp else 14.dp)
        ) {
            ThumbNeckPanel(
                title = localized("Hợp âm mở · Giữa cần", "Open chord · Mid-neck"),
                isBarre = false,
                isCompact = isCompact,
                modifier = Modifier.weight(1f)
            )
            ThumbNeckPanel(
                title = localized("Hợp âm chặn · Hạ thấp", "Barre chord · Lower position"),
                isBarre = true,
                isCompact = isCompact,
                modifier = Modifier.weight(1f)
            )
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TechniqueMicroBadge(text = localized("Điểm tựa đối lực", "Thumb support"), color = GuitarTheme.primary)
            TechniqueMicroBadge(text = localized("Không gồng lòng bàn tay", "Relax the palm"), color = GuitarTheme.teal)
        }
    }
}

@Composable
private fun ThumbNeckPanel(
    title: String,
    isBarre: Boolean,
    isCompact: Boolean,
    modifier: Modifier = Modifier
) {
    val accent = if (isBarre) GuitarTheme.teal else GuitarTheme.primary
    val neckBrush = remember {
        Brush.verticalGradient(
            listOf(GuitarTheme.mapleEdge, Color(0xFFB98B56), GuitarTheme.mapleEdge)
        )
    }
    val thumbTextPaint = remember {
        NativePaint(NativePaint.ANTI_ALIAS_FLAG).apply {
            textAlign = NativePaint.Align.CENTER
            typeface = Typeface.create(Typeface.SANS_SERIF, Typeface.BOLD)
            color = android.graphics.Color.WHITE
        }
    }

    Column(
        modifier = modifier
            .clip(RoundedCornerShape(16.dp))
            .background(GuitarTheme.surfaceSubtle)
            .border(1.dp, GuitarTheme.border, RoundedCornerShape(16.dp))
            .padding(if (isCompact) 8.dp else 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(if (isCompact) 6.dp else 8.dp)
    ) {
        Text(
            text = title,
            fontSize = if (isCompact) 10.5.sp else 12.sp,
            fontWeight = FontWeight.Bold,
            color = accent,
            maxLines = 1,
            modifier = Modifier
                .background(accent.copy(alpha = 0.12f), RoundedCornerShape(50))
                .padding(horizontal = 10.dp, vertical = 4.dp)
        )

        Canvas(
            modifier = Modifier
                .fillMaxWidth()
                .height(if (isCompact) 96.dp else 124.dp)
        ) {
            val w = size.width
            val h = size.height
            val neckLeft = w * 0.08f
            val neckTop = h * 0.24f
            val neckW = w * 0.84f
            val neckH = h * 0.50f
            val neckMidY = neckTop + neckH * 0.5f

            drawRoundRect(
                brush = neckBrush,
                topLeft = Offset(neckLeft, neckTop),
                size = Size(neckW, neckH),
                cornerRadius = CornerRadius(12.dp.toPx(), 12.dp.toPx())
            )
            drawRoundRect(
                color = GuitarTheme.rosewood.copy(alpha = 0.55f),
                topLeft = Offset(neckLeft, neckTop),
                size = Size(neckW, neckH),
                cornerRadius = CornerRadius(12.dp.toPx(), 12.dp.toPx()),
                style = Stroke(width = 1.4.dp.toPx())
            )

            // Dashed midline guide
            drawLine(
                color = Color.White.copy(alpha = 0.58f),
                start = Offset(neckLeft + 6.dp.toPx(), neckMidY),
                end = Offset(neckLeft + neckW - 6.dp.toPx(), neckMidY),
                strokeWidth = 1.2.dp.toPx(),
                pathEffect = PathEffect.dashPathEffect(floatArrayOf(10f, 7f), 0f)
            )

            for (step in 1..3) {
                val fx = neckLeft + neckW * (step.toFloat() / 3.6f)
                drawLine(
                    color = GuitarTheme.rosewood.copy(alpha = 0.22f),
                    start = Offset(fx, neckTop + 3.dp.toPx()),
                    end = Offset(fx, neckTop + neckH - 3.dp.toPx()),
                    strokeWidth = 1.dp.toPx()
                )
            }

            val padX = neckLeft + neckW * (if (isBarre) 0.34f else 0.50f)
            val padY = if (isBarre) neckMidY + neckH * 0.16f else neckMidY

            drawLine(
                color = Color(0xFFD99B78),
                start = Offset(padX, h * 0.94f),
                end = Offset(padX, padY + 4.dp.toPx()),
                strokeWidth = (if (isCompact) 15.dp else 18.dp).toPx(),
                cap = StrokeCap.Round
            )

            val padRadius = 12.dp.toPx()
            drawCircle(color = accent, radius = padRadius, center = Offset(padX, padY))
            drawCircle(
                color = Color.White,
                radius = padRadius,
                center = Offset(padX, padY),
                style = Stroke(width = 2.dp.toPx())
            )
            thumbTextPaint.textSize = 11.sp.toPx()
            drawContext.canvas.nativeCanvas.drawText(
                "T",
                padX,
                padY + 4.dp.toPx(),
                thumbTextPaint
            )
        }
    }
}

@Composable
private fun WristStrumArcVisual(isCompact: Boolean) {
    val stringLabelPaint = remember {
        NativePaint(NativePaint.ANTI_ALIAS_FLAG).apply {
            textAlign = NativePaint.Align.CENTER
            typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
        }
    }

    Column(
        modifier = Modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(if (isCompact) 8.dp else 12.dp)
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(GuitarTheme.surfaceSubtle)
                .border(1.dp, GuitarTheme.border, RoundedCornerShape(16.dp))
                .padding(horizontal = 6.dp)
        ) {
            Canvas(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(if (isCompact) 122.dp else 156.dp)
            ) {
                val w = size.width
                val h = size.height
                val leftX = w * 0.16f
                val rightX = w * 0.90f
                val topY = h * 0.16f
                val rowGap = (h * 0.68f) / 5.0f

                val holeR = minOf(w, h) * 0.34f
                val holeCenter = Offset(w * 0.54f, h * 0.50f)
                drawCircle(
                    color = GuitarTheme.rosewoodDeep.copy(alpha = 0.10f),
                    radius = holeR,
                    center = holeCenter
                )
                drawCircle(
                    color = GuitarTheme.mapleEdge.copy(alpha = 0.58f),
                    radius = holeR + 4.dp.toPx(),
                    center = holeCenter,
                    style = Stroke(width = 2.dp.toPx())
                )

                stringLabelPaint.textSize = 10.5.sp.toPx()
                for (idx in 0 until 6) {
                    val stringNum = 6 - idx
                    val y = topY + idx * rowGap
                    val isMutedBass = stringNum == 6
                    drawLine(
                        color = if (isMutedBass) {
                            GuitarTheme.pink.copy(alpha = 0.58f)
                        } else {
                            GuitarTheme.ink.copy(alpha = 0.32f)
                        },
                        start = Offset(leftX, y),
                        end = Offset(rightX, y),
                        strokeWidth = if (isMutedBass) {
                            2.2.dp.toPx()
                        } else {
                            (0.9f + (6 - idx) * 0.25f).dp.toPx()
                        },
                        pathEffect = if (isMutedBass) {
                            PathEffect.dashPathEffect(floatArrayOf(12f, 9f), 0f)
                        } else {
                            null
                        }
                    )

                    stringLabelPaint.color = (if (isMutedBass) GuitarTheme.pink else GuitarTheme.inkSecondary).toArgb()
                    drawContext.canvas.nativeCanvas.drawText(
                        if (isMutedBass) localized("D6 ×", "S6 ×") else localized("D$stringNum", "S$stringNum"),
                        leftX * 0.52f,
                        y + 3.5.dp.toPx(),
                        stringLabelPaint
                    )
                }

                val pivot = Offset(w * 0.28f, topY + rowGap * 1.1f)
                val arcStartY = topY + rowGap * 0.92f
                val arcEndY = topY + rowGap * 5.15f

                // Curved emerald downstroke arc D5 -> D1
                val downArc = Path().apply {
                    moveTo(w * 0.48f, arcStartY)
                    quadraticTo(w * 0.58f, (arcStartY + arcEndY) * 0.5f, w * 0.48f, arcEndY)
                }
                drawPath(
                    path = downArc,
                    color = GuitarTheme.primary,
                    style = Stroke(width = 3.5.dp.toPx(), cap = StrokeCap.Round)
                )
                val downHead = Path().apply {
                    moveTo(w * 0.48f - 6.dp.toPx(), arcEndY - 7.dp.toPx())
                    lineTo(w * 0.48f, arcEndY + 2.dp.toPx())
                    lineTo(w * 0.48f + 7.dp.toPx(), arcEndY - 6.dp.toPx())
                }
                drawPath(
                    path = downHead,
                    color = GuitarTheme.primary,
                    style = Stroke(width = 3.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
                )

                // Dashed teal upstroke arc D1 -> D5
                val upTipY = arcStartY + rowGap * 0.9f
                val upArc = Path().apply {
                    moveTo(w * 0.68f, arcEndY)
                    quadraticTo(w * 0.76f, (arcStartY + arcEndY) * 0.54f, w * 0.68f, upTipY)
                }
                drawPath(
                    path = upArc,
                    color = GuitarTheme.teal,
                    style = Stroke(
                        width = 3.dp.toPx(),
                        cap = StrokeCap.Round,
                        pathEffect = PathEffect.dashPathEffect(floatArrayOf(13f, 9f), 0f)
                    )
                )
                val upHead = Path().apply {
                    moveTo(w * 0.68f - 6.dp.toPx(), upTipY + 7.dp.toPx())
                    lineTo(w * 0.68f, upTipY - 2.dp.toPx())
                    lineTo(w * 0.68f + 6.dp.toPx(), upTipY + 7.dp.toPx())
                }
                drawPath(
                    path = upHead,
                    color = GuitarTheme.teal,
                    style = Stroke(width = 2.8.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
                )

                drawCircle(color = GuitarTheme.ink, radius = 6.dp.toPx(), center = pivot)
                drawCircle(
                    color = Color.White,
                    radius = 6.dp.toPx(),
                    center = pivot,
                    style = Stroke(width = 2.dp.toPx())
                )
            }
        }

        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            TechniqueMicroBadge(text = localized("Quạt từ D5 → D1", "Strum from string 5 to 1"), color = GuitarTheme.primary)
            TechniqueMicroBadge(text = localized("Né D6 (×)", "Avoid string 6 (×)"), color = GuitarTheme.pink)
            TechniqueMicroBadge(text = localized("Cổ tay mềm ↓ ↑", "Relax the wrist ↓ ↑"), color = GuitarTheme.teal)
        }
    }
}

@Composable
private fun TechniqueMicroBadge(text: String, color: Color) {
    Text(
        text = text,
        style = MaterialTheme.typography.labelSmall,
        color = color,
        fontWeight = FontWeight.Bold,
        modifier = Modifier
            .background(color.copy(alpha = 0.14f), RoundedCornerShape(50))
            .padding(horizontal = 10.dp, vertical = 5.dp)
    )
}

@Composable
private fun PracticeStepStage(
    lesson: GuitarLesson,
    curriculum: Curriculum,
    soundEngine: PracticeSoundEngine,
    audioEngine: GuitarAudioEngine,
    instrument: GuitarInstrument,
    capoFret: Int,
    visualTab: Int,
    isGuidedPhraseMode: Boolean,
    isPreviewPlaying: Boolean,
    isCompact: Boolean,
    onCapoChange: (Int) -> Unit,
    onSelectVisualTab: (Int) -> Unit,
    onSelectGuidedMode: (Boolean) -> Unit,
    onTogglePreview: () -> Unit,
    onLaunchPlayAlong: () -> Unit,
    onSelfComplete: () -> Unit
) {
    val chords = remember(lesson.id, curriculum) { orderedChordsForLesson(lesson, curriculum) }
    val poses = remember(lesson.id, curriculum) {
        if (chords.isNotEmpty()) {
            chords.map { Hand3DPoseEngine.poseForChord(it) }
        } else {
            listOf(Hand3DPoseEngine.poseForLesson(lesson, curriculum))
        }
    }
    val meterTop = lesson.meter.getOrElse(0) { 4 }.coerceAtLeast(1)
    val meterBottom = lesson.meter.getOrElse(1) { 4 }.coerceAtLeast(1)
    val ticksPerBar = (lesson.ticksPerBeat * meterTop * 4) / meterBottom
    val maxEndTick = lesson.events.maxOfOrNull { it.startTick + it.durationTick } ?: ticksPerBar
    val barCount = ((maxEndTick + ticksPerBar - 1) / ticksPerBar.coerceAtLeast(1)).coerceAtLeast(1)

    Row(
        modifier = Modifier.fillMaxSize(),
        horizontalArrangement = Arrangement.spacedBy(if (isCompact) 12.dp else 18.dp)
    ) {
        GuitarCard(
            modifier = Modifier
                .weight(0.60f)
                .fillMaxHeight(),
            padding = if (isCompact) 10.dp else 14.dp,
            radius = 22.dp
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                SimpleSegmentedToggle(
                    options = listOf(localized("Tay 3D", "3D hand"), if (chords.isEmpty()) localized("Bản Tab", "TAB") else localized("Hợp âm gỗ", "Chord diagram")),
                    icons = listOf(
                        SakuraIconName.Hand3d,
                        if (chords.isEmpty()) SakuraIconName.TabStaff else SakuraIconName.ChordGrid
                    ),
                    selectedIndex = visualTab,
                    onSelect = onSelectVisualTab
                )
                Spacer(modifier = Modifier.weight(1f))
                Text(
                    text = localized("$barCount ô · ${lesson.tempo} BPM", "$barCount bars · ${lesson.tempo} BPM"),
                    style = MaterialTheme.typography.labelSmall,
                    color = GuitarTheme.muted
                )
            }

            Spacer(modifier = Modifier.height(8.dp))

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
                contentAlignment = Alignment.Center
            ) {
                if (visualTab == 0) {
                    Hand3DCoachComposable(
                        poses = poses,
                        soundEngine = soundEngine,
                        audioEngine = audioEngine,
                        instrument = instrument,
                        capoFret = capoFret,
                        onCapoChange = onCapoChange,
                        compact = isCompact,
                        allChords = curriculum.chords,
                        modifier = Modifier.fillMaxSize()
                    )
                } else if (chords.isNotEmpty()) {
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        chords.take(4).forEach { shape ->
                            Column(
                                modifier = Modifier
                                    .background(GuitarTheme.background, RoundedCornerShape(14.dp))
                                    .padding(8.dp),
                                horizontalAlignment = Alignment.CenterHorizontally
                            ) {
                                ChordDiagramComposable(
                                    shape = shape,
                                    size = if (isCompact) 84.dp else 116.dp
                                )
                                Text(
                                    text = shape.name,
                                    style = MaterialTheme.typography.titleSmall,
                                    color = GuitarTheme.ink
                                )
                            }
                        }
                    }
                } else {
                    TabAndStaffPreviewComposable(
                        lesson = lesson,
                        barIndex = 0,
                        showStaff = false
                    )
                }
            }
        }

        GuitarCard(
            modifier = Modifier
                .weight(0.40f)
                .fillMaxHeight(),
            padding = if (isCompact) 12.dp else 18.dp,
            radius = 22.dp
        ) {
            LessonArtComposable(
                spec = LessonArtwork.coverSpecForLesson(lesson),
                height = if (isCompact) 68.dp else 122.dp,
                cornerRadius = 14.dp,
                tint = GuitarTheme.trackColor(lesson.track)
            )

            Spacer(modifier = Modifier.height(if (isCompact) 6.dp else 10.dp))

            Text(
                text = lesson.title,
                style = if (isCompact) {
                    MaterialTheme.typography.titleSmall
                } else {
                    MaterialTheme.typography.titleMedium
                },
                color = GuitarTheme.ink,
                maxLines = 2
            )

            if (lesson.coaching.isNotBlank()) {
                Spacer(modifier = Modifier.height(4.dp))
                Text(
                    text = lesson.coaching,
                    style = MaterialTheme.typography.bodySmall,
                    color = GuitarTheme.muted,
                    maxLines = if (isCompact) 2 else 3
                )
            }

            val eraNote = lesson.credit?.eraNote
            if (!eraNote.isNullOrBlank()) {
                Spacer(modifier = Modifier.height(4.dp))
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    SakuraIcon(
                        name = SakuraIconName.TabStaff,
                        size = 12.dp,
                        tint = GuitarTheme.inkSecondary
                    )
                    Text(
                        text = eraNote,
                        style = MaterialTheme.typography.labelSmall,
                        color = GuitarTheme.inkSecondary,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }

            Spacer(modifier = Modifier.weight(1f))

            if (barCount > 2) {
                SimpleSegmentedToggle(
                    options = listOf(localized("Từng câu 2 ô", "Two-bar phrases"), localized("Cả bài", "Full lesson")),
                    icons = listOf(SakuraIconName.TargetFront, SakuraIconName.Songs),
                    selectedIndex = if (isGuidedPhraseMode) 0 else 1,
                    onSelect = { idx -> onSelectGuidedMode(idx == 0) }
                )
                Spacer(modifier = Modifier.height(8.dp))
            }

            GuitarTactileButton(
                text = if (barCount > 2 && isGuidedPhraseMode) {
                    localized("TẬP TỪNG CÂU 3D", "PRACTICE PHRASES")
                } else {
                    localized("VÀO CHƠI ĐÀN 3D", "START PRACTICE")
                },
                sakuraIcon = SakuraIconName.Play,
                onClick = onLaunchPlayAlong,
                modifier = Modifier.fillMaxWidth(),
                minHeight = if (isCompact) 44.dp else 52.dp,
                radius = 14.dp
            )

            Spacer(modifier = Modifier.height(8.dp))

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                GuitarTactileButton(
                    text = if (isPreviewPlaying) localized("Dừng", "Stop") else localized("Nghe mẫu", "Play reference"),
                    sakuraIcon = if (isPreviewPlaying) SakuraIconName.Pause else SakuraIconName.Speaker,
                    isPrimary = false,
                    onClick = onTogglePreview,
                    modifier = Modifier.weight(1f),
                    minHeight = 44.dp,
                    radius = 14.dp
                )
                GuitarTactileButton(
                    text = localized("Tự đánh dấu", "Mark as practiced"),
                    sakuraIcon = SakuraIconName.Check,
                    isPrimary = false,
                    onClick = onSelfComplete,
                    modifier = Modifier.weight(1f),
                    minHeight = 44.dp,
                    radius = 14.dp
                )
            }
        }
    }
}

@Composable
fun EmbeddedQuizStageComposable(
    badgeTitle: String,
    questions: List<QuizQuestion>,
    maxFret: Int,
    isCompact: Boolean,
    badgeIcon: SakuraIconName = SakuraIconName.Quiz,
    voiceTutor: VietnameseVoiceTutor? = null,
    canInteract: Boolean = true,
    onOpenPaywall: () -> Unit = {},
    onMistake: () -> Boolean,
    onFinishWithAccuracy: (Double) -> Unit
) {
    var index by remember(questions) { mutableIntStateOf(0) }
    var correctCount by remember(questions) { mutableIntStateOf(0) }
    var selectedOption by remember(questions) { mutableStateOf<Int?>(null) }
    var tappedFretPos by remember(questions) { mutableStateOf<Pair<Int, Int>?>(null) }
    var pendingOutcome by remember(questions) { mutableStateOf<Pair<Boolean, Boolean>?>(null) }
    var blockedByHearts by remember(questions) { mutableStateOf(!canInteract) }
    var lostLastHeartOnCurrentAttempt by remember(questions) { mutableStateOf(false) }
    var penalizedQuestionIndices by remember(questions) { mutableStateOf(emptySet<Int>()) }

    LaunchedEffect(canInteract) {
        if (canInteract) {
            blockedByHearts = false
            lostLastHeartOnCurrentAttempt = false
        } else if (pendingOutcome == null) {
            blockedByHearts = true
        }
    }

    val question = questions.getOrNull(index)
    if (question == null) {
        LaunchedEffect(questions) {
            onFinishWithAccuracy(DEFAULT_FALLBACK_ACCURACY)
        }
        return
    }

    LaunchedEffect(index, pendingOutcome) {
        val outcome = pendingOutcome ?: return@LaunchedEffect
        val (_, canAdvance) = outcome
        delay(680)
        pendingOutcome = null
        if (!canAdvance) {
            selectedOption = null
            tappedFretPos = null
            blockedByHearts = true
            return@LaunchedEffect
        }
        if (index + 1 < questions.size) {
            selectedOption = null
            tappedFretPos = null
            lostLastHeartOnCurrentAttempt = false
            index += 1
        } else {
            val ratio = correctCount.toDouble() / questions.size.coerceAtLeast(1).toDouble()
            onFinishWithAccuracy(ratio)
        }
    }

    fun submitOutcome(isCorrect: Boolean) {
        if (pendingOutcome != null) return
        if (blockedByHearts || !canInteract) {
            blockedByHearts = true
            onOpenPaywall()
            return
        }
        val canAdvance = if (isCorrect) {
            if (index !in penalizedQuestionIndices) {
                correctCount += 1
            }
            lostLastHeartOnCurrentAttempt = false
            voiceTutor?.say(localized("Chính xác!", "Correct!"), interrupt = true)
            true
        } else {
            penalizedQuestionIndices = penalizedQuestionIndices + index
            voiceTutor?.say(localized("Chưa đúng, thử nhìn kỹ lại nhé!", "Not quite. Take another look!"), interrupt = true)
            val stillHasHearts = onMistake()
            lostLastHeartOnCurrentAttempt = !stillHasHearts
            if (!stillHasHearts) {
                blockedByHearts = true
            }
            stillHasHearts
        }
        pendingOutcome = isCorrect to canAdvance
    }

    Column(
        modifier = Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.spacedBy(if (isCompact) 8.dp else 12.dp)
    ) {
        // Progress capsules bar
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Row(
                modifier = Modifier.weight(1f),
                horizontalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                for (step in questions.indices) {
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .height(9.dp)
                            .background(
                                when {
                                    step < index -> GuitarTheme.primary
                                    step == index -> GuitarTheme.sky
                                    else -> GuitarTheme.raised
                                },
                                RoundedCornerShape(50)
                            )
                    )
                }
            }
            Text(
                text = "${index + 1}/${questions.size}",
                style = MaterialTheme.typography.labelMedium,
                color = GuitarTheme.muted
            )
        }

        Row(
            modifier = Modifier.weight(1f),
            horizontalArrangement = Arrangement.spacedBy(if (isCompact) 14.dp else 22.dp)
        ) {
            // Left Prompt Card (~46%)
            GuitarCard(
                modifier = Modifier
                    .weight(0.46f)
                    .fillMaxHeight(),
                padding = if (isCompact) 12.dp else 18.dp,
                radius = 22.dp
            ) {
                Row(
                    modifier = Modifier
                        .background(GuitarTheme.surfaceMuted, RoundedCornerShape(50))
                        .border(1.dp, GuitarTheme.border, RoundedCornerShape(50))
                        .padding(horizontal = 10.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    SakuraIcon(
                        name = badgeIcon,
                        size = 13.dp,
                        tint = GuitarTheme.slateInactiveFg
                    )
                    Text(
                        text = badgeTitle,
                        fontSize = 10.5.sp,
                        fontWeight = FontWeight.Bold,
                        color = GuitarTheme.slateInactiveFg
                    )
                }

                Spacer(modifier = Modifier.height(6.dp))

                Text(
                    text = quizPromptHeadline(question.kind),
                    style = if (isCompact) {
                        MaterialTheme.typography.titleMedium
                    } else {
                        MaterialTheme.typography.headlineSmall
                    },
                    color = GuitarTheme.ink
                )

                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f),
                    contentAlignment = Alignment.Center
                ) {
                    QuizPromptVisualComposable(
                        prompt = question.prompt,
                        isCompact = isCompact
                    )
                }
            }

            // Right Answer Area (~54%)
            Column(
                modifier = Modifier
                    .weight(0.54f)
                    .fillMaxHeight(),
                verticalArrangement = Arrangement.spacedBy(if (isCompact) 8.dp else 12.dp, Alignment.CenterVertically)
            ) {
                if (blockedByHearts && pendingOutcome == null) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(16.dp))
                            .background(GuitarTheme.pink.copy(alpha = 0.12f))
                            .border(1.5.dp, GuitarTheme.pink, RoundedCornerShape(16.dp))
                            .clickable(onClick = onOpenPaywall)
                            .padding(horizontal = 12.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        SakuraIcon(
                            name = SakuraIconName.Heart,
                            tint = GuitarTheme.pink,
                            size = 20.dp
                        )
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = localized("Đã hết tim (0/${HeartsState.MAX_FREE_HEARTS})", "No hearts left (0/${HeartsState.MAX_FREE_HEARTS})"),
                                style = MaterialTheme.typography.labelLarge,
                                color = GuitarTheme.pink,
                                fontWeight = FontWeight.Bold
                            )
                            Text(
                                text = localized("Mở Sakura Pro hoặc nạp tim để trả lời tiếp", "Get Sakura Pro or refill hearts to continue"),
                                style = MaterialTheme.typography.bodySmall,
                                color = GuitarTheme.inkSecondary
                            )
                        }
                        GuitarPillButton(
                            text = localized("Nạp tim / Pro", "Refill / Pro"),
                            isSelected = true,
                            activeTint = GuitarTheme.pink,
                            minHeight = 44.dp,
                            onClick = onOpenPaywall
                        )
                    }
                }

                if (question.kind == QuizKind.NOTE_TO_FRET) {
                    val highlights = remember(tappedFretPos, question, lostLastHeartOnCurrentAttempt) {
                        val tapped = tappedFretPos
                        val ans = question.answerPosition
                        if (tapped == null || ans == null) {
                            emptyList()
                        } else if (tapped.first == ans.string && tapped.second == ans.fret) {
                            listOf(FretHighlightUi(tapped.first, tapped.second, "OK", GuitarTheme.primary))
                        } else if (lostLastHeartOnCurrentAttempt) {
                            listOf(FretHighlightUi(tapped.first, tapped.second, "×", GuitarTheme.pink))
                        } else {
                            listOf(
                                FretHighlightUi(tapped.first, tapped.second, "×", GuitarTheme.pink),
                                FretHighlightUi(ans.string, ans.fret, "OK", GuitarTheme.primary)
                            )
                        }
                    }
                    GuitarCard(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f),
                        padding = if (isCompact) 10.dp else 16.dp,
                        radius = 22.dp
                    ) {
                        Text(
                            text = localized("Chạm đúng dây & phím trên cần đàn", "Tap the correct string and fret"),
                            style = MaterialTheme.typography.labelLarge,
                            color = GuitarTheme.muted
                        )
                        Spacer(modifier = Modifier.weight(1f))
                        FretboardDiagramComposable(
                            frets = 0..maxFret.coerceAtLeast(3),
                            highlights = highlights,
                            rowHeight = if (isCompact) 24.dp else 36.dp,
                            onTap = { s, f ->
                                if (blockedByHearts || !canInteract) {
                                    blockedByHearts = true
                                    onOpenPaywall()
                                } else if (tappedFretPos == null) {
                                    tappedFretPos = s to f
                                    val ans = question.answerPosition
                                    submitOutcome(ans != null && ans.string == s && ans.fret == f)
                                }
                            }
                        )
                        Spacer(modifier = Modifier.weight(1f))
                    }
                } else {
                    val locked = selectedOption != null
                    val shouldRevealRightAnswer = locked && !lostLastHeartOnCurrentAttempt
                    val rows = question.options.chunked(2)
                    Column(
                        modifier = Modifier.fillMaxWidth(),
                        verticalArrangement = Arrangement.spacedBy(if (isCompact) 10.dp else 14.dp)
                    ) {
                        rows.forEachIndexed { rIdx, pair ->
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(if (isCompact) 10.dp else 14.dp)
                            ) {
                                pair.forEachIndexed { cIdx, optText ->
                                    val optIdx = rIdx * 2 + cIdx
                                    val isRight = optIdx == question.answerIndex
                                    val isChosen = optIdx == selectedOption
                                    val btnFill = when {
                                        !locked -> if (blockedByHearts) GuitarTheme.raised else GuitarTheme.surface
                                        isChosen && !isRight -> GuitarTheme.pink
                                        shouldRevealRightAnswer && isRight -> GuitarTheme.primary
                                        else -> GuitarTheme.raised
                                    }
                                    val btnFg = when {
                                        !locked -> if (blockedByHearts) GuitarTheme.muted else GuitarTheme.ink
                                        (isChosen && !isRight) || (shouldRevealRightAnswer && isRight) -> Color.White
                                        else -> GuitarTheme.muted
                                    }
                                    GuitarTactileButton(
                                        text = optText,
                                        isPrimary = locked && ((isChosen && !isRight) || (shouldRevealRightAnswer && isRight)),
                                        fill = btnFill,
                                        foreground = btnFg,
                                        minHeight = if (isCompact) {
                                            if (blockedByHearts) 62.dp else 76.dp
                                        } else {
                                            if (blockedByHearts) 94.dp else 112.dp
                                        },
                                        radius = 20.dp,
                                        onClick = {
                                            if (blockedByHearts || !canInteract) {
                                                blockedByHearts = true
                                                onOpenPaywall()
                                            } else if (!locked) {
                                                selectedOption = optIdx
                                                submitOutcome(isRight)
                                            }
                                        },
                                        modifier = Modifier.weight(1f)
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
fun QuizPromptVisualComposable(
    prompt: QuizPrompt,
    isCompact: Boolean
) {
    when (prompt) {
        is QuizPrompt.Fretboard -> FretboardDiagramComposable(
            frets = 0..maxOf(4, prompt.fret),
            highlights = listOf(FretHighlightUi(prompt.string, prompt.fret, "?", GuitarTheme.primary)),
            rowHeight = if (isCompact) 22.dp else 32.dp
        )
        is QuizPrompt.FretTarget -> Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text(
                text = prompt.note,
                fontSize = if (isCompact) 44.sp else 60.sp,
                fontWeight = FontWeight.ExtraBold,
                color = GuitarTheme.mint
            )
            Text(
                text = localized("Dây ${prompt.string}", "String ${prompt.string}"),
                style = MaterialTheme.typography.titleSmall,
                color = Color.White,
                modifier = Modifier
                    .background(GuitarTheme.primary, RoundedCornerShape(50))
                    .padding(horizontal = 16.dp, vertical = 6.dp)
            )
        }
        is QuizPrompt.Tab -> SingleTabSnippetComposable(
            events = listOf(listOf(prompt.string to prompt.fret))
        )
        is QuizPrompt.Staff -> SingleStaffNoteComposable(writtenMidi = prompt.writtenMidi)
        is QuizPrompt.StaffToTab -> SingleStaffNoteComposable(writtenMidi = prompt.writtenMidi)
        is QuizPrompt.Chord -> ChordDiagramComposable(
            shape = prompt.chord,
            size = if (isCompact) 118.dp else 164.dp
        )
        is QuizPrompt.Rhythm -> RhythmValuesRowComposable(values = prompt.values)
        is QuizPrompt.StringNumber -> Column(
            modifier = Modifier.fillMaxWidth(),
            verticalArrangement = Arrangement.spacedBy(if (isCompact) 5.dp else 8.dp)
        ) {
            for (s in 6 downTo 1) {
                val isTarget = s == prompt.string
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(if (isCompact) 20.dp else 24.dp)
                            .background(
                                if (isTarget) GuitarTheme.primary else GuitarTheme.raised,
                                CircleShape
                            ),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = "$s",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (isTarget) Color.White else GuitarTheme.ink
                        )
                    }
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .height((1.0f + s * 0.45f).dp)
                            .background(if (isTarget) GuitarTheme.primary else GuitarTheme.border)
                    )
                }
            }
        }
    }
}

private fun quizPromptHeadline(kind: QuizKind): String {
    return when (kind) {
        QuizKind.STRING_NAME -> localized("Dây số mấy?", "Which string?")
        QuizKind.FRET_NOTE -> localized("Nốt gì đây?", "What note is this?")
        QuizKind.NOTE_TO_FRET -> localized("Chạm đúng phím", "Tap the correct fret")
        QuizKind.TAB_READ -> localized("Vị trí nào?", "Which position?")
        QuizKind.STAFF_NOTE -> localized("Nốt gì?", "What note?")
        QuizKind.STAFF_TO_TAB -> localized("Bấm phím nào?", "Which fret?")
        QuizKind.CHORD_NAME -> localized("Hợp âm gì?", "Which chord?")
        QuizKind.RHYTHM_COUNT -> localized("Bao nhiêu phách?", "How many beats?")
        QuizKind.MIXED -> localized("Chọn đáp án", "Choose an answer")
    }
}

@Composable
private fun SubLessonVictoryCard(
    subLesson: SubLesson,
    curriculum: Curriculum,
    starStore: StarProgressStore,
    uiState: SubLessonUiState,
    isCompact: Boolean,
    onNextSubLesson: () -> Unit,
    onReplay: () -> Unit
) {
    val totalStars = remember(starStore, curriculum) { starStore.totalStars(curriculum) }
    val headline = when (uiState.earnedStars) {
        3 -> localized("Xuất sắc! 3 Sao Vàng!", "Excellent! 3 stars!")
        2 -> localized("Tuyệt vời! 2 Sao!", "Great! 2 stars!")
        1 -> localized("Hoàn thành! 1 Sao!", "Complete! 1 star!")
        else -> localized("Cố thêm chút nữa để lấy 1 sao!", "Try again to earn a star!")
    }

    val isReduceMotionEnabled = rememberReduceMotionEnabled()
    var revealedStars by remember { mutableIntStateOf(if (isReduceMotionEnabled) uiState.earnedStars else 0) }
    LaunchedEffect(uiState.earnedStars, isReduceMotionEnabled) {
        if (isReduceMotionEnabled) {
            revealedStars = uiState.earnedStars
        } else {
            revealedStars = 0
            for (s in 1..uiState.earnedStars) {
                delay(180)
                revealedStars = s
            }
        }
    }

    Row(
        modifier = Modifier.fillMaxSize(),
        horizontalArrangement = Arrangement.spacedBy(if (isCompact) 14.dp else 22.dp)
    ) {
        GuitarCard(
            modifier = Modifier
                .weight(0.56f)
                .fillMaxHeight(),
            padding = if (isCompact) 16.dp else 26.dp,
            radius = 24.dp
        ) {
            Column(
                modifier = Modifier.fillMaxSize(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center
            ) {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(if (isCompact) 12.dp else 18.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    for (star in 1..3) {
                        val lit = star <= revealedStars
                        val targetScale = if (lit) (if (star == 2) 1.15f else 1.0f) else 0.88f
                        val scale by animateFloatAsState(
                            targetValue = if (isReduceMotionEnabled) 1.0f else targetScale,
                            animationSpec = spring(dampingRatio = 0.55f),
                            label = "victoryStar$star"
                        )
                        SakuraIcon(
                            name = if (lit) SakuraIconName.StarFilled else SakuraIconName.Star,
                            tint = if (lit) GuitarTheme.gold else GuitarTheme.border,
                            size = if (isCompact) 52.dp else 72.dp,
                            modifier = Modifier.scale(scale)
                        )
                    }
                }

                Spacer(modifier = Modifier.height(if (isCompact) 10.dp else 16.dp))

                Text(
                    text = headline,
                    style = if (isCompact) {
                        MaterialTheme.typography.headlineSmall
                    } else {
                        MaterialTheme.typography.headlineMedium
                    },
                    color = GuitarTheme.ink,
                    textAlign = TextAlign.Center
                )

                Spacer(modifier = Modifier.height(10.dp))

                Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        text = "${uiState.finalPercent}%",
                        style = MaterialTheme.typography.titleMedium,
                        color = Color.White,
                        modifier = Modifier
                            .background(GuitarTheme.primary, RoundedCornerShape(50))
                            .padding(horizontal = 14.dp, vertical = 5.dp)
                    )
                    Row(
                        modifier = Modifier
                            .background(Color(0xFFFFFBEB), RoundedCornerShape(50))
                            .border(1.dp, Color(0xFFFDE68A), RoundedCornerShape(50))
                            .padding(horizontal = 12.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(5.dp)
                    ) {
                        SakuraIcon(
                            name = SakuraIconName.StarFilled,
                            size = 14.dp,
                            tint = GuitarTheme.gold
                        )
                        Text(
                            text = localized("${totalStars.earned}/${totalStars.max} sao", "${totalStars.earned}/${totalStars.max} stars"),
                            style = MaterialTheme.typography.titleSmall,
                            color = GuitarTheme.amberDeep
                        )
                    }
                }
            }
        }

        GuitarCard(
            modifier = Modifier
                .weight(0.44f)
                .fillMaxHeight(),
            padding = if (isCompact) 14.dp else 22.dp,
            radius = 24.dp
        ) {
            Text(
                text = subLesson.tier.title,
                style = MaterialTheme.typography.labelSmall,
                color = GuitarTheme.mint,
                modifier = Modifier
                    .background(GuitarTheme.mintSoft, RoundedCornerShape(50))
                    .padding(horizontal = 10.dp, vertical = 4.dp)
            )

            Spacer(modifier = Modifier.height(6.dp))

            Text(
                text = subLesson.title,
                style = MaterialTheme.typography.titleMedium,
                color = GuitarTheme.ink,
                maxLines = 2
            )

            Spacer(modifier = Modifier.height(10.dp))

            val hasHand3DStep = subLesson.exercises.any { it is SubExercise.Hand3D }
            val drillAcc = uiState.drillAccuracy(subLesson.exercises)
            val practiceAcc = uiState.practiceAccuracy(subLesson.exercises)
            val reviewAcc = uiState.reviewAccuracy(subLesson.exercises)

            Column(
                modifier = Modifier
                    .weight(1f)
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                if (hasHand3DStep) {
                    VictorySummaryRow(
                        sakuraIcon = SakuraIconName.Hand3d,
                        title = localized("Mô phỏng Tay 3D", "3D hand guide"),
                        status = if (uiState.isHand3DCompleted) "OK" else "—",
                        showCheckIcon = uiState.isHand3DCompleted
                    )
                }
                if (drillAcc != null) {
                    VictorySummaryRow(
                        sakuraIcon = SakuraIconName.Quiz,
                        title = localized("Kiểm tra nhanh", "Quick quiz"),
                        status = "${(drillAcc * 100.0).toInt()}%"
                    )
                }
                if (practiceAcc != null) {
                    VictorySummaryRow(
                        sakuraIcon = SakuraIconName.Guitar,
                        title = localized("Thực hành đàn", "Guitar practice"),
                        status = "${(practiceAcc * 100.0).toInt()}%"
                    )
                }
                if (reviewAcc != null) {
                    VictorySummaryRow(
                        sakuraIcon = SakuraIconName.Refresh,
                        title = localized("Ôn bài cũ & mới", "Review and practice"),
                        status = "${(reviewAcc * 100.0).toInt()}%"
                    )
                }
                if (uiState.earnedStars == 0) {
                    Text(
                        text = localized("Cần đạt từ 60% trở lên để mở 1 sao và hoàn thành bài học.", "Score at least 60% to earn one star and complete the lesson."),
                        style = MaterialTheme.typography.bodySmall,
                        color = GuitarTheme.pink
                    )
                }
            }

            Spacer(modifier = Modifier.height(8.dp))

            if (uiState.earnedStars == 0) {
                GuitarTactileButton(
                    text = localized("Chơi lại lấy 3 sao", "Replay for 3 stars"),
                    sakuraIcon = SakuraIconName.Refresh,
                    isPrimary = true,
                    onClick = onReplay,
                    modifier = Modifier.fillMaxWidth(),
                    minHeight = if (isCompact) 44.dp else 52.dp,
                    radius = 14.dp
                )

                Spacer(modifier = Modifier.height(8.dp))

                GuitarTactileButton(
                    text = localized("Bài tiếp theo", "Next lesson"),
                    trailingSakuraIcon = SakuraIconName.Play,
                    isPrimary = false,
                    onClick = onNextSubLesson,
                    modifier = Modifier.fillMaxWidth(),
                    minHeight = if (isCompact) 44.dp else 46.dp,
                    radius = 14.dp
                )
            } else {
                GuitarTactileButton(
                    text = localized("Bài tiếp theo", "Next lesson"),
                    trailingSakuraIcon = SakuraIconName.Play,
                    onClick = onNextSubLesson,
                    modifier = Modifier.fillMaxWidth(),
                    minHeight = if (isCompact) 44.dp else 52.dp,
                    radius = 14.dp
                )

                Spacer(modifier = Modifier.height(8.dp))

                GuitarTactileButton(
                    text = localized("Chơi lại lấy 3 sao", "Replay for 3 stars"),
                    sakuraIcon = SakuraIconName.Refresh,
                    isPrimary = false,
                    onClick = onReplay,
                    modifier = Modifier.fillMaxWidth(),
                    minHeight = if (isCompact) 44.dp else 46.dp,
                    radius = 14.dp
                )
            }
        }
    }
}

@Composable
private fun VictorySummaryRow(
    sakuraIcon: SakuraIconName,
    title: String,
    status: String,
    showCheckIcon: Boolean = false
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(GuitarTheme.surfaceSubtle, RoundedCornerShape(12.dp))
            .border(1.dp, GuitarTheme.border, RoundedCornerShape(12.dp))
            .padding(horizontal = 10.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Box(
            modifier = Modifier
                .size(28.dp)
                .background(GuitarTheme.surfaceMuted, RoundedCornerShape(8.dp))
                .border(1.dp, GuitarTheme.border, RoundedCornerShape(8.dp)),
            contentAlignment = Alignment.Center
        ) {
            SakuraIcon(
                name = sakuraIcon,
                tint = GuitarTheme.ink,
                size = 15.dp
            )
        }
        Text(
            text = title,
            style = MaterialTheme.typography.bodyMedium,
            color = GuitarTheme.ink,
            modifier = Modifier.weight(1f)
        )
        if (showCheckIcon) {
            SakuraIcon(
                name = SakuraIconName.Check,
                tint = GuitarTheme.mint,
                size = 16.dp
            )
        } else {
            Text(
                text = status,
                style = MaterialTheme.typography.titleSmall,
                color = GuitarTheme.ink
            )
        }
    }
}

@Composable
private fun FallbackStepStage(
    title: String,
    subtitle: String,
    onContinue: () -> Unit
) {
    GuitarCard(
        modifier = Modifier.fillMaxSize(),
        padding = 24.dp,
        radius = 22.dp
    ) {
        Column(
            modifier = Modifier.fillMaxSize(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.Center
        ) {
            Text(text = title, style = MaterialTheme.typography.headlineSmall, color = GuitarTheme.ink)
            Spacer(modifier = Modifier.height(6.dp))
            Text(text = subtitle, style = MaterialTheme.typography.bodyMedium, color = GuitarTheme.muted)
            Spacer(modifier = Modifier.height(16.dp))
            GuitarTactileButton(
                text = localized("Tiếp tục →", "Continue →"),
                onClick = onContinue,
                modifier = Modifier.width(240.dp)
            )
        }
    }
}

private fun resolveHand3DPoses(
    chordNames: List<String>,
    lessonId: String?,
    title: String,
    curriculum: Curriculum
): List<Hand3DPose> {
    val fromNames = chordNames.mapNotNull { name ->
        curriculum.chord(name)?.let { Hand3DPoseEngine.poseForChord(it) }
    }
    if (fromNames.isNotEmpty()) return fromNames

    if (!lessonId.isNullOrBlank()) {
        val lesson = curriculum.lesson(lessonId)
        if (lesson != null) {
            val chords = orderedChordsForLesson(lesson, curriculum)
            if (chords.isNotEmpty()) {
                return chords.map { Hand3DPoseEngine.poseForChord(it) }
            }
            return listOf(Hand3DPoseEngine.poseForLesson(lesson, curriculum))
        }
    }
    return listOf(Hand3DPoseEngine.poseForNotes(emptyList(), title))
}

private fun orderedChordsForLesson(lesson: GuitarLesson, curriculum: Curriculum): List<ChordShape> {
    val seen = mutableSetOf<String>()
    val result = mutableListOf<ChordShape>()
    for (ev in lesson.events) {
        val name = ev.chord
        if (!name.isNullOrBlank() && seen.add(name)) {
            curriculum.chord(name)?.let { result.add(it) }
        }
    }
    return result
}

private fun buildSpacedReviewQuestions(
    subLesson: SubLesson,
    reviewIds: List<String>,
    currentIds: List<String>,
    curriculum: Curriculum,
    seedSalt: Long = 0L
): List<QuizQuestion> {
    var seed = ((subLesson.id.hashCode().toLong() and 0xFFFFFFFFL) xor 0xA5A55A5AL) + seedSalt

    fun collectFrom(ids: List<String>, limit: Int): List<QuizQuestion> {
        val out = mutableListOf<QuizQuestion>()
        for (id in ids) {
            seed += 17L
            val drill = curriculum.drill(id)
            if (drill != null) {
                out.addAll(QuizEngine.make(drill, curriculum.chords, count = 2, seed = seed))
            } else {
                val lesson = curriculum.lesson(id)
                if (lesson != null) {
                    val chordNames = lesson.events.mapNotNull { it.chord }.distinct()
                    val synth = if (chordNames.isNotEmpty()) {
                        Drill(
                            id = "rev-$id",
                            unit = subLesson.unitID,
                            title = lesson.title,
                            quiz = "chordName",
                            params = QuizParams(maxFret = 5, chords = chordNames),
                            skill = "openChords"
                        )
                    } else {
                        val strings = lesson.events.flatMap { it.notes.map { n -> n.string } }.distinct().sorted()
                        Drill(
                            id = "rev-$id",
                            unit = subLesson.unitID,
                            title = lesson.title,
                            quiz = "fretNote",
                            params = QuizParams(
                                strings = strings.ifEmpty { listOf(1, 2, 3) },
                                maxFret = 4,
                                naturalOnly = true
                            ),
                            skill = "fretNotes"
                        )
                    }
                    out.addAll(QuizEngine.make(synth, curriculum.chords, count = 2, seed = seed))
                }
            }
            if (out.size >= limit) break
        }
        return out.take(limit)
    }

    val combined = mutableListOf<QuizQuestion>()
    combined.addAll(collectFrom(reviewIds, limit = 3))
    combined.addAll(collectFrom(currentIds, limit = 3))

    if (combined.size < 4) {
        val fallback = Drill(
            id = "rev-fallback-${subLesson.id}",
            unit = subLesson.unitID,
            title = subLesson.title,
            quiz = "mixed",
            params = QuizParams(strings = listOf(1, 2, 3), maxFret = 4, naturalOnly = true),
            skill = "mixed"
        )
        combined.addAll(QuizEngine.make(fallback, curriculum.chords, count = 4, seed = seed + 99L))
    }
    return combined.take(6)
}
