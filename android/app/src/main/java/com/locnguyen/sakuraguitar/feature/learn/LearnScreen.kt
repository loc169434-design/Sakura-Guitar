package com.locnguyen.sakuraguitar.feature.learn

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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import com.locnguyen.sakuraguitar.core.model.CourseUnit
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.DifficultyTier
import com.locnguyen.sakuraguitar.core.model.GuitarUIMode
import com.locnguyen.sakuraguitar.core.progression.CourseProgression
import com.locnguyen.sakuraguitar.core.progression.LessonArtwork
import com.locnguyen.sakuraguitar.core.progression.StarProgressStore
import com.locnguyen.sakuraguitar.core.progression.StarSummary
import com.locnguyen.sakuraguitar.core.progression.SubLesson
import com.locnguyen.sakuraguitar.feature.navigation.SakuraRoute
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.LessonArtComposable
import com.locnguyen.sakuraguitar.ui.SakuraIcon
import com.locnguyen.sakuraguitar.ui.SakuraIconName
import com.locnguyen.sakuraguitar.ui.StarRow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

private const val DEFAULT_DUE_REVIEW_COUNT = 4

sealed interface LearnIntent {
    data class SelectTier(val tier: DifficultyTier?) : LearnIntent
}

data class LearnUiState(
    val selectedTier: DifficultyTier? = null
)

class LearnViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(LearnUiState())
    val uiState: StateFlow<LearnUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: LearnIntent) {
        when (intent) {
            is LearnIntent.SelectTier -> {
                _uiState.update { it.copy(selectedTier = intent.tier) }
            }
        }
    }
}

data class NextSubLessonTarget(
    val subLesson: SubLesson,
    val unitTitle: String
)

fun findNextSubLesson(
    curriculum: Curriculum,
    starStore: StarProgressStore,
    tier: DifficultyTier? = null
): NextSubLessonTarget? {
    val matchingPairs = curriculum.units.mapNotNull { unit ->
        val subs = CourseProgression.subLessons(unit, curriculum)
            .filter { tier == null || it.tier == tier }
        if (subs.isEmpty()) null else unit to subs
    }
    for ((unit, subs) in matchingPairs) {
        val unstarted = subs.firstOrNull { starStore.stars(it.id) == 0 }
        if (unstarted != null) return NextSubLessonTarget(unstarted, unit.title)
    }
    for ((unit, subs) in matchingPairs) {
        val improvable = subs.firstOrNull { starStore.stars(it.id) < 3 }
        if (improvable != null) return NextSubLessonTarget(improvable, unit.title)
    }
    val firstPair = matchingPairs.firstOrNull() ?: return null
    return firstPair.second.firstOrNull()?.let { NextSubLessonTarget(it, firstPair.first.title) }
}

fun tierBadgeTint(tier: DifficultyTier): Color {
    return when (tier) {
        DifficultyTier.BEGINNER -> GuitarTheme.primary
        DifficultyTier.ELEMENTARY -> GuitarTheme.oceanBlue
        DifficultyTier.INTERMEDIATE -> GuitarTheme.tangerine
        DifficultyTier.ADVANCED -> GuitarTheme.lavender
    }
}

fun tierShortDisplayName(tier: DifficultyTier): String {
    return when (tier) {
        DifficultyTier.BEGINNER -> "Nhập môn"
        DifficultyTier.ELEMENTARY -> "Cơ bản"
        DifficultyTier.INTERMEDIATE -> "Trung cấp"
        DifficultyTier.ADVANCED -> "Nâng cao"
    }
}

fun unitTierForId(unitId: String): DifficultyTier {
    return when (unitId) {
        "notes" -> DifficultyTier.BEGINNER
        "chords", "songs" -> DifficultyTier.ELEMENTARY
        "strum-styles", "fingerstyle" -> DifficultyTier.INTERMEDIATE
        "reading", "lead-barre" -> DifficultyTier.ADVANCED
        else -> DifficultyTier.BEGINNER
    }
}

fun unitSakuraIcon(unitId: String, iconName: String = ""): SakuraIconName {
    return when (unitId) {
        "notes" -> SakuraIconName.TabStaff
        "chords" -> SakuraIconName.ChordGrid
        "songs" -> SakuraIconName.Songs
        "strum-styles" -> SakuraIconName.Guitar
        "fingerstyle" -> SakuraIconName.Hand3d
        "reading" -> SakuraIconName.Theory
        "lead-barre" -> SakuraIconName.Sparkles
        else -> when {
            iconName.contains("book") || iconName.contains("doc") -> SakuraIconName.Theory
            iconName.contains("grid") -> SakuraIconName.ChordGrid
            iconName.contains("flame") -> SakuraIconName.Flame
            else -> SakuraIconName.Guitar
        }
    }
}

@Composable
fun LearnScreen(
    curriculum: Curriculum,
    starStore: StarProgressStore,
    completedItemIds: Set<String>,
    uiMode: GuitarUIMode,
    streakDays: Int,
    isActiveToday: Boolean,
    hasPassedWarmupToday: Boolean,
    onToggleUiMode: () -> Unit,
    onOpenStreak: () -> Unit,
    onNavigate: (SakuraRoute) -> Unit,
    modifier: Modifier = Modifier
) {
    val viewModel = remember { LearnViewModel() }
    val uiState by viewModel.uiState.collectAsState()

    val nextTarget = remember(curriculum, starStore, uiState.selectedTier) {
        findNextSubLesson(curriculum, starStore, uiState.selectedTier)
    }
    val totalStars = remember(curriculum, starStore) {
        starStore.totalStars(curriculum)
    }
    val filteredUnits = remember(curriculum, uiState.selectedTier) {
        val tier = uiState.selectedTier
        if (tier == null) {
            curriculum.units
        } else {
            curriculum.units.filter { unit ->
                unitTierForId(unit.id) == tier ||
                    CourseProgression.subLessons(unit, curriculum).any { it.tier == tier }
            }
        }
    }
    val dueCount = remember(completedItemIds) {
        (completedItemIds.size.coerceIn(DEFAULT_DUE_REVIEW_COUNT, 8))
    }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxSize()
            .background(GuitarTheme.background)
    ) {
        val isCompactHeight = maxHeight < GuitarTheme.COMPACT_LANDSCAPE_HEIGHT_DP.dp
        val hPad = if (isCompactHeight) 14.dp else 22.dp
        val vPad = if (isCompactHeight) 6.dp else 12.dp
        val contentWidth = (maxWidth - hPad * 2).coerceAtMost(GuitarTheme.CANVAS_MAX_WIDTH_DP.dp)
        val leftWidth = if (isCompactHeight) {
            (contentWidth * 0.36f).coerceIn(242.dp, 304.dp)
        } else {
            (contentWidth * 0.37f).coerceIn(316.dp, 412.dp)
        }

        Row(
            modifier = Modifier
                .widthIn(max = GuitarTheme.CANVAS_MAX_WIDTH_DP.dp)
                .fillMaxSize()
                .align(Alignment.TopCenter)
                .padding(horizontal = hPad, vertical = vPad),
            horizontalArrangement = Arrangement.spacedBy(if (isCompactHeight) 12.dp else 20.dp),
            verticalAlignment = Alignment.Top
        ) {
            // Left Column: Hero Next Lesson + 3 Quick Pills + Daily Streak Summary Card
            LeftFocalColumn(
                nextTarget = nextTarget,
                starStore = starStore,
                dueCount = dueCount,
                streakDays = streakDays,
                isActiveToday = isActiveToday,
                hasPassedWarmupToday = hasPassedWarmupToday,
                isCompactHeight = isCompactHeight,
                onOpenStreak = onOpenStreak,
                onNavigate = onNavigate,
                modifier = Modifier.width(leftWidth)
            )

            // Right Column: Chapters Header + Difficulty Tier Chips + 7 Chapters + 18 Chords 3D Card
            RightChaptersColumn(
                curriculum = curriculum,
                units = filteredUnits,
                starStore = starStore,
                totalStars = totalStars,
                selectedTier = uiState.selectedTier,
                uiMode = uiMode,
                isCompactHeight = isCompactHeight,
                onSelectTier = { viewModel.handleIntent(LearnIntent.SelectTier(it)) },
                onToggleUiMode = onToggleUiMode,
                onNavigate = onNavigate,
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight()
            )
        }
    }
}

@Composable
private fun LeftFocalColumn(
    nextTarget: NextSubLessonTarget?,
    starStore: StarProgressStore,
    dueCount: Int,
    streakDays: Int,
    isActiveToday: Boolean,
    hasPassedWarmupToday: Boolean,
    isCompactHeight: Boolean,
    onOpenStreak: () -> Unit,
    onNavigate: (SakuraRoute) -> Unit,
    modifier: Modifier = Modifier
) {
    val reviewLabel = if (hasPassedWarmupToday) "Ôn thêm" else "Ôn ($dueCount)"

    Column(
        modifier = modifier
            .fillMaxHeight()
            .verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 7.dp else 11.dp)
    ) {
        // Hero "BÀI HỌC TIẾP THEO" Card
        GuitarCard(
            modifier = Modifier.fillMaxWidth(),
            padding = if (isCompactHeight) 10.dp else 14.dp,
            radius = 20.dp
        ) {
            if (nextTarget != null) {
                val sub = nextTarget.subLesson
                val stars = starStore.stars(sub.id)

                Box(modifier = Modifier.fillMaxWidth()) {
                    LessonArtComposable(
                        spec = sub.coverSpec,
                        height = if (isCompactHeight) 88.dp else 156.dp,
                        cornerRadius = 14.dp,
                        tint = GuitarTheme.primary
                    )

                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(8.dp),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "BÀI TIẾP THEO",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = GuitarTheme.primary,
                            modifier = Modifier
                                .background(GuitarTheme.surface.copy(alpha = 0.96f), RoundedCornerShape(50))
                                .border(1.dp, GuitarTheme.border, RoundedCornerShape(50))
                                .padding(horizontal = 9.dp, vertical = 3.5.dp)
                        )
                        Text(
                            text = tierShortDisplayName(sub.tier),
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color.White,
                            modifier = Modifier
                                .background(GuitarTheme.slateActive.copy(alpha = 0.88f), RoundedCornerShape(50))
                                .padding(horizontal = 9.dp, vertical = 3.5.dp)
                        )
                    }
                }

                Spacer(modifier = Modifier.height(if (isCompactHeight) 6.dp else 10.dp))

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = nextTarget.unitTitle,
                            style = MaterialTheme.typography.labelSmall,
                            color = GuitarTheme.inkSecondary,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                        Text(
                            text = sub.title,
                            style = if (isCompactHeight) {
                                MaterialTheme.typography.titleSmall
                            } else {
                                MaterialTheme.typography.titleMedium
                            },
                            color = GuitarTheme.ink,
                            maxLines = if (isCompactHeight) 1 else 2,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                    Spacer(modifier = Modifier.width(6.dp))
                    StarRow(filled = stars, size = if (isCompactHeight) 14.dp else 17.dp)
                }

                Spacer(modifier = Modifier.height(if (isCompactHeight) 6.dp else 10.dp))

                GuitarTactileButton(
                    text = "HỌC NGAY",
                    trailingSakuraIcon = SakuraIconName.Play,
                    onClick = { onNavigate(SakuraRoute.SubLessonRunner(sub.id)) },
                    modifier = Modifier.fillMaxWidth(),
                    minHeight = if (isCompactHeight) 44.dp else 50.dp,
                    radius = 14.dp
                )
            } else {
                Text(
                    text = "Sẵn sàng chơi đàn",
                    style = MaterialTheme.typography.titleMedium,
                    color = GuitarTheme.ink
                )
            }
        }

        // 3 Quick US Hairline Shortcut Pills (Ôn, Lộ trình, Kiểm tra)
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(7.dp)
        ) {
            QuickShortcutPill(
                title = reviewLabel,
                sakuraIcon = SakuraIconName.Refresh,
                isCompactHeight = isCompactHeight,
                onClick = { onNavigate(SakuraRoute.Warmup) },
                modifier = Modifier.weight(1f)
            )
            QuickShortcutPill(
                title = "Lộ trình",
                sakuraIcon = SakuraIconName.CalendarPlan,
                isCompactHeight = isCompactHeight,
                onClick = { onNavigate(SakuraRoute.Program) },
                modifier = Modifier.weight(1f)
            )
            QuickShortcutPill(
                title = if (isCompactHeight) "Trình độ" else "Kiểm tra",
                sakuraIcon = SakuraIconName.TargetFront,
                isCompactHeight = isCompactHeight,
                onClick = { onNavigate(SakuraRoute.Placement) },
                modifier = Modifier.weight(1f)
            )
        }

        // Clean 1-Row Visual Streak & Focus Hairline Card
        GuitarCard(
            modifier = Modifier.fillMaxWidth(),
            padding = if (isCompactHeight) 8.dp else 10.dp,
            radius = 16.dp
        ) {
            val isFlameLit = isActiveToday || streakDays > 0
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Row(
                    modifier = Modifier
                        .defaultMinSize(minHeight = 44.dp)
                        .clip(RoundedCornerShape(50))
                        .clickable(onClick = onOpenStreak)
                        .padding(horizontal = 6.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    SakuraIcon(
                        name = SakuraIconName.Flame,
                        size = if (isCompactHeight) 17.dp else 19.dp,
                        tint = if (isFlameLit) GuitarTheme.gold else GuitarTheme.inkSecondary
                    )
                    Text(
                        text = "$streakDays ngày",
                        style = MaterialTheme.typography.labelLarge,
                        color = GuitarTheme.ink,
                        maxLines = 1
                    )
                    if (hasPassedWarmupToday) {
                        SakuraIcon(
                            name = SakuraIconName.Check,
                            size = 13.dp,
                            tint = GuitarTheme.mint
                        )
                    }
                }

                Row(
                    modifier = Modifier
                        .weight(1f, fill = false)
                        .background(GuitarTheme.surfaceMuted, RoundedCornerShape(50))
                        .border(1.dp, GuitarTheme.border, RoundedCornerShape(50))
                        .padding(horizontal = 8.dp, vertical = 5.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    SakuraIcon(
                        name = SakuraIconName.Sparkles,
                        size = 12.dp,
                        tint = GuitarTheme.slateInactiveFg
                    )
                    Text(
                        text = "Hợp âm & Nhịp",
                        fontSize = 10.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        color = GuitarTheme.slateInactiveFg,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }

                Spacer(modifier = Modifier.weight(1f))

                Box(
                    modifier = Modifier
                        .defaultMinSize(minHeight = 44.dp)
                        .clip(RoundedCornerShape(50))
                        .background(GuitarTheme.slateActive, RoundedCornerShape(50))
                        .clickable { onNavigate(SakuraRoute.Warmup) }
                        .padding(horizontal = 12.dp, vertical = 6.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = "Ôn →",
                        style = MaterialTheme.typography.labelMedium,
                        color = Color.White,
                        maxLines = 1
                    )
                }
            }
        }
    }
}

@Composable
private fun QuickShortcutPill(
    title: String,
    sakuraIcon: SakuraIconName,
    isCompactHeight: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    GuitarCard(
        modifier = modifier.defaultMinSize(minHeight = 44.dp),
        padding = if (isCompactHeight) 6.dp else 8.dp,
        radius = 14.dp,
        onClick = onClick
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Box(
                modifier = Modifier
                    .size(if (isCompactHeight) 24.dp else 28.dp)
                    .background(GuitarTheme.surfaceMuted, RoundedCornerShape(8.dp))
                    .border(1.dp, GuitarTheme.border, RoundedCornerShape(8.dp)),
                contentAlignment = Alignment.Center
            ) {
                SakuraIcon(
                    name = sakuraIcon,
                    size = if (isCompactHeight) 13.dp else 15.dp,
                    tint = GuitarTheme.ink
                )
            }
            Text(
                text = title,
                fontSize = if (isCompactHeight) 10.5.sp else 11.5.sp,
                fontWeight = FontWeight.Bold,
                color = GuitarTheme.ink,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
private fun RightChaptersColumn(
    curriculum: Curriculum,
    units: List<CourseUnit>,
    starStore: StarProgressStore,
    totalStars: StarSummary,
    selectedTier: DifficultyTier?,
    uiMode: GuitarUIMode,
    isCompactHeight: Boolean,
    onSelectTier: (DifficultyTier?) -> Unit,
    onToggleUiMode: () -> Unit,
    onNavigate: (SakuraRoute) -> Unit,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier,
        verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 6.dp else 10.dp)
    ) {
        // Header row: Chương học + total stars + Easy/Pro mode toggle
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text(
                text = "Chương học",
                style = if (isCompactHeight) {
                    MaterialTheme.typography.titleMedium
                } else {
                    MaterialTheme.typography.headlineSmall
                },
                color = GuitarTheme.ink
            )

            Row(
                modifier = Modifier
                    .background(Color(0xFFFFFBEB), RoundedCornerShape(50))
                    .border(1.dp, Color(0xFFFDE68A), RoundedCornerShape(50))
                    .padding(horizontal = 9.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                SakuraIcon(
                    name = SakuraIconName.StarFilled,
                    size = 13.dp,
                    tint = GuitarTheme.gold
                )
                Text(
                    text = "${totalStars.earned}/${totalStars.max.coerceAtLeast(1)}",
                    style = MaterialTheme.typography.labelMedium,
                    color = GuitarTheme.brownAmber
                )
            }

            Spacer(modifier = Modifier.weight(1f))

            GuitarPillButton(
                text = if (uiMode == GuitarUIMode.EASY) "Chế độ: Dễ" else "Chuyên nghiệp",
                onClick = onToggleUiMode,
                minHeight = 44.dp,
                contentPadding = PaddingValues(horizontal = 13.dp, vertical = 6.dp)
            )
        }

        // 5 Monochrome US Slate Difficulty Filter Chips (Zero Rainbow Pill Soup)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(7.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            GuitarPillButton(
                text = "Tất cả",
                isSelected = selectedTier == null,
                activeTint = GuitarTheme.slateActive,
                minHeight = 44.dp,
                contentPadding = PaddingValues(horizontal = 13.dp, vertical = 6.dp),
                onClick = { onSelectTier(null) }
            )
            DifficultyTier.entries.forEach { tier ->
                GuitarPillButton(
                    text = tierShortDisplayName(tier),
                    isSelected = selectedTier == tier,
                    activeTint = GuitarTheme.slateActive,
                    minHeight = 44.dp,
                    contentPadding = PaddingValues(horizontal = 13.dp, vertical = 6.dp),
                    onClick = { onSelectTier(tier) }
                )
            }
        }

        // Chapters Grid (wide tablet) or Horizontal Strip (compact phone height)
        if (isCompactHeight) {
            LazyRow(
                modifier = Modifier.fillMaxSize(),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                contentPadding = PaddingValues(end = 8.dp, top = 2.dp, bottom = 4.dp)
            ) {
                items(units, key = { it.id }) { unit ->
                    val originalIdx = curriculum.units.indexOfFirst { it.id == unit.id }.coerceAtLeast(0)
                    ChapterStoryCard(
                        unit = unit,
                        chapterIndex = originalIdx,
                        curriculum = curriculum,
                        starStore = starStore,
                        isCompact = true,
                        onClick = { onNavigate(SakuraRoute.UnitDetail(unit.id)) },
                        modifier = Modifier.width(224.dp)
                    )
                }
                if (selectedTier == null && curriculum.chords.isNotEmpty()) {
                    item(key = "chord_lib_3d") {
                        ChordLibraryChapterCard(
                            chordsCount = curriculum.chords.size,
                            isCompact = true,
                            onClick = { onNavigate(SakuraRoute.ChordLibrary3D) },
                            modifier = Modifier.width(210.dp)
                        )
                    }
                }
            }
        } else {
            LazyVerticalGrid(
                columns = GridCells.Fixed(3),
                modifier = Modifier.fillMaxSize(),
                horizontalArrangement = Arrangement.spacedBy(13.dp),
                verticalArrangement = Arrangement.spacedBy(13.dp),
                contentPadding = PaddingValues(bottom = 12.dp)
            ) {
                items(units, key = { it.id }) { unit ->
                    val originalIdx = curriculum.units.indexOfFirst { it.id == unit.id }.coerceAtLeast(0)
                    ChapterStoryCard(
                        unit = unit,
                        chapterIndex = originalIdx,
                        curriculum = curriculum,
                        starStore = starStore,
                        isCompact = false,
                        onClick = { onNavigate(SakuraRoute.UnitDetail(unit.id)) }
                    )
                }
                if (selectedTier == null && curriculum.chords.isNotEmpty()) {
                    item(key = "chord_lib_3d") {
                        ChordLibraryChapterCard(
                            chordsCount = curriculum.chords.size,
                            isCompact = false,
                            onClick = { onNavigate(SakuraRoute.ChordLibrary3D) }
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ChapterStoryCard(
    unit: CourseUnit,
    @Suppress("UNUSED_PARAMETER") chapterIndex: Int,
    curriculum: Curriculum,
    starStore: StarProgressStore,
    isCompact: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val unitStars = remember(unit.id, curriculum, starStore) {
        starStore.unitStars(unit, curriculum)
    }
    val ratio = (unitStars.earned.toFloat() / unitStars.max.coerceAtLeast(1).toFloat()).coerceIn(0f, 1f)

    GuitarCard(
        modifier = modifier.fillMaxWidth(),
        padding = if (isCompact) 9.dp else 10.dp,
        radius = 18.dp,
        onClick = onClick
    ) {
        Box(modifier = Modifier.fillMaxWidth()) {
            LessonArtComposable(
                spec = LessonArtwork.coverSpecForUnit(unit.id),
                height = if (isCompact) 104.dp else 136.dp,
                cornerRadius = 13.dp,
                tint = GuitarTheme.primary
            )

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(6.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    modifier = Modifier
                        .size(26.dp)
                        .shadow(1.5.dp, RoundedCornerShape(8.dp))
                        .background(Color.White.copy(alpha = 0.96f), RoundedCornerShape(8.dp))
                        .border(1.dp, GuitarTheme.border, RoundedCornerShape(8.dp)),
                    contentAlignment = Alignment.Center
                ) {
                    SakuraIcon(
                        name = unitSakuraIcon(unit.id, unit.icon),
                        size = 14.dp,
                        tint = GuitarTheme.ink
                    )
                }

                Row(
                    modifier = Modifier
                        .background(Color(0xBD0F172A), RoundedCornerShape(50))
                        .padding(horizontal = 8.dp, vertical = 3.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    SakuraIcon(
                        name = SakuraIconName.StarFilled,
                        size = 11.dp,
                        tint = GuitarTheme.gold
                    )
                    Text(
                        text = "${unitStars.earned}/${unitStars.max}",
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        color = Color.White
                    )
                }
            }
        }

        Spacer(modifier = Modifier.height(if (isCompact) 7.dp else 9.dp))

        Text(
            text = unit.title,
            style = if (isCompact) {
                MaterialTheme.typography.titleSmall
            } else {
                MaterialTheme.typography.titleMedium
            },
            color = GuitarTheme.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )

        Spacer(modifier = Modifier.height(if (isCompact) 6.dp else 8.dp))

        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(5.dp)
                .clip(RoundedCornerShape(50))
                .background(GuitarTheme.surfaceMuted)
        ) {
            if (ratio > 0f) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth(ratio.coerceAtLeast(0.08f))
                        .fillMaxHeight()
                        .background(GuitarTheme.primary, RoundedCornerShape(50))
                )
            }
        }
    }
}

@Composable
private fun ChordLibraryChapterCard(
    chordsCount: Int,
    isCompact: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    GuitarCard(
        modifier = modifier.fillMaxWidth(),
        padding = if (isCompact) 9.dp else 10.dp,
        radius = 18.dp,
        onClick = onClick
    ) {
        Box(modifier = Modifier.fillMaxWidth()) {
            LessonArtComposable(
                spec = LessonArtwork.coverSpecForUnit("chord-library"),
                height = if (isCompact) 104.dp else 136.dp,
                cornerRadius = 13.dp,
                tint = GuitarTheme.ink
            )
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(6.dp),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(
                    modifier = Modifier
                        .size(26.dp)
                        .shadow(1.5.dp, RoundedCornerShape(8.dp))
                        .background(Color.White.copy(alpha = 0.96f), RoundedCornerShape(8.dp))
                        .border(1.dp, GuitarTheme.border, RoundedCornerShape(8.dp)),
                    contentAlignment = Alignment.Center
                ) {
                    SakuraIcon(
                        name = SakuraIconName.ChordGrid,
                        size = 14.dp,
                        tint = GuitarTheme.ink
                    )
                }
                Row(
                    modifier = Modifier
                        .background(Color(0xBD0F172A), RoundedCornerShape(50))
                        .padding(horizontal = 8.dp, vertical = 3.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    SakuraIcon(
                        name = SakuraIconName.Hand3d,
                        size = 11.dp,
                        tint = Color.White
                    )
                    Text(
                        text = "3D · Ảnh",
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        color = Color.White
                    )
                }
            }
        }

        Spacer(modifier = Modifier.height(if (isCompact) 7.dp else 9.dp))

        Text(
            text = "$chordsCount Hợp âm",
            style = if (isCompact) {
                MaterialTheme.typography.titleSmall
            } else {
                MaterialTheme.typography.titleMedium
            },
            color = GuitarTheme.ink,
            maxLines = 1
        )

        Spacer(modifier = Modifier.height(if (isCompact) 6.dp else 8.dp))

        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(5.dp)
                .clip(RoundedCornerShape(50))
                .background(GuitarTheme.surfaceMuted)
        )
    }
}
