package com.locnguyen.sakuraguitar.feature.library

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
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AccountBalance
import androidx.compose.material.icons.rounded.CameraAlt
import androidx.compose.material.icons.rounded.Clear
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.Headphones
import androidx.compose.material.icons.rounded.Lightbulb
import androidx.compose.material.icons.rounded.MusicNote
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material.icons.rounded.UploadFile
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.GuitarLesson
import com.locnguyen.sakuraguitar.core.progression.LessonArtwork
import com.locnguyen.sakuraguitar.core.progression.LessonCoverStyle
import com.locnguyen.sakuraguitar.ui.ComposerAssetPortrait
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.LessonArtComposable
import com.locnguyen.sakuraguitar.ui.SectionHeader
import com.locnguyen.sakuraguitar.ui.SimpleSegmentedToggle
import com.locnguyen.sakuraguitar.ui.TabAndStaffPreviewComposable
import java.text.Normalizer
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

private val NEW_YEAR_TET_AND_VIET_FOLK_IDS = setOf(
    "song-auld-lang-syne",
    "song-radetzky-new-year",
    "song-handel-fireworks",
    "song-ode-to-joy",
    "song-beo-dat-may-troi",
    "song-trong-com",
    "song-ly-cay-bong",
    "song-cay-truc-xinh",
    "song-ly-ngua-o",
    "song-tet-hoi-xuan",
    "song-vivaldi-spring",
    "song-strauss-spring-waltz",
    "strum-newyear-countdown",
    "strum-tet-festival"
)

enum class LibraryFilterChip(val key: String, val title: String) {
    ALL("all", "Tất cả"),
    NEW_YEAR_TET_FOLK("tet", "Năm mới · Tết & Dân ca"),
    STRUM_STYLES("strum", "Điệu quạt"),
    FINGERSTYLE("fingerstyle", "Fingerstyle"),
    SCANNED("scanned", "Đã quét")
}

data class ArtistFilterItem(
    val artist: String,
    val assetName: String?,
    val count: Int
)

sealed interface LibraryIntent {
    data class SelectFilter(val filter: LibraryFilterChip) : LibraryIntent
    data class UpdateSearchQuery(val query: String) : LibraryIntent
    data class SelectArtist(val artist: String?) : LibraryIntent
    data class SelectLesson(val lessonId: String?) : LibraryIntent
    data class SetShowStaffNotation(val showStaff: Boolean) : LibraryIntent
    data class SetPreviewPlayingId(val lessonId: String?) : LibraryIntent
}

data class LibraryUiState(
    val filter: LibraryFilterChip = LibraryFilterChip.ALL,
    val searchQuery: String = "",
    val selectedArtist: String? = null,
    val selectedLessonId: String? = null,
    val shouldShowStaffNotation: Boolean = false,
    val previewPlayingLessonId: String? = null
)

class LibraryViewModel(initialFilterKey: String? = null) : ViewModel() {

    private val initialFilter = LibraryFilterChip.entries.firstOrNull {
        it.key.equals(initialFilterKey, ignoreCase = true) ||
            it.name.equals(initialFilterKey, ignoreCase = true)
    } ?: LibraryFilterChip.ALL

    private val _uiState = MutableStateFlow(LibraryUiState(filter = initialFilter))
    val uiState: StateFlow<LibraryUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: LibraryIntent) {
        when (intent) {
            is LibraryIntent.SelectFilter -> {
                _uiState.update { state ->
                    val nextArtist = if (
                        intent.filter == LibraryFilterChip.STRUM_STYLES ||
                        intent.filter == LibraryFilterChip.SCANNED
                    ) {
                        null
                    } else {
                        state.selectedArtist
                    }
                    state.copy(
                        filter = intent.filter,
                        selectedArtist = nextArtist,
                        previewPlayingLessonId = null
                    )
                }
            }
            is LibraryIntent.UpdateSearchQuery -> {
                _uiState.update { it.copy(searchQuery = intent.query) }
            }
            is LibraryIntent.SelectArtist -> {
                _uiState.update { state ->
                    val resolved = if (state.selectedArtist == intent.artist) null else intent.artist
                    state.copy(selectedArtist = resolved)
                }
            }
            is LibraryIntent.SelectLesson -> {
                _uiState.update {
                    it.copy(
                        selectedLessonId = intent.lessonId,
                        previewPlayingLessonId = null
                    )
                }
            }
            is LibraryIntent.SetShowStaffNotation -> {
                _uiState.update { it.copy(shouldShowStaffNotation = intent.showStaff) }
            }
            is LibraryIntent.SetPreviewPlayingId -> {
                _uiState.update { it.copy(previewPlayingLessonId = intent.lessonId) }
            }
        }
    }
}

@Composable
fun LibraryScreen(
    curriculum: Curriculum,
    scannedLessons: List<GuitarLesson>,
    soundEngine: PracticeSoundEngine,
    instrument: GuitarInstrument,
    initialFilterKey: String? = null,
    onOpenScanner: () -> Unit,
    onDeleteScanned: (String) -> Unit,
    onPlayLesson: (String) -> Unit,
    onPracticeLesson: (GuitarLesson) -> Unit,
    modifier: Modifier = Modifier
) {
    val viewModel = remember(initialFilterKey) { LibraryViewModel(initialFilterKey) }
    val uiState by viewModel.uiState.collectAsState()

    DisposableEffect(Unit) {
        onDispose {
            soundEngine.stop()
        }
    }

    val creditedSongs = remember(curriculum) {
        val allCredited = curriculum.lessons.filter { it.credit != null }
        val songsUnit = curriculum.units.firstOrNull { it.id == "songs" }
        if (songsUnit == null) {
            allCredited
        } else {
            val rankMap = songsUnit.items.withIndex().associate { (idx, id) -> id to idx }
            allCredited.sortedBy { rankMap[it.id] ?: Int.MAX_VALUE }
        }
    }

    val strumLessons = remember(curriculum) {
        curriculum.lessons.filter { !it.style.isNullOrBlank() }
    }

    val baseSongsForFilter = remember(creditedSongs, uiState.filter) {
        when (uiState.filter) {
            LibraryFilterChip.ALL -> creditedSongs
            LibraryFilterChip.NEW_YEAR_TET_FOLK ->
                creditedSongs.filter { NEW_YEAR_TET_AND_VIET_FOLK_IDS.contains(it.id) }
            LibraryFilterChip.FINGERSTYLE ->
                creditedSongs.filter {
                    it.track.equals("fingerstyle", ignoreCase = true) ||
                        it.skills.contains("fingerpicking")
                }
            LibraryFilterChip.STRUM_STYLES, LibraryFilterChip.SCANNED -> emptyList()
        }
    }

    val artistFilters = remember(baseSongsForFilter, uiState.filter) {
        if (
            uiState.filter != LibraryFilterChip.ALL &&
            uiState.filter != LibraryFilterChip.NEW_YEAR_TET_FOLK &&
            uiState.filter != LibraryFilterChip.FINGERSTYLE
        ) {
            emptyList()
        } else {
            val order = mutableListOf<String>()
            val counts = mutableMapOf<String, Int>()
            val assets = mutableMapOf<String, String?>()
            for (song in baseSongsForFilter) {
                val artist = resolveLessonArtist(song) ?: continue
                if (!counts.containsKey(artist)) {
                    order.add(artist)
                }
                counts[artist] = (counts[artist] ?: 0) + 1
                if (assets[artist] == null) {
                    assets[artist] = portraitAssetForLesson(song)
                }
            }
            order.mapIndexed { idx, artist ->
                idx to ArtistFilterItem(
                    artist = artist,
                    assetName = assets[artist],
                    count = counts[artist] ?: 0
                )
            }.sortedWith(
                compareByDescending<Pair<Int, ArtistFilterItem>> { it.second.count }
                    .thenBy { it.first }
            ).map { it.second }
        }
    }

    val visibleScanned = remember(scannedLessons, uiState.filter, uiState.selectedArtist, uiState.searchQuery) {
        if (uiState.selectedArtist != null) {
            emptyList()
        } else {
            when (uiState.filter) {
                LibraryFilterChip.ALL, LibraryFilterChip.SCANNED ->
                    scannedLessons.filter { matchesDiacriticSearch(it, uiState.searchQuery) }
                else -> emptyList()
            }
        }
    }

    val visibleSongs = remember(baseSongsForFilter, uiState.selectedArtist, uiState.searchQuery) {
        baseSongsForFilter.filter { song ->
            val artistOk = uiState.selectedArtist == null || resolveLessonArtist(song) == uiState.selectedArtist
            artistOk && matchesDiacriticSearch(song, uiState.searchQuery)
        }
    }

    val visibleStrums = remember(strumLessons, uiState.filter, uiState.selectedArtist, uiState.searchQuery) {
        if (uiState.selectedArtist != null) {
            emptyList()
        } else {
            when (uiState.filter) {
                LibraryFilterChip.ALL, LibraryFilterChip.STRUM_STYLES ->
                    strumLessons.filter { matchesDiacriticSearch(it, uiState.searchQuery) }
                LibraryFilterChip.NEW_YEAR_TET_FOLK ->
                    strumLessons.filter {
                        NEW_YEAR_TET_AND_VIET_FOLK_IDS.contains(it.id) &&
                            matchesDiacriticSearch(it, uiState.searchQuery)
                    }
                else -> emptyList()
            }
        }
    }

    val allVisible = remember(visibleScanned, visibleSongs, visibleStrums) {
        visibleScanned + visibleSongs + visibleStrums
    }

    val selectedLesson = remember(uiState.selectedLessonId, allVisible) {
        allVisible.firstOrNull { it.id == uiState.selectedLessonId } ?: allVisible.firstOrNull()
    }

    LaunchedEffect(allVisible) {
        if (uiState.selectedLessonId == null || allVisible.none { it.id == uiState.selectedLessonId }) {
            viewModel.handleIntent(LibraryIntent.SelectLesson(allVisible.firstOrNull()?.id))
        }
    }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxSize()
            .background(GuitarTheme.background)
    ) {
        val containerMaxWidth = maxWidth
        val isCompactHeight = maxHeight < GuitarTheme.COMPACT_LANDSCAPE_HEIGHT_DP.dp
        val isMasterDetail = containerMaxWidth >= 800.dp

        Column(
            modifier = Modifier
                .widthIn(max = GuitarTheme.CANVAS_MAX_WIDTH_DP.dp)
                .fillMaxSize()
                .align(Alignment.TopCenter)
        ) {
            // Filter chips + Diacritic Search + Scan CTA + Artist Portrait Strip
            LibraryHeaderBar(
                uiState = uiState,
                artistFilters = artistFilters,
                isWide = containerMaxWidth >= 720.dp,
                isCompactHeight = isCompactHeight,
                onSelectFilter = {
                    soundEngine.stop()
                    viewModel.handleIntent(LibraryIntent.SelectFilter(it))
                },
                onSearchChange = { viewModel.handleIntent(LibraryIntent.UpdateSearchQuery(it)) },
                onSelectArtist = { viewModel.handleIntent(LibraryIntent.SelectArtist(it)) },
                onOpenScanner = {
                    soundEngine.stop()
                    onOpenScanner()
                }
            )

            if (isMasterDetail) {
                Row(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth()
                        .padding(horizontal = 16.dp),
                    horizontalArrangement = Arrangement.spacedBy(16.dp),
                    verticalAlignment = Alignment.Top
                ) {
                    // Master Column: Scan Dropzone + 2-column Song/Strum/Scanned list
                    LibraryMasterListColumn(
                        visibleScanned = visibleScanned,
                        visibleSongs = visibleSongs,
                        visibleStrums = visibleStrums,
                        selectedLessonId = selectedLesson?.id,
                        onOpenScanner = onOpenScanner,
                        onDeleteScanned = onDeleteScanned,
                        onClearFilters = {
                            viewModel.handleIntent(LibraryIntent.UpdateSearchQuery(""))
                            viewModel.handleIntent(LibraryIntent.SelectArtist(null))
                        },
                        onTapCard = { lesson ->
                            soundEngine.stop()
                            viewModel.handleIntent(LibraryIntent.SelectLesson(lesson.id))
                        },
                        onPlayNow = { lesson ->
                            soundEngine.stop()
                            onPlayLesson(lesson.id)
                        },
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxHeight()
                    )

                    // Detail Column: Portrait + EraNote + Tab/Staff Preview + Practice / Play CTAs
                    LibraryDetailColumn(
                        lesson = selectedLesson,
                        isScanned = selectedLesson != null && scannedLessons.any { it.id == selectedLesson.id },
                        showStaff = uiState.shouldShowStaffNotation,
                        isPreviewPlaying = selectedLesson != null && uiState.previewPlayingLessonId == selectedLesson.id,
                        onToggleNotation = { showStaff ->
                            viewModel.handleIntent(LibraryIntent.SetShowStaffNotation(showStaff))
                        },
                        onToggleAudioPreview = { lesson ->
                            if (uiState.previewPlayingLessonId == lesson.id) {
                                soundEngine.stop()
                                viewModel.handleIntent(LibraryIntent.SetPreviewPlayingId(null))
                            } else {
                                soundEngine.playLessonPreview(
                                    lesson = lesson,
                                    instrument = instrument
                                )
                                viewModel.handleIntent(LibraryIntent.SetPreviewPlayingId(lesson.id))
                            }
                        },
                        onPractice = { lesson ->
                            soundEngine.stop()
                            onPracticeLesson(lesson)
                        },
                        onPlayNow = { lesson ->
                            soundEngine.stop()
                            onPlayLesson(lesson.id)
                        },
                        modifier = Modifier
                            .width((containerMaxWidth * 0.37f).coerceIn(330.dp, 446.dp))
                            .fillMaxHeight()
                    )
                }
            } else {
                // Compact Phone Landscape Grid
                LibraryMasterListColumn(
                    visibleScanned = visibleScanned,
                    visibleSongs = visibleSongs,
                    visibleStrums = visibleStrums,
                    selectedLessonId = null,
                    onOpenScanner = onOpenScanner,
                    onDeleteScanned = onDeleteScanned,
                    onClearFilters = {
                        viewModel.handleIntent(LibraryIntent.UpdateSearchQuery(""))
                        viewModel.handleIntent(LibraryIntent.SelectArtist(null))
                    },
                    onTapCard = { lesson ->
                        soundEngine.stop()
                        onPracticeLesson(lesson)
                    },
                    onPlayNow = { lesson ->
                        soundEngine.stop()
                        onPlayLesson(lesson.id)
                    },
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth()
                        .padding(horizontal = 14.dp)
                )
            }
        }
    }
}

@Composable
private fun LibraryHeaderBar(
    uiState: LibraryUiState,
    artistFilters: List<ArtistFilterItem>,
    isWide: Boolean,
    isCompactHeight: Boolean,
    onSelectFilter: (LibraryFilterChip) -> Unit,
    onSearchChange: (String) -> Unit,
    onSelectArtist: (String?) -> Unit,
    onOpenScanner: () -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(
                horizontal = 16.dp,
                vertical = if (isCompactHeight) 5.dp else 8.dp
            ),
        verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 5.dp else 7.dp)
    ) {
        if (isWide) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Row(
                    modifier = Modifier
                        .weight(1f, fill = false)
                        .horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(7.dp)
                ) {
                    LibraryFilterChip.entries.forEach { chip ->
                        GuitarPillButton(
                            text = chip.title,
                            isSelected = uiState.filter == chip,
                            minHeight = 44.dp,
                            onClick = { onSelectFilter(chip) }
                        )
                    }
                }

                LibrarySearchPill(
                    query = uiState.searchQuery,
                    isCompact = isCompactHeight,
                    onQueryChange = onSearchChange,
                    modifier = Modifier
                        .weight(1f)
                        .widthIn(min = 180.dp, max = 330.dp)
                )

                GuitarPillButton(
                    text = if (isCompactHeight) "Quét Tab" else "Quét Tab từ Ảnh / PDF",
                    icon = Icons.Rounded.CameraAlt,
                    isSelected = true,
                    activeTint = GuitarTheme.primary,
                    minHeight = 44.dp,
                    onClick = onOpenScanner
                )
            }
        } else {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Row(
                    modifier = Modifier
                        .weight(1f)
                        .horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    LibraryFilterChip.entries.forEach { chip ->
                        GuitarPillButton(
                            text = chip.title,
                            isSelected = uiState.filter == chip,
                            minHeight = 44.dp,
                            onClick = { onSelectFilter(chip) }
                        )
                    }
                }
                GuitarPillButton(
                    text = "Quét Tab",
                    icon = Icons.Rounded.CameraAlt,
                    isSelected = true,
                    minHeight = 44.dp,
                    onClick = onOpenScanner
                )
            }
            LibrarySearchPill(
                query = uiState.searchQuery,
                isCompact = true,
                onQueryChange = onSearchChange,
                modifier = Modifier.fillMaxWidth()
            )
        }

        if (artistFilters.isNotEmpty()) {
            LazyRow(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(7.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                item(key = "artist_label") {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp),
                        modifier = Modifier.padding(end = 2.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Person,
                            contentDescription = null,
                            tint = GuitarTheme.gold,
                            modifier = Modifier.size(14.dp)
                        )
                        Text(
                            text = "Nghệ sĩ",
                            style = MaterialTheme.typography.labelSmall,
                            color = GuitarTheme.muted
                        )
                    }
                }

                item(key = "artist_all") {
                    val allActive = uiState.selectedArtist == null
                    Box(
                        modifier = Modifier
                            .defaultMinSize(minHeight = 44.dp)
                            .clip(RoundedCornerShape(50))
                            .background(
                                if (allActive) GuitarTheme.mintSoft else GuitarTheme.surface,
                                RoundedCornerShape(50)
                            )
                            .border(
                                1.3.dp,
                                if (allActive) GuitarTheme.primary else GuitarTheme.border,
                                RoundedCornerShape(50)
                            )
                            .clickable { onSelectArtist(null) }
                            .padding(horizontal = 12.dp, vertical = 6.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = "Tất cả nghệ sĩ",
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (allActive) GuitarTheme.primaryDeep else GuitarTheme.ink
                        )
                    }
                }

                items(artistFilters, key = { it.artist }) { item ->
                    val isSelected = uiState.selectedArtist == item.artist
                    Row(
                        modifier = Modifier
                            .defaultMinSize(minHeight = 44.dp)
                            .clip(RoundedCornerShape(50))
                            .background(
                                if (isSelected) GuitarTheme.mintSoft else GuitarTheme.surface,
                                RoundedCornerShape(50)
                            )
                            .border(
                                1.3.dp,
                                if (isSelected) GuitarTheme.primary else GuitarTheme.border,
                                RoundedCornerShape(50)
                            )
                            .clickable { onSelectArtist(item.artist) }
                            .padding(start = 6.dp, end = 10.dp, top = 4.dp, bottom = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        ComposerAssetPortrait(
                            assetName = item.assetName,
                            modifier = Modifier
                                .size(if (isCompactHeight) 20.dp else 22.dp)
                                .clip(CircleShape)
                                .border(0.8.dp, GuitarTheme.border, CircleShape)
                        )
                        Text(
                            text = item.artist,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (isSelected) GuitarTheme.primaryDeep else GuitarTheme.ink,
                            maxLines = 1
                        )
                        Text(
                            text = "${item.count}",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (isSelected) GuitarTheme.primaryDeep else GuitarTheme.muted,
                            modifier = Modifier
                                .background(
                                    if (isSelected) GuitarTheme.surface else GuitarTheme.raised,
                                    RoundedCornerShape(50)
                                )
                                .padding(horizontal = 5.dp, vertical = 1.dp)
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun LibrarySearchPill(
    query: String,
    isCompact: Boolean,
    onQueryChange: (String) -> Unit,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier
            .defaultMinSize(minHeight = 44.dp)
            .background(GuitarTheme.surface, RoundedCornerShape(50))
            .border(
                1.4.dp,
                if (query.isEmpty()) GuitarTheme.border else GuitarTheme.primary,
                RoundedCornerShape(50)
            )
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(7.dp)
    ) {
        Icon(
            imageVector = Icons.Rounded.Search,
            contentDescription = null,
            tint = GuitarTheme.muted,
            modifier = Modifier.size(15.dp)
        )
        Box(
            modifier = Modifier.weight(1f),
            contentAlignment = Alignment.CenterStart
        ) {
            if (query.isEmpty()) {
                Text(
                    text = "Tìm bài hát, nghệ sĩ, năm (vd: Tết, Strauss, 1848)...",
                    fontSize = 11.5.sp,
                    color = GuitarTheme.muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            BasicTextField(
                value = query,
                onValueChange = onQueryChange,
                singleLine = true,
                textStyle = TextStyle(
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    color = GuitarTheme.ink
                ),
                cursorBrush = SolidColor(GuitarTheme.primary),
                modifier = Modifier.fillMaxWidth()
            )
        }
        if (query.isNotEmpty()) {
            Icon(
                imageVector = Icons.Rounded.Clear,
                contentDescription = "Xoá tìm kiếm",
                tint = GuitarTheme.muted,
                modifier = Modifier
                    .size(16.dp)
                    .clickable { onQueryChange("") }
            )
        }
    }
}

@Composable
private fun LibraryMasterListColumn(
    visibleScanned: List<GuitarLesson>,
    visibleSongs: List<GuitarLesson>,
    visibleStrums: List<GuitarLesson>,
    selectedLessonId: String?,
    onOpenScanner: () -> Unit,
    onDeleteScanned: (String) -> Unit,
    onClearFilters: () -> Unit,
    onTapCard: (GuitarLesson) -> Unit,
    onPlayNow: (GuitarLesson) -> Unit,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier.verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        // Scan Photo / PDF Banner
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(GuitarTheme.surface, RoundedCornerShape(16.dp))
                .border(1.4.dp, GuitarTheme.border, RoundedCornerShape(16.dp))
                .clickable(onClick = onOpenScanner)
                .padding(11.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Box(
                modifier = Modifier
                    .size(38.dp)
                    .background(GuitarTheme.mintSoft, RoundedCornerShape(11.dp)),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = Icons.Rounded.UploadFile,
                    contentDescription = null,
                    tint = GuitarTheme.mint,
                    modifier = Modifier.size(20.dp)
                )
            }
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = "Bấm để quét Tab từ Ảnh hoặc PDF",
                    style = MaterialTheme.typography.titleSmall,
                    color = GuitarTheme.ink
                )
                Text(
                    text = "Nhận diện tự động bản Tab 6 dây & Khuông nhạc offline trên máy",
                    style = MaterialTheme.typography.bodySmall,
                    color = GuitarTheme.muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }

        // Scanned Tabs Section
        if (visibleScanned.isNotEmpty()) {
            SectionHeader(
                title = "Đã quét",
                icon = Icons.Rounded.Description,
                tint = GuitarTheme.mint
            ) {
                Text(
                    text = "${visibleScanned.size}",
                    style = MaterialTheme.typography.labelMedium,
                    color = GuitarTheme.muted
                )
            }
            TwoColumnLessonGrid(
                lessons = visibleScanned,
                selectedLessonId = selectedLessonId,
                badgeProvider = { "TAB ĐÃ QUÉT" to GuitarTheme.mint },
                onTapCard = onTapCard,
                onPlayNow = onPlayNow,
                onDelete = onDeleteScanned
            )
        }

        // Credited Songs Section
        if (visibleSongs.isNotEmpty()) {
            SectionHeader(
                title = "Bài hát",
                icon = Icons.Rounded.MusicNote,
                tint = GuitarTheme.gold
            ) {
                Text(
                    text = "${visibleSongs.size} bài",
                    style = MaterialTheme.typography.labelMedium,
                    color = GuitarTheme.muted
                )
            }
            TwoColumnLessonGrid(
                lessons = visibleSongs,
                selectedLessonId = selectedLessonId,
                badgeProvider = { song ->
                    if (song.track.equals("fingerstyle", ignoreCase = true)) {
                        "Fingerstyle" to GuitarTheme.pink
                    } else {
                        "Giai điệu" to GuitarTheme.gold
                    }
                },
                onTapCard = onTapCard,
                onPlayNow = onPlayNow
            )
        }

        // Strumming Styles Section
        if (visibleStrums.isNotEmpty()) {
            SectionHeader(
                title = "Điệu quạt",
                icon = Icons.Rounded.MusicNote,
                tint = GuitarTheme.teal
            ) {
                Text(
                    text = "${visibleStrums.size} điệu",
                    style = MaterialTheme.typography.labelMedium,
                    color = GuitarTheme.muted
                )
            }
            TwoColumnLessonGrid(
                lessons = visibleStrums,
                selectedLessonId = selectedLessonId,
                badgeProvider = { item -> strumStyleLabel(item.style) to GuitarTheme.teal },
                onTapCard = onTapCard,
                onPlayNow = onPlayNow
            )
        }

        if (visibleScanned.isEmpty() && visibleSongs.isEmpty() && visibleStrums.isEmpty()) {
            GuitarCard(modifier = Modifier.fillMaxWidth()) {
                Column(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(
                        text = "Không tìm thấy bài phù hợp",
                        style = MaterialTheme.typography.titleSmall,
                        color = GuitarTheme.ink
                    )
                    GuitarTactileButton(
                        text = "Xoá bộ lọc",
                        isPrimary = false,
                        minHeight = 44.dp,
                        onClick = onClearFilters
                    )
                }
            }
        }

        Spacer(modifier = Modifier.height(16.dp))
    }
}

@Composable
private fun TwoColumnLessonGrid(
    lessons: List<GuitarLesson>,
    selectedLessonId: String?,
    badgeProvider: (GuitarLesson) -> Pair<String, Color>,
    onTapCard: (GuitarLesson) -> Unit,
    onPlayNow: (GuitarLesson) -> Unit,
    onDelete: ((String) -> Unit)? = null
) {
    val rows = remember(lessons) { lessons.chunked(2) }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        rows.forEach { pair ->
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                pair.forEach { lesson ->
                    val (badge, tint) = badgeProvider(lesson)
                    val isSelected = selectedLessonId == lesson.id
                    LibrarySongCard(
                        lesson = lesson,
                        badge = badge,
                        tint = tint,
                        isSelected = isSelected,
                        onTapCard = { onTapCard(lesson) },
                        onPlayNow = { onPlayNow(lesson) },
                        onDelete = onDelete?.let { del -> { del(lesson.id) } },
                        modifier = Modifier.weight(1f)
                    )
                }
                if (pair.size == 1) {
                    Spacer(modifier = Modifier.weight(1f))
                }
            }
        }
    }
}

@Composable
private fun LibrarySongCard(
    lesson: GuitarLesson,
    badge: String,
    tint: Color,
    isSelected: Boolean,
    onTapCard: () -> Unit,
    onPlayNow: () -> Unit,
    onDelete: (() -> Unit)? = null,
    modifier: Modifier = Modifier
) {
    GuitarCard(
        modifier = modifier,
        padding = 11.dp,
        radius = 18.dp,
        fill = if (isSelected) GuitarTheme.mintSoft else GuitarTheme.surface,
        borderColor = if (isSelected) GuitarTheme.primary else GuitarTheme.border,
        lipColor = if (isSelected) GuitarTheme.primaryDeep else GuitarTheme.lip,
        lipHeight = 3.dp,
        onClick = onTapCard
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            val credit = lesson.credit
            if (credit != null) {
                val asset = portraitAssetForLesson(lesson)
                ComposerAssetPortrait(
                    assetName = asset,
                    fallbackTint = tint,
                    modifier = Modifier
                        .size(52.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .border(1.dp, GuitarTheme.border, RoundedCornerShape(12.dp))
                )
            } else {
                LessonArtComposable(
                    spec = LessonArtwork.coverSpecForLesson(lesson),
                    height = 50.dp,
                    cornerRadius = 11.dp,
                    tint = tint,
                    modifier = Modifier.width(74.dp)
                )
            }

            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = lesson.title,
                    style = MaterialTheme.typography.titleSmall,
                    color = GuitarTheme.ink,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = lessonSubtitleLine(lesson),
                    style = MaterialTheme.typography.bodySmall,
                    color = GuitarTheme.muted,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }

            if (onDelete != null) {
                Box(
                    modifier = Modifier
                        .size(44.dp)
                        .clip(CircleShape)
                        .clickable(onClick = onDelete),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = Icons.Rounded.DeleteOutline,
                        contentDescription = "Xoá bản quét",
                        tint = GuitarTheme.pink,
                        modifier = Modifier.size(19.dp)
                    )
                }
            }
        }

        Spacer(modifier = Modifier.height(7.dp))

        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            Text(
                text = badge,
                fontSize = 10.sp,
                fontWeight = FontWeight.Bold,
                color = tint,
                modifier = Modifier
                    .background(tint.copy(alpha = 0.14f), RoundedCornerShape(50))
                    .padding(horizontal = 8.dp, vertical = 2.5.dp)
            )
            Text(
                text = "${lesson.tempo} BPM",
                style = MaterialTheme.typography.labelSmall,
                color = GuitarTheme.muted
            )
            Spacer(modifier = Modifier.weight(1f))
            Row(
                modifier = Modifier
                    .defaultMinSize(minHeight = 44.dp)
                    .clip(RoundedCornerShape(50))
                    .background(GuitarTheme.primary, RoundedCornerShape(50))
                    .clickable(onClick = onPlayNow)
                    .padding(horizontal = 12.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Icon(
                    imageVector = Icons.Rounded.PlayArrow,
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(13.dp)
                )
                Text(
                    text = "Chơi",
                    fontSize = 10.5.sp,
                    fontWeight = FontWeight.Bold,
                    color = Color.White
                )
            }
        }
    }
}

@Composable
private fun LibraryDetailColumn(
    lesson: GuitarLesson?,
    isScanned: Boolean,
    showStaff: Boolean,
    isPreviewPlaying: Boolean,
    onToggleNotation: (Boolean) -> Unit,
    onToggleAudioPreview: (GuitarLesson) -> Unit,
    onPractice: (GuitarLesson) -> Unit,
    onPlayNow: (GuitarLesson) -> Unit,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier.verticalScroll(rememberScrollState())
    ) {
        if (lesson == null) {
            GuitarCard(modifier = Modifier.fillMaxWidth()) {
                Text(
                    text = "Chọn một bài hát để xem trước",
                    style = MaterialTheme.typography.titleMedium,
                    color = GuitarTheme.muted
                )
            }
        } else {
            val meterTop = lesson.meter.getOrElse(0) { 4 }.coerceAtLeast(1)
            val meterBottom = lesson.meter.getOrElse(1) { 4 }.coerceAtLeast(1)
            val ticksPerBar = (lesson.ticksPerBeat * meterTop * 4) / meterBottom
            val maxEnd = lesson.events.maxOfOrNull { it.startTick + it.durationTick } ?: ticksPerBar
            val barCount = ((maxEnd + ticksPerBar - 1) / ticksPerBar.coerceAtLeast(1)).coerceAtLeast(1)

            GuitarCard(
                modifier = Modifier.fillMaxWidth(),
                padding = 16.dp,
                radius = 20.dp
            ) {
                val credit = lesson.credit
                if (credit != null) {
                    val asset = portraitAssetForLesson(lesson)
                    Row(
                        verticalAlignment = Alignment.Top,
                        horizontalArrangement = Arrangement.spacedBy(13.dp)
                    ) {
                        ComposerAssetPortrait(
                            assetName = asset,
                            modifier = Modifier
                                .size(74.dp)
                                .clip(RoundedCornerShape(16.dp))
                                .border(1.5.dp, GuitarTheme.border, RoundedCornerShape(16.dp))
                        )
                        Column(
                            modifier = Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(5.dp)
                        ) {
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                val trackColor = GuitarTheme.trackColor(lesson.track)
                                DetailBadgePill(
                                    text = if (lesson.track.equals("fingerstyle", true)) "Fingerstyle" else "Giai điệu",
                                    fill = trackColor.copy(alpha = 0.14f),
                                    textColor = trackColor
                                )
                                credit.year?.let { yr ->
                                    DetailBadgePill(
                                        text = "Sáng tác năm $yr",
                                        fill = GuitarTheme.gold.copy(alpha = 0.16f),
                                        textColor = GuitarTheme.amberDeep
                                    )
                                }
                            }
                            Text(
                                text = lesson.title,
                                style = MaterialTheme.typography.titleMedium,
                                color = GuitarTheme.ink
                            )
                            Text(
                                text = credit.artist?.takeIf { it.isNotBlank() } ?: credit.composer,
                                style = MaterialTheme.typography.bodyMedium,
                                color = GuitarTheme.muted
                            )
                        }
                    }

                    Spacer(modifier = Modifier.height(10.dp))

                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        DetailBadgePill("${lesson.tempo} BPM", GuitarTheme.raised, GuitarTheme.ink)
                        DetailBadgePill("$barCount ô nhịp", GuitarTheme.raised, GuitarTheme.muted)
                    }

                    if (!credit.eraNote.isNullOrBlank()) {
                        Spacer(modifier = Modifier.height(10.dp))
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .background(Color(0xFFFDF8EC), RoundedCornerShape(12.dp))
                                .border(1.dp, GuitarTheme.border, RoundedCornerShape(12.dp))
                                .padding(10.dp),
                            verticalAlignment = Alignment.Top,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.AccountBalance,
                                contentDescription = null,
                                tint = GuitarTheme.gold,
                                modifier = Modifier.size(15.dp)
                            )
                            Text(
                                text = credit.eraNote,
                                style = MaterialTheme.typography.bodySmall,
                                color = GuitarTheme.ink
                            )
                        }
                    }
                } else {
                    LessonArtComposable(
                        spec = LessonArtwork.coverSpecForLesson(lesson),
                        height = 120.dp,
                        cornerRadius = 15.dp,
                        tint = if (lesson.style != null) GuitarTheme.teal else GuitarTheme.primary
                    )

                    Spacer(modifier = Modifier.height(10.dp))

                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        if (isScanned) {
                            DetailBadgePill("TAB ĐÃ QUÉT", GuitarTheme.mintSoft, GuitarTheme.mint)
                        } else if (lesson.style != null) {
                            DetailBadgePill(
                                strumStyleLabel(lesson.style),
                                GuitarTheme.teal.copy(alpha = 0.14f),
                                GuitarTheme.teal
                            )
                        }
                        DetailBadgePill("${lesson.tempo} BPM", GuitarTheme.raised, GuitarTheme.ink)
                        DetailBadgePill("$barCount ô nhịp", GuitarTheme.raised, GuitarTheme.muted)
                    }

                    Spacer(modifier = Modifier.height(8.dp))

                    Text(
                        text = lesson.title,
                        style = MaterialTheme.typography.headlineSmall,
                        color = GuitarTheme.ink
                    )
                    if (lesson.detail.isNotBlank()) {
                        Text(
                            text = lesson.detail,
                            style = MaterialTheme.typography.bodyMedium,
                            color = GuitarTheme.muted
                        )
                    }
                }

                if (lesson.coaching.isNotBlank()) {
                    Spacer(modifier = Modifier.height(10.dp))
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .background(GuitarTheme.raised, RoundedCornerShape(12.dp))
                            .padding(10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Lightbulb,
                            contentDescription = null,
                            tint = GuitarTheme.gold,
                            modifier = Modifier.size(16.dp)
                        )
                        Text(
                            text = lesson.coaching,
                            style = MaterialTheme.typography.bodySmall,
                            color = GuitarTheme.ink
                        )
                    }
                }

                Spacer(modifier = Modifier.height(12.dp))

                // Bar 1 Tab / Staff Preview Header
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Text(
                        text = "Ô nhịp 1",
                        style = MaterialTheme.typography.labelMedium,
                        color = GuitarTheme.muted
                    )
                    SimpleSegmentedToggle(
                        options = listOf("Tab", "Khuông"),
                        selectedIndex = if (showStaff) 1 else 0,
                        onSelect = { idx -> onToggleNotation(idx == 1) }
                    )
                }

                Spacer(modifier = Modifier.height(8.dp))

                TabAndStaffPreviewComposable(
                    lesson = lesson,
                    barIndex = 0,
                    showStaff = showStaff
                )

                Spacer(modifier = Modifier.height(12.dp))

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    GuitarTactileButton(
                        text = if (isPreviewPlaying) "Dừng" else "Nghe",
                        icon = if (isPreviewPlaying) Icons.Rounded.Stop else Icons.Rounded.Headphones,
                        isPrimary = false,
                        minHeight = 44.dp,
                        onClick = { onToggleAudioPreview(lesson) },
                        modifier = Modifier.weight(0.85f)
                    )
                    GuitarTactileButton(
                        text = "Luyện",
                        isPrimary = false,
                        minHeight = 44.dp,
                        onClick = { onPractice(lesson) },
                        modifier = Modifier.weight(0.85f)
                    )
                    GuitarTactileButton(
                        text = "Chơi ngay",
                        icon = Icons.Rounded.PlayArrow,
                        minHeight = 44.dp,
                        onClick = { onPlayNow(lesson) },
                        modifier = Modifier.weight(1.3f)
                    )
                }
            }
        }
        Spacer(modifier = Modifier.height(16.dp))
    }
}

@Composable
private fun DetailBadgePill(
    text: String,
    fill: Color,
    textColor: Color
) {
    Text(
        text = text,
        fontSize = 11.sp,
        fontWeight = FontWeight.Bold,
        color = textColor,
        modifier = Modifier
            .background(fill, RoundedCornerShape(50))
            .padding(horizontal = 9.dp, vertical = 4.dp)
    )
}

private fun portraitAssetForLesson(lesson: GuitarLesson): String? {
    lesson.credit?.portraitAsset?.takeIf { it.isNotBlank() }?.let { return it }
    return (LessonArtwork.coverSpecForLesson(lesson) as? LessonCoverStyle.ComposerPortrait)?.asset
}

private fun resolveLessonArtist(lesson: GuitarLesson): String? {
    val credit = lesson.credit ?: return null
    val raw = credit.artist?.takeIf { it.isNotBlank() } ?: credit.composer
    return raw.trim().takeIf { it.isNotEmpty() }
}

private fun lessonSubtitleLine(lesson: GuitarLesson): String {
    val credit = lesson.credit
    if (credit != null) {
        val artist = resolveLessonArtist(lesson) ?: credit.composer
        return if (credit.year != null) "$artist · Năm ${credit.year}" else artist
    }
    return lesson.detail
}

private fun strumStyleLabel(style: String?): String {
    return when (style) {
        "pop" -> "Pop"
        "ballad" -> "Ballad"
        "slowrock" -> "Slow Rock"
        "valse" -> "Valse 3/4"
        "bolero" -> "Bolero"
        "reggae" -> "Reggae"
        "bossa" -> "Bossa Nova"
        "rumba" -> "Rumba"
        "flamenco" -> "Flamenco"
        else -> "Điệu quạt"
    }
}

private fun stripVietnameseDiacritics(input: String): String {
    val normalized = Normalizer.normalize(input.trim().lowercase(), Normalizer.Form.NFD)
    return normalized
        .replace("\\p{InCombiningDiacriticalMarks}+".toRegex(), "")
        .replace('đ', 'd')
}

private fun matchesDiacriticSearch(lesson: GuitarLesson, queryRaw: String): Boolean {
    val query = stripVietnameseDiacritics(queryRaw)
    if (query.isEmpty()) return true
    val fields = buildList {
        add(lesson.title)
        add(lesson.detail)
        add(lesson.coaching)
        lesson.credit?.let { c ->
            c.artist?.let { add(it) }
            add(c.composer)
            c.year?.let { add(it.toString()) }
            c.eraNote?.let { add(it) }
        }
        lesson.style?.let {
            add(it)
            add(strumStyleLabel(it))
        }
    }
    return fields.any { stripVietnameseDiacritics(it).contains(query) }
}
