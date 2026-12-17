package com.locnguyen.sakuraguitar.feature.library

import com.locnguyen.sakuraguitar.ui.localized
import android.content.res.Configuration
import androidx.activity.compose.BackHandler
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Clear
import androidx.compose.material.icons.rounded.DeleteOutline
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Icon
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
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
import com.locnguyen.sakuraguitar.core.progression.TabScanQuotaStore
import com.locnguyen.sakuraguitar.ui.ComposerAssetPortrait
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarBackButton
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.LessonArtComposable
import com.locnguyen.sakuraguitar.ui.SakuraIcon
import com.locnguyen.sakuraguitar.ui.SakuraIconName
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

enum class LibraryFilterChip(val key: String) {
    ALL("all"),
    NEW_YEAR_TET_FOLK("tet"),
    STRUM_STYLES("strum"),
    FINGERSTYLE("fingerstyle"),
    SCANNED("scanned");

    val title: String
        get() = when (this) {
            ALL -> localized("Tất cả", "All")
            NEW_YEAR_TET_FOLK -> localized("Năm mới · Tết & Dân ca", "New Year & folk")
            STRUM_STYLES -> localized("Điệu quạt", "Strumming")
            FINGERSTYLE -> "Fingerstyle"
            SCANNED -> localized("Đã quét", "Scanned")
        }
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
    isSubscriber: Boolean = false,
    tabScanQuotaStore: TabScanQuotaStore? = null,
    onOpenPaywall: () -> Unit = {},
    onOpenScanner: () -> Unit,
    onDeleteScanned: (String) -> Unit,
    onPlayLesson: (String) -> Unit,
    onPracticeLesson: (GuitarLesson) -> Unit,
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val effectiveQuotaStore = remember(tabScanQuotaStore, context) {
        tabScanQuotaStore ?: TabScanQuotaStore(context)
    }
    val remainingScansToday = effectiveQuotaStore.remaining(isPro = isSubscriber)
    val scanQuotaBadgeText = if (isSubscriber) {
        "Pro ∞"
    } else {
        localized(
            "Còn $remainingScansToday/${TabScanQuotaStore.FREE_DAILY_LIMIT} lượt hôm nay",
            "$remainingScansToday/${TabScanQuotaStore.FREE_DAILY_LIMIT} left today"
        )
    }
    val handleScanTabRequest: () -> Unit = {
        soundEngine.stop()
        if (effectiveQuotaStore.canScan(isPro = isSubscriber)) {
            onOpenScanner()
        } else {
            onOpenPaywall()
        }
    }

    val viewModel = remember(initialFilterKey) { LibraryViewModel(initialFilterKey) }
    val orientation = LocalConfiguration.current.orientation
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

    var showPhoneDetail by remember { mutableStateOf(false) }
    fun closePhoneDetail() {
        soundEngine.stop()
        viewModel.handleIntent(LibraryIntent.SetPreviewPlayingId(null))
        showPhoneDetail = false
    }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxSize()
            .background(GuitarTheme.background)
    ) {
        val containerMaxWidth = maxWidth
        val isCompactHeight = maxHeight < GuitarTheme.COMPACT_LANDSCAPE_HEIGHT_DP.dp
        val isMasterDetail = containerMaxWidth >= 800.dp
        val isPhonePortrait = containerMaxWidth < 600.dp && orientation == Configuration.ORIENTATION_PORTRAIT
        LaunchedEffect(isPhonePortrait) {
            if (!isPhonePortrait) showPhoneDetail = false
        }
        BackHandler(enabled = isPhonePortrait && showPhoneDetail) { closePhoneDetail() }

        if (isPhonePortrait) {
            Column(
                modifier = Modifier.fillMaxSize().padding(horizontal = 14.dp, vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                if (showPhoneDetail && selectedLesson != null) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        GuitarBackButton(onClick = { closePhoneDetail() })
                        if (scannedLessons.any { it.id == selectedLesson.id }) {
                            Box(
                                modifier = Modifier.size(44.dp).clip(CircleShape)
                                    .clickable {
                                        onDeleteScanned(selectedLesson.id)
                                        closePhoneDetail()
                                    },
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(Icons.Rounded.DeleteOutline, contentDescription = localized("Xoá bản quét", "Delete scan"),
                                    tint = GuitarTheme.pink, modifier = Modifier.size(20.dp))
                            }
                        }
                    }
                    LibraryDetailColumn(
                        lesson = selectedLesson,
                        isScanned = scannedLessons.any { it.id == selectedLesson.id },
                        showStaff = uiState.shouldShowStaffNotation,
                        isPreviewPlaying = uiState.previewPlayingLessonId == selectedLesson.id,
                        isCompactHeight = true,
                        isPhonePortrait = true,
                        onToggleNotation = { viewModel.handleIntent(LibraryIntent.SetShowStaffNotation(it)) },
                        onToggleAudioPreview = { lesson ->
                            if (uiState.previewPlayingLessonId == lesson.id) {
                                soundEngine.stop()
                                viewModel.handleIntent(LibraryIntent.SetPreviewPlayingId(null))
                            } else {
                                soundEngine.playLessonPreview(lesson = lesson, instrument = instrument)
                                viewModel.handleIntent(LibraryIntent.SetPreviewPlayingId(lesson.id))
                            }
                        },
                        onPractice = { soundEngine.stop(); onPracticeLesson(it) },
                        onPlayNow = { soundEngine.stop(); onPlayLesson(it.id) },
                        modifier = Modifier.fillMaxWidth().weight(1f)
                    )
                } else {
                    LibraryPhoneHeader(
                        uiState = uiState,
                        artistFilters = artistFilters,
                        scanQuotaBadge = scanQuotaBadgeText,
                        onSelectFilter = {
                            soundEngine.stop()
                            viewModel.handleIntent(LibraryIntent.SelectFilter(it))
                        },
                        onSearchChange = { viewModel.handleIntent(LibraryIntent.UpdateSearchQuery(it)) },
                        onSelectArtist = { viewModel.handleIntent(LibraryIntent.SelectArtist(it)) },
                        onOpenScanner = handleScanTabRequest
                    )
                    LibraryPhoneList(
                        lessons = allVisible.distinctBy { it.id },
                        scanQuotaBadge = scanQuotaBadgeText,
                        onTap = { lesson ->
                            soundEngine.stop()
                            viewModel.handleIntent(LibraryIntent.SelectLesson(lesson.id))
                            showPhoneDetail = true
                        },
                        onClear = {
                            viewModel.handleIntent(LibraryIntent.UpdateSearchQuery(""))
                            viewModel.handleIntent(LibraryIntent.SelectArtist(null))
                            viewModel.handleIntent(LibraryIntent.SelectFilter(LibraryFilterChip.ALL))
                        },
                        onOpenScanner = handleScanTabRequest,
                        modifier = Modifier.fillMaxWidth().weight(1f)
                    )
                }
            }
        } else {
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
                scanQuotaBadge = scanQuotaBadgeText,
                isWide = containerMaxWidth >= 720.dp,
                isCompactHeight = isCompactHeight,
                onSelectFilter = {
                    soundEngine.stop()
                    viewModel.handleIntent(LibraryIntent.SelectFilter(it))
                },
                onSearchChange = { viewModel.handleIntent(LibraryIntent.UpdateSearchQuery(it)) },
                onSelectArtist = { viewModel.handleIntent(LibraryIntent.SelectArtist(it)) },
                onOpenScanner = handleScanTabRequest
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
                    // Master Column: 2-column Song/Strum/Scanned list
                    LibraryMasterListColumn(
                        activeFilter = uiState.filter,
                        visibleScanned = visibleScanned,
                        visibleSongs = visibleSongs,
                        visibleStrums = visibleStrums,
                        selectedLessonId = selectedLesson?.id,
                        scanQuotaBadge = scanQuotaBadgeText,
                        onOpenScanner = handleScanTabRequest,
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

                    // Detail Column: Portrait + 1-line Meta + Tall Tab/Staff Score Preview + CTAs
                    LibraryDetailColumn(
                        lesson = selectedLesson,
                        isScanned = selectedLesson != null && scannedLessons.any { it.id == selectedLesson.id },
                        showStaff = uiState.shouldShowStaffNotation,
                        isPreviewPlaying = selectedLesson != null && uiState.previewPlayingLessonId == selectedLesson.id,
                        isCompactHeight = isCompactHeight,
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
                    activeFilter = uiState.filter,
                    visibleScanned = visibleScanned,
                    visibleSongs = visibleSongs,
                    visibleStrums = visibleStrums,
                    selectedLessonId = null,
                    scanQuotaBadge = scanQuotaBadgeText,
                    onOpenScanner = handleScanTabRequest,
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
}

@Composable
private fun LibraryPhoneHeader(
    uiState: LibraryUiState,
    artistFilters: List<ArtistFilterItem>,
    scanQuotaBadge: String,
    onSelectFilter: (LibraryFilterChip) -> Unit,
    onSearchChange: (String) -> Unit,
    onSelectArtist: (String?) -> Unit,
    onOpenScanner: () -> Unit
) {
    var showArtists by remember { mutableStateOf(false) }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text(
                localized("Thư viện", "Library"), modifier = Modifier.weight(1f),
                color = GuitarTheme.ink, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold
            )
            GuitarPillButton(
                text = localized("Quét Tab", "Scan TAB"),
                sakuraIcon = SakuraIconName.ScanTab,
                badgeText = scanQuotaBadge,
                onClick = onOpenScanner
            )
        }
        LibrarySearchPill(
            query = uiState.searchQuery, onQueryChange = onSearchChange,
            modifier = Modifier.fillMaxWidth()
        )
        Row(
            modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
            horizontalArrangement = Arrangement.spacedBy(6.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            LibraryFilterChip.entries.forEach { chip ->
                GuitarPillButton(
                    text = chip.title, isSelected = uiState.filter == chip,
                    activeTint = GuitarTheme.slateActive, onClick = { onSelectFilter(chip) }
                )
            }
            if (artistFilters.isNotEmpty()) {
                Box {
                    GuitarPillButton(
                        text = localized("Nghệ sĩ", "Artists"), isSelected = uiState.selectedArtist != null,
                        onClick = { showArtists = true }
                    )
                    DropdownMenu(expanded = showArtists, onDismissRequest = { showArtists = false }) {
                        DropdownMenuItem(
                            text = { Text(localized("Tất cả nghệ sĩ", "All artists")) },
                            onClick = {
                                if (uiState.selectedArtist != null) onSelectArtist(null)
                                showArtists = false
                            }
                        )
                        artistFilters.forEach { artist ->
                            DropdownMenuItem(
                                text = { Text(artist.artist, fontWeight = if (uiState.selectedArtist == artist.artist) FontWeight.Bold else FontWeight.Normal) },
                                onClick = { onSelectArtist(artist.artist); showArtists = false }
                            )
                        }
                    }
                }
            }
        }
        if (uiState.selectedArtist != null) {
            Text(
                text = uiState.selectedArtist, color = GuitarTheme.inkSecondary,
                fontSize = 12.sp, fontWeight = FontWeight.SemiBold,
                modifier = Modifier.clickable { onSelectArtist(uiState.selectedArtist) }.padding(vertical = 4.dp)
            )
        }
    }
}

@Composable
private fun LibraryPhoneList(
    lessons: List<GuitarLesson>,
    scanQuotaBadge: String,
    onTap: (GuitarLesson) -> Unit,
    onClear: () -> Unit,
    onOpenScanner: () -> Unit,
    modifier: Modifier = Modifier
) {
    if (lessons.isEmpty()) {
        Column(
            modifier = modifier.padding(top = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Text(localized("Không tìm thấy bài phù hợp", "No matches"), color = GuitarTheme.inkSecondary)
            GuitarPillButton(text = localized("Xoá bộ lọc", "Clear filters"), onClick = onClear)
            GuitarPillButton(
                text = localized("Quét Tab", "Scan TAB"),
                sakuraIcon = SakuraIconName.ScanTab,
                badgeText = scanQuotaBadge,
                onClick = onOpenScanner
            )
        }
    } else {
        LazyColumn(
            modifier = modifier,
            verticalArrangement = Arrangement.spacedBy(8.dp),
            contentPadding = PaddingValues(bottom = 12.dp)
        ) {
            items(lessons, key = { it.id }) { lesson ->
                GuitarCard(
                    modifier = Modifier.fillMaxWidth(), padding = 10.dp, radius = 15.dp,
                    onClick = { onTap(lesson) }
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        if (lesson.credit != null) {
                            ComposerAssetPortrait(
                                assetName = portraitAssetForLesson(lesson),
                                modifier = Modifier.size(48.dp).clip(RoundedCornerShape(10.dp))
                                    .border(1.dp, GuitarTheme.border, RoundedCornerShape(10.dp))
                            )
                        } else {
                            LessonArtComposable(
                                spec = LessonArtwork.coverSpecForLesson(lesson), height = 48.dp,
                                cornerRadius = 10.dp, tint = GuitarTheme.teal, modifier = Modifier.width(58.dp)
                            )
                        }
                        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Text(
                                lesson.title, color = GuitarTheme.ink, fontSize = 16.sp,
                                fontWeight = FontWeight.Bold, maxLines = 2, overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                lessonSubtitleLine(lesson), color = GuitarTheme.inkMuted, fontSize = 12.sp,
                                maxLines = 1, overflow = TextOverflow.Ellipsis
                            )
                        }
                        SakuraIcon(
                            SakuraIconName.Back, modifier = Modifier.rotate(180f),
                            size = 16.dp, tint = GuitarTheme.inkMuted
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun LibraryHeaderBar(
    uiState: LibraryUiState,
    artistFilters: List<ArtistFilterItem>,
    scanQuotaBadge: String,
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
                            activeTint = GuitarTheme.slateActive,
                            minHeight = 44.dp,
                            onClick = { onSelectFilter(chip) }
                        )
                    }
                }

                LibrarySearchPill(
                    query = uiState.searchQuery,
                    onQueryChange = onSearchChange,
                    modifier = Modifier
                        .weight(1f)
                        .widthIn(min = 180.dp, max = 300.dp)
                )

                GuitarPillButton(
                    text = localized("Quét Tab", "Scan TAB"),
                    sakuraIcon = SakuraIconName.ScanTab,
                    badgeText = scanQuotaBadge,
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
                            activeTint = GuitarTheme.slateActive,
                            minHeight = 44.dp,
                            onClick = { onSelectFilter(chip) }
                        )
                    }
                }
                GuitarPillButton(
                    text = localized("Quét Tab", "Scan TAB"),
                    sakuraIcon = SakuraIconName.ScanTab,
                    badgeText = scanQuotaBadge,
                    isSelected = true,
                    activeTint = GuitarTheme.primary,
                    minHeight = 44.dp,
                    onClick = onOpenScanner
                )
            }
            LibrarySearchPill(
                query = uiState.searchQuery,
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
                    Text(
                        text = localized("Nghệ sĩ", "Artist"),
                        style = MaterialTheme.typography.labelSmall,
                        color = GuitarTheme.muted,
                        modifier = Modifier.padding(end = 4.dp)
                    )
                }

                item(key = "artist_all") {
                    val allActive = uiState.selectedArtist == null
                    Box(
                        modifier = Modifier
                            .defaultMinSize(minHeight = 40.dp)
                            .clip(RoundedCornerShape(50))
                            .background(
                                if (allActive) GuitarTheme.slateActive else GuitarTheme.surface,
                                RoundedCornerShape(50)
                            )
                            .border(
                                1.dp,
                                if (allActive) GuitarTheme.slateActive else GuitarTheme.border,
                                RoundedCornerShape(50)
                            )
                            .clickable { onSelectArtist(null) }
                            .padding(horizontal = 12.dp, vertical = 6.dp),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = localized("Tất cả nghệ sĩ", "All artists"),
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (allActive) Color.White else GuitarTheme.slateInactiveFg
                        )
                    }
                }

                items(artistFilters, key = { it.artist }) { item ->
                    val isSelected = uiState.selectedArtist == item.artist
                    Row(
                        modifier = Modifier
                            .defaultMinSize(minHeight = 40.dp)
                            .clip(RoundedCornerShape(50))
                            .background(
                                if (isSelected) GuitarTheme.slateActive else GuitarTheme.surface,
                                RoundedCornerShape(50)
                            )
                            .border(
                                1.dp,
                                if (isSelected) GuitarTheme.slateActive else GuitarTheme.border,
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
                            color = if (isSelected) Color.White else GuitarTheme.slateInactiveFg,
                            maxLines = 1
                        )
                        Text(
                            text = "${item.count}",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (isSelected) Color.White else GuitarTheme.muted,
                            modifier = Modifier
                                .background(
                                    if (isSelected) Color.White.copy(alpha = 0.20f) else GuitarTheme.surfaceMuted,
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
                    text = localized("Tìm bài hát, nghệ sĩ...", "Find a song or artist…"),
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
                contentDescription = localized("Xoá tìm kiếm", "Clear search"),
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
    activeFilter: LibraryFilterChip,
    visibleScanned: List<GuitarLesson>,
    visibleSongs: List<GuitarLesson>,
    visibleStrums: List<GuitarLesson>,
    selectedLessonId: String?,
    scanQuotaBadge: String,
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
        // Scanned Tabs Section
        if (visibleScanned.isNotEmpty()) {
            SectionHeader(
                title = localized("Đã quét", "Scanned"),
                sakuraIcon = SakuraIconName.ScanTab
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
                badgeProvider = { localized("TAB ĐÃ QUÉT", "SCANNED TAB") to GuitarTheme.mint },
                onTapCard = onTapCard,
                onPlayNow = onPlayNow,
                onDelete = onDeleteScanned
            )
        }

        // Credited Songs Section
        if (visibleSongs.isNotEmpty()) {
            SectionHeader(
                title = localized("Bài hát", "Songs"),
                sakuraIcon = SakuraIconName.Songs
            ) {
                Text(
                    text = localized("${visibleSongs.size} bài", "${visibleSongs.size} songs"),
                    style = MaterialTheme.typography.labelMedium,
                    color = GuitarTheme.muted
                )
            }
            TwoColumnLessonGrid(
                lessons = visibleSongs,
                selectedLessonId = selectedLessonId,
                badgeProvider = { song ->
                    if (song.track.equals("fingerstyle", ignoreCase = true)) {
                        "Fingerstyle" to GuitarTheme.slateInactiveFg
                    } else {
                        localized("Giai điệu", "Melody") to GuitarTheme.slateInactiveFg
                    }
                },
                onTapCard = onTapCard,
                onPlayNow = onPlayNow
            )
        }

        // Strumming Styles Section
        if (visibleStrums.isNotEmpty()) {
            SectionHeader(
                title = localized("Điệu quạt", "Strumming"),
                sakuraIcon = SakuraIconName.Guitar
            ) {
                Text(
                    text = localized("${visibleStrums.size} điệu", "${visibleStrums.size} patterns"),
                    style = MaterialTheme.typography.labelMedium,
                    color = GuitarTheme.muted
                )
            }
            TwoColumnLessonGrid(
                lessons = visibleStrums,
                selectedLessonId = selectedLessonId,
                badgeProvider = { item -> strumStyleLabel(item.style) to GuitarTheme.slateInactiveFg },
                onTapCard = onTapCard,
                onPlayNow = onPlayNow
            )
        }

        if (visibleScanned.isEmpty() && visibleSongs.isEmpty() && visibleStrums.isEmpty()) {
            if (activeFilter == LibraryFilterChip.SCANNED) {
                GuitarCard(
                    modifier = Modifier.fillMaxWidth(),
                    padding = 20.dp,
                    onClick = onOpenScanner
                ) {
                    Column(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(54.dp)
                                .background(GuitarTheme.surfaceMuted, RoundedCornerShape(16.dp))
                                .border(1.dp, GuitarTheme.border, RoundedCornerShape(16.dp)),
                            contentAlignment = Alignment.Center
                        ) {
                            SakuraIcon(
                                name = SakuraIconName.ScanTab,
                                tint = GuitarTheme.ink,
                                size = 26.dp
                            )
                        }
                        Text(
                            text = localized("Ảnh / PDF → Tab 6 dây", "Photo / PDF → six-string TAB"),
                            style = MaterialTheme.typography.titleSmall,
                            color = GuitarTheme.ink
                        )
                        Text(
                            text = scanQuotaBadge,
                            style = MaterialTheme.typography.bodySmall,
                            color = GuitarTheme.inkSecondary
                        )
                        GuitarTactileButton(
                            text = localized("Quét Tab", "Scan TAB"),
                            sakuraIcon = SakuraIconName.ScanTab,
                            minHeight = 44.dp,
                            onClick = onOpenScanner
                        )
                    }
                }
            } else {
                GuitarCard(modifier = Modifier.fillMaxWidth()) {
                    Column(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Text(
                            text = localized("Không tìm thấy bài phù hợp", "No matches"),
                            style = MaterialTheme.typography.titleSmall,
                            color = GuitarTheme.ink
                        )
                        GuitarTactileButton(
                            text = localized("Xoá bộ lọc", "Clear filters"),
                            isPrimary = false,
                            minHeight = 44.dp,
                            onClick = onClearFilters
                        )
                    }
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
                        contentDescription = localized("Xoá bản quét", "Delete scan"),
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
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                fontSize = 10.sp,
                fontWeight = FontWeight.SemiBold,
                color = tint,
                modifier = Modifier
                    .weight(1f, fill = false)
                    .background(GuitarTheme.surfaceMuted, RoundedCornerShape(50))
                    .padding(horizontal = 8.dp, vertical = 2.5.dp)
            )
            Text(
                text = "${lesson.tempo} BPM",
                maxLines = 1,
                style = MaterialTheme.typography.labelSmall,
                color = GuitarTheme.muted
            )
            Spacer(modifier = Modifier.weight(1f))
            Row(
                modifier = Modifier
                    .defaultMinSize(minWidth = 56.dp, minHeight = 40.dp)
                    .clip(RoundedCornerShape(50))
                    .background(GuitarTheme.primary, RoundedCornerShape(50))
                    .clickable(onClick = onPlayNow)
                    .padding(horizontal = 8.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                SakuraIcon(
                    name = SakuraIconName.Play,
                    tint = Color.White,
                    size = 12.dp
                )
                Text(
                    text = localized("Tập", "Practice"),
                    maxLines = 1,
                    fontSize = 11.sp,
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
    isCompactHeight: Boolean,
    isPhonePortrait: Boolean = false,
    onToggleNotation: (Boolean) -> Unit,
    onToggleAudioPreview: (GuitarLesson) -> Unit,
    onPractice: (GuitarLesson) -> Unit,
    onPlayNow: (GuitarLesson) -> Unit,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = if (isCompactHeight) {
            modifier.verticalScroll(rememberScrollState())
        } else {
            modifier.padding(bottom = 12.dp)
        }
    ) {
        if (lesson == null) {
            GuitarCard(modifier = Modifier.fillMaxWidth()) {
                Text(
                    text = localized("Chọn một bài hát", "Choose a song"),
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
                modifier = if (isCompactHeight) {
                    Modifier.fillMaxWidth()
                } else {
                    Modifier.fillMaxSize()
                },
                padding = 14.dp,
                radius = 20.dp
            ) {
                val credit = lesson.credit
                if (credit != null) {
                    val asset = portraitAssetForLesson(lesson)
                    val artistName = credit.artist?.takeIf { it.isNotBlank() } ?: credit.composer
                    val metaLine = buildList {
                        add(artistName)
                        credit.year?.let { add(it.toString()) }
                        add("${lesson.tempo} BPM")
                    }.joinToString(" · ")

                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        ComposerAssetPortrait(
                            assetName = asset,
                            modifier = Modifier
                                .size(64.dp)
                                .clip(RoundedCornerShape(14.dp))
                                .border(1.5.dp, GuitarTheme.border, RoundedCornerShape(14.dp))
                        )
                        Column(
                            modifier = Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                val trackColor = GuitarTheme.trackColor(lesson.track)
                                DetailBadgePill(
                                    text = if (lesson.track.equals("fingerstyle", true)) "Fingerstyle" else localized("Giai điệu", "Melody"),
                                    fill = trackColor.copy(alpha = 0.14f),
                                    textColor = trackColor
                                )
                                DetailBadgePill(localized("$barCount ô", "$barCount bars"), GuitarTheme.raised, GuitarTheme.muted)
                            }
                            Text(
                                text = lesson.title,
                                style = MaterialTheme.typography.titleMedium,
                                color = GuitarTheme.ink,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                text = metaLine,
                                style = MaterialTheme.typography.bodySmall,
                                color = GuitarTheme.muted,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                } else {
                    LessonArtComposable(
                        spec = LessonArtwork.coverSpecForLesson(lesson),
                        height = if (isCompactHeight) 84.dp else 104.dp,
                        cornerRadius = 14.dp,
                        tint = if (lesson.style != null) GuitarTheme.teal else GuitarTheme.primary
                    )

                    Spacer(modifier = Modifier.height(8.dp))

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Text(
                            text = lesson.title,
                            style = MaterialTheme.typography.titleMedium,
                            color = GuitarTheme.ink,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f)
                        )
                        Spacer(modifier = Modifier.width(6.dp))
                        Text(
                            text = localized("${lesson.tempo} BPM · $barCount ô", "${lesson.tempo} BPM · $barCount bars"),
                            style = MaterialTheme.typography.labelSmall,
                            color = GuitarTheme.muted
                        )
                    }

                    if (isScanned || lesson.style != null) {
                        Spacer(modifier = Modifier.height(4.dp))
                        if (isScanned) {
                            DetailBadgePill(localized("TAB ĐÃ QUÉT", "SCANNED TAB"), GuitarTheme.mintSoft, GuitarTheme.mint)
                        } else if (lesson.style != null) {
                            DetailBadgePill(
                                strumStyleLabel(lesson.style),
                                GuitarTheme.teal.copy(alpha = 0.14f),
                                GuitarTheme.teal
                            )
                        }
                    }
                }

                Spacer(modifier = Modifier.height(10.dp))

                // Bar 1 Tab / Staff Preview Header
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Text(
                        text = localized("Ô nhịp 1", "Bar 1"),
                        style = MaterialTheme.typography.labelMedium,
                        color = GuitarTheme.muted
                    )
                    SimpleSegmentedToggle(
                        options = listOf("Tab", localized("Khuông", "Staff")),
                        icons = listOf(SakuraIconName.ChordGrid, SakuraIconName.TabStaff),
                        selectedIndex = if (showStaff) 1 else 0,
                        onSelect = { idx -> onToggleNotation(idx == 1) }
                    )
                }

                Spacer(modifier = Modifier.height(8.dp))

                TabAndStaffPreviewComposable(
                    lesson = lesson,
                    barIndex = 0,
                    showStaff = showStaff,
                    modifier = if (isCompactHeight) {
                        Modifier
                            .fillMaxWidth()
                            .height(176.dp)
                    } else {
                        Modifier
                            .fillMaxWidth()
                            .weight(1f)
                            .defaultMinSize(minHeight = 180.dp)
                    }
                )

                Spacer(modifier = Modifier.height(10.dp))

                if (isPhonePortrait) {
                    Column(
                        modifier = Modifier.fillMaxWidth(),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            GuitarTactileButton(
                                text = if (isPreviewPlaying) localized("Dừng", "Stop") else localized("Nghe", "Listen"),
                                sakuraIcon = if (isPreviewPlaying) SakuraIconName.Pause else SakuraIconName.Speaker,
                                isPrimary = false, minHeight = 44.dp,
                                onClick = { onToggleAudioPreview(lesson) }, modifier = Modifier.weight(1f)
                            )
                            GuitarTactileButton(
                                text = localized("Luyện", "Practice"), sakuraIcon = SakuraIconName.Hand3d,
                                isPrimary = false, minHeight = 44.dp,
                                onClick = { onPractice(lesson) }, modifier = Modifier.weight(1f)
                            )
                        }
                        GuitarTactileButton(
                            text = localized("Tập ngay", "Start practice"), sakuraIcon = SakuraIconName.Play,
                            minHeight = 44.dp, onClick = { onPlayNow(lesson) }, modifier = Modifier.fillMaxWidth()
                        )
                    }
                } else Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    GuitarTactileButton(
                        text = if (isPreviewPlaying) localized("Dừng", "Stop") else localized("Nghe", "Listen"),
                        sakuraIcon = if (isPreviewPlaying) SakuraIconName.Pause else SakuraIconName.Speaker,
                        isPrimary = false,
                        minHeight = 44.dp,
                        onClick = { onToggleAudioPreview(lesson) },
                        modifier = Modifier.weight(0.85f)
                    )
                    GuitarTactileButton(
                        text = localized("Luyện", "Practice"),
                        sakuraIcon = SakuraIconName.Hand3d,
                        isPrimary = false,
                        minHeight = 44.dp,
                        onClick = { onPractice(lesson) },
                        modifier = Modifier.weight(0.85f)
                    )
                    GuitarTactileButton(
                        text = localized("Tập ngay", "Start practice"),
                        sakuraIcon = SakuraIconName.Play,
                        minHeight = 44.dp,
                        onClick = { onPlayNow(lesson) },
                        modifier = Modifier.weight(1.3f)
                    )
                }
            }
        }
        if (isCompactHeight) {
            Spacer(modifier = Modifier.height(16.dp))
        }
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
        return if (credit.year != null) "$artist · ${credit.year}" else artist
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
        else -> localized("Điệu quạt", "Strumming")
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
