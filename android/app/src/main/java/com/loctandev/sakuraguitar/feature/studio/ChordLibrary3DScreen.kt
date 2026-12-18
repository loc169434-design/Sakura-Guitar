package com.loctandev.sakuraguitar.feature.studio

import com.loctandev.sakuraguitar.ui.localized
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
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
import com.loctandev.sakuraguitar.core.audio.GuitarAudioEngine
import com.loctandev.sakuraguitar.core.audio.PracticeSoundEngine
import com.loctandev.sakuraguitar.core.model.ChordShape
import com.loctandev.sakuraguitar.core.model.Curriculum
import com.loctandev.sakuraguitar.core.model.GuitarInstrument
import com.loctandev.sakuraguitar.core.model.Hand3DPoseEngine
import com.loctandev.sakuraguitar.gl3d.Hand3DCoachComposable
import com.loctandev.sakuraguitar.ui.ChordDiagramComposable
import com.loctandev.sakuraguitar.ui.GuitarBackButton
import com.loctandev.sakuraguitar.ui.GuitarCard
import com.loctandev.sakuraguitar.ui.GuitarPillButton
import com.loctandev.sakuraguitar.ui.GuitarTactileButton
import com.loctandev.sakuraguitar.ui.GuitarTheme
import com.loctandev.sakuraguitar.ui.SakuraIconName
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

private const val MIN_LIBRARY_CAPO = 0
private const val MAX_LIBRARY_CAPO = 7

enum class ChordCategoryFilter(val label: String) {
    ALL(localized("Tất cả", "All")),
    OPEN_TRIADS(localized("Hợp âm mở", "Open chords")),
    SEVENTH_AND_COLOR(localized("Hợp âm 7 & Màu", "Sevenths & more")),
    BARRE(localized("Hợp âm chặn", "Barre chords"));

    fun matches(chord: ChordShape): Boolean {
        return when (this) {
            ALL -> true
            OPEN_TRIADS -> chord.barre == null && !chord.name.contains("7") && !chord.name.contains("sus") && !chord.name.contains("add")
            SEVENTH_AND_COLOR -> chord.name.contains("7") || chord.name.contains("sus") || chord.name.contains("add")
            BARRE -> chord.barre != null
        }
    }
}

sealed interface ChordLibrary3DIntent {
    data class SelectFilter(val filter: ChordCategoryFilter) : ChordLibrary3DIntent
    data class SelectChord(val chordName: String) : ChordLibrary3DIntent
}

data class ChordLibrary3DUiState(
    val selectedFilter: ChordCategoryFilter = ChordCategoryFilter.ALL,
    val selectedChordName: String = "C",
)

class ChordLibrary3DViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(ChordLibrary3DUiState())
    val uiState: StateFlow<ChordLibrary3DUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: ChordLibrary3DIntent) {
        when (intent) {
            is ChordLibrary3DIntent.SelectFilter -> {
                _uiState.update { it.copy(selectedFilter = intent.filter) }
            }

            is ChordLibrary3DIntent.SelectChord -> {
                _uiState.update { it.copy(selectedChordName = intent.chordName) }
            }


        }
    }
}

@Composable
fun ChordLibrary3DScreen(
    capoFret: Int,
    onCapoChange: (Int) -> Unit,
    tuning: com.loctandev.sakuraguitar.core.audio.GuitarTuning,
    curriculum: Curriculum,
    instrument: GuitarInstrument,
    soundEngine: PracticeSoundEngine,
    audioEngine: GuitarAudioEngine,
    onBack: () -> Unit,
    forceDemoAutoPlay: Boolean = false,
    modifier: Modifier = Modifier,
    viewModel: ChordLibrary3DViewModel = viewModel()
) {
    val uiState by viewModel.uiState.collectAsState()
    var slideSeed by remember { mutableIntStateOf(0) }

    val filteredChords = remember(curriculum.chords, uiState.selectedFilter) {
        curriculum.chords.filter { uiState.selectedFilter.matches(it) }
            .ifEmpty { curriculum.chords }
    }
    val selectedChord = remember(curriculum.chords, uiState.selectedChordName) {
        curriculum.chord(uiState.selectedChordName) ?: curriculum.chords.first()
    }
    val chordPose = remember(selectedChord) {
        Hand3DPoseEngine.poseForChord(selectedChord)
    }

    DisposableEffect(Unit) {
        onDispose {
            soundEngine.stop()
        }
    }

    androidx.compose.runtime.LaunchedEffect(forceDemoAutoPlay) {
        if (!forceDemoAutoPlay) return@LaunchedEffect
        val demoChords = listOf("C", "Am", "F", "G")
        var idx = 0
        while (true) {
            val next = demoChords[idx % demoChords.size]
            if (curriculum.chord(next) != null) {
                viewModel.handleIntent(ChordLibrary3DIntent.SelectChord(next))
            }
            kotlinx.coroutines.delay(1950L)
            idx += 1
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
            verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 6.dp else 8.dp)
        ) {
            // Top bar: Back + Title + Category Filters + Capo 0..7 quick pills
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                GuitarBackButton(onClick = onBack)

                Text(
                    text = localized("Hợp âm", "Chords"),
                    color = GuitarTheme.ink,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.ExtraBold
                )

                ChordCategoryFilter.entries.forEach { filter ->
                    GuitarPillButton(
                        text = filter.label,
                        isSelected = uiState.selectedFilter == filter,
                        activeTint = GuitarTheme.slateActive,
                        minHeight = 44.dp,
                        onClick = { viewModel.handleIntent(ChordLibrary3DIntent.SelectFilter(filter)) }
                    )
                }

                for (capo in MIN_LIBRARY_CAPO..MAX_LIBRARY_CAPO) {
                    GuitarPillButton(
                        text = if (capo == 0) localized("Không Capo", "No capo") else "Capo $capo",
                        sakuraIcon = if (capo > 0) SakuraIconName.Capo else null,
                        isSelected = capoFret == capo,
                        activeTint = GuitarTheme.slateActive,
                        minHeight = 44.dp,
                        onClick = { onCapoChange(capo) }
                    )
                }
            }

            // Master-Detail Landscape Split
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Left 38%: 18 Chords Grid with Mini 2D Diagrams
                GuitarCard(
                    modifier = Modifier
                        .weight(0.38f)
                        .fillMaxHeight(),
                    padding = 8.dp
                ) {
                    LazyVerticalGrid(
                        columns = GridCells.Fixed(3),
                        contentPadding = PaddingValues(4.dp),
                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                        verticalArrangement = Arrangement.spacedBy(6.dp),
                        modifier = Modifier.fillMaxSize()
                    ) {
                        items(filteredChords, key = { it.name }) { chord ->
                            val isSelected = chord.name == selectedChord.name
                            Column(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(
                                        if (isSelected) {
                                            GuitarTheme.mintSoft
                                        } else {
                                            GuitarTheme.surfaceSubtle
                                        }
                                    )
                                    .border(
                                        width = if (isSelected) 1.5.dp else 1.dp,
                                        color = if (isSelected) GuitarTheme.primary else GuitarTheme.border,
                                        shape = RoundedCornerShape(12.dp)
                                    )
                                    .clickable {
                                        slideSeed += 1
                                        soundEngine.playChordWithSlide(
                                            fromFrets = selectedChord.frets,
                                            toFrets = chord.frets,
                                            stroke = "d",
                                            instrument = instrument,
                                            capoFret = capoFret,
                                            tuning = tuning.pitches,
                                            seed = slideSeed
                                        )
                                        viewModel.handleIntent(ChordLibrary3DIntent.SelectChord(chord.name))
                                    }
                                    .padding(vertical = 6.dp, horizontal = 4.dp),
                                horizontalAlignment = Alignment.CenterHorizontally
                            ) {
                                Text(
                                    text = chord.name,
                                    color = if (isSelected) GuitarTheme.primary else GuitarTheme.ink,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.ExtraBold
                                )
                                ChordDiagramComposable(
                                    chord = chord,
                                    showFingers = true,
                                    modifier = Modifier.size(width = 52.dp, height = 60.dp)
                                )
                            }
                        }
                    }
                }

                // Right 62%: Interactive 3D Hand / Real Photo Stage + Play Chord CTA
                GuitarCard(
                    modifier = Modifier
                        .weight(0.62f)
                        .fillMaxHeight(),
                    padding = 10.dp
                ) {
                    Column(
                        modifier = Modifier.fillMaxSize(),
                        verticalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(
                                modifier = Modifier.weight(1f),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Text(
                                    text = Hand3DPoseEngine.chordDisplayName(selectedChord.name),
                                    color = GuitarTheme.ink,
                                    fontSize = if (isCompactHeight) 15.sp else 17.sp,
                                    fontWeight = FontWeight.Black,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                                if (capoFret > 0) {
                                    Text(
                                        text = "→ ${Hand3DPoseEngine.transposedChordName(selectedChord.name, capoFret)}",
                                        color = Color(0xFF92400E),
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.ExtraBold,
                                        modifier = Modifier
                                            .clip(CircleShape)
                                            .background(GuitarTheme.gold.copy(alpha = 0.22f))
                                            .padding(horizontal = 8.dp, vertical = 2.dp)
                                    )
                                }
                            }

                            GuitarTactileButton(
                                text = localized("Nghe", "Listen"),
                                sakuraIcon = SakuraIconName.Speaker,
                                color = GuitarTheme.primary,
                                lipColor = GuitarTheme.primaryLip,
                                onClick = {
                                    soundEngine.playChord(
                                        frets = selectedChord.frets,
                                        tuning = tuning.pitches,
                                        instrument = instrument,
                                        capoFret = capoFret
                                    )
                                }
                            )
                        }

                        Hand3DCoachComposable(
                            poses = listOf(chordPose),
                            tuningPitches = tuning.pitches,
                            soundEngine = soundEngine,
                            audioEngine = audioEngine,
                            instrument = instrument,
                            capoFret = capoFret,
                            onCapoChange = {
                                onCapoChange(it)
                            },
                            compact = isCompactHeight,
                            minimalOverlay = false,
                            modifier = Modifier
                                .fillMaxWidth()
                                .weight(1f)
                        )
                    }
                }
            }
        }
    }
}
