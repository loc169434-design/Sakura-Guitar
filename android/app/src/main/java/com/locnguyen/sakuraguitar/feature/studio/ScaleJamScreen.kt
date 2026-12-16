package com.locnguyen.sakuraguitar.feature.studio

import android.graphics.Paint
import android.graphics.Typeface
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.AutoFixHigh
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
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
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import com.locnguyen.sakuraguitar.core.audio.BackingGroove
import com.locnguyen.sakuraguitar.core.audio.GuitarTuning
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.Pitch
import com.locnguyen.sakuraguitar.core.progression.FretBoxPosition
import com.locnguyen.sakuraguitar.core.progression.JamProgression
import com.locnguyen.sakuraguitar.core.progression.MusicTheoryEngine
import com.locnguyen.sakuraguitar.core.progression.ScaleKind
import com.locnguyen.sakuraguitar.core.progression.ScaleNotePosition
import com.locnguyen.sakuraguitar.ui.GuitarBackButton
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.SimpleSegmentedToggle
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlin.math.hypot
import kotlin.math.roundToInt

private const val MAX_SCALE_FRET = 12
private const val MIN_JAM_TEMPO = 60
private const val MAX_JAM_TEMPO = 140
private val PEARL_INLAY_FRETS = setOf(3, 5, 7, 9, 12)

private val ROSEWOOD_BOARD_BG = Color(0xFF3B2418)
private val FRET_WIRE_COLOR = Color(0xFFC9C3B5)
private val BONE_NUT_COLOR = Color(0xFFF5ECD8)
private val PEARL_DOT_COLOR = Color(0xFFE7DFCF)

sealed interface ScaleJamIntent {
    data class SelectRootKey(val rootPitchClass: Int) : ScaleJamIntent
    data class SelectScale(val scaleKind: ScaleKind) : ScaleJamIntent
    data class SelectFretBox(val boxPosition: FretBoxPosition) : ScaleJamIntent
    data class SetShowDegrees(val shouldShowDegrees: Boolean) : ScaleJamIntent
    data class SelectProgression(val progression: JamProgression) : ScaleJamIntent
    data object SnapScaleToProgression : ScaleJamIntent
    data class SetJamTempo(val bpm: Int) : ScaleJamIntent
    data object ToggleJamPlayback : ScaleJamIntent
    data object StopJamPlayback : ScaleJamIntent
    data object AdvanceJamChordBar : ScaleJamIntent
    data class HighlightTappedNote(val noteId: String?) : ScaleJamIntent
}

data class ScaleJamUiState(
    val rootPitchClass: Int = 0, // C
    val scaleKind: ScaleKind = ScaleKind.MAJOR_PENTATONIC,
    val fretBox: FretBoxPosition = FretBoxPosition.ALL,
    val shouldShowDegrees: Boolean = false,
    val selectedProgression: JamProgression = JamProgression.PRESETS.first(),
    val jamTempoBpm: Int = 96,
    val isJamPlaying: Boolean = false,
    val activeChordBarIndex: Int = 0,
    val lastTappedNoteId: String? = null
)

class ScaleJamViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(ScaleJamUiState())
    val uiState: StateFlow<ScaleJamUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: ScaleJamIntent) {
        when (intent) {
            is ScaleJamIntent.SelectRootKey -> {
                _uiState.update { it.copy(rootPitchClass = intent.rootPitchClass.coerceIn(0, 11)) }
            }

            is ScaleJamIntent.SelectScale -> {
                _uiState.update { it.copy(scaleKind = intent.scaleKind) }
            }

            is ScaleJamIntent.SelectFretBox -> {
                _uiState.update { it.copy(fretBox = intent.boxPosition) }
            }

            is ScaleJamIntent.SetShowDegrees -> {
                _uiState.update { it.copy(shouldShowDegrees = intent.shouldShowDegrees) }
            }

            is ScaleJamIntent.SelectProgression -> {
                _uiState.update {
                    it.copy(
                        selectedProgression = intent.progression,
                        jamTempoBpm = intent.progression.defaultTempo,
                        activeChordBarIndex = 0
                    )
                }
            }

            ScaleJamIntent.SnapScaleToProgression -> {
                _uiState.update {
                    it.copy(
                        rootPitchClass = it.selectedProgression.recommendedRoot,
                        scaleKind = it.selectedProgression.recommendedScale
                    )
                }
            }

            is ScaleJamIntent.SetJamTempo -> {
                _uiState.update {
                    it.copy(jamTempoBpm = intent.bpm.coerceIn(MIN_JAM_TEMPO, MAX_JAM_TEMPO))
                }
            }

            ScaleJamIntent.ToggleJamPlayback -> {
                _uiState.update {
                    it.copy(isJamPlaying = !it.isJamPlaying, activeChordBarIndex = 0)
                }
            }

            ScaleJamIntent.StopJamPlayback -> {
                _uiState.update {
                    if (!it.isJamPlaying) it else it.copy(isJamPlaying = false, activeChordBarIndex = 0)
                }
            }

            ScaleJamIntent.AdvanceJamChordBar -> {
                _uiState.update { state ->
                    if (!state.isJamPlaying) return@update state
                    val count = state.selectedProgression.chordNames.size.coerceAtLeast(1)
                    state.copy(activeChordBarIndex = (state.activeChordBarIndex + 1) % count)
                }
            }

            is ScaleJamIntent.HighlightTappedNote -> {
                _uiState.update { it.copy(lastTappedNoteId = intent.noteId) }
            }
        }
    }
}

@Composable
fun ScaleJamScreen(
    curriculum: Curriculum,
    instrument: GuitarInstrument,
    soundEngine: PracticeSoundEngine,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    viewModel: ScaleJamViewModel = viewModel()
) {
    val uiState by viewModel.uiState.collectAsState()
    val isEnginePlaying by soundEngine.isPlaying.collectAsState()
    var didStartBackingLoop by remember { mutableStateOf(false) }

    val scalePositions = remember(uiState.rootPitchClass, uiState.scaleKind, uiState.fretBox) {
        MusicTheoryEngine.positions(
            rootPitchClass = uiState.rootPitchClass,
            scale = uiState.scaleKind,
            box = uiState.fretBox,
            tuning = GuitarTuning.STANDARD.pitches
        )
    }

    // Drive backing track loop
    LaunchedEffect(
        uiState.isJamPlaying,
        uiState.selectedProgression,
        uiState.jamTempoBpm,
        instrument
    ) {
        if (uiState.isJamPlaying) {
            val chordFrets = uiState.selectedProgression.chordNames.map { name ->
                curriculum.chord(name)?.frets ?: listOf(null, 3, 2, 0, 1, 0)
            }
            soundEngine.startBackingLoop(
                chordsFrets = chordFrets,
                groove = BackingGroove.fromRaw(uiState.selectedProgression.grooveRaw),
                tempo = uiState.jamTempoBpm,
                instrument = instrument
            )
            didStartBackingLoop = true
        } else {
            didStartBackingLoop = false
            soundEngine.stop()
        }
    }

    LaunchedEffect(isEnginePlaying) {
        if (uiState.isJamPlaying && didStartBackingLoop && !isEnginePlaying) {
            didStartBackingLoop = false
            viewModel.handleIntent(ScaleJamIntent.StopJamPlayback)
        }
    }

    // Advance active bar highlight every 4 beats
    LaunchedEffect(uiState.isJamPlaying, uiState.jamTempoBpm, uiState.selectedProgression) {
        if (!uiState.isJamPlaying) return@LaunchedEffect
        val barMs = (4L * 60_000L / uiState.jamTempoBpm.coerceAtLeast(MIN_JAM_TEMPO)).coerceAtLeast(800L)
        while (uiState.isJamPlaying) {
            delay(barMs)
            viewModel.handleIntent(ScaleJamIntent.AdvanceJamChordBar)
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
            verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 5.dp else 8.dp)
        ) {
            // Top bar: Back + Root Key pills + ScaleKind pills + Box pills + Note/Degree toggle
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                GuitarBackButton(onClick = onBack)

                Pitch.NAMES.forEachIndexed { pc, name ->
                    GuitarPillButton(
                        text = name,
                        isSelected = uiState.rootPitchClass == pc,
                        accent = GuitarTheme.coralRose,
                        onClick = { viewModel.handleIntent(ScaleJamIntent.SelectRootKey(pc)) }
                    )
                }

                ScaleKind.entries.forEach { kind ->
                    GuitarPillButton(
                        text = kind.title,
                        isSelected = uiState.scaleKind == kind,
                        accent = GuitarTheme.teal,
                        onClick = { viewModel.handleIntent(ScaleJamIntent.SelectScale(kind)) }
                    )
                }

                FretBoxPosition.entries.forEach { box ->
                    GuitarPillButton(
                        text = box.title,
                        isSelected = uiState.fretBox == box,
                        accent = GuitarTheme.sky,
                        onClick = { viewModel.handleIntent(ScaleJamIntent.SelectFretBox(box)) }
                    )
                }

                SimpleSegmentedToggle(
                    options = listOf(false, true),
                    selected = uiState.shouldShowDegrees,
                    labelFor = { if (it) "Bậc" else "Tên nốt" },
                    onSelect = { viewModel.handleIntent(ScaleJamIntent.SetShowDegrees(it)) }
                )
            }

            // Center: 12-Fret Interactive Scale Fretboard
            GuitarCard(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
                padding = if (isCompactHeight) 6.dp else 10.dp
            ) {
                Column(
                    modifier = Modifier.fillMaxSize(),
                    verticalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "Âm giai ${Pitch.NAMES[uiState.rootPitchClass]} ${uiState.scaleKind.title} · Chạm nốt bất kỳ để gảy solo",
                            color = GuitarTheme.ink,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.ExtraBold
                        )
                        Text(
                            text = "Đỏ cam = Nốt gốc (${Pitch.NAMES[uiState.rootPitchClass]}) · Xanh ngọc = Nốt âm giai",
                            color = GuitarTheme.inkMuted,
                            fontSize = 11.sp
                        )
                    }

                    InteractiveScaleFretboardCanvas(
                        positions = scalePositions,
                        shouldShowDegrees = uiState.shouldShowDegrees,
                        highlightedNoteId = uiState.lastTappedNoteId,
                        onPluckNote = { pos ->
                            viewModel.handleIntent(ScaleJamIntent.HighlightTappedNote(pos.id))
                            if (uiState.isJamPlaying) {
                                soundEngine.playOverlayNote(
                                    string = pos.string,
                                    fret = pos.fret,
                                    instrument = instrument
                                )
                            } else {
                                soundEngine.playNote(
                                    string = pos.string,
                                    fret = pos.fret,
                                    instrument = instrument
                                )
                            }
                        },
                        modifier = Modifier
                            .fillMaxWidth()
                            .weight(1f)
                    )
                }
            }

            // Bottom Backing Jam Strip: 5 Presets + Snap Scale + Active Chords + Tempo + Jam CTA
            GuitarCard(
                modifier = Modifier.fillMaxWidth(),
                padding = if (isCompactHeight) 8.dp else 10.dp
            ) {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        JamProgression.PRESETS.forEach { prog ->
                            GuitarPillButton(
                                text = prog.title,
                                isSelected = uiState.selectedProgression.id == prog.id,
                                accent = GuitarTheme.lavender,
                                onClick = {
                                    viewModel.handleIntent(ScaleJamIntent.SelectProgression(prog))
                                }
                            )
                        }

                        GuitarPillButton(
                            text = "Khớp âm giai",
                            icon = Icons.Rounded.AutoFixHigh,
                            isSelected = false,
                            accent = GuitarTheme.gold,
                            onClick = {
                                viewModel.handleIntent(ScaleJamIntent.SnapScaleToProgression)
                            }
                        )
                    }

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        // Active Chord Progression Strip
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            uiState.selectedProgression.chordNames.forEachIndexed { idx, chordName ->
                                val isActiveBar = uiState.isJamPlaying && uiState.activeChordBarIndex == idx
                                Box(
                                    modifier = Modifier
                                        .defaultMinSize(minWidth = 44.dp, minHeight = 44.dp)
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(
                                            if (isActiveBar) {
                                                GuitarTheme.lavender
                                            } else {
                                                GuitarTheme.surfaceRaised
                                            }
                                        )
                                        .border(
                                            1.dp,
                                            if (isActiveBar) GuitarTheme.lavender else GuitarTheme.border,
                                            RoundedCornerShape(10.dp)
                                        )
                                        .clickable {
                                            curriculum.chord(chordName)?.let { shape ->
                                                if (uiState.isJamPlaying) {
                                                    soundEngine.playOverlayChord(
                                                        chord = shape,
                                                        instrument = instrument
                                                    )
                                                } else {
                                                    soundEngine.playChord(
                                                        chord = shape,
                                                        instrument = instrument
                                                    )
                                                }
                                            }
                                        }
                                        .padding(horizontal = 12.dp, vertical = 6.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = chordName,
                                        color = if (isActiveBar) Color.White else GuitarTheme.ink,
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.ExtraBold
                                    )
                                }
                            }
                        }

                        Text(
                            text = "${uiState.jamTempoBpm} BPM",
                            color = GuitarTheme.inkSecondary,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Bold
                        )

                        Slider(
                            value = uiState.jamTempoBpm.toFloat(),
                            onValueChange = {
                                viewModel.handleIntent(ScaleJamIntent.SetJamTempo(it.roundToInt()))
                            },
                            valueRange = MIN_JAM_TEMPO.toFloat()..MAX_JAM_TEMPO.toFloat(),
                            colors = SliderDefaults.colors(
                                thumbColor = GuitarTheme.lavender,
                                activeTrackColor = GuitarTheme.lavender,
                                inactiveTrackColor = GuitarTheme.border
                            ),
                            modifier = Modifier
                                .weight(1f)
                                .height(26.dp)
                        )

                        GuitarTactileButton(
                            text = if (uiState.isJamPlaying) "Dừng Jam" else "Chơi Jam",
                            icon = if (uiState.isJamPlaying) Icons.Rounded.Stop else Icons.Rounded.PlayArrow,
                            color = if (uiState.isJamPlaying) GuitarTheme.coralRose else GuitarTheme.primary,
                            lipColor = if (uiState.isJamPlaying) Color(0xFFBE123C) else GuitarTheme.primaryLip,
                            onClick = { viewModel.handleIntent(ScaleJamIntent.ToggleJamPlayback) }
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun InteractiveScaleFretboardCanvas(
    positions: List<ScaleNotePosition>,
    shouldShowDegrees: Boolean,
    highlightedNoteId: String?,
    onPluckNote: (ScaleNotePosition) -> Unit,
    modifier: Modifier = Modifier
) {
    var hitTargets by remember { mutableStateOf<List<Pair<ScaleNotePosition, Offset>>>(emptyList()) }
    val labelPaint = remember {
        Paint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Typeface.create("sans-serif", Typeface.BOLD)
            textAlign = Paint.Align.CENTER
        }
    }
    val fretNumPaint = remember {
        Paint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Typeface.create("sans-serif", Typeface.BOLD)
            textAlign = Paint.Align.CENTER
        }
    }

    Canvas(
        modifier = modifier.pointerInput(positions) {
            detectTapGestures { tap ->
                val closest = hitTargets.minByOrNull { (_, pt) ->
                    hypot(tap.x - pt.x, tap.y - pt.y)
                }
                if (closest != null && hypot(tap.x - closest.second.x, tap.y - closest.second.y) <= 42f) {
                    onPluckNote(closest.first)
                }
            }
        }
    ) {
        val w = size.width
        val h = size.height
        val openColWidth = w * 0.065f
        val nutX = openColWidth
        val boardWidth = w - nutX - 8.dp.toPx()
        val boardTop = 6.dp.toPx()
        val boardBottom = h - 18.dp.toPx()
        val boardHeight = (boardBottom - boardTop).coerceAtLeast(40f)
        val fretStep = boardWidth / MAX_SCALE_FRET.toFloat()

        // Rosewood fingerboard slab
        drawRoundRect(
            color = ROSEWOOD_BOARD_BG,
            topLeft = Offset(nutX, boardTop),
            size = Size(boardWidth, boardHeight),
            cornerRadius = CornerRadius(8.dp.toPx())
        )

        // Bone nut
        drawRoundRect(
            color = BONE_NUT_COLOR,
            topLeft = Offset(nutX - 3.dp.toPx(), boardTop),
            size = Size(6.dp.toPx(), boardHeight),
            cornerRadius = CornerRadius(2.dp.toPx())
        )

        // Fret wires & Pearl inlays & Fret numbers
        fretNumPaint.color = GuitarTheme.inkMuted.toArgb()
        fretNumPaint.textSize = 10.sp.toPx()
        for (fret in 1..MAX_SCALE_FRET) {
            val fx = nutX + fret * fretStep
            drawLine(
                color = FRET_WIRE_COLOR,
                start = Offset(fx, boardTop),
                end = Offset(fx, boardBottom),
                strokeWidth = 2.dp.toPx()
            )
            val centerFretX = fx - fretStep * 0.5f
            if (PEARL_INLAY_FRETS.contains(fret)) {
                if (fret == 12) {
                    drawCircle(
                        color = PEARL_DOT_COLOR.copy(alpha = 0.45f),
                        radius = 4.dp.toPx(),
                        center = Offset(centerFretX, boardTop + boardHeight * 0.30f)
                    )
                    drawCircle(
                        color = PEARL_DOT_COLOR.copy(alpha = 0.45f),
                        radius = 4.dp.toPx(),
                        center = Offset(centerFretX, boardTop + boardHeight * 0.70f)
                    )
                } else {
                    drawCircle(
                        color = PEARL_DOT_COLOR.copy(alpha = 0.45f),
                        radius = 4.5.dp.toPx(),
                        center = Offset(centerFretX, boardTop + boardHeight * 0.50f)
                    )
                }
            }
            drawContext.canvas.nativeCanvas.drawText(
                "$fret",
                centerFretX,
                h - 3.dp.toPx(),
                fretNumPaint
            )
        }

        // 6 Strings (1 high E at top -> 6 low E at bottom)
        val stringYs = FloatArray(6) { idx ->
            val pad = boardHeight * 0.11f
            boardTop + pad + (boardHeight - 2f * pad) * (idx / 5f)
        }
        for (stringNum in 1..6) {
            val y = stringYs[stringNum - 1]
            val strColor = if (stringNum >= 4) Color(0xFFD6A15C) else Color(0xFFE5E7EB)
            val strokeW = (1.1f + (stringNum - 1) * 0.32f).dp.toPx()
            drawLine(
                color = strColor,
                start = Offset(nutX, y),
                end = Offset(nutX + boardWidth, y),
                strokeWidth = strokeW
            )
        }

        // Scale Note Circles
        val dotRadius = (minOf(fretStep * 0.34f, boardHeight / 14.5f)).coerceIn(8.dp.toPx(), 15.dp.toPx())
        labelPaint.textSize = (dotRadius * 0.98f).coerceAtLeast(9.sp.toPx())
        val targets = ArrayList<Pair<ScaleNotePosition, Offset>>(positions.size)

        for (pos in positions) {
            val y = stringYs[(pos.string - 1).coerceIn(0, 5)]
            val x = if (pos.fret == 0) {
                nutX * 0.5f
            } else {
                nutX + (pos.fret - 0.5f) * fretStep
            }
            val center = Offset(x, y)
            targets.add(pos to center)

            val isTapped = pos.id == highlightedNoteId
            val fill = when {
                isTapped -> GuitarTheme.gold
                pos.isRoot -> GuitarTheme.coralRose
                else -> GuitarTheme.teal
            }
            if (isTapped) {
                drawCircle(
                    color = GuitarTheme.gold.copy(alpha = 0.35f),
                    radius = dotRadius + 4.dp.toPx(),
                    center = center
                )
            }
            drawCircle(color = fill, radius = dotRadius, center = center)
            drawCircle(color = Color.White, radius = dotRadius, center = center, style = androidx.compose.ui.graphics.drawscope.Stroke(width = 1.5.dp.toPx()))

            val label = if (shouldShowDegrees) pos.degreeLabel else pos.noteName
            labelPaint.color = android.graphics.Color.WHITE
            val textY = center.y - (labelPaint.descent() + labelPaint.ascent()) * 0.5f
            drawContext.canvas.nativeCanvas.drawText(label, center.x, textY, labelPaint)
        }
        hitTargets = targets
    }
}
