package com.loctandev.sakuraguitar.feature.program

import com.loctandev.sakuraguitar.ui.localized

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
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
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Tune
import androidx.compose.material3.Icon
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import com.loctandev.sakuraguitar.core.model.Curriculum
import com.loctandev.sakuraguitar.core.model.CurriculumItem
import com.loctandev.sakuraguitar.core.model.DifficultyTier
import com.loctandev.sakuraguitar.core.progression.AchievementBadge
import com.loctandev.sakuraguitar.core.progression.AchievementEngine
import com.loctandev.sakuraguitar.core.progression.LessonArtwork
import com.loctandev.sakuraguitar.core.progression.ProgramPlan
import com.loctandev.sakuraguitar.core.progression.SkillTracker
import com.loctandev.sakuraguitar.core.progression.StreakState
import com.loctandev.sakuraguitar.core.progression.WarmupEngine
import com.loctandev.sakuraguitar.feature.studio.AchievementBadgeCard
import com.loctandev.sakuraguitar.feature.warmup.localizedSkillLabel
import com.loctandev.sakuraguitar.ui.GuitarBackButton
import com.loctandev.sakuraguitar.ui.GuitarCard
import com.loctandev.sakuraguitar.ui.GuitarNotice
import com.loctandev.sakuraguitar.ui.GuitarPillButton
import com.loctandev.sakuraguitar.ui.GuitarTactileButton
import com.loctandev.sakuraguitar.ui.GuitarTheme
import com.loctandev.sakuraguitar.ui.LessonArtComposable
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlin.math.roundToInt

// iOS Calendar.weekday mapping: 2=Mon .. 7=Sat, 1=Sun
private val WEEKDAY_OPTIONS: List<Pair<Int, String>> = listOf(
    2 to "T2",
    3 to "T3",
    4 to "T4",
    5 to "T5",
    6 to "T6",
    7 to "T7",
    1 to "CN"
)

private val PROGRAM_LENGTH_OPTIONS = listOf(60, 90)
private val SESSION_MINUTE_OPTIONS = listOf(10, 20, 30)

sealed interface ProgramIntent {
    data class SyncPlan(val plan: ProgramPlan) : ProgramIntent
    data object ToggleConfigEditor : ProgramIntent
    data class SetProgramLength(val days: Int) : ProgramIntent
    data class SetSessionMinutes(val minutes: Int) : ProgramIntent
    data class ToggleWeekday(val iosWeekday: Int) : ProgramIntent
    data class SetStartLevel(val level: Int) : ProgramIntent
}

data class ProgramUiState(
    val plan: ProgramPlan = ProgramPlan(),
    val shouldShowConfigEditor: Boolean = false
)

class ProgramViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(ProgramUiState())
    val uiState: StateFlow<ProgramUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: ProgramIntent) {
        when (intent) {
            is ProgramIntent.SyncPlan -> {
                _uiState.update { it.copy(plan = intent.plan) }
            }

            ProgramIntent.ToggleConfigEditor -> {
                _uiState.update { it.copy(shouldShowConfigEditor = !it.shouldShowConfigEditor) }
            }

            is ProgramIntent.SetProgramLength -> {
                _uiState.update {
                    it.copy(plan = it.plan.copy(length = if (intent.days == 60) 60 else 90))
                }
            }

            is ProgramIntent.SetSessionMinutes -> {
                _uiState.update {
                    it.copy(plan = it.plan.copy(minutes = intent.minutes))
                }
            }

            is ProgramIntent.ToggleWeekday -> {
                _uiState.update { state ->
                    val current = state.plan.weekdays
                    val next = if (current.contains(intent.iosWeekday) && current.size > 1) {
                        current - intent.iosWeekday
                    } else {
                        current + intent.iosWeekday
                    }
                    state.copy(plan = state.plan.copy(weekdays = next))
                }
            }

            is ProgramIntent.SetStartLevel -> {
                val lvl = intent.level.coerceIn(0, 3)
                _uiState.update {
                    it.copy(
                        plan = it.plan.copy(
                            level = lvl,
                            startStage = ProgramPlan.startStageForLevel(lvl),
                            pointer = 0
                        )
                    )
                }
            }
        }
    }
}

@Composable
fun ProgramScreen(
    curriculum: Curriculum,
    programPlan: ProgramPlan,
    skillTracker: SkillTracker,
    completedIds: Set<String>,
    streakState: StreakState,
    bestChordCpm: Int,
    bestEarPercent: Int,
    onSavePlan: (ProgramPlan) -> Unit,
    onOpenCurriculumItem: (String) -> Unit,
    onOpenPlacementTest: () -> Unit,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    viewModel: ProgramViewModel = viewModel()
) {
    val uiState by viewModel.uiState.collectAsState()

    LaunchedEffect(programPlan) {
        viewModel.handleIntent(ProgramIntent.SyncPlan(programPlan))
    }

    val plan = uiState.plan
    val todaySession = plan.todaySession(tracker = skillTracker, curriculum = curriculum)
    val currentStageIdx = plan.currentStageIndex(curriculum)
    val behindSessions = plan.behindCount()
    val scheduledSet = plan.scheduledDays().toHashSet()
    val currentDayOffset = plan.dayIndex() ?: 0

    val todayNumber = WarmupEngine.dayNumber()
    val achievements: List<AchievementBadge> = AchievementEngine.evaluate(
        completed = completedIds,
        curriculum = curriculum,
        streakDays = streakState.effectiveStreakOn(todayNumber),
        longestStreak = streakState.longestStreak,
        bestChordCpm = bestChordCpm,
        bestEarPercent = bestEarPercent
    )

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
            // Top bar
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
                            text = localized("Lộ trình ${plan.length} ngày · ${DifficultyTier.fromLevel(plan.level).title}", "${plan.length}-day plan · ${DifficultyTier.fromLevel(plan.level).title}"),
                            color = GuitarTheme.ink,
                            fontSize = 17.sp,
                            fontWeight = FontWeight.ExtraBold
                        )
                        Text(
                            text = localized("${plan.minutes} phút/buổi · Đã xong ${plan.completedDays.size} ngày · Giai đoạn $currentStageIdx/12", "${plan.minutes} min/session · ${plan.completedDays.size} days completed · Stage $currentStageIdx/12"),
                            color = GuitarTheme.inkSecondary,
                            fontSize = 11.sp
                        )
                    }
                }

                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    GuitarPillButton(
                        text = localized("Kiểm tra xếp lớp", "Placement test"),
                        isSelected = false,
                        accent = GuitarTheme.sky,
                        onClick = onOpenPlacementTest
                    )
                    GuitarPillButton(
                        text = if (uiState.shouldShowConfigEditor) localized("Lưu lịch tập", "Save schedule") else localized("Chỉnh lịch tập", "Edit schedule"),
                        icon = Icons.Rounded.Tune,
                        isSelected = uiState.shouldShowConfigEditor,
                        accent = GuitarTheme.teal,
                        onClick = {
                            if (uiState.shouldShowConfigEditor) {
                                onSavePlan(uiState.plan)
                            }
                            viewModel.handleIntent(ProgramIntent.ToggleConfigEditor)
                        }
                    )
                }
            }

            // Optional Schedule Configurator Banner
            if (uiState.shouldShowConfigEditor) {
                GuitarCard(
                    modifier = Modifier.fillMaxWidth(),
                    padding = 10.dp
                ) {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Text(localized("Thời lượng:", "Duration"), color = GuitarTheme.inkSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            PROGRAM_LENGTH_OPTIONS.forEach { len ->
                                GuitarPillButton(
                                    text = localized("$len ngày", "$len days"),
                                    isSelected = plan.length == len,
                                    accent = GuitarTheme.teal,
                                    onClick = {
                                        viewModel.handleIntent(ProgramIntent.SetProgramLength(len))
                                    }
                                )
                            }

                            Text(localized("Mỗi buổi:", "Per session"), color = GuitarTheme.inkSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            SESSION_MINUTE_OPTIONS.forEach { mins ->
                                GuitarPillButton(
                                    text = localized("$mins phút", "$mins min"),
                                    isSelected = plan.minutes == mins,
                                    accent = GuitarTheme.gold,
                                    onClick = {
                                        viewModel.handleIntent(ProgramIntent.SetSessionMinutes(mins))
                                    }
                                )
                            }

                            Text(localized("Cấp bắt đầu:", "Starting level"), color = GuitarTheme.inkSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            DifficultyTier.entries.forEach { tier ->
                                GuitarPillButton(
                                    text = tier.shortTitle,
                                    isSelected = plan.level == tier.level,
                                    accent = GuitarTheme.lavender,
                                    onClick = {
                                        viewModel.handleIntent(ProgramIntent.SetStartLevel(tier.level))
                                    }
                                )
                            }
                        }

                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Text(localized("Ngày tập trong tuần:", "Practice days"), color = GuitarTheme.inkSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                            WEEKDAY_OPTIONS.forEach { (wd, label) ->
                                GuitarPillButton(
                                    text = localized(label, when (wd) {
                                        2 -> "Mon"
                                        3 -> "Tue"
                                        4 -> "Wed"
                                        5 -> "Thu"
                                        6 -> "Fri"
                                        7 -> "Sat"
                                        else -> "Sun"
                                    }),
                                    isSelected = plan.weekdays.contains(wd),
                                    accent = GuitarTheme.primary,
                                    onClick = {
                                        viewModel.handleIntent(ProgramIntent.ToggleWeekday(wd))
                                    }
                                )
                            }
                        }
                    }
                }
            }

            // Main 2-Column Landscape Layout
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Left Column: Today's AI Session + Calendar Heatmap + Skill Mastery Bars
                Column(
                    modifier = Modifier
                        .weight(0.50f)
                        .fillMaxHeight()
                        .verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    if (behindSessions > 0) {
                        GuitarNotice(
                            text = localized("Bạn đang chậm $behindSessions buổi so với lịch — Sakura AI đã tự động gộp bài ôn bù nhẹ nhàng cho hôm nay.", "You are $behindSessions sessions behind schedule. Sakura AI has combined a gentle review for today."),
                            accent = GuitarTheme.gold
                        )
                    }

                    // Today's AI Session Card
                    GuitarCard(
                        modifier = Modifier.fillMaxWidth(),
                        padding = 12.dp
                    ) {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(
                                text = localized("BUỔI TẬP HÔM NAY (NGÀY ${currentDayOffset + 1}/${plan.length})", "TODAY’S PRACTICE (DAY ${currentDayOffset + 1}/${plan.length})"),
                                color = GuitarTheme.teal,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.ExtraBold
                            )

                            if (todaySession == null) {
                                Text(
                                    text = localized("Chúc mừng! Bạn đã hoàn thành toàn bộ giáo trình trong lộ trình.", "Congratulations! You have completed every lesson in your plan."),
                                    color = GuitarTheme.ink,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            } else {
                                todaySession.items.forEach { itemId ->
                                    val item = curriculum.item(itemId)
                                    val roleBadge = when (itemId) {
                                        todaySession.remedialItem -> localized("Ôn củng cố", "Reinforcement") to GuitarTheme.gold
                                        todaySession.reviewItem -> localized("Ôn nhắc lại", "Review") to GuitarTheme.sky
                                        else -> localized("Bài mới", "New lesson") to GuitarTheme.mint
                                    }
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .defaultMinSize(minHeight = 44.dp)
                                            .clip(RoundedCornerShape(10.dp))
                                            .background(GuitarTheme.surfaceRaised)
                                            .border(1.dp, GuitarTheme.border, RoundedCornerShape(10.dp))
                                            .clickable { onOpenCurriculumItem(itemId) }
                                            .padding(horizontal = 10.dp, vertical = 8.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.SpaceBetween
                                    ) {
                                        Column(modifier = Modifier.weight(1f)) {
                                            Text(
                                                text = roleBadge.first,
                                                color = roleBadge.second,
                                                fontSize = 10.sp,
                                                fontWeight = FontWeight.ExtraBold
                                            )
                                            Text(
                                                text = item?.title ?: itemId,
                                                color = GuitarTheme.ink,
                                                fontSize = 13.sp,
                                                fontWeight = FontWeight.Bold,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                        }
                                        Icon(
                                            imageVector = Icons.Rounded.PlayArrow,
                                            contentDescription = localized("Tập ngay", "Practice now"),
                                            tint = GuitarTheme.primary
                                        )
                                    }
                                }

                                GuitarTactileButton(
                                    text = localized("Hoàn thành buổi tập hôm nay", "Complete today’s practice"),
                                    icon = Icons.Rounded.Check,
                                    color = GuitarTheme.primary,
                                    lipColor = GuitarTheme.primaryLip,
                                    onClick = {
                                        val scores = todaySession.items.associateWith { 0.85 }
                                        val updated = plan.complete(
                                            session = todaySession,
                                            results = scores,
                                            curriculum = curriculum
                                        )
                                        viewModel.handleIntent(ProgramIntent.SyncPlan(updated))
                                        onSavePlan(updated)
                                    },
                                    modifier = Modifier.fillMaxWidth()
                                )
                            }
                        }
                    }

                    // 28-Day Rolling Heatmap Strip
                    GuitarCard(
                        modifier = Modifier.fillMaxWidth(),
                        padding = 12.dp
                    ) {
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.CalendarMonth,
                                    contentDescription = null,
                                    tint = GuitarTheme.teal,
                                    modifier = Modifier.size(16.dp)
                                )
                                Text(
                                    text = localized("Lịch nhiệt độ 4 tuần gần nhất", "Activity over the last 4 weeks"),
                                    color = GuitarTheme.ink,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.ExtraBold
                                )
                            }

                            val windowStart = (currentDayOffset - 13).coerceAtLeast(0)
                            val daysWindow = (windowStart until minOf(plan.length, windowStart + 28)).toList()
                            daysWindow.chunked(14).forEach { rowDays ->
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                                ) {
                                    rowDays.forEach { dIdx ->
                                        val isDone = plan.completedDays.contains(dIdx)
                                        val isToday = dIdx == currentDayOffset
                                        val isScheduled = scheduledSet.contains(dIdx)
                                        val cellColor = when {
                                            isDone -> GuitarTheme.primary
                                            isToday -> GuitarTheme.gold.copy(alpha = 0.45f)
                                            isScheduled -> GuitarTheme.teal.copy(alpha = 0.18f)
                                            else -> GuitarTheme.surfaceRaised
                                        }
                                        Box(
                                            modifier = Modifier
                                                .weight(1f)
                                                .height(22.dp)
                                                .clip(RoundedCornerShape(5.dp))
                                                .background(cellColor)
                                                .border(
                                                    width = if (isToday) 1.5.dp else 0.5.dp,
                                                    color = if (isToday) GuitarTheme.ink else GuitarTheme.border,
                                                    shape = RoundedCornerShape(5.dp)
                                                ),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Text(
                                                text = "${dIdx + 1}",
                                                color = if (isDone) Color.White else GuitarTheme.inkSecondary,
                                                fontSize = 9.sp,
                                                fontWeight = FontWeight.Bold
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Skill Mastery Bars
                    GuitarCard(
                        modifier = Modifier.fillMaxWidth(),
                        padding = 12.dp
                    ) {
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(
                                text = localized("Độ thuần thục 11 kỹ năng Guitar", "Mastery of 11 guitar skills"),
                                color = GuitarTheme.ink,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.ExtraBold
                            )
                            val skills = listOf(
                                "openStrings", "fretNotes", "openChords", "chordChanges",
                                "strumming", "rhythm", "tabReading", "sheetReading",
                                "fingerpicking", "melody", "barreChords"
                            )
                            skills.forEach { sk ->
                                val lvl = skillTracker.level(sk).coerceIn(0.0, 1.0)
                                val pct = (lvl * 100.0).roundToInt()
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Text(
                                        text = localizedSkillLabel(sk),
                                        color = GuitarTheme.inkSecondary,
                                        fontSize = 11.sp,
                                        modifier = Modifier.width(114.dp),
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    LinearProgressIndicator(
                                        progress = { lvl.toFloat() },
                                        color = if (pct >= 70) GuitarTheme.mint else GuitarTheme.teal,
                                        trackColor = GuitarTheme.border,
                                        modifier = Modifier
                                            .weight(1f)
                                            .height(6.dp)
                                            .clip(CircleShape)
                                    )
                                    Text(
                                        text = "$pct%",
                                        color = GuitarTheme.ink,
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold,
                                        modifier = Modifier.width(30.dp)
                                    )
                                }
                            }
                        }
                    }
                }

                // Right Column: 12 Curriculum Stages + Achievements Shelf
                Column(
                    modifier = Modifier
                        .weight(0.50f)
                        .fillMaxHeight()
                        .verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text(
                        text = localized("12 Chặng Học Tập Từ Cơ Bản Đến Biểu Diễn", "12 Stages from First Steps to Performance"),
                        color = GuitarTheme.ink,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.ExtraBold
                    )

                    curriculum.stages.sortedBy { it.index }.forEach { stage ->
                        val isCurrent = stage.index == currentStageIdx
                        val doneInStage = stage.items.count { completedIds.contains(it) }
                        val firstItem: CurriculumItem? = stage.items.firstNotNullOfOrNull { curriculum.item(it) }
                        val coverSpec = firstItem?.let { LessonArtwork.coverSpecForItem(it) }
                            ?: LessonArtwork.coverSpecForUnit("notes")

                        GuitarCard(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    stage.items.firstOrNull()?.let { onOpenCurriculumItem(it) }
                                },
                            padding = 10.dp
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                LessonArtComposable(
                                    spec = coverSpec,
                                    cornerRadius = 10.dp,
                                    modifier = Modifier.size(width = 66.dp, height = 52.dp)
                                )
                                Column(
                                    modifier = Modifier.weight(1f),
                                    verticalArrangement = Arrangement.spacedBy(3.dp)
                                ) {
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        Text(
                                            text = localized("Chặng ${stage.index}: ${stage.title}", "Stage ${stage.index}: ${stage.title}"),
                                            color = GuitarTheme.ink,
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.ExtraBold,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                        if (isCurrent) {
                                            Text(
                                                text = localized("Đang học", "In progress"),
                                                color = GuitarTheme.teal,
                                                fontSize = 9.sp,
                                                fontWeight = FontWeight.ExtraBold,
                                                modifier = Modifier
                                                    .clip(CircleShape)
                                                    .background(GuitarTheme.teal.copy(alpha = 0.16f))
                                                    .padding(horizontal = 6.dp, vertical = 2.dp)
                                            )
                                        }
                                    }
                                    Text(
                                        text = stage.skills.joinToString(" · ") { localizedSkillLabel(it) },
                                        color = GuitarTheme.inkMuted,
                                        fontSize = 10.sp,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    LinearProgressIndicator(
                                        progress = {
                                            if (stage.items.isEmpty()) 0f
                                            else doneInStage.toFloat() / stage.items.size.toFloat()
                                        },
                                        color = GuitarTheme.primary,
                                        trackColor = GuitarTheme.border,
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .height(4.dp)
                                            .clip(CircleShape)
                                    )
                                }
                                Text(
                                    text = "$doneInStage/${stage.items.size}",
                                    color = GuitarTheme.inkSecondary,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            }
                        }
                    }

                    // Achievements Shelf
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        achievements.forEach { badge ->
                            AchievementBadgeCard(badge = badge)
                        }
                    }
                }
            }
        }
    }
}
