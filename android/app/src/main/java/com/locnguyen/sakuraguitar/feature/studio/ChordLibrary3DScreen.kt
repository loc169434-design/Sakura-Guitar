package com.locnguyen.sakuraguitar.feature.studio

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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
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
import com.locnguyen.sakuraguitar.core.audio.GuitarAudioEngine
import com.locnguyen.sakuraguitar.core.audio.GuitarTuning
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.core.model.ChordShape
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.Hand3DPoseEngine
import com.locnguyen.sakuraguitar.core.model.Pitch
import com.locnguyen.sakuraguitar.gl3d.Hand3DCoachComposable
import com.locnguyen.sakuraguitar.ui.ChordDiagramComposable
import com.locnguyen.sakuraguitar.ui.FingerLegendRow
import com.locnguyen.sakuraguitar.ui.GuitarBackButton
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update

private const val MIN_LIBRARY_CAPO = 0
private const val MAX_LIBRARY_CAPO = 7

enum class ChordCategoryFilter(val label: String) {
    ALL("Tất cả"),
    OPEN_TRIADS("Hợp âm mở"),
    SEVENTH_AND_COLOR("Hợp âm 7 & Màu"),
    BARRE("Hợp âm chặn");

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
    data class SetCapoFret(val capoFret: Int) : ChordLibrary3DIntent
}

data class ChordLibrary3DUiState(
    val selectedFilter: ChordCategoryFilter = ChordCategoryFilter.ALL,
    val selectedChordName: String = "C",
    val capoFret: Int = 0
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

            is ChordLibrary3DIntent.SetCapoFret -> {
                _uiState.update {
                    it.copy(capoFret = intent.capoFret.coerceIn(MIN_LIBRARY_CAPO, MAX_LIBRARY_CAPO))
                }
            }
        }
    }
}

@Composable
fun ChordLibrary3DScreen(
    curriculum: Curriculum,
    instrument: GuitarInstrument,
    soundEngine: PracticeSoundEngine,
    audioEngine: GuitarAudioEngine,
    onBack: () -> Unit,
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

    val soundingNotesText = remember(selectedChord, uiState.capoFret) {
        val tuning = GuitarTuning.STANDARD.pitches
        val letters = selectedChord.frets.mapIndexedNotNull { idx, fret ->
            if (fret == null) null else Pitch.letter(tuning[idx] + fret + uiState.capoFret)
        }.distinct()
        letters.joinToString(" · ")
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
                    text = "Cẩm nang ${curriculum.chords.size} Hợp âm 3D & Ảnh thật",
                    color = GuitarTheme.ink,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.ExtraBold
                )

                ChordCategoryFilter.entries.forEach { filter ->
                    GuitarPillButton(
                        text = filter.label,
                        isSelected = uiState.selectedFilter == filter,
                        accent = GuitarTheme.lavender,
                        onClick = { viewModel.handleIntent(ChordLibrary3DIntent.SelectFilter(filter)) }
                    )
                }

                for (capo in 0..5) {
                    GuitarPillButton(
                        text = if (capo == 0) "Không Capo" else "Capo $capo",
                        isSelected = uiState.capoFret == capo,
                        accent = GuitarTheme.gold,
                        onClick = { viewModel.handleIntent(ChordLibrary3DIntent.SetCapoFret(capo)) }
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
                                            GuitarTheme.lavender.copy(alpha = 0.16f)
                                        } else {
                                            GuitarTheme.surfaceRaised
                                        }
                                    )
                                    .border(
                                        width = if (isSelected) 2.dp else 1.dp,
                                        color = if (isSelected) GuitarTheme.lavender else GuitarTheme.border,
                                        shape = RoundedCornerShape(12.dp)
                                    )
                                    .clickable {
                                        slideSeed += 1
                                        soundEngine.playChordWithSlide(
                                            fromFrets = selectedChord.frets,
                                            toFrets = chord.frets,
                                            stroke = "d",
                                            instrument = instrument,
                                            capoFret = uiState.capoFret,
                                            seed = slideSeed
                                        )
                                        viewModel.handleIntent(ChordLibrary3DIntent.SelectChord(chord.name))
                                    }
                                    .padding(vertical = 6.dp, horizontal = 4.dp),
                                horizontalAlignment = Alignment.CenterHorizontally
                            ) {
                                Text(
                                    text = chord.name,
                                    color = if (isSelected) GuitarTheme.lavender else GuitarTheme.ink,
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

                // Right 62%: Interactive 3D Hand Coach + Notes + Finger Legend + Play Chord CTA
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
                            Column(modifier = Modifier.weight(1f)) {
                                Row(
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
                                    if (uiState.capoFret > 0) {
                                        Text(
                                            text = "→ ${Hand3DPoseEngine.transposedChordName(selectedChord.name, uiState.capoFret)}",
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
                                Text(
                                    text = "Nốt cấu thành: $soundingNotesText",
                                    color = GuitarTheme.inkSecondary,
                                    fontSize = 11.sp
                                )
                            }

                            GuitarTactileButton(
                                text = "Nghe hợp âm",
                                icon = Icons.AutoMirrored.Rounded.VolumeUp,
                                color = GuitarTheme.primary,
                                lipColor = GuitarTheme.primaryLip,
                                onClick = {
                                    soundEngine.playChord(
                                        chord = selectedChord,
                                        instrument = instrument,
                                        capoFret = uiState.capoFret
                                    )
                                }
                            )
                        }

                        Hand3DCoachComposable(
                            poses = listOf(chordPose),
                            soundEngine = soundEngine,
                            audioEngine = audioEngine,
                            instrument = instrument,
                            capoFret = uiState.capoFret,
                            onCapoChange = {
                                viewModel.handleIntent(ChordLibrary3DIntent.SetCapoFret(it))
                            },
                            compact = isCompactHeight,
                            minimalOverlay = false,
                            modifier = Modifier
                                .fillMaxWidth()
                                .weight(1f)
                        )

                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            FingerLegendRow()
                            Text(
                                text = "${chordPose.steps.size} ngón bấm · Vuốt để xoay 360°",
                                color = GuitarTheme.inkMuted,
                                fontSize = 10.sp
                            )
                        }
                    }
                }
            }
        }
    }
}
