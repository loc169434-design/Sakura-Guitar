package com.locnguyen.sakuraguitar.feature.learn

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
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Favorite
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import com.locnguyen.sakuraguitar.core.model.CourseUnit
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.GuitarUIMode
import com.locnguyen.sakuraguitar.core.progression.CourseProgression
import com.locnguyen.sakuraguitar.core.progression.HeartsState
import com.locnguyen.sakuraguitar.core.progression.StarProgressStore
import com.locnguyen.sakuraguitar.core.progression.SubLesson
import com.locnguyen.sakuraguitar.ui.GuitarBackButton
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.LessonArtComposable
import com.locnguyen.sakuraguitar.ui.StarRow
import com.locnguyen.sakuraguitar.ui.TapHint
import kotlin.math.max
import kotlin.math.sin
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

private enum class LevelStoneState {
    MASTERED,
    CURRENT,
    STARTED,
    UPCOMING
}

sealed interface UnitDetailIntent {
    data class HighlightSubLesson(val subLessonId: String?) : UnitDetailIntent
}

data class UnitDetailUiState(
    val highlightedSubLessonId: String? = null
)

class UnitDetailViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(UnitDetailUiState())
    val uiState: StateFlow<UnitDetailUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: UnitDetailIntent) {
        when (intent) {
            is UnitDetailIntent.HighlightSubLesson -> {
                _uiState.update { it.copy(highlightedSubLessonId = intent.subLessonId) }
            }
        }
    }
}

@Composable
fun UnitDetailScreen(
    unit: CourseUnit,
    curriculum: Curriculum,
    starStore: StarProgressStore,
    uiMode: GuitarUIMode,
    onToggleUiMode: () -> Unit,
    onOpenSubLesson: (String) -> Unit,
    onBack: () -> Unit,
    heartsState: HeartsState = HeartsState(),
    onOpenPaywall: () -> Unit = {},
    modifier: Modifier = Modifier
) {
    val viewModel = remember(unit.id) { UnitDetailViewModel() }
    val uiState by viewModel.uiState.collectAsState()

    val chapterIdx = remember(unit.id, curriculum) {
        curriculum.units.indexOfFirst { it.id == unit.id }.coerceAtLeast(0)
    }
    val unitColor = remember(unit.color, chapterIdx) {
        GuitarTheme.unitColor(unit.color, chapterIdx)
    }
    val subLessons = remember(unit.id, curriculum) {
        CourseProgression.subLessons(unit, curriculum)
    }
    val nextSub = remember(subLessons, starStore) {
        subLessons.firstOrNull { starStore.stars(it.id) == 0 }
            ?: subLessons.firstOrNull { starStore.stars(it.id) < 3 }
            ?: subLessons.firstOrNull()
    }
    val unitStars = remember(unit.id, curriculum, starStore) {
        starStore.unitStars(unit, curriculum)
    }
    val progress = (unitStars.earned.toFloat() / unitStars.max.coerceAtLeast(1).toFloat()).coerceIn(0f, 1f)

    LaunchedEffect(nextSub?.id) {
        viewModel.handleIntent(UnitDetailIntent.HighlightSubLesson(nextSub?.id))
    }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxSize()
            .background(GuitarTheme.background)
    ) {
        val isCompactHeight = maxHeight < GuitarTheme.COMPACT_LANDSCAPE_HEIGHT_DP.dp
        val viewportWidth = maxWidth
        val viewportHeight = maxHeight

        Column(modifier = Modifier.fillMaxSize()) {
            // Top Header Bar
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(
                        horizontal = if (isCompactHeight) 14.dp else 22.dp,
                        vertical = if (isCompactHeight) 6.dp else 10.dp
                    ),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                GuitarBackButton(onClick = onBack)

                Box(
                    modifier = Modifier
                        .size(if (isCompactHeight) 30.dp else 36.dp)
                        .background(unitColor, RoundedCornerShape(10.dp)),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = unitVectorIcon(unit.icon),
                        contentDescription = null,
                        tint = Color.White,
                        modifier = Modifier.size(if (isCompactHeight) 16.dp else 20.dp)
                    )
                }

                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = unit.title,
                        style = if (isCompactHeight) {
                            MaterialTheme.typography.titleSmall
                        } else {
                            MaterialTheme.typography.titleMedium
                        },
                        color = GuitarTheme.ink,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .width(if (isCompactHeight) 84.dp else 128.dp)
                                .height(6.dp)
                                .clip(RoundedCornerShape(50))
                                .background(GuitarTheme.raised)
                        ) {
                            if (progress > 0f) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxWidth(progress.coerceAtLeast(0.08f))
                                        .fillMaxHeight()
                                        .background(GuitarTheme.starGold, RoundedCornerShape(50))
                                )
                            }
                        }
                        Icon(
                            imageVector = Icons.Rounded.Star,
                            contentDescription = null,
                            tint = GuitarTheme.starGold,
                            modifier = Modifier.size(12.dp)
                        )
                        Text(
                            text = "${unitStars.earned}/${unitStars.max.coerceAtLeast(1)}★",
                            style = MaterialTheme.typography.labelSmall,
                            color = GuitarTheme.muted
                        )
                    }
                }

                // Hearts status pill (>= 44dp touch target)
                Row(
                    modifier = Modifier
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
                        .padding(horizontal = 11.dp, vertical = 6.dp),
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

                GuitarPillButton(
                    text = if (uiMode == GuitarUIMode.EASY) "Chế độ: Dễ" else "Chuyên nghiệp",
                    onClick = onToggleUiMode,
                    minHeight = 44.dp
                )

                if (nextSub != null) {
                    GuitarPillButton(
                        text = "Tiếp tục",
                        icon = Icons.Rounded.PlayArrow,
                        isSelected = true,
                        activeTint = GuitarTheme.primary,
                        minHeight = 44.dp,
                        onClick = { onOpenSubLesson(nextSub.id) }
                    )
                }
            }

            HorizontalDivider(color = GuitarTheme.border, thickness = 1.dp)

            if (uiMode == GuitarUIMode.EASY) {
                EasyHorizontalLevelMap(
                    subLessons = subLessons,
                    nextId = uiState.highlightedSubLessonId ?: nextSub?.id,
                    starStore = starStore,
                    unitColor = unitColor,
                    isCompactHeight = isCompactHeight,
                    viewportWidth = viewportWidth,
                    viewportHeight = viewportHeight,
                    onOpenSubLesson = onOpenSubLesson,
                    modifier = Modifier.weight(1f)
                )
            } else {
                ProSubLessonGrid(
                    subLessons = subLessons,
                    nextId = uiState.highlightedSubLessonId ?: nextSub?.id,
                    starStore = starStore,
                    unitColor = unitColor,
                    isCompactHeight = isCompactHeight,
                    viewportWidth = viewportWidth,
                    onOpenSubLesson = onOpenSubLesson,
                    modifier = Modifier.weight(1f)
                )
            }
        }
    }
}

@Composable
private fun EasyHorizontalLevelMap(
    subLessons: List<SubLesson>,
    nextId: String?,
    starStore: StarProgressStore,
    unitColor: Color,
    isCompactHeight: Boolean,
    viewportWidth: Dp,
    viewportHeight: Dp,
    onOpenSubLesson: (String) -> Unit,
    modifier: Modifier = Modifier
) {
    val itemWidth = if (isCompactHeight) 196.dp else 242.dp
    val itemSpacing = if (isCompactHeight) 16.dp else 24.dp
    val stepPitch = itemWidth + itemSpacing
    val horizontalPad = if (isCompactHeight) 28.dp else 46.dp
    val artHeight = if (isCompactHeight) 74.dp else 110.dp
    val approxCardHeight = artHeight + if (isCompactHeight) 92.dp else 116.dp
    val amplitude = if (isCompactHeight) 10.dp else 34.dp
    val availableHeight = max(
        if (isCompactHeight) 220f else 380f,
        (viewportHeight - if (isCompactHeight) 56.dp else 72.dp).value
    ).dp
    val baseTop = max(
        if (isCompactHeight) 24f else 42f,
        (availableHeight.value - approxCardHeight.value) * 0.42f
    ).dp

    val totalWidth = max(
        viewportWidth.value,
        horizontalPad.value * 2f +
            subLessons.size * itemWidth.value +
            max(0, subLessons.size - 1) * itemSpacing.value
    ).dp

    val scrollState = rememberScrollState()
    val density = LocalDensity.current

    LaunchedEffect(nextId, subLessons) {
        val idx = subLessons.indexOfFirst { it.id == nextId }
        if (idx > 0) {
            val targetPx = with(density) {
                (horizontalPad + stepPitch * idx - viewportWidth * 0.32f).coerceAtLeast(0.dp).roundToPx()
            }
            scrollState.animateScrollTo(targetPx)
        }
    }

    Box(
        modifier = modifier
            .fillMaxSize()
            .horizontalScroll(scrollState)
    ) {
        Box(
            modifier = Modifier
                .width(totalWidth)
                .height(availableHeight)
        ) {
            // Winding cubic Bezier level road
            Canvas(modifier = Modifier.fillMaxSize()) {
                val padPx = horizontalPad.toPx()
                val pitchPx = stepPitch.toPx()
                val itemWPx = itemWidth.toPx()
                val baseTopPx = baseTop.toPx()
                val ampPx = amplitude.toPx()
                val centerOffsetPx = approxCardHeight.toPx() * 0.5f

                for (index in 0 until max(0, subLessons.size - 1)) {
                    val x1 = padPx + index * pitchPx + itemWPx * 0.5f
                    val y1 = baseTopPx + sin(index * 1.35f) * ampPx + centerOffsetPx
                    val x2 = padPx + (index + 1) * pitchPx + itemWPx * 0.5f
                    val y2 = baseTopPx + sin((index + 1) * 1.35f) * ampPx + centerOffsetPx
                    val midX = (x1 + x2) * 0.5f

                    val road = Path().apply {
                        moveTo(x1, y1)
                        cubicTo(midX, y1, midX, y2, x2, y2)
                    }
                    val lit = starStore.stars(subLessons[index].id) > 0
                    if (lit) {
                        drawPath(
                            path = road,
                            color = unitColor,
                            style = Stroke(
                                width = if (isCompactHeight) 7.dp.toPx() else 9.dp.toPx(),
                                cap = StrokeCap.Round
                            )
                        )
                    } else {
                        drawPath(
                            path = road,
                            color = GuitarTheme.lip,
                            style = Stroke(
                                width = if (isCompactHeight) 6.dp.toPx() else 8.dp.toPx(),
                                cap = StrokeCap.Round,
                                pathEffect = PathEffect.dashPathEffect(
                                    floatArrayOf(12.dp.toPx(), 10.dp.toPx()),
                                    0f
                                )
                            )
                        )
                    }
                }
            }

            // Stepping stone cards
            Row(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(horizontal = horizontalPad),
                horizontalArrangement = Arrangement.spacedBy(itemSpacing),
                verticalAlignment = Alignment.Top
            ) {
                subLessons.forEachIndexed { idx, sub ->
                    val stars = starStore.stars(sub.id)
                    val state = when {
                        stars >= 3 -> LevelStoneState.MASTERED
                        sub.id == nextId -> LevelStoneState.CURRENT
                        stars > 0 -> LevelStoneState.STARTED
                        else -> LevelStoneState.UPCOMING
                    }
                    val dy = (sin(idx * 1.35f) * amplitude.value).dp
                    val topPad = max(24f, baseTop.value + dy.value).dp

                    LevelStoneCard(
                        subLesson = sub,
                        stars = stars,
                        state = state,
                        unitColor = unitColor,
                        artHeight = artHeight,
                        itemWidth = itemWidth,
                        isCompactHeight = isCompactHeight,
                        onClick = { onOpenSubLesson(sub.id) },
                        modifier = Modifier.padding(top = topPad)
                    )
                }
            }
        }
    }
}

@Composable
private fun LevelStoneCard(
    subLesson: SubLesson,
    stars: Int,
    state: LevelStoneState,
    unitColor: Color,
    artHeight: Dp,
    itemWidth: Dp,
    isCompactHeight: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val isCurrent = state == LevelStoneState.CURRENT
    val borderColor = if (isCurrent) GuitarTheme.primary else GuitarTheme.border
    val lipColor = if (isCurrent) GuitarTheme.primaryDeep else GuitarTheme.lip
    val stepsPreview = subLesson.exercises.take(3).joinToString(" + ") { it.shortLabel }

    Box(
        modifier = modifier.width(itemWidth),
        contentAlignment = Alignment.TopCenter
    ) {
        GuitarCard(
            modifier = Modifier.fillMaxWidth(),
            padding = if (isCompactHeight) 8.dp else 10.dp,
            radius = 18.dp,
            borderColor = borderColor,
            lipColor = lipColor,
            lipHeight = 4.dp,
            onClick = onClick
        ) {
            Box(modifier = Modifier.fillMaxWidth()) {
                LessonArtComposable(
                    spec = subLesson.coverSpec,
                    height = artHeight,
                    cornerRadius = 13.dp,
                    tint = unitColor
                )

                Box(
                    modifier = Modifier
                        .align(Alignment.TopEnd)
                        .padding(6.dp)
                ) {
                    when (state) {
                        LevelStoneState.MASTERED -> {
                            Icon(
                                imageVector = Icons.Rounded.CheckCircle,
                                contentDescription = null,
                                tint = unitColor,
                                modifier = Modifier
                                    .size(if (isCompactHeight) 22.dp else 26.dp)
                                    .background(Color.White, CircleShape)
                            )
                        }
                        LevelStoneState.CURRENT -> {
                            Box(
                                modifier = Modifier
                                    .size(if (isCompactHeight) 24.dp else 28.dp)
                                    .background(GuitarTheme.primary, CircleShape)
                                    .border(2.dp, Color.White, CircleShape),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.PlayArrow,
                                    contentDescription = null,
                                    tint = Color.White,
                                    modifier = Modifier.size(16.dp)
                                )
                            }
                        }
                        LevelStoneState.STARTED, LevelStoneState.UPCOMING -> {
                            Box(
                                modifier = Modifier
                                    .size(23.dp)
                                    .background(Color.Black.copy(alpha = 0.58f), CircleShape),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = "${subLesson.indexInUnit}",
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Color.White
                                )
                            }
                        }
                    }
                }
            }

            Spacer(modifier = Modifier.height(if (isCompactHeight) 5.dp else 7.dp))

            Row(horizontalArrangement = Arrangement.spacedBy(5.dp)) {
                Text(
                    text = "BÀI ${subLesson.indexInUnit}",
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = if (isCurrent) GuitarTheme.mint else GuitarTheme.ink,
                    modifier = Modifier
                        .background(
                            if (isCurrent) GuitarTheme.mintSoft else GuitarTheme.raised,
                            RoundedCornerShape(50)
                        )
                        .padding(horizontal = 7.dp, vertical = 2.dp)
                )
                Text(
                    text = subLesson.tier.shortTitle,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = unitColor,
                    modifier = Modifier
                        .background(unitColor.copy(alpha = 0.13f), RoundedCornerShape(50))
                        .padding(horizontal = 6.dp, vertical = 2.dp)
                )
            }

            Spacer(modifier = Modifier.height(4.dp))

            Text(
                text = subLesson.title,
                style = if (isCompactHeight) {
                    MaterialTheme.typography.labelLarge
                } else {
                    MaterialTheme.typography.titleSmall
                },
                color = GuitarTheme.ink,
                maxLines = 2,
                minLines = 2,
                overflow = TextOverflow.Ellipsis
            )

            Spacer(modifier = Modifier.height(5.dp))

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(GuitarTheme.raised.copy(alpha = 0.78f), RoundedCornerShape(10.dp))
                    .padding(horizontal = 8.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                StarRow(filled = stars, size = if (isCompactHeight) 14.dp else 17.dp)
                Text(
                    text = "${subLesson.exercises.size} bước",
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = GuitarTheme.muted
                )
            }

            if (!isCompactHeight) {
                Spacer(modifier = Modifier.height(4.dp))
                Text(
                    text = stepsPreview,
                    style = MaterialTheme.typography.labelSmall,
                    color = GuitarTheme.muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }

        if (isCurrent) {
            TapHint(
                text = "Bắt đầu!",
                modifier = Modifier.offset(y = (-22).dp)
            )
        }
    }
}

@Composable
private fun ProSubLessonGrid(
    subLessons: List<SubLesson>,
    nextId: String?,
    starStore: StarProgressStore,
    unitColor: Color,
    isCompactHeight: Boolean,
    viewportWidth: Dp,
    onOpenSubLesson: (String) -> Unit,
    modifier: Modifier = Modifier
) {
    val columnCount = if (viewportWidth >= 720.dp) 3 else 2

    Box(
        modifier = modifier.fillMaxSize(),
        contentAlignment = Alignment.TopCenter
    ) {
        LazyVerticalGrid(
            columns = GridCells.Fixed(columnCount),
            modifier = Modifier
                .widthIn(max = 1240.dp)
                .fillMaxSize(),
            contentPadding = PaddingValues(horizontal = 18.dp, vertical = 12.dp),
            horizontalArrangement = Arrangement.spacedBy(14.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            items(subLessons, key = { it.id }) { sub ->
                val stars = starStore.stars(sub.id)
                val isCurrent = sub.id == nextId
                val stepsSummary = sub.exercises.joinToString(" · ") { it.shortLabel }

                GuitarCard(
                    padding = if (isCompactHeight) 10.dp else 14.dp,
                    radius = 18.dp,
                    borderColor = if (isCurrent) GuitarTheme.primary else GuitarTheme.border,
                    lipColor = if (isCurrent) GuitarTheme.primaryDeep else GuitarTheme.lip,
                    onClick = { onOpenSubLesson(sub.id) }
                ) {
                    LessonArtComposable(
                        spec = sub.coverSpec,
                        height = if (isCompactHeight) 78.dp else 106.dp,
                        cornerRadius = 14.dp,
                        tint = unitColor
                    )

                    Spacer(modifier = Modifier.height(8.dp))

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Text(
                            text = "Bài ${sub.indexInUnit}",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color.White,
                            modifier = Modifier
                                .background(
                                    when {
                                        stars >= 3 -> unitColor
                                        isCurrent -> GuitarTheme.primary
                                        else -> GuitarTheme.muted
                                    },
                                    RoundedCornerShape(50)
                                )
                                .padding(horizontal = 8.dp, vertical = 2.5.dp)
                        )
                        Text(
                            text = sub.tier.shortTitle,
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = unitColor,
                            modifier = Modifier
                                .background(unitColor.copy(alpha = 0.14f), RoundedCornerShape(50))
                                .padding(horizontal = 7.dp, vertical = 2.5.dp)
                        )
                        Spacer(modifier = Modifier.weight(1f))
                        StarRow(filled = stars, size = 14.dp)
                    }

                    Spacer(modifier = Modifier.height(6.dp))

                    Text(
                        text = sub.title,
                        style = MaterialTheme.typography.titleSmall,
                        color = GuitarTheme.ink,
                        maxLines = 2,
                        minLines = 2,
                        overflow = TextOverflow.Ellipsis
                    )

                    Spacer(modifier = Modifier.height(4.dp))

                    Text(
                        text = stepsSummary,
                        style = MaterialTheme.typography.labelSmall,
                        color = GuitarTheme.muted,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }
    }
}
