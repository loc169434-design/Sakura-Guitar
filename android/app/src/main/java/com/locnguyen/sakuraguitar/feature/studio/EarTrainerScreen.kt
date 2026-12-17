package com.locnguyen.sakuraguitar.feature.studio

import com.locnguyen.sakuraguitar.ui.localized
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.core.model.ChordShape
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.Hand3DPoseEngine
import com.locnguyen.sakuraguitar.core.model.Pitch
import com.locnguyen.sakuraguitar.core.progression.EarQuestion
import com.locnguyen.sakuraguitar.core.progression.EarTrainerEngine
import com.locnguyen.sakuraguitar.core.progression.EarTrainingMode
import com.locnguyen.sakuraguitar.core.progression.StarProgressStore
import com.locnguyen.sakuraguitar.core.progression.TutorScript
import com.locnguyen.sakuraguitar.ui.ChordDiagramComposable
import com.locnguyen.sakuraguitar.ui.GuitarBackButton
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.PulsingPlayButton
import com.locnguyen.sakuraguitar.ui.StarRow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlin.math.roundToInt

private const val QUESTIONS_PER_EAR_ROUND = 8

sealed interface EarTrainerIntent {
    data class StartRound(
        val mode: EarTrainingMode,
        val chords: List<ChordShape>
    ) : EarTrainerIntent

    data class SelectAnswer(val optionIndex: Int) : EarTrainerIntent
    data object NextQuestion : EarTrainerIntent
}

data class EarTrainerUiState(
    val selectedMode: EarTrainingMode = EarTrainingMode.CHORD_QUALITY,
    val questions: List<EarQuestion> = emptyList(),
    val currentIndex: Int = 0,
    val selectedOptionIndex: Int? = null,
    val correctCount: Int = 0,
    val comboCount: Int = 0,
    val isRoundFinished: Boolean = false
) {
    val currentQuestion: EarQuestion?
        get() = questions.getOrNull(currentIndex)

    val accuracyRatio: Double
        get() = if (questions.isEmpty()) 0.0 else correctCount.toDouble() / questions.size.toDouble()

    val accuracyPercent: Int
        get() = (accuracyRatio * 100.0).roundToInt()

    val earnedStars: Int
        get() = StarProgressStore.starsForAccuracy(accuracyRatio)
}

class EarTrainerViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(EarTrainerUiState())
    val uiState: StateFlow<EarTrainerUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: EarTrainerIntent) {
        when (intent) {
            is EarTrainerIntent.StartRound -> {
                val generated = EarTrainerEngine.makeRound(
                    mode = intent.mode,
                    chords = intent.chords,
                    count = QUESTIONS_PER_EAR_ROUND,
                    allowQualityRepeats = true
                )
                _uiState.update {
                    it.copy(
                        selectedMode = intent.mode,
                        questions = generated,
                        currentIndex = 0,
                        selectedOptionIndex = null,
                        correctCount = 0,
                        comboCount = 0,
                        isRoundFinished = false
                    )
                }
            }

            is EarTrainerIntent.SelectAnswer -> {
                _uiState.update { state ->
                    if (state.selectedOptionIndex != null) return@update state
                    val q = state.currentQuestion ?: return@update state
                    val isCorrect = intent.optionIndex == q.answerIndex
                    state.copy(
                        selectedOptionIndex = intent.optionIndex,
                        correctCount = if (isCorrect) state.correctCount + 1 else state.correctCount,
                        comboCount = if (isCorrect) state.comboCount + 1 else 0
                    )
                }
            }

            EarTrainerIntent.NextQuestion -> {
                _uiState.update { state ->
                    if (state.currentIndex + 1 >= state.questions.size) {
                        state.copy(isRoundFinished = true)
                    } else {
                        state.copy(
                            currentIndex = state.currentIndex + 1,
                            selectedOptionIndex = null
                        )
                    }
                }
            }
        }
    }
}

@Composable
fun EarTrainerScreen(
    curriculum: Curriculum,
    instrument: GuitarInstrument,
    bestEarPercent: Int,
    onRecordBestEarPercent: (Int, String, Int, Int) -> Unit,
    onSpeakTutor: ((String) -> Unit)? = null,
    soundEngine: PracticeSoundEngine,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    viewModel: EarTrainerViewModel = viewModel()
) {
    val uiState by viewModel.uiState.collectAsState()

    fun playEarPrompt(question: EarQuestion?) {
        val q = question ?: return
        val chordName = q.chordName
        if (chordName != null) {
            val shape = curriculum.chord(chordName)
            if (shape != null) {
                soundEngine.playChord(chord = shape, instrument = instrument)
            }
        } else if (q.firstMidi != null && q.secondMidi != null) {
            soundEngine.playInterval(
                firstMidi = q.firstMidi,
                secondMidi = q.secondMidi,
                harmonic = q.harmonic,
                instrument = instrument
            )
        }
    }

    LaunchedEffect(curriculum) {
        if (uiState.questions.isEmpty()) {
            viewModel.handleIntent(
                EarTrainerIntent.StartRound(
                    mode = EarTrainingMode.CHORD_QUALITY,
                    chords = curriculum.chords
                )
            )
        }
    }

    // Auto-play audio prompt whenever a new question appears
    LaunchedEffect(uiState.currentQuestion?.id, uiState.selectedMode, uiState.isRoundFinished) {
        if (!uiState.isRoundFinished) {
            playEarPrompt(uiState.currentQuestion)
        }
    }

    LaunchedEffect(uiState.isRoundFinished) {
        if (uiState.isRoundFinished && uiState.questions.isNotEmpty()) {
            onRecordBestEarPercent(
                uiState.accuracyPercent,
                uiState.selectedMode.skillKey,
                uiState.correctCount,
                uiState.questions.size
            )
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            soundEngine.stop()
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
            // Top bar: Back + Title + 3 Mode Tabs + Combo Flame Pill
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    GuitarBackButton(onClick = onBack)

                    Text(
                        text = localized("Luyện tai nghe", "Ear training"),
                        color = GuitarTheme.ink,
                        fontSize = 17.sp,
                        fontWeight = FontWeight.ExtraBold
                    )

                    EarTrainingMode.entries.forEach { mode ->
                        GuitarPillButton(
                            text = mode.title,
                            isSelected = uiState.selectedMode == mode,
                            accent = GuitarTheme.mint,
                            onClick = {
                                viewModel.handleIntent(
                                    EarTrainerIntent.StartRound(
                                        mode = mode,
                                        chords = curriculum.chords
                                    )
                                )
                            }
                        )
                    }
                }

                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    if (uiState.comboCount >= 2) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(3.dp),
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(GuitarTheme.tangerine.copy(alpha = 0.16f))
                                .padding(horizontal = 9.dp, vertical = 4.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.LocalFireDepartment,
                                contentDescription = null,
                                tint = GuitarTheme.tangerine,
                                modifier = Modifier.size(14.dp)
                            )
                            Text(
                                text = "Combo x${uiState.comboCount}",
                                color = GuitarTheme.tangerine,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.ExtraBold
                            )
                        }
                    }

                    Text(
                        text = localized("Câu ${(uiState.currentIndex + 1).coerceAtMost(QUESTIONS_PER_EAR_ROUND)}/$QUESTIONS_PER_EAR_ROUND", "Question ${(uiState.currentIndex + 1).coerceAtMost(QUESTIONS_PER_EAR_ROUND)}/$QUESTIONS_PER_EAR_ROUND"),
                        color = GuitarTheme.inkSecondary,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold
                    )
                }
            }

            LinearProgressIndicator(
                progress = {
                    if (uiState.questions.isEmpty()) 0f
                    else (uiState.currentIndex + 1).toFloat() / uiState.questions.size.toFloat()
                },
                color = GuitarTheme.mint,
                trackColor = GuitarTheme.border,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(6.dp)
                    .clip(CircleShape)
            )

            if (uiState.isRoundFinished) {
                // 3-Star Round Summary Card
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
                        verticalArrangement = Arrangement.spacedBy(10.dp, Alignment.CenterVertically)
                    ) {
                        Text(
                            text = localized("KẾT QUẢ LUYỆN TAI NGHE · ${uiState.selectedMode.title.uppercase()}", "EAR TRAINING · ${uiState.selectedMode.title.uppercase()}"),
                            color = GuitarTheme.teal,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.ExtraBold
                        )
                        StarRow(earned = uiState.earnedStars, max = 3, starSize = 36.dp)
                        Text(
                            text = localized("Đúng ${uiState.correctCount}/${uiState.questions.size} câu (${uiState.accuracyPercent}%)", "${uiState.correctCount}/${uiState.questions.size} correct (${uiState.accuracyPercent}%)"),
                            color = GuitarTheme.ink,
                            fontSize = 24.sp,
                            fontWeight = FontWeight.Black
                        )
                        Text(
                            text = localized("Thành tích tốt nhất: ${maxOf(bestEarPercent, uiState.accuracyPercent)}%", "Best · ${maxOf(bestEarPercent, uiState.accuracyPercent)}%"),
                            color = GuitarTheme.inkSecondary,
                            fontSize = 13.sp
                        )
                        GuitarTactileButton(
                            text = localized("Luyện vòng mới (8 câu)", "New round (8 questions)"),
                            icon = Icons.Rounded.Refresh,
                            color = GuitarTheme.primary,
                            lipColor = GuitarTheme.primaryLip,
                            onClick = {
                                viewModel.handleIntent(
                                    EarTrainerIntent.StartRound(
                                        mode = uiState.selectedMode,
                                        chords = curriculum.chords
                                    )
                                )
                            }
                        )
                    }
                }
            } else {
                val question = uiState.currentQuestion
                if (question != null) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f),
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        // Left Column: Pulsing Speaker + Reveal Diagram / Notes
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
                                    text = question.prompt,
                                    color = GuitarTheme.ink,
                                    fontSize = 16.sp,
                                    fontWeight = FontWeight.ExtraBold,
                                    textAlign = TextAlign.Center
                                )

                                PulsingPlayButton(
                                    onClick = { playEarPrompt(question) },
                                    size = if (isCompactHeight) 62.dp else 76.dp,
                                    color = GuitarTheme.teal,
                                    icon = Icons.AutoMirrored.Rounded.VolumeUp
                                )

                                Text(
                                    text = localized("Chạm loa để nghe lại âm thanh đàn ${instrument.title}", "Tap the speaker to hear the ${instrument.title} guitar again"),
                                    color = GuitarTheme.inkMuted,
                                    fontSize = 11.sp
                                )

                                // Reveal Card once answered
                                if (uiState.selectedOptionIndex != null) {
                                    val chordShape = question.chordName?.let { curriculum.chord(it) }
                                    if (chordShape != null) {
                                        Row(
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                                            modifier = Modifier
                                                .clip(RoundedCornerShape(12.dp))
                                                .background(GuitarTheme.surfaceRaised)
                                                .padding(8.dp)
                                        ) {
                                            ChordDiagramComposable(
                                                chord = chordShape,
                                                showFingers = true,
                                                modifier = Modifier.size(width = 58.dp, height = 68.dp)
                                            )
                                            Column {
                                                Text(
                                                    text = Hand3DPoseEngine.chordDisplayName(chordShape.name),
                                                    color = GuitarTheme.ink,
                                                    fontSize = 13.sp,
                                                    fontWeight = FontWeight.ExtraBold
                                                )
                                                Text(
                                                    text = localized("Đáp án: ${question.options[question.answerIndex]}", "Answer · ${question.options[question.answerIndex]}"),
                                                    color = GuitarTheme.mint,
                                                    fontSize = 12.sp,
                                                    fontWeight = FontWeight.Bold
                                                )
                                            }
                                        }
                                    } else if (question.firstMidi != null && question.secondMidi != null) {
                                        Text(
                                            text = localized("2 nốt vừa vang: ${Pitch.name(question.firstMidi)} → ${Pitch.name(question.secondMidi)}", "You heard ${Pitch.name(question.firstMidi)} → ${Pitch.name(question.secondMidi)}"),
                                            color = GuitarTheme.teal,
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.ExtraBold
                                        )
                                    }
                                }
                            }
                        }

                        // Right Column: Answer Buttons + Next CTA
                        GuitarCard(
                            modifier = Modifier
                                .weight(0.54f)
                                .fillMaxHeight(),
                            padding = 12.dp
                        ) {
                            Column(
                                modifier = Modifier
                                    .fillMaxSize()
                                    .verticalScroll(rememberScrollState()),
                                verticalArrangement = Arrangement.SpaceBetween
                            ) {
                                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                    question.options.forEachIndexed { optIdx, label ->
                                        val selected = uiState.selectedOptionIndex
                                        val isAnswered = selected != null
                                        val isCorrectOption = optIdx == question.answerIndex
                                        val isPicked = selected == optIdx

                                        val bg = when {
                                            !isAnswered -> GuitarTheme.surfaceRaised
                                            isCorrectOption -> GuitarTheme.mint.copy(alpha = 0.18f)
                                            isPicked -> GuitarTheme.coralRose.copy(alpha = 0.16f)
                                            else -> GuitarTheme.surfaceRaised
                                        }
                                        val borderCol = when {
                                            !isAnswered -> GuitarTheme.borderStrong
                                            isCorrectOption -> GuitarTheme.mint
                                            isPicked -> GuitarTheme.coralRose
                                            else -> GuitarTheme.border
                                        }

                                        Box(
                                            modifier = Modifier
                                                .fillMaxWidth()
                                                .defaultMinSize(minHeight = 44.dp)
                                                .clip(RoundedCornerShape(14.dp))
                                                .background(bg)
                                                .border(2.dp, borderCol, RoundedCornerShape(14.dp))
                                                .clickable(enabled = !isAnswered) {
                                                    val right = optIdx == question.answerIndex
                                                    viewModel.handleIntent(EarTrainerIntent.SelectAnswer(optIdx))
                                                    val line = if (right) {
                                                        TutorScript.correct(
                                                            streak = uiState.comboCount + 1,
                                                            seed = uiState.currentIndex
                                                        )
                                                    } else {
                                                        TutorScript.wrong(
                                                            hint = localized("Đáp án là ${question.options[question.answerIndex]}", "The answer is ${question.options[question.answerIndex]}"),
                                                            seed = uiState.currentIndex
                                                        )
                                                    }
                                                    onSpeakTutor?.invoke(line)
                                                }
                                                .padding(vertical = if (isCompactHeight) 10.dp else 14.dp, horizontal = 14.dp),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Text(
                                                text = label,
                                                color = GuitarTheme.ink,
                                                fontSize = 16.sp,
                                                fontWeight = FontWeight.ExtraBold
                                            )
                                        }
                                    }
                                }

                                if (uiState.selectedOptionIndex != null) {
                                    Spacer(modifier = Modifier.height(6.dp))
                                    GuitarTactileButton(
                                        text = if (uiState.currentIndex + 1 >= uiState.questions.size) {
                                            localized("Xem kết quả vòng tập", "See results")
                                        } else {
                                            localized("Câu tiếp theo", "Next question")
                                        },
                                        icon = Icons.AutoMirrored.Rounded.ArrowForward,
                                        color = GuitarTheme.primary,
                                        lipColor = GuitarTheme.primaryLip,
                                        onClick = {
                                            viewModel.handleIntent(EarTrainerIntent.NextQuestion)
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
