package com.locnguyen.sakuraguitar.feature.sublesson

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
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
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.rounded.ArrowDownward
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.Autorenew
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.Headphones
import androidx.compose.material.icons.rounded.HeartBroken
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.PanTool
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material.icons.rounded.Verified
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.lifecycle.ViewModel
import com.locnguyen.sakuraguitar.core.audio.GuitarAudioEngine
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.core.model.ChordShape
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.Drill
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.GuitarLesson
import com.locnguyen.sakuraguitar.core.model.GuitarUIMode
import com.locnguyen.sakuraguitar.core.model.Hand3DPose
import com.locnguyen.sakuraguitar.core.model.Hand3DPoseEngine
import com.locnguyen.sakuraguitar.core.model.QuizParams
import com.locnguyen.sakuraguitar.core.model.TheoryCard
import com.locnguyen.sakuraguitar.core.progression.HeartsState
import com.locnguyen.sakuraguitar.core.progression.LessonArtwork
import com.locnguyen.sakuraguitar.core.progression.QuizEngine
import com.locnguyen.sakuraguitar.core.progression.QuizKind
import com.locnguyen.sakuraguitar.core.progression.QuizPrompt
import com.locnguyen.sakuraguitar.core.progression.QuizQuestion
import com.locnguyen.sakuraguitar.core.progression.StarProgressStore
import com.locnguyen.sakuraguitar.core.progression.SubExercise
import com.locnguyen.sakuraguitar.core.progression.SubLesson
import com.locnguyen.sakuraguitar.core.progression.WarmupEngine
import com.locnguyen.sakuraguitar.feature.navigation.VietnameseVoiceTutor
import com.locnguyen.sakuraguitar.feature.playalong.PlayAlongScreen
import com.locnguyen.sakuraguitar.gl3d.Hand3DCoachComposable
import com.locnguyen.sakuraguitar.ui.ChordDiagramComposable
import com.locnguyen.sakuraguitar.ui.FingerLegendRow
import com.locnguyen.sakuraguitar.ui.FretHighlightUi
import com.locnguyen.sakuraguitar.ui.FretboardDiagramComposable
import com.locnguyen.sakuraguitar.ui.GuitarBackButton
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.LessonArtComposable
import com.locnguyen.sakuraguitar.ui.RhythmValuesRowComposable
import com.locnguyen.sakuraguitar.ui.SingleStaffNoteComposable
import com.locnguyen.sakuraguitar.ui.SingleTabSnippetComposable
import com.locnguyen.sakuraguitar.ui.TabAndStaffPreviewComposable
import com.locnguyen.sakuraguitar.ui.midiNoteLetter
import com.locnguyen.sakuraguitar.ui.rememberReduceMotionEnabled
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

private const val DEFAULT_FALLBACK_ACCURACY = 0.85
private const val SELF_CHECK_PRACTICE_ACCURACY = 0.82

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
    private val subLesson: SubLesson
) : ViewModel() {

    private val _uiState = MutableStateFlow(SubLessonUiState())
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
    val viewModel = remember(subLesson.id) { SubLessonViewModel(subLesson) }
    val uiState by viewModel.uiState.collectAsState()
    val isReduceMotionEnabled = rememberReduceMotionEnabled()

    val micPermissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) { _ -> }

    LaunchedEffect(subLesson.id) {
        val granted = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
        if (!granted) {
            micPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
        }
    }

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
                    val currentExercise = subLesson.exercises.getOrNull(uiState.stepIndex)
                    if (currentExercise != null) {
                        when (currentExercise) {
                            is SubExercise.Hand3D -> Hand3DStepStage(
                                title = currentExercise.title,
                                chordNames = currentExercise.chordNames,
                                lessonId = currentExercise.lessonID,
                                stepIndex = uiState.stepIndex,
                                totalSteps = subLesson.exercises.size,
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
                                        title = "Kiến thức nền",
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
                                        badgeTitle = "Bước ${uiState.stepIndex + 1}/${subLesson.exercises.size} · Kiểm tra nhanh",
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
                                        title = "Kiểm tra nhanh",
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
                                        isPreviewPlaying = uiState.isPreviewPlaying,
                                        isCompact = isCompact,
                                        onCapoChange = onCapoChange,
                                        onSelectVisualTab = {
                                            viewModel.handleIntent(SubLessonIntent.SelectPracticeVisualTab(it))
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
                                        title = "Thực hành đàn",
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
                                    badgeTitle = "🔄 Bước ${uiState.stepIndex + 1}/${subLesson.exercises.size} · Ôn bài cũ & Củng cố",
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
                text = subLesson.tier.shortTitle,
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

        // 5-Step Progress Strip
        Row(
            horizontalArrangement = Arrangement.spacedBy(4.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            subLesson.exercises.forEachIndexed { idx, ex ->
                val isDone = isFinished || idx < stepIndex
                val isCurrent = !isFinished && idx == stepIndex
                Row(
                    modifier = Modifier
                        .background(
                            if (isCurrent) GuitarTheme.surface else GuitarTheme.raised.copy(alpha = 0.7f),
                            RoundedCornerShape(50)
                        )
                        .border(
                            width = 1.2.dp,
                            color = if (isCurrent) GuitarTheme.primary else GuitarTheme.border,
                            shape = RoundedCornerShape(50)
                        )
                        .padding(horizontal = if (isCompact) 6.dp else 8.dp, vertical = 4.dp),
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
                                    else -> GuitarTheme.raised
                                },
                                CircleShape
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
                    if (!isCompact || isCurrent) {
                        Text(
                            text = ex.shortLabel,
                            fontSize = 10.5.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (isCurrent) GuitarTheme.ink else GuitarTheme.muted,
                            maxLines = 1
                        )
                    }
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
                    width = 1.5.dp,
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
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Icon(
                imageVector = Icons.Rounded.Favorite,
                contentDescription = null,
                tint = if (heartsState.isSubscriber) GuitarTheme.gold else GuitarTheme.pink,
                modifier = Modifier.size(14.dp)
            )
            Text(
                text = if (heartsState.isSubscriber) "∞ PRO" else "${heartsState.hearts}/${HeartsState.MAX_FREE_HEARTS}",
                style = MaterialTheme.typography.labelMedium,
                color = when {
                    heartsState.isSubscriber -> GuitarTheme.gold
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
    stepIndex: Int,
    totalSteps: Int,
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
    val activePose = resolvedPoses.getOrNull(
        selectedPoseIndex.coerceIn(0, (resolvedPoses.size - 1).coerceAtLeast(0))
    ) ?: resolvedPoses.firstOrNull()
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
                externalPoseIndex = null,
                onMicVerified = onMicVerified,
                onPoseIndexChanged = { idx -> selectedPoseIndex = idx },
                modifier = Modifier.fillMaxSize()
            )
        }

        GuitarCard(
            modifier = Modifier
                .weight(0.38f)
                .fillMaxHeight(),
            padding = if (isCompact) 12.dp else 18.dp,
            radius = 22.dp
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Text(
                    text = "BƯỚC ${stepIndex + 1}/$totalSteps",
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = Color.White,
                    modifier = Modifier
                        .background(GuitarTheme.primary, RoundedCornerShape(50))
                        .padding(horizontal = 8.dp, vertical = 3.dp)
                )
                Text(
                    text = "Mô phỏng Tay 3D",
                    style = MaterialTheme.typography.labelMedium,
                    color = GuitarTheme.mint
                )
            }

            Spacer(modifier = Modifier.height(if (isCompact) 6.dp else 10.dp))

            Text(
                text = if (resolvedPoses.size > 1 && activePose != null) {
                    activePose.title
                } else {
                    title
                },
                style = if (isCompact) {
                    MaterialTheme.typography.titleSmall
                } else {
                    MaterialTheme.typography.titleMedium
                },
                color = GuitarTheme.ink,
                maxLines = 2
            )

            if (activePose != null) {
                Spacer(modifier = Modifier.height(4.dp))
                Text(
                    text = activePose.subtitle,
                    style = MaterialTheme.typography.bodySmall,
                    color = GuitarTheme.muted,
                    maxLines = if (isCompact) 2 else 3
                )

                Spacer(modifier = Modifier.height(8.dp))

                Column(
                    modifier = Modifier
                        .weight(1f)
                        .verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(if (isCompact) 4.dp else 6.dp)
                ) {
                    activePose.steps.forEach { step ->
                        val fgFill = GuitarTheme.fingerColor(step.finger)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(GuitarTheme.background, RoundedCornerShape(10.dp))
                                .padding(horizontal = 8.dp, vertical = if (isCompact) 4.dp else 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(if (isCompact) 20.dp else 22.dp)
                                    .background(fgFill, CircleShape),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = "${step.finger}",
                                    fontSize = 10.5.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = GuitarTheme.fingerForeground(step.finger)
                                )
                            }
                            val stepText = if (isCompact) {
                                if (step.isBarre) {
                                    "${step.fingerName} chặn phím ${step.fret}"
                                } else {
                                    "${step.fingerName} · Dây ${step.string} · Phím ${step.fret}"
                                }
                            } else {
                                step.instruction
                            }
                            Text(
                                text = stepText,
                                style = MaterialTheme.typography.bodySmall,
                                color = GuitarTheme.ink,
                                maxLines = 2
                            )
                        }
                    }
                }
            } else {
                Spacer(modifier = Modifier.weight(1f))
            }

            if (isMicVerified) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .background(GuitarTheme.mintSoft, RoundedCornerShape(10.dp))
                        .padding(horizontal = 10.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Verified,
                        contentDescription = null,
                        tint = GuitarTheme.mint,
                        modifier = Modifier.size(16.dp)
                    )
                    Text(
                        text = "Micro xác nhận: bạn đã bấm đúng trên đàn thật!",
                        style = MaterialTheme.typography.labelSmall,
                        color = GuitarTheme.mint
                    )
                }
                Spacer(modifier = Modifier.height(6.dp))
            }

            GuitarTactileButton(
                text = if (isMicVerified) "Tuyệt vời · Tiếp tục" else "Đã hiểu · Tiếp tục",
                trailingIcon = Icons.AutoMirrored.Rounded.ArrowForward,
                onClick = onContinue,
                modifier = Modifier.fillMaxWidth(),
                minHeight = if (isCompact) 44.dp else 54.dp,
                radius = 16.dp
            )
        }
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
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        GuitarPillButton(
                            text = "🖐 Tay 3D",
                            isSelected = showHand3D,
                            minHeight = 44.dp,
                            onClick = { showHand3D = true }
                        )
                        GuitarPillButton(
                            text = "📘 Sơ đồ",
                            isSelected = !showHand3D,
                            minHeight = 44.dp,
                            onClick = { showHand3D = false }
                        )
                    }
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
                            text = "← Slide trước",
                            isPrimary = false,
                            onClick = { page -= 1 },
                            modifier = Modifier.weight(0.42f),
                            minHeight = if (isCompact) 44.dp else 54.dp,
                            radius = 16.dp
                        )
                    }
                    GuitarTactileButton(
                        text = if (isLast) "Hiểu rồi! ✓" else "Tiếp theo →",
                        onClick = {
                            if (!isLast) {
                                page += 1
                            } else {
                                onComplete()
                            }
                        },
                        modifier = Modifier.weight(1f),
                        minHeight = if (isCompact) 44.dp else 54.dp,
                        radius = 16.dp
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
                    Text("Quạt xuống", style = MaterialTheme.typography.labelMedium, color = GuitarTheme.mint)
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
                    Text("Quạt lên", style = MaterialTheme.typography.labelMedium, color = GuitarTheme.pink)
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
private fun PracticeStepStage(
    lesson: GuitarLesson,
    curriculum: Curriculum,
    soundEngine: PracticeSoundEngine,
    audioEngine: GuitarAudioEngine,
    instrument: GuitarInstrument,
    capoFret: Int,
    visualTab: Int,
    isPreviewPlaying: Boolean,
    isCompact: Boolean,
    onCapoChange: (Int) -> Unit,
    onSelectVisualTab: (Int) -> Unit,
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
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                GuitarPillButton(
                    text = "🖐 Tay 3D",
                    isSelected = visualTab == 0,
                    minHeight = 44.dp,
                    onClick = { onSelectVisualTab(0) }
                )
                GuitarPillButton(
                    text = if (chords.isEmpty()) "🎸 Bản Tab" else "🎸 Hợp âm gỗ",
                    isSelected = visualTab == 1,
                    minHeight = 44.dp,
                    onClick = { onSelectVisualTab(1) }
                )
                Spacer(modifier = Modifier.weight(1f))
                Text(
                    text = "$barCount ô · ${lesson.tempo} BPM",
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
                        modifier = Modifier.fillMaxSize()
                    )
                } else if (chords.isNotEmpty()) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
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
                                        size = if (isCompact) 80.dp else 112.dp
                                    )
                                    Text(
                                        text = shape.name,
                                        style = MaterialTheme.typography.titleSmall,
                                        color = GuitarTheme.ink
                                    )
                                }
                            }
                        }
                        FingerLegendRow()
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
                Text(
                    text = "📜 $eraNote",
                    style = MaterialTheme.typography.labelSmall,
                    color = GuitarTheme.amberDeep,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }

            Spacer(modifier = Modifier.weight(1f))

            GuitarTactileButton(
                text = "VÀO CHƠI ĐÀN 3D",
                icon = Icons.Rounded.PlayArrow,
                onClick = onLaunchPlayAlong,
                modifier = Modifier.fillMaxWidth(),
                minHeight = if (isCompact) 44.dp else 54.dp,
                radius = 16.dp
            )

            Spacer(modifier = Modifier.height(8.dp))

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                GuitarTactileButton(
                    text = if (isPreviewPlaying) "Dừng" else "Nghe mẫu",
                    icon = if (isPreviewPlaying) Icons.Rounded.Stop else Icons.Rounded.Headphones,
                    isPrimary = false,
                    onClick = onTogglePreview,
                    modifier = Modifier.weight(1f),
                    minHeight = 44.dp,
                    radius = 14.dp
                )
                GuitarTactileButton(
                    text = "Tự đánh dấu ✓",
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
            voiceTutor?.say("Chính xác!", interrupt = true)
            true
        } else {
            penalizedQuestionIndices = penalizedQuestionIndices + index
            voiceTutor?.say("Chưa đúng, thử nhìn kỹ lại nhé!", interrupt = true)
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
                Text(
                    text = badgeTitle,
                    fontSize = 10.5.sp,
                    fontWeight = FontWeight.Bold,
                    color = GuitarTheme.sky,
                    modifier = Modifier
                        .background(GuitarTheme.sky.copy(alpha = 0.14f), RoundedCornerShape(50))
                        .padding(horizontal = 10.dp, vertical = 3.5.dp)
                )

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
                        Icon(
                            imageVector = Icons.Rounded.HeartBroken,
                            contentDescription = null,
                            tint = GuitarTheme.pink,
                            modifier = Modifier.size(20.dp)
                        )
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = "Đã hết tim (0/${HeartsState.MAX_FREE_HEARTS} ❤️)",
                                style = MaterialTheme.typography.labelLarge,
                                color = GuitarTheme.pink,
                                fontWeight = FontWeight.Bold
                            )
                            Text(
                                text = "Mở Sakura Pro hoặc nạp tim để trả lời tiếp",
                                style = MaterialTheme.typography.bodySmall,
                                color = GuitarTheme.inkSecondary
                            )
                        }
                        GuitarPillButton(
                            text = "Nạp tim / Pro",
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
                            listOf(FretHighlightUi(tapped.first, tapped.second, "✓", GuitarTheme.primary))
                        } else if (lostLastHeartOnCurrentAttempt) {
                            listOf(FretHighlightUi(tapped.first, tapped.second, "×", GuitarTheme.pink))
                        } else {
                            listOf(
                                FretHighlightUi(tapped.first, tapped.second, "×", GuitarTheme.pink),
                                FretHighlightUi(ans.string, ans.fret, "✓", GuitarTheme.primary)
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
                            text = "Chạm đúng dây & phím trên cần đàn",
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
                text = "Dây ${prompt.string}",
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
        QuizKind.STRING_NAME -> "Dây số mấy?"
        QuizKind.FRET_NOTE -> "Nốt gì đây?"
        QuizKind.NOTE_TO_FRET -> "Chạm đúng phím"
        QuizKind.TAB_READ -> "Vị trí nào?"
        QuizKind.STAFF_NOTE -> "Nốt gì?"
        QuizKind.STAFF_TO_TAB -> "Bấm phím nào?"
        QuizKind.CHORD_NAME -> "Hợp âm gì?"
        QuizKind.RHYTHM_COUNT -> "Bao nhiêu phách?"
        QuizKind.MIXED -> "Chọn đáp án"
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
        3 -> "Xuất sắc! 3 Sao Vàng!"
        2 -> "Tuyệt vời! 2 Sao!"
        1 -> "Hoàn thành! 1 Sao!"
        else -> "Cố thêm chút nữa để lấy 1★!"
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
                        Icon(
                            imageVector = Icons.Rounded.Star,
                            contentDescription = null,
                            tint = if (lit) GuitarTheme.starGold else GuitarTheme.border,
                            modifier = Modifier
                                .size(if (isCompact) 52.dp else 72.dp)
                                .scale(scale)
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
                    Text(
                        text = "★ ${totalStars.earned}/${totalStars.max} sao",
                        style = MaterialTheme.typography.titleSmall,
                        color = GuitarTheme.amberDeep,
                        modifier = Modifier
                            .background(GuitarTheme.starGold.copy(alpha = 0.25f), RoundedCornerShape(50))
                            .padding(horizontal = 12.dp, vertical = 6.dp)
                    )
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
                        icon = Icons.Rounded.PanTool,
                        title = "Mô phỏng Tay 3D",
                        status = if (uiState.isHand3DCompleted) "✓" else "—",
                        tint = GuitarTheme.sky
                    )
                }
                if (drillAcc != null) {
                    VictorySummaryRow(
                        icon = Icons.Rounded.CheckCircle,
                        title = "Kiểm tra nhanh",
                        status = "${(drillAcc * 100.0).toInt()}%",
                        tint = GuitarTheme.lavender
                    )
                }
                if (practiceAcc != null) {
                    VictorySummaryRow(
                        icon = Icons.Rounded.MusicNote,
                        title = "Thực hành đàn",
                        status = "${(practiceAcc * 100.0).toInt()}%",
                        tint = GuitarTheme.primary
                    )
                }
                if (reviewAcc != null) {
                    VictorySummaryRow(
                        icon = Icons.Rounded.Autorenew,
                        title = "Ôn bài cũ & mới",
                        status = "${(reviewAcc * 100.0).toInt()}%",
                        tint = GuitarTheme.tangerine
                    )
                }
                if (uiState.earnedStars == 0) {
                    Text(
                        text = "Cần đạt từ 60% trở lên để mở 1★ và hoàn thành bài học.",
                        style = MaterialTheme.typography.bodySmall,
                        color = GuitarTheme.pink
                    )
                }
            }

            Spacer(modifier = Modifier.height(8.dp))

            if (uiState.earnedStars == 0) {
                GuitarTactileButton(
                    text = "🔄 Chơi lại lấy 3★",
                    icon = Icons.Rounded.Refresh,
                    isPrimary = true,
                    onClick = onReplay,
                    modifier = Modifier.fillMaxWidth(),
                    minHeight = if (isCompact) 44.dp else 52.dp,
                    radius = 16.dp
                )

                Spacer(modifier = Modifier.height(8.dp))

                GuitarTactileButton(
                    text = "Bài tiếp theo ▶",
                    isPrimary = false,
                    onClick = onNextSubLesson,
                    modifier = Modifier.fillMaxWidth(),
                    minHeight = if (isCompact) 44.dp else 46.dp,
                    radius = 16.dp
                )
            } else {
                GuitarTactileButton(
                    text = "Bài tiếp theo ▶",
                    onClick = onNextSubLesson,
                    modifier = Modifier.fillMaxWidth(),
                    minHeight = if (isCompact) 44.dp else 52.dp,
                    radius = 16.dp
                )

                Spacer(modifier = Modifier.height(8.dp))

                GuitarTactileButton(
                    text = "🔄 Chơi lại lấy 3★",
                    icon = Icons.Rounded.Refresh,
                    isPrimary = false,
                    onClick = onReplay,
                    modifier = Modifier.fillMaxWidth(),
                    minHeight = if (isCompact) 44.dp else 46.dp,
                    radius = 16.dp
                )
            }
        }
    }
}

@Composable
private fun VictorySummaryRow(
    icon: ImageVector,
    title: String,
    status: String,
    tint: Color
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(GuitarTheme.background, RoundedCornerShape(12.dp))
            .padding(horizontal = 10.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Box(
            modifier = Modifier
                .size(26.dp)
                .background(tint, CircleShape),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = Color.White,
                modifier = Modifier.size(14.dp)
            )
        }
        Text(
            text = title,
            style = MaterialTheme.typography.bodyMedium,
            color = GuitarTheme.ink,
            modifier = Modifier.weight(1f)
        )
        Text(
            text = status,
            style = MaterialTheme.typography.titleSmall,
            color = tint
        )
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
                text = "Tiếp tục →",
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
