package com.locnguyen.sakuraguitar.feature.studio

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
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.EmojiEvents
import androidx.compose.material.icons.rounded.Hearing
import androidx.compose.material.icons.rounded.LocalFireDepartment
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.PanTool
import androidx.compose.material.icons.rounded.Speed
import androidx.compose.material.icons.rounded.WorkspacePremium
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
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.progression.AchievementBadge
import com.locnguyen.sakuraguitar.core.progression.AchievementEngine
import com.locnguyen.sakuraguitar.core.progression.LessonArtwork
import com.locnguyen.sakuraguitar.core.progression.SkillTracker
import com.locnguyen.sakuraguitar.core.progression.StreakState
import com.locnguyen.sakuraguitar.core.progression.WarmupEngine
import com.locnguyen.sakuraguitar.core.progression.WarmupItemStats
import com.locnguyen.sakuraguitar.ui.FingerLegendRow
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.LessonArtComposable
import com.locnguyen.sakuraguitar.ui.SectionHeader
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

enum class StudioToolDestination(
    val toolId: String,
    val title: String,
    val subtitle: String
) {
    CHORD_TRAINER(
        toolId = "chord-trainer",
        title = "Đổi hợp âm 60s",
        subtitle = "Thử thách CPM · Ngón trụ & Tay 3D"
    ),
    METRONOME(
        toolId = "metronome",
        title = "Máy đếm nhịp",
        subtitle = "40–220 BPM · Quả lắc & Tự tăng tốc"
    ),
    SCALE_JAM(
        toolId = "scale-jam",
        title = "Cần đàn & Nhạc đệm",
        subtitle = "6 Âm giai · 5 vòng hoà âm Jam"
    ),
    EAR_TRAINER(
        toolId = "ear-trainer",
        title = "Luyện tai nghe",
        subtitle = "Trưởng/Thứ · Hợp âm mở · Quãng âm"
    )
}

private val WEEKDAY_SHORT_LABELS = listOf("D-6", "D-5", "D-4", "D-3", "D-2", "H.qua", "H.nay")

sealed interface StudioHubIntent {
    data class RefreshMetrics(
        val curriculum: Curriculum,
        val completedIds: Set<String>,
        val streakState: StreakState,
        val skillTracker: SkillTracker,
        val itemStats: Map<String, WarmupItemStats>,
        val bestChordCpm: Int,
        val bestEarPercent: Int
    ) : StudioHubIntent
}

data class StudioHubUiState(
    val streakDays: Int = 0,
    val longestStreak: Int = 0,
    val last7DaysActive: List<Boolean> = List(7) { false },
    val weakSpots: List<WarmupEngine.WeakSpotItem> = emptyList(),
    val achievements: List<AchievementBadge> = emptyList(),
    val bestChordCpm: Int = 0,
    val bestEarPercent: Int = 0
)

class StudioHubViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(StudioHubUiState())
    val uiState: StateFlow<StudioHubUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: StudioHubIntent) {
        when (intent) {
            is StudioHubIntent.RefreshMetrics -> {
                val today = WarmupEngine.dayNumber()
                val effStreak = intent.streakState.effectiveStreakOn(today)
                val last7 = intent.streakState.last7DaysOn(today)
                val weak = WarmupEngine.weakSpots(
                    curriculum = intent.curriculum,
                    itemStats = intent.itemStats,
                    skillMastery = intent.skillTracker.mastery,
                    limit = 3
                )
                val badges = AchievementEngine.evaluate(
                    completed = intent.completedIds,
                    curriculum = intent.curriculum,
                    streakDays = effStreak,
                    longestStreak = intent.streakState.longestStreak,
                    bestChordCpm = intent.bestChordCpm,
                    bestEarPercent = intent.bestEarPercent
                )
                _uiState.update {
                    it.copy(
                        streakDays = effStreak,
                        longestStreak = intent.streakState.longestStreak,
                        last7DaysActive = last7,
                        weakSpots = weak,
                        achievements = badges,
                        bestChordCpm = intent.bestChordCpm,
                        bestEarPercent = intent.bestEarPercent
                    )
                }
            }
        }
    }
}

@Composable
fun StudioHubScreen(
    curriculum: Curriculum,
    completedIds: Set<String>,
    streakState: StreakState,
    skillTracker: SkillTracker,
    itemStats: Map<String, WarmupItemStats>,
    bestChordCpm: Int,
    bestEarPercent: Int,
    onOpenTool: (StudioToolDestination) -> Unit,
    onOpenChordLibrary3D: () -> Unit,
    onOpenWarmup: () -> Unit,
    onOpenWeakSpotLesson: (String) -> Unit,
    modifier: Modifier = Modifier,
    viewModel: StudioHubViewModel = viewModel()
) {
    val uiState by viewModel.uiState.collectAsState()

    LaunchedEffect(
        curriculum,
        completedIds,
        streakState,
        skillTracker,
        itemStats,
        bestChordCpm,
        bestEarPercent
    ) {
        viewModel.handleIntent(
            StudioHubIntent.RefreshMetrics(
                curriculum = curriculum,
                completedIds = completedIds,
                streakState = streakState,
                skillTracker = skillTracker,
                itemStats = itemStats,
                bestChordCpm = bestChordCpm,
                bestEarPercent = bestEarPercent
            )
        )
    }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxSize()
            .background(GuitarTheme.background)
            .padding(horizontal = 16.dp, vertical = 10.dp)
    ) {
        val isCompactHeight = maxHeight < 480.dp

        Row(
            modifier = Modifier.fillMaxSize(),
            horizontalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            // Left Column: 2x2 Illustrated Studio Tool Cards + 18 3D Chords Lookup Banner
            Column(
                modifier = Modifier
                    .weight(0.55f)
                    .fillMaxHeight()
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                SectionHeader(
                    title = "Phòng tập & Công cụ",
                    subtitle = "Luyện kỹ thuật chuyên sâu, cảm âm & nhịp phách"
                )

                val destinations = StudioToolDestination.entries
                for (rowIndex in 0 until 2) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        for (colIndex in 0 until 2) {
                            val dest = destinations[rowIndex * 2 + colIndex]
                            val recordBadge = when (dest) {
                                StudioToolDestination.CHORD_TRAINER -> {
                                    if (uiState.bestChordCpm > 0) "${uiState.bestChordCpm} CPM" else null
                                }
                                StudioToolDestination.EAR_TRAINER -> {
                                    if (uiState.bestEarPercent > 0) "${uiState.bestEarPercent}%" else null
                                }
                                else -> null
                            }
                            StudioToolCard(
                                destination = dest,
                                recordBadge = recordBadge,
                                compact = isCompactHeight,
                                onClick = { onOpenTool(dest) },
                                modifier = Modifier.weight(1f)
                            )
                        }
                    }
                }

                // 18 Chords 3D Library Banner
                GuitarCard(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { onOpenChordLibrary3D() },
                    padding = 12.dp
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(if (isCompactHeight) 44.dp else 52.dp)
                                .clip(RoundedCornerShape(14.dp))
                                .background(GuitarTheme.lavender.copy(alpha = 0.16f)),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.PanTool,
                                contentDescription = null,
                                tint = GuitarTheme.lavender,
                                modifier = Modifier.size(26.dp)
                            )
                        }
                        Column(
                            modifier = Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(3.dp)
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                Text(
                                    text = "Cẩm nang 18 Hợp âm 3D",
                                    color = GuitarTheme.ink,
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.ExtraBold
                                )
                                Text(
                                    text = "Capo 0–7",
                                    color = GuitarTheme.gold,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .background(GuitarTheme.gold.copy(alpha = 0.16f))
                                        .padding(horizontal = 7.dp, vertical = 2.dp)
                                )
                            }
                            Text(
                                text = "Xoay bàn tay 3D 360°, ảnh tay thật, bấm từng ngón 1→4 & kiểm tra Micro",
                                color = GuitarTheme.inkSecondary,
                                fontSize = 12.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            FingerLegendRow()
                        }
                        Icon(
                            imageVector = Icons.AutoMirrored.Rounded.ArrowForward,
                            contentDescription = "Mở cẩm nang 3D",
                            tint = GuitarTheme.lavender
                        )
                    }
                }
            }

            // Right Column: 7-Day Activity & AI Weak-Spot Radar Card + 8 Achievements Strip
            Column(
                modifier = Modifier
                    .weight(0.45f)
                    .fillMaxHeight()
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                // 7-Day Activity & AI Weak-Spot Radar Card
                GuitarCard(
                    modifier = Modifier.fillMaxWidth(),
                    padding = 12.dp
                ) {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.AutoAwesome,
                                    contentDescription = null,
                                    tint = GuitarTheme.teal,
                                    modifier = Modifier.size(18.dp)
                                )
                                Text(
                                    text = "Hoạt động 7 ngày & Radar AI",
                                    color = GuitarTheme.ink,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.ExtraBold
                                )
                            }
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(3.dp),
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(GuitarTheme.tangerine.copy(alpha = 0.14f))
                                    .padding(horizontal = 8.dp, vertical = 3.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.LocalFireDepartment,
                                    contentDescription = null,
                                    tint = GuitarTheme.tangerine,
                                    modifier = Modifier.size(14.dp)
                                )
                                Text(
                                    text = "${uiState.streakDays} ngày",
                                    color = GuitarTheme.tangerine,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            }
                        }

                        // 7-Day Activity Bar Strip
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(GuitarTheme.surfaceRaised)
                                .padding(horizontal = 10.dp, vertical = 8.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.Bottom
                        ) {
                            uiState.last7DaysActive.forEachIndexed { idx, isActive ->
                                Column(
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.spacedBy(4.dp)
                                ) {
                                    Box(
                                        modifier = Modifier
                                            .width(20.dp)
                                            .height(if (isActive) 26.dp else 10.dp)
                                            .clip(RoundedCornerShape(6.dp))
                                            .background(
                                                if (isActive) {
                                                    GuitarTheme.primary
                                                } else {
                                                    GuitarTheme.borderStrong.copy(alpha = 0.5f)
                                                }
                                            )
                                    )
                                    Text(
                                        text = WEEKDAY_SHORT_LABELS.getOrElse(idx) { "" },
                                        color = if (isActive) GuitarTheme.ink else GuitarTheme.inkMuted,
                                        fontSize = 9.sp,
                                        fontWeight = if (isActive) FontWeight.Bold else FontWeight.Normal
                                    )
                                }
                            }
                        }

                        // AI Weak-Spot Radar items
                        Text(
                            text = "Điểm cần củng cố theo AI:",
                            color = GuitarTheme.inkSecondary,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Bold
                        )

                        uiState.weakSpots.forEach { spot ->
                            WeakSpotRow(
                                spot = spot,
                                onPracticeClick = {
                                    val itemId = spot.itemId
                                    if (itemId != null && curriculum.item(itemId) != null) {
                                        onOpenWeakSpotLesson(itemId)
                                    } else {
                                        onOpenWarmup()
                                    }
                                }
                            )
                        }
                    }
                }

                // 8 Achievements Strip
                GuitarCard(
                    modifier = Modifier.fillMaxWidth(),
                    padding = 12.dp
                ) {
                    val unlockedCount = uiState.achievements.count { it.unlocked }
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.EmojiEvents,
                                    contentDescription = null,
                                    tint = GuitarTheme.gold,
                                    modifier = Modifier.size(18.dp)
                                )
                                Text(
                                    text = "Huy hiệu Thành tích",
                                    color = GuitarTheme.ink,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.ExtraBold
                                )
                            }
                            Text(
                                text = "$unlockedCount/${uiState.achievements.size} đã mở",
                                color = GuitarTheme.inkMuted,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold
                            )
                        }

                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            uiState.achievements.forEach { badge ->
                                AchievementBadgeCard(badge = badge)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun StudioToolCard(
    destination: StudioToolDestination,
    recordBadge: String?,
    compact: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val spec = LessonArtwork.coverSpecForStudioTool(destination.toolId)
    GuitarCard(
        modifier = modifier.clickable(onClick = onClick),
        padding = if (compact) 8.dp else 10.dp
    ) {
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Box(modifier = Modifier.fillMaxWidth()) {
                LessonArtComposable(
                    spec = spec,
                    cornerRadius = 12.dp,
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(if (compact) 58.dp else 76.dp)
                )
                if (recordBadge != null) {
                    Text(
                        text = recordBadge,
                        color = Color.White,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.ExtraBold,
                        modifier = Modifier
                            .align(Alignment.TopEnd)
                            .padding(6.dp)
                            .clip(CircleShape)
                            .background(GuitarTheme.ink.copy(alpha = 0.78f))
                            .padding(horizontal = 7.dp, vertical = 2.dp)
                    )
                }
            }
            Text(
                text = destination.title,
                color = GuitarTheme.ink,
                fontSize = if (compact) 13.sp else 14.sp,
                fontWeight = FontWeight.ExtraBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = destination.subtitle,
                color = GuitarTheme.inkSecondary,
                fontSize = 11.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
private fun WeakSpotRow(
    spot: WarmupEngine.WeakSpotItem,
    onPracticeClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .defaultMinSize(minHeight = 44.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(GuitarTheme.surfaceRaised)
            .border(1.dp, GuitarTheme.border, RoundedCornerShape(10.dp))
            .clickable(onClick = onPracticeClick)
            .padding(horizontal = 10.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            Text(
                text = spot.title,
                color = GuitarTheme.ink,
                fontSize = 12.sp,
                fontWeight = FontWeight.Bold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Text(
                text = spot.subtitle,
                color = GuitarTheme.inkMuted,
                fontSize = 10.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            LinearProgressIndicator(
                progress = { (spot.accuracyPercent / 100f).coerceIn(0.05f, 1f) },
                color = if (spot.accuracyPercent >= 75) GuitarTheme.mint else GuitarTheme.tangerine,
                trackColor = GuitarTheme.border,
                modifier = Modifier
                    .fillMaxWidth()
                    .height(4.dp)
                    .clip(CircleShape)
            )
        }

        Text(
            text = "Ôn ngay",
            color = GuitarTheme.teal,
            fontSize = 11.sp,
            fontWeight = FontWeight.ExtraBold,
            modifier = Modifier
                .clip(CircleShape)
                .background(GuitarTheme.teal.copy(alpha = 0.14f))
                .padding(horizontal = 9.dp, vertical = 4.dp)
        )
    }
}

@Composable
fun AchievementBadgeCard(
    badge: AchievementBadge,
    modifier: Modifier = Modifier
) {
    val accent = when (badge.tintName) {
        "mint" -> GuitarTheme.mint
        "gold" -> GuitarTheme.gold
        "teal" -> GuitarTheme.teal
        "pink" -> GuitarTheme.pink
        "lavender" -> GuitarTheme.lavender
        else -> GuitarTheme.sky
    }
    val iconVec: ImageVector = when (badge.icon) {
        "flame" -> Icons.Rounded.LocalFireDepartment
        "crown" -> Icons.Rounded.WorkspacePremium
        "bolt" -> Icons.Rounded.Bolt
        "speed" -> Icons.Rounded.Speed
        "ear" -> Icons.Rounded.Hearing
        "music", "guitar" -> Icons.Rounded.MusicNote
        else -> Icons.Rounded.EmojiEvents
    }

    Column(
        modifier = modifier
            .width(128.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(
                if (badge.unlocked) accent.copy(alpha = 0.13f) else GuitarTheme.surfaceRaised
            )
            .border(
                width = 1.dp,
                color = if (badge.unlocked) accent.copy(alpha = 0.55f) else GuitarTheme.border,
                shape = RoundedCornerShape(12.dp)
            )
            .padding(9.dp),
        verticalArrangement = Arrangement.spacedBy(5.dp)
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
            modifier = Modifier.fillMaxWidth()
        ) {
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .clip(CircleShape)
                    .background(if (badge.unlocked) accent else GuitarTheme.borderStrong.copy(alpha = 0.4f)),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = iconVec,
                    contentDescription = null,
                    tint = if (badge.unlocked) Color.White else GuitarTheme.inkMuted,
                    modifier = Modifier.size(16.dp)
                )
            }
            Text(
                text = badge.progressText,
                color = if (badge.unlocked) accent else GuitarTheme.inkMuted,
                fontSize = 10.sp,
                fontWeight = FontWeight.ExtraBold
            )
        }
        Text(
            text = badge.title,
            color = if (badge.unlocked) GuitarTheme.ink else GuitarTheme.inkSecondary,
            fontSize = 11.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        Text(
            text = badge.subtitle,
            color = GuitarTheme.inkMuted,
            fontSize = 9.sp,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis,
            lineHeight = 12.sp
        )
        LinearProgressIndicator(
            progress = { badge.progress.toFloat().coerceIn(0f, 1f) },
            color = accent,
            trackColor = GuitarTheme.border,
            modifier = Modifier
                .fillMaxWidth()
                .height(4.dp)
                .clip(CircleShape)
        )
    }
}
