package com.locnguyen.sakuraguitar.feature.warmup

import com.locnguyen.sakuraguitar.ui.localized

import android.graphics.Paint
import android.graphics.Typeface
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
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
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.Icon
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
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.progression.FretPosition
import com.locnguyen.sakuraguitar.core.progression.ReviewModel
import com.locnguyen.sakuraguitar.core.progression.SkillTracker
import com.locnguyen.sakuraguitar.core.progression.StreakState
import com.locnguyen.sakuraguitar.core.progression.TutorScript
import com.locnguyen.sakuraguitar.core.progression.WarmupCandidate
import com.locnguyen.sakuraguitar.core.progression.WarmupDailyResult
import com.locnguyen.sakuraguitar.core.progression.WarmupEngine
import com.locnguyen.sakuraguitar.core.progression.WarmupItemStats
import com.locnguyen.sakuraguitar.core.progression.WarmupPrompt
import com.locnguyen.sakuraguitar.core.progression.WarmupPromptContent
import com.locnguyen.sakuraguitar.ui.ChordDiagramComposable
import com.locnguyen.sakuraguitar.ui.GuitarBackButton
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.SakuraIcon
import com.locnguyen.sakuraguitar.ui.SakuraIconName
import com.locnguyen.sakuraguitar.ui.RhythmValuesRowComposable
import com.locnguyen.sakuraguitar.ui.SingleStaffNoteComposable
import com.locnguyen.sakuraguitar.ui.SingleTabSnippetComposable
import com.locnguyen.sakuraguitar.ui.StreakFlameComposable
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlin.math.hypot
import kotlin.math.roundToInt

private const val FEEDBACK_HOLD_MS = 650L
private val WARMUP_WEEKDAY_LABELS = listOf("D-6", "D-5", "D-4", "D-3", "D-2", "H.qua", "H.nay")

internal fun localizedSkillLabel(skill: String): String = localized(
    WarmupEngine.skillLabel(skill),
    when (skill) {
        "openStrings" -> "Six open strings"
        "fretNotes" -> "Fretboard notes"
        "tabReading" -> "TAB reading"
        "sheetReading" -> "Staff reading"
        "openChords" -> "Open chords"
        "chordChanges" -> "Chord changes"
        "barreChords" -> "Barre chords"
        "strumming" -> "Rhythm and strumming"
        "rhythm" -> "Note durations"
        "fingerpicking" -> "Fingerpicking"
        "melody" -> "Song melodies"
        else -> skill
    }
)

/** Translate answer labels for display while retaining the original quiz values. */
internal fun localizedAnswerLabel(value: String): String {
    val tab = Regex("""Dây (\d+) · phím (\d+)""").matchEntire(value)
    val beats = Regex("""(\d+) phách""").matchEntire(value)
    val english = when (value) {
        "Chưa từng chơi" -> "Never played"
        "Dưới 3 tháng" -> "Under 3 months"
        "3–12 tháng" -> "3–12 months"
        "Trên 1 năm" -> "Over 1 year"
        "Nhiều hơn" -> "More"
        "Chưa" -> "No"
        "Có" -> "Yes"
        "F·chặn" -> "F barre"
        else -> when {
            tab != null -> "String ${tab.groupValues[1]} · fret ${tab.groupValues[2]}"
            beats != null -> if (beats.groupValues[1] == "1") "1 beat" else "${beats.groupValues[1]} beats"
            else -> value
        }
    }
    return localized(value, english)
}

data class WarmupCompletionPayload(
    val dailyResult: WarmupDailyResult,
    val updatedTracker: SkillTracker,
    val updatedItemStats: Map<String, WarmupItemStats>,
    val updatedUserBias: Double,
    val updatedStreakState: StreakState
)

data class WarmupReviewLogEntry(
    val itemId: String,
    val skill: String,
    val kind: String,
    val predictedRecall: Double,
    val correct: Boolean,
    val responseTimeMs: Int
)

sealed interface WarmupIntent {
    data class InitializeSession(
        val curriculum: Curriculum,
        val completedIds: Set<String>,
        val skillTracker: SkillTracker,
        val itemStats: Map<String, WarmupItemStats>,
        val userBias: Double,
        val streakState: StreakState,
        val reviewModel: ReviewModel
    ) : WarmupIntent

    data object TickOneSecond : WarmupIntent
    data class SubmitOptionAnswer(val optionIndex: Int, val responseMs: Int) : WarmupIntent
    data class SubmitFretAnswer(val position: FretPosition, val responseMs: Int) : WarmupIntent
    data class AdvanceToNextPrompt(
        val curriculum: Curriculum,
        val completedIds: Set<String>,
        val reviewModel: ReviewModel
    ) : WarmupIntent

    data object SkipWarmup : WarmupIntent
}

data class WarmupUiState(
    val durationSeconds: Int = 45,
    val remainingSeconds: Int = 45,
    val requiredCorrect: Int = 4,
    val currentPrompt: WarmupPrompt? = null,
    val promptShownEpochMs: Long = System.currentTimeMillis(),
    val selectedOptionIndex: Int? = null,
    val selectedFretPosition: FretPosition? = null,
    val lastAnswerCorrect: Boolean? = null,
    val totalAnswered: Int = 0,
    val correctCount: Int = 0,
    val comboCount: Int = 0,
    val pointsEarned: Int = 0,
    val isRunning: Boolean = false,
    val isFinished: Boolean = false,
    val wasSkipped: Boolean = false,
    val workingTracker: SkillTracker = SkillTracker(),
    val workingStats: Map<String, WarmupItemStats> = emptyMap(),
    val workingUserBias: Double = 0.0,
    val workingStreak: StreakState = StreakState(),
    val candidates: List<WarmupCandidate> = emptyList()
) {
    val isPassed: Boolean
        get() = WarmupEngine.isPassed(
            correct = correctCount,
            total = totalAnswered,
            required = requiredCorrect
        )

    val accuracyPercent: Int
        get() = if (totalAnswered <= 0) 0 else ((correctCount.toDouble() / totalAnswered.toDouble()) * 100.0).roundToInt()
}

class WarmupViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(WarmupUiState())
    val uiState: StateFlow<WarmupUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: WarmupIntent) {
        when (intent) {
            is WarmupIntent.InitializeSession -> {
                val today = WarmupEngine.dayNumber()
                val activeSkillCount = intent.skillTracker.mastery.count { it.value > 0.15 }
                val duration = WarmupEngine.durationSeconds(activeSkillCount)
                val effStreak = intent.streakState.effectiveStreakOn(today)
                val target = WarmupEngine.dailyTarget(effStreak)
                val ranked = WarmupEngine.rankedCandidatesWithStarterFallback(
                    completedIds = intent.completedIds,
                    tracker = intent.skillTracker,
                    statsByItem = intent.itemStats,
                    userBias = intent.userBias,
                    currentDay = today,
                    curriculum = intent.curriculum,
                    model = intent.reviewModel
                )
                val firstPrompt = WarmupEngine.nextPrompt(
                    candidates = ranked,
                    curriculum = intent.curriculum
                )
                _uiState.value = WarmupUiState(
                    durationSeconds = duration,
                    remainingSeconds = duration,
                    requiredCorrect = target,
                    currentPrompt = firstPrompt,
                    promptShownEpochMs = System.currentTimeMillis(),
                    isRunning = firstPrompt != null,
                    isFinished = firstPrompt == null,
                    workingTracker = intent.skillTracker,
                    workingStats = intent.itemStats,
                    workingUserBias = intent.userBias,
                    workingStreak = intent.streakState,
                    candidates = ranked
                )
            }

            WarmupIntent.TickOneSecond -> {
                _uiState.update { state ->
                    if (!state.isRunning || state.isFinished) return@update state
                    val nextRem = (state.remainingSeconds - 1).coerceAtLeast(0)
                    if (nextRem == 0) {
                        val today = WarmupEngine.dayNumber()
                        val passed = WarmupEngine.isPassed(
                            correct = state.correctCount,
                            total = state.totalAnswered,
                            required = state.requiredCorrect
                        )
                        val nextStreak = if (passed) {
                            state.workingStreak.recordActivityOn(today).first
                        } else {
                            state.workingStreak
                        }
                        state.copy(
                            remainingSeconds = 0,
                            isRunning = false,
                            isFinished = true,
                            workingStreak = nextStreak
                        )
                    } else {
                        state.copy(remainingSeconds = nextRem)
                    }
                }
            }

            is WarmupIntent.SubmitOptionAnswer -> {
                _uiState.update { state ->
                    val prompt = state.currentPrompt ?: return@update state
                    if (state.lastAnswerCorrect != null) return@update state
                    val isCorrect = intent.optionIndex == prompt.answerIndex
                    applyAnswerOutcome(
                        state = state.copy(selectedOptionIndex = intent.optionIndex),
                        prompt = prompt,
                        isCorrect = isCorrect,
                        responseMs = intent.responseMs
                    )
                }
            }

            is WarmupIntent.SubmitFretAnswer -> {
                _uiState.update { state ->
                    val prompt = state.currentPrompt ?: return@update state
                    if (state.lastAnswerCorrect != null) return@update state
                    val isCorrect = prompt.answerPosition == intent.position
                    applyAnswerOutcome(
                        state = state.copy(selectedFretPosition = intent.position),
                        prompt = prompt,
                        isCorrect = isCorrect,
                        responseMs = intent.responseMs
                    )
                }
            }

            is WarmupIntent.AdvanceToNextPrompt -> {
                _uiState.update { state ->
                    if (state.isFinished) return@update state
                    val today = WarmupEngine.dayNumber()
                    val refreshedCandidates = WarmupEngine.rankedCandidatesWithStarterFallback(
                        completedIds = intent.completedIds,
                        tracker = state.workingTracker,
                        statsByItem = state.workingStats,
                        userBias = state.workingUserBias,
                        currentDay = today,
                        curriculum = intent.curriculum,
                        model = intent.reviewModel
                    )
                    val nextPrompt = WarmupEngine.nextPrompt(
                        candidates = refreshedCandidates,
                        curriculum = intent.curriculum,
                        avoidingPromptKey = state.currentPrompt?.promptKey,
                        avoidingItemSkill = state.currentPrompt?.let { it.itemId to it.skill }
                    )
                    state.copy(
                        candidates = refreshedCandidates,
                        currentPrompt = nextPrompt,
                        promptShownEpochMs = System.currentTimeMillis(),
                        selectedOptionIndex = null,
                        selectedFretPosition = null,
                        lastAnswerCorrect = null
                    )
                }
            }

            WarmupIntent.SkipWarmup -> {
                _uiState.update {
                    it.copy(
                        isRunning = false,
                        isFinished = true,
                        wasSkipped = true
                    )
                }
            }
        }
    }

    private fun applyAnswerOutcome(
        state: WarmupUiState,
        prompt: WarmupPrompt,
        isCorrect: Boolean,
        responseMs: Int
    ): WarmupUiState {
        val today = WarmupEngine.dayNumber()
        val nextCombo = if (isCorrect) state.comboCount + 1 else 0
        val gainedPoints = if (isCorrect) WarmupEngine.pointsForCorrect(state.comboCount) else 0
        val nextTracker = state.workingTracker.observe(
            skill = prompt.skill,
            correct = if (isCorrect) 1 else 0,
            total = 1,
            guess = prompt.guessProbability
        )
        val existingStat = state.workingStats[prompt.itemId] ?: WarmupItemStats()
        val updatedStat = existingStat.copy(
            lastSeenDay = today,
            attempts = existingStat.attempts + 1,
            correct = existingStat.correct + if (isCorrect) 1 else 0,
            recentResults = (existingStat.recentResults + isCorrect).takeLast(8),
            responseTimesMs = (existingStat.responseTimesMs + responseMs.coerceIn(150, 15_000)).takeLast(8)
        )
        val target = if (isCorrect) 1.0 else 0.0
        val updatedBias = (state.workingUserBias + 0.05 * (target - prompt.predictedRecall))
            .coerceIn(-1.0, 1.0)

        return state.copy(
            lastAnswerCorrect = isCorrect,
            totalAnswered = state.totalAnswered + 1,
            correctCount = state.correctCount + if (isCorrect) 1 else 0,
            comboCount = nextCombo,
            pointsEarned = state.pointsEarned + gainedPoints,
            workingTracker = nextTracker,
            workingStats = state.workingStats + (prompt.itemId to updatedStat),
            workingUserBias = updatedBias
        )
    }
}

@Composable
fun WarmupScreen(
    curriculum: Curriculum,
    completedIds: Set<String>,
    skillTracker: SkillTracker,
    itemStats: Map<String, WarmupItemStats>,
    userBias: Double,
    streakState: StreakState,
    reviewModel: ReviewModel,
    instrument: GuitarInstrument,
    soundEngine: PracticeSoundEngine,
    onSpeakTutor: ((String) -> Unit)? = null,
    onLogReviewEvent: ((WarmupReviewLogEntry) -> Unit)? = null,
    onSessionFinished: (WarmupCompletionPayload) -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    viewModel: WarmupViewModel = viewModel()
) {
    val uiState by viewModel.uiState.collectAsState()
    var hasEmittedCompletion by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        hasEmittedCompletion = false
        viewModel.handleIntent(
            WarmupIntent.InitializeSession(
                curriculum = curriculum,
                completedIds = completedIds,
                skillTracker = skillTracker,
                itemStats = itemStats,
                userBias = userBias,
                streakState = streakState,
                reviewModel = reviewModel
            )
        )
    }

    // Voice tutor warmup intro
    LaunchedEffect(uiState.durationSeconds, uiState.requiredCorrect, uiState.isRunning) {
        if (uiState.isRunning && uiState.totalAnswered == 0) {
            onSpeakTutor?.invoke(
                TutorScript.warmupIntro(
                    required = uiState.requiredCorrect,
                    seconds = uiState.durationSeconds
                )
            )
        }
    }

    // 1-second timer countdown
    LaunchedEffect(uiState.isRunning, uiState.isFinished) {
        while (uiState.isRunning && !uiState.isFinished) {
            delay(1_000L)
            viewModel.handleIntent(WarmupIntent.TickOneSecond)
        }
    }

    // Auto-advance after brief feedback pause
    LaunchedEffect(uiState.lastAnswerCorrect, uiState.currentPrompt?.id) {
        if (uiState.lastAnswerCorrect != null && !uiState.isFinished) {
            delay(FEEDBACK_HOLD_MS)
            viewModel.handleIntent(
                WarmupIntent.AdvanceToNextPrompt(
                    curriculum = curriculum,
                    completedIds = completedIds,
                    reviewModel = reviewModel
                )
            )
        }
    }

    // Persist completion payload once finished
    LaunchedEffect(uiState.isFinished) {
        if (uiState.isFinished && !hasEmittedCompletion) {
            hasEmittedCompletion = true
            val today = WarmupEngine.dayNumber()
            val result = WarmupDailyResult(
                day = today,
                passed = uiState.isPassed,
                skipped = uiState.wasSkipped,
                pointsEarned = uiState.pointsEarned,
                correct = uiState.correctCount,
                total = uiState.totalAnswered,
                required = uiState.requiredCorrect
            )
            onSessionFinished(
                WarmupCompletionPayload(
                    dailyResult = result,
                    updatedTracker = uiState.workingTracker,
                    updatedItemStats = uiState.workingStats,
                    updatedUserBias = uiState.workingUserBias,
                    updatedStreakState = uiState.workingStreak
                )
            )
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            soundEngine.stop()
        }
    }

    fun playPromptAudio(prompt: WarmupPrompt) {
        when (val content = prompt.content) {
            is WarmupPromptContent.TabToFret -> {
                soundEngine.playNote(
                    string = content.string,
                    fret = content.fret,
                    instrument = instrument
                )
            }
            is WarmupPromptContent.NoteNameStaff -> {
                soundEngine.playNote(
                    midi = (content.writtenMidi - 12).coerceIn(40, 84),
                    instrument = instrument
                )
            }
            is WarmupPromptContent.NoteNameTab -> {
                soundEngine.playNote(
                    string = content.string,
                    fret = content.fret,
                    instrument = instrument
                )
            }
            is WarmupPromptContent.ChordName -> {
                soundEngine.playChord(chord = content.chord, instrument = instrument)
            }
            is WarmupPromptContent.StrumPattern -> {
                val lesson = content.lessonId?.let { curriculum.lesson(it) }
                if (lesson != null) {
                    soundEngine.playLessonPreview(
                        lesson = lesson,
                        window = lesson.ticksInBar(0),
                        instrument = instrument
                    )
                } else {
                    val cChord = curriculum.chord("C") ?: curriculum.chords.first()
                    soundEngine.playChord(
                        chord = cChord,
                        stroke = content.strokes.firstOrNull() ?: "d",
                        instrument = instrument
                    )
                }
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
            // Top bar: Back + Timer Ring + Correct / Target + Combo + Skip
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    GuitarBackButton(onClick = onBack)
                    Column {
                        Text(
                            text = localized("Ôn bài mỗi ngày (Spaced Review AI)", "Daily Review (Spaced Review AI)"),
                            color = GuitarTheme.ink,
                            fontSize = 16.sp,
                            fontWeight = FontWeight.ExtraBold
                        )
                        Text(
                            text = localized("Mục tiêu: Đúng ${uiState.requiredCorrect} câu (≥ 70%) để giữ lửa chuỗi ngày", "Goal · Get ${uiState.requiredCorrect} answers right (≥ 70%) to keep your streak"),
                            color = GuitarTheme.inkSecondary,
                            fontSize = 11.sp
                        )
                    }
                }

                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    if (uiState.comboCount >= 2) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(3.dp),
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(GuitarTheme.tangerine.copy(alpha = 0.16f))
                                .padding(horizontal = 8.dp, vertical = 4.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.LocalFireDepartment,
                                contentDescription = null,
                                tint = GuitarTheme.tangerine,
                                modifier = Modifier.size(14.dp)
                            )
                            Text(
                                text = "x${uiState.comboCount}",
                                color = GuitarTheme.tangerine,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.ExtraBold
                            )
                        }
                    }

                    Row(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(GuitarTheme.mintSoft)
                            .border(1.dp, GuitarTheme.mint.copy(alpha = 0.25f), CircleShape)
                            .padding(horizontal = 10.dp, vertical = 5.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        SakuraIcon(
                            name = SakuraIconName.Check,
                            size = 13.dp,
                            tint = GuitarTheme.mint
                        )
                        Text(
                            text = localized("${uiState.correctCount}/${uiState.requiredCorrect} · +${uiState.pointsEarned} đ", "${uiState.correctCount}/${uiState.requiredCorrect} · +${uiState.pointsEarned} pts"),
                            color = GuitarTheme.mint,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.ExtraBold
                        )
                    }

                    // Countdown Ring Badge
                    Box(
                        modifier = Modifier.size(38.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        val frac = uiState.remainingSeconds.toFloat() / uiState.durationSeconds.coerceAtLeast(1).toFloat()
                        Canvas(modifier = Modifier.fillMaxSize()) {
                            drawCircle(
                                color = GuitarTheme.border,
                                style = Stroke(width = 4.dp.toPx())
                            )
                            drawArc(
                                color = if (uiState.remainingSeconds <= 10) GuitarTheme.coralRose else GuitarTheme.teal,
                                startAngle = -90f,
                                sweepAngle = 360f * frac,
                                useCenter = false,
                                style = Stroke(width = 4.dp.toPx(), cap = StrokeCap.Round)
                            )
                        }
                        Text(
                            text = "${uiState.remainingSeconds}",
                            color = GuitarTheme.ink,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Black
                        )
                    }
                }
            }

            if (uiState.isFinished) {
                val today = WarmupEngine.dayNumber()
                val last7 = uiState.workingStreak.last7DaysOn(today)
                val effStreak = uiState.workingStreak.effectiveStreakOn(today)

                GuitarCard(
                    modifier = Modifier
                        .fillMaxWidth()
                        .weight(1f),
                    padding = 16.dp
                ) {
                    Row(
                        modifier = Modifier.fillMaxSize(),
                        horizontalArrangement = Arrangement.spacedBy(16.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(
                            modifier = Modifier
                                .weight(0.5f)
                                .verticalScroll(rememberScrollState()),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            StreakFlameComposable(
                                streakDays = effStreak,
                                isActiveToday = uiState.isPassed,
                                size = if (isCompactHeight) 54.dp else 68.dp
                            )
                            Text(
                                text = if (uiState.isPassed) {
                                    localized("ĐẠT MỤC TIÊU ÔN TẬP HÔM NAY!", "DAILY REVIEW GOAL REACHED!")
                                } else {
                                    localized("HOÀN THÀNH LƯỢT ÔN NHANH", "QUICK REVIEW COMPLETE")
                                },
                                color = if (uiState.isPassed) GuitarTheme.mint else GuitarTheme.gold,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.ExtraBold
                            )
                            Text(
                                text = localized("Đúng ${uiState.correctCount}/${uiState.totalAnswered} câu (${uiState.accuracyPercent}%) · +${uiState.pointsEarned} điểm", "${uiState.correctCount}/${uiState.totalAnswered} correct (${uiState.accuracyPercent}%) · +${uiState.pointsEarned} points"),
                                color = GuitarTheme.ink,
                                fontSize = 17.sp,
                                fontWeight = FontWeight.Black,
                                textAlign = TextAlign.Center
                            )
                            Text(
                                text = localized("Chuỗi hiện tại: $effStreak ngày (Kỷ lục: ${uiState.workingStreak.longestStreak} ngày)", "Current streak: $effStreak days (Best: ${uiState.workingStreak.longestStreak} days)"),
                                color = GuitarTheme.inkSecondary,
                                fontSize = 12.sp
                            )
                        }

                        Column(
                            modifier = Modifier
                                .weight(0.5f)
                                .verticalScroll(rememberScrollState()),
                            verticalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            // 7-day flame row
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(GuitarTheme.surfaceRaised)
                                    .padding(10.dp),
                                horizontalArrangement = Arrangement.SpaceBetween
                            ) {
                                last7.forEachIndexed { idx, active ->
                                    Column(
                                        horizontalAlignment = Alignment.CenterHorizontally,
                                        verticalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        Icon(
                                            imageVector = Icons.Rounded.CheckCircle,
                                            contentDescription = null,
                                            tint = if (active) GuitarTheme.primary else GuitarTheme.borderStrong,
                                            modifier = Modifier.size(20.dp)
                                        )
                                        Text(
                                            text = localized(WARMUP_WEEKDAY_LABELS.getOrElse(idx) { "" },
                                                listOf("6d ago", "5d ago", "4d ago", "3d ago", "2d ago", "Yesterday", "Today").getOrElse(idx) { "" }),
                                            color = GuitarTheme.inkMuted,
                                            fontSize = 9.sp
                                        )
                                    }
                                }
                            }

                            GuitarTactileButton(
                                text = localized("Ôn thêm một lượt nữa", "Review another round"),
                                icon = Icons.Rounded.Refresh,
                                color = GuitarTheme.teal,
                                lipColor = Color(0xFF0F766E),
                                onClick = {
                                    hasEmittedCompletion = false
                                    viewModel.handleIntent(
                                        WarmupIntent.InitializeSession(
                                            curriculum = curriculum,
                                            completedIds = completedIds,
                                            skillTracker = uiState.workingTracker,
                                            itemStats = uiState.workingStats,
                                            userBias = uiState.workingUserBias,
                                            streakState = uiState.workingStreak,
                                            reviewModel = reviewModel
                                        )
                                    )
                                },
                                modifier = Modifier.fillMaxWidth()
                            )

                            GuitarTactileButton(
                                text = localized("Về màn hình Học", "Back to Learn"),
                                color = GuitarTheme.primary,
                                lipColor = GuitarTheme.primaryLip,
                                onClick = onBack,
                                modifier = Modifier.fillMaxWidth()
                            )
                        }
                    }
                }
            } else {
                val prompt = uiState.currentPrompt
                if (prompt != null) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f),
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        // Left 46%: Prompt Visual Card + Audio Preview
                        GuitarCard(
                            modifier = Modifier
                                .weight(0.46f)
                                .fillMaxHeight(),
                            padding = 12.dp
                        ) {
                            Column(
                                modifier = Modifier.fillMaxSize(),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.SpaceBetween
                            ) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween,
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(
                                        text = localizedSkillLabel(prompt.skill),
                                        color = GuitarTheme.teal,
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.ExtraBold,
                                        modifier = Modifier
                                            .clip(CircleShape)
                                            .background(GuitarTheme.teal.copy(alpha = 0.14f))
                                            .padding(horizontal = 9.dp, vertical = 3.dp)
                                    )

                                    Row(
                                        modifier = Modifier
                                            .defaultMinSize(minHeight = 44.dp)
                                            .clip(CircleShape)
                                            .background(GuitarTheme.sky.copy(alpha = 0.14f))
                                            .clickable { playPromptAudio(prompt) }
                                            .padding(horizontal = 12.dp, vertical = 6.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(5.dp)
                                    ) {
                                        Icon(
                                            imageVector = Icons.AutoMirrored.Rounded.VolumeUp,
                                            contentDescription = localized("Nghe mẫu", "Play reference"),
                                            tint = GuitarTheme.sky,
                                            modifier = Modifier.size(14.dp)
                                        )
                                        Text(
                                            text = localized("Nghe", "Listen"),
                                            color = GuitarTheme.sky,
                                            fontSize = 11.sp,
                                            fontWeight = FontWeight.Bold
                                        )
                                    }
                                }

                                when (val content = prompt.content) {
                                    is WarmupPromptContent.TabToFret -> {
                                        Text(
                                            text = localized("Chạm đúng dây & phím trên cần đàn cho nốt Tab này:", "Tap the string and fret shown in this TAB:"),
                                            color = GuitarTheme.ink,
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            textAlign = TextAlign.Center
                                        )
                                        SingleTabSnippetComposable(
                                            string = content.string,
                                            fret = content.fret,
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .height(if (isCompactHeight) 82.dp else 104.dp)
                                        )
                                    }

                                    is WarmupPromptContent.NoteNameStaff -> {
                                        Text(
                                            text = localized("Nốt trên khuông nhạc này tên là gì?", "What note is shown on the staff?"),
                                            color = GuitarTheme.ink,
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold
                                        )
                                        SingleStaffNoteComposable(
                                            writtenMidi = content.writtenMidi,
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .height(if (isCompactHeight) 82.dp else 104.dp)
                                        )
                                    }

                                    is WarmupPromptContent.NoteNameTab -> {
                                        Text(
                                            text = localized("Vị trí Tab (Dây ${content.string}, Phím ${content.fret}) là nốt gì?", "What note is at string ${content.string}, fret ${content.fret}?"),
                                            color = GuitarTheme.ink,
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            textAlign = TextAlign.Center
                                        )
                                        SingleTabSnippetComposable(
                                            string = content.string,
                                            fret = content.fret,
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .height(if (isCompactHeight) 82.dp else 104.dp)
                                        )
                                    }

                                    is WarmupPromptContent.ChordName -> {
                                        Text(
                                            text = localized("Sơ đồ này là hợp âm nào?", "Which chord does this diagram show?"),
                                            color = GuitarTheme.ink,
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold
                                        )
                                        ChordDiagramComposable(
                                            chord = content.chord,
                                            showFingers = true,
                                            modifier = Modifier.size(
                                                width = if (isCompactHeight) 92.dp else 112.dp,
                                                height = if (isCompactHeight) 104.dp else 128.dp
                                            )
                                        )
                                    }

                                    is WarmupPromptContent.StrumPattern -> {
                                        Text(
                                            text = localized("Chọn mẫu chiều quạt (↓/↑) khớp với tiết tấu này:", "Choose the strumming pattern (↓/↑) matching this rhythm:"),
                                            color = GuitarTheme.ink,
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.Bold,
                                            textAlign = TextAlign.Center
                                        )
                                        RhythmValuesRowComposable(
                                            values = content.rhythmValues,
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .height(if (isCompactHeight) 70.dp else 88.dp)
                                        )
                                    }
                                }

                                Text(
                                    text = localized("Xác suất nhớ AI dự đoán: ${(prompt.predictedRecall * 100.0).roundToInt()}%", "AI predicted recall: ${(prompt.predictedRecall * 100.0).roundToInt()}%"),
                                    color = GuitarTheme.inkMuted,
                                    fontSize = 10.sp
                                )
                            }
                        }

                        // Right 54%: Interactive Fretboard (TabToFret) OR 2x2 Option Grid
                        GuitarCard(
                            modifier = Modifier
                                .weight(0.54f)
                                .fillMaxHeight(),
                            padding = 12.dp
                        ) {
                            val tabToFretContent = prompt.content as? WarmupPromptContent.TabToFret
                            if (tabToFretContent != null) {
                                WarmupFretTargetPickerCanvas(
                                    maxFret = tabToFretContent.maxFret.coerceAtLeast(4),
                                    selectedPosition = uiState.selectedFretPosition,
                                    answerPosition = prompt.answerPosition,
                                    onTapPosition = { tapped ->
                                        if (uiState.lastAnswerCorrect != null) return@WarmupFretTargetPickerCanvas
                                        val rtMs = (System.currentTimeMillis() - uiState.promptShownEpochMs).toInt()
                                        val isRight = tapped == prompt.answerPosition
                                        soundEngine.playNote(
                                            string = tapped.string,
                                            fret = tapped.fret,
                                            instrument = instrument
                                        )
                                        onLogReviewEvent?.invoke(
                                            WarmupReviewLogEntry(
                                                itemId = prompt.itemId,
                                                skill = prompt.skill,
                                                kind = prompt.kind.rawValue,
                                                predictedRecall = prompt.predictedRecall,
                                                correct = isRight,
                                                responseTimeMs = rtMs
                                            )
                                        )
                                        onSpeakTutor?.invoke(
                                            if (isRight) TutorScript.correct(uiState.comboCount + 1)
                                            else TutorScript.wrong(prompt.hint)
                                        )
                                        viewModel.handleIntent(
                                            WarmupIntent.SubmitFretAnswer(
                                                position = tapped,
                                                responseMs = rtMs
                                            )
                                        )
                                    },
                                    modifier = Modifier.fillMaxSize()
                                )
                            } else {
                                Column(
                                    modifier = Modifier.fillMaxSize(),
                                    verticalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterVertically)
                                ) {
                                    val rows = prompt.options.chunked(2)
                                    rows.forEachIndexed { rIdx, rowOpts ->
                                        Row(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .weight(1f),
                                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                                        ) {
                                            rowOpts.forEachIndexed { cIdx, label ->
                                                val optIdx = rIdx * 2 + cIdx
                                                val answered = uiState.lastAnswerCorrect != null
                                                val isCorrectOpt = optIdx == prompt.answerIndex
                                                val isPicked = uiState.selectedOptionIndex == optIdx

                                                val bg = when {
                                                    !answered -> GuitarTheme.surfaceRaised
                                                    isCorrectOpt -> GuitarTheme.mint.copy(alpha = 0.20f)
                                                    isPicked -> GuitarTheme.coralRose.copy(alpha = 0.16f)
                                                    else -> GuitarTheme.surfaceRaised
                                                }
                                                val borderCol = when {
                                                    !answered -> GuitarTheme.borderStrong
                                                    isCorrectOpt -> GuitarTheme.mint
                                                    isPicked -> GuitarTheme.coralRose
                                                    else -> GuitarTheme.border
                                                }

                                                Box(
                                                    modifier = Modifier
                                                        .weight(1f)
                                                        .fillMaxHeight()
                                                        .clip(RoundedCornerShape(14.dp))
                                                        .background(bg)
                                                        .border(2.dp, borderCol, RoundedCornerShape(14.dp))
                                                        .clickable(enabled = !answered) {
                                                            val rtMs = (System.currentTimeMillis() - uiState.promptShownEpochMs).toInt()
                                                            val isRight = optIdx == prompt.answerIndex
                                                            playPromptAudio(prompt)
                                                            onLogReviewEvent?.invoke(
                                                                WarmupReviewLogEntry(
                                                                    itemId = prompt.itemId,
                                                                    skill = prompt.skill,
                                                                    kind = prompt.kind.rawValue,
                                                                    predictedRecall = prompt.predictedRecall,
                                                                    correct = isRight,
                                                                    responseTimeMs = rtMs
                                                                )
                                                            )
                                                            onSpeakTutor?.invoke(
                                                                if (isRight) TutorScript.correct(uiState.comboCount + 1)
                                                                else TutorScript.wrong(prompt.hint)
                                                            )
                                                            viewModel.handleIntent(
                                                                WarmupIntent.SubmitOptionAnswer(
                                                                    optionIndex = optIdx,
                                                                    responseMs = rtMs
                                                                )
                                                            )
                                                        }
                                                        .padding(8.dp),
                                                    contentAlignment = Alignment.Center
                                                ) {
                                                    Text(
                                                        text = localizedAnswerLabel(label),
                                                        color = GuitarTheme.ink,
                                                        fontSize = if (label.length > 6) 15.sp else 20.sp,
                                                        fontWeight = FontWeight.Black,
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
            }
        }
    }
}

@Composable
private fun WarmupFretTargetPickerCanvas(
    maxFret: Int,
    selectedPosition: FretPosition?,
    answerPosition: FretPosition?,
    onTapPosition: (FretPosition) -> Unit,
    modifier: Modifier = Modifier
) {
    var cellCenters by remember { mutableStateOf<List<Pair<FretPosition, Offset>>>(emptyList()) }
    val textPaint = remember {
        Paint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Typeface.create("sans-serif", Typeface.BOLD)
            textAlign = Paint.Align.CENTER
        }
    }

    Canvas(
        modifier = modifier.pointerInput(maxFret) {
            detectTapGestures { tap ->
                val hit = cellCenters.minByOrNull { (_, pt) ->
                    hypot(tap.x - pt.x, tap.y - pt.y)
                }
                if (hit != null && hypot(tap.x - hit.second.x, tap.y - hit.second.y) <= 48f) {
                    onTapPosition(hit.first)
                }
            }
        }
    ) {
        val w = size.width
        val h = size.height
        val openColW = w * 0.14f
        val nutX = openColW
        val boardW = w - nutX - 8.dp.toPx()
        val topY = 12.dp.toPx()
        val botY = h - 22.dp.toPx()
        val boardH = (botY - topY).coerceAtLeast(40f)
        val fretCols = maxFret.coerceIn(4, 12)
        val fretStep = boardW / fretCols.toFloat()

        // Rosewood neck
        drawRoundRect(
            color = Color(0xFF3B2418),
            topLeft = Offset(nutX, topY),
            size = Size(boardW, boardH),
            cornerRadius = CornerRadius(8.dp.toPx())
        )
        // Nut
        drawRoundRect(
            color = Color(0xFFF5ECD8),
            topLeft = Offset(nutX - 3.dp.toPx(), topY),
            size = Size(6.dp.toPx(), boardH),
            cornerRadius = CornerRadius(2.dp.toPx())
        )

        textPaint.color = GuitarTheme.inkMuted.toArgb()
        textPaint.textSize = 10.sp.toPx()
        drawContext.canvas.nativeCanvas.drawText(localized("Buông (0)", "Open (0)"), nutX * 0.5f, h - 4.dp.toPx(), textPaint)

        for (fret in 1..fretCols) {
            val fx = nutX + fret * fretStep
            drawLine(
                color = Color(0xFFC9C3B5),
                start = Offset(fx, topY),
                end = Offset(fx, botY),
                strokeWidth = 2.dp.toPx()
            )
            drawContext.canvas.nativeCanvas.drawText(
                localized("P$fret", "F$fret"),
                fx - fretStep * 0.5f,
                h - 4.dp.toPx(),
                textPaint
            )
        }

        val padY = boardH * 0.11f
        val stringYs = FloatArray(6) { idx ->
            topY + padY + (boardH - 2f * padY) * (idx / 5f)
        }
        for (s in 1..6) {
            val y = stringYs[s - 1]
            drawLine(
                color = if (s >= 4) Color(0xFFD6A15C) else Color(0xFFE5E7EB),
                start = Offset(nutX, y),
                end = Offset(nutX + boardW, y),
                strokeWidth = (1.2f + (s - 1) * 0.3f).dp.toPx()
            )
        }

        val centers = ArrayList<Pair<FretPosition, Offset>>(6 * (fretCols + 1))
        for (s in 1..6) {
            val y = stringYs[s - 1]
            for (f in 0..fretCols) {
                val x = if (f == 0) nutX * 0.5f else nutX + (f - 0.5f) * fretStep
                val pos = FretPosition(s, f)
                val pt = Offset(x, y)
                centers.add(pos to pt)

                val isAnswered = selectedPosition != null
                val isCorrectTarget = isAnswered && pos == answerPosition
                val isWrongTap = isAnswered && pos == selectedPosition && selectedPosition != answerPosition

                when {
                    isCorrectTarget -> {
                        drawCircle(color = GuitarTheme.mint, radius = 12.dp.toPx(), center = pt)
                    }
                    isWrongTap -> {
                        drawCircle(color = GuitarTheme.coralRose, radius = 12.dp.toPx(), center = pt)
                    }
                    f == 0 -> {
                        drawCircle(
                            color = GuitarTheme.borderStrong,
                            radius = 7.dp.toPx(),
                            center = pt,
                            style = Stroke(width = 1.5.dp.toPx())
                        )
                    }
                }
            }
        }
        cellCenters = centers
    }
}
