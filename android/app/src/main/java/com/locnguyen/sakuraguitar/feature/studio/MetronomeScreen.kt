package com.locnguyen.sakuraguitar.feature.studio

import com.locnguyen.sakuraguitar.ui.localized
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material.icons.automirrored.rounded.TrendingUp
import androidx.compose.material3.Icon
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.ViewModel
import androidx.lifecycle.viewmodel.compose.viewModel
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.ui.GuitarBackButton
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

private const val MIN_BPM = 40
private const val MAX_BPM = 220
private const val AUTO_SPEEDUP_BAR_INTERVAL = 4
private const val MAX_TAP_INTERVAL_MS = 2_500L

enum class MetronomeMeter(
    val label: String,
    val beatsPerBar: Int,
    val pulseScale: Double = 1.0,
    val secondaryAccentBeat: Int? = null
) {
    FOUR_FOUR("4/4", 4, pulseScale = 1.0),
    THREE_FOUR("3/4", 3, pulseScale = 1.0),
    TWO_FOUR("2/4", 2, pulseScale = 1.0),
    SIX_EIGHT("6/8", 6, pulseScale = 0.5, secondaryAccentBeat = 3)
}

enum class MetronomeSubdivision(val label: String, val multiplier: Int) {
    SINGLE(localized("♩ Đơn", "♩ Quarter"), 1),
    EIGHTH(localized("♪ Đôi", "♪ Eighth"), 2),
    TRIPLET(localized("3 Liên ba", "3 Triplets"), 3),
    SIXTEENTH(localized("♬ Chùm 4", "♬ Sixteenth"), 4)
}

enum class AutoSpeedUpOption(val label: String, val bpmStepPerFourBars: Int) {
    OFF(localized("Tắt", "Off"), 0),
    PLUS_TWO(localized("+2 BPM / 4 ô", "+2 BPM / 4 bars"), 2),
    PLUS_FIVE(localized("+5 BPM / 4 ô", "+5 BPM / 4 bars"), 5)
}

sealed interface MetronomeIntent {
    data class SetTempo(val bpm: Int) : MetronomeIntent
    data class AdjustTempo(val delta: Int) : MetronomeIntent
    data class SelectMeter(val meter: MetronomeMeter) : MetronomeIntent
    data class ToggleAccentFirst(val shouldAccent: Boolean) : MetronomeIntent
    data class SelectSubdivision(val subdivision: MetronomeSubdivision) : MetronomeIntent
    data class SelectAutoSpeedUp(val option: AutoSpeedUpOption) : MetronomeIntent
    data class RegisterTapTempo(val epochMs: Long) : MetronomeIntent
    data object ToggleRunning : MetronomeIntent
    data object StopRunning : MetronomeIntent
    data object OnVisualBeatStep : MetronomeIntent
}

data class MetronomeUiState(
    val tempoBpm: Int = 92,
    val meter: MetronomeMeter = MetronomeMeter.FOUR_FOUR,
    val shouldAccentFirstBeat: Boolean = true,
    val subdivision: MetronomeSubdivision = MetronomeSubdivision.SINGLE,
    val autoSpeedUp: AutoSpeedUpOption = AutoSpeedUpOption.OFF,
    val isRunning: Boolean = false,
    val activeBeatIndex: Int = 0,
    val completedBars: Int = 0,
    val pendulumRight: Boolean = true,
    val recentTapTimestampsMs: List<Long> = emptyList()
) {
    val italianTempoMarking: String
        get() = when {
            tempoBpm < 60 -> localized("Largo · Rất chậm", "Largo · Very slow")
            tempoBpm < 76 -> localized("Adagio · Thong thả", "Adagio · Slow")
            tempoBpm < 108 -> localized("Andante · Vừa phải", "Andante · Walking pace")
            tempoBpm < 120 -> localized("Moderato · Nhịp nhàng", "Moderato · Moderate")
            tempoBpm < 156 -> "Allegro · Nhanh vui"
            else -> localized("Presto · Rất nhanh", "Presto · Very fast")
        }
}

class MetronomeViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(MetronomeUiState())
    val uiState: StateFlow<MetronomeUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: MetronomeIntent) {
        when (intent) {
            is MetronomeIntent.SetTempo -> {
                _uiState.update { it.copy(tempoBpm = intent.bpm.coerceIn(MIN_BPM, MAX_BPM)) }
            }

            is MetronomeIntent.AdjustTempo -> {
                _uiState.update {
                    it.copy(tempoBpm = (it.tempoBpm + intent.delta).coerceIn(MIN_BPM, MAX_BPM))
                }
            }

            is MetronomeIntent.SelectMeter -> {
                _uiState.update { it.copy(meter = intent.meter, activeBeatIndex = 0) }
            }

            is MetronomeIntent.ToggleAccentFirst -> {
                _uiState.update { it.copy(shouldAccentFirstBeat = intent.shouldAccent) }
            }

            is MetronomeIntent.SelectSubdivision -> {
                _uiState.update { it.copy(subdivision = intent.subdivision) }
            }

            is MetronomeIntent.SelectAutoSpeedUp -> {
                _uiState.update { it.copy(autoSpeedUp = intent.option, completedBars = 0) }
            }

            is MetronomeIntent.RegisterTapTempo -> {
                _uiState.update { state ->
                    val lastTap = state.recentTapTimestampsMs.lastOrNull()
                    val fresh = if (lastTap == null || intent.epochMs - lastTap > MAX_TAP_INTERVAL_MS) {
                        listOf(intent.epochMs)
                    } else {
                        (state.recentTapTimestampsMs + intent.epochMs).takeLast(5)
                    }
                    if (fresh.size >= 2) {
                        val avgIntervalMs = fresh.zipWithNext { a, b -> b - a }.average()
                        val computedBpm = if (avgIntervalMs > 0.0) {
                            (60_000.0 / avgIntervalMs).roundToInt().coerceIn(MIN_BPM, MAX_BPM)
                        } else {
                            state.tempoBpm
                        }
                        state.copy(tempoBpm = computedBpm, recentTapTimestampsMs = fresh)
                    } else {
                        state.copy(recentTapTimestampsMs = fresh)
                    }
                }
            }

            MetronomeIntent.ToggleRunning -> {
                _uiState.update {
                    it.copy(
                        isRunning = !it.isRunning,
                        activeBeatIndex = 0,
                        completedBars = 0
                    )
                }
            }

            MetronomeIntent.StopRunning -> {
                _uiState.update { it.copy(isRunning = false, activeBeatIndex = 0) }
            }

            MetronomeIntent.OnVisualBeatStep -> {
                _uiState.update { state ->
                    if (!state.isRunning) return@update state
                    val nextBeat = (state.activeBeatIndex + 1) % state.meter.beatsPerBar
                    val barWrapped = nextBeat == 0
                    val nextBars = if (barWrapped) state.completedBars + 1 else state.completedBars
                    val shouldStepUp = barWrapped &&
                        state.autoSpeedUp.bpmStepPerFourBars > 0 &&
                        nextBars > 0 &&
                        nextBars % AUTO_SPEEDUP_BAR_INTERVAL == 0
                    val nextTempo = if (shouldStepUp) {
                        (state.tempoBpm + state.autoSpeedUp.bpmStepPerFourBars).coerceIn(MIN_BPM, MAX_BPM)
                    } else {
                        state.tempoBpm
                    }
                    state.copy(
                        activeBeatIndex = nextBeat,
                        completedBars = nextBars,
                        tempoBpm = nextTempo,
                        pendulumRight = !state.pendulumRight
                    )
                }
            }
        }
    }
}

@Composable
fun MetronomeScreen(
    soundEngine: PracticeSoundEngine,
    onBack: () -> Unit,
    modifier: Modifier = Modifier,
    viewModel: MetronomeViewModel = viewModel()
) {
    val uiState by viewModel.uiState.collectAsState()
    val isEnginePlaying by soundEngine.isPlaying.collectAsState()
    var didStartMetronomeLoop by remember { mutableStateOf(false) }
    var sliderDraftBpm by remember(uiState.tempoBpm) { mutableFloatStateOf(uiState.tempoBpm.toFloat()) }

    // Drive low-latency audio metronome loop whenever parameters or running state change
    LaunchedEffect(
        uiState.isRunning,
        uiState.tempoBpm,
        uiState.meter,
        uiState.subdivision,
        uiState.shouldAccentFirstBeat
    ) {
        if (uiState.isRunning) {
            soundEngine.startMetronomeLoop(
                tempo = uiState.tempoBpm,
                beatsPerBar = uiState.meter.beatsPerBar,
                subdivision = uiState.subdivision.multiplier,
                accentFirst = uiState.shouldAccentFirstBeat,
                pulseScale = uiState.meter.pulseScale,
                secondaryAccentBeat = uiState.meter.secondaryAccentBeat
            )
            didStartMetronomeLoop = true
        } else {
            didStartMetronomeLoop = false
            soundEngine.stop()
        }
    }

    LaunchedEffect(isEnginePlaying) {
        if (uiState.isRunning && didStartMetronomeLoop && !isEnginePlaying) {
            didStartMetronomeLoop = false
            viewModel.handleIntent(MetronomeIntent.StopRunning)
        }
    }

    // Visual pendulum & beat orb synchronized loop (honors 6/8 eighth-note pulseScale = 0.5)
    LaunchedEffect(uiState.isRunning, uiState.tempoBpm, uiState.meter) {
        if (!uiState.isRunning) return@LaunchedEffect
        val beatMs = ((60_000.0 * uiState.meter.pulseScale) / uiState.tempoBpm.coerceAtLeast(MIN_BPM).toDouble())
            .roundToInt()
            .toLong()
            .coerceAtLeast(90L)
        while (uiState.isRunning) {
            delay(beatMs)
            viewModel.handleIntent(MetronomeIntent.OnVisualBeatStep)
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
            // Header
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
                            text = localized("Máy đếm nhịp (Metronome)", "Metronome"),
                            color = GuitarTheme.ink,
                            fontSize = 17.sp,
                            fontWeight = FontWeight.ExtraBold
                        )
                        Text(
                            text = localized("${uiState.italianTempoMarking} · Giữ nhịp đều cổ tay & ngón gảy", "${uiState.italianTempoMarking} · Keep a steady pulse"),
                            color = GuitarTheme.inkSecondary,
                            fontSize = 11.sp
                        )
                    }
                }

                GuitarPillButton(
                    text = localized("Chạm theo nhịp", "Tap tempo"),
                    icon = Icons.Rounded.TouchApp,
                    isSelected = false,
                    accent = GuitarTheme.gold,
                    onClick = {
                        soundEngine.playMetronomeTick(accent = true)
                        viewModel.handleIntent(
                            MetronomeIntent.RegisterTapTempo(System.currentTimeMillis())
                        )
                    }
                )
            }

            // 2-Column Landscape Layout
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Left Column: Pendulum Arc + Beat Orbs + Big BPM + Slider + Play/Stop CTA
                GuitarCard(
                    modifier = Modifier
                        .weight(0.52f)
                        .fillMaxHeight(),
                    padding = if (isCompactHeight) 10.dp else 14.dp
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxSize()
                            .verticalScroll(rememberScrollState()),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.SpaceBetween
                    ) {
                        // Beat Orbs Strip
                        Row(
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            for (beatIdx in 0 until uiState.meter.beatsPerBar) {
                                val isCurrent = uiState.isRunning && uiState.activeBeatIndex == beatIdx
                                val isAccent = beatIdx == 0 && uiState.shouldAccentFirstBeat
                                val isSecondaryAccent = beatIdx == uiState.meter.secondaryAccentBeat
                                val orbColor = when {
                                    isCurrent && isAccent -> GuitarTheme.gold
                                    isCurrent && isSecondaryAccent -> GuitarTheme.teal
                                    isCurrent -> GuitarTheme.primary
                                    isAccent -> GuitarTheme.gold.copy(alpha = 0.25f)
                                    isSecondaryAccent -> GuitarTheme.teal.copy(alpha = 0.22f)
                                    else -> GuitarTheme.border
                                }
                                Box(
                                    modifier = Modifier
                                        .size(if (isCurrent) 30.dp else 24.dp)
                                        .clip(CircleShape)
                                        .background(orbColor),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(
                                        text = "${beatIdx + 1}",
                                        color = if (isCurrent) Color.White else GuitarTheme.inkSecondary,
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.ExtraBold
                                    )
                                }
                            }
                        }

                        // Animated Pendulum Canvas
                        MetronomePendulumCanvas(
                            isRunning = uiState.isRunning,
                            pendulumRight = uiState.pendulumRight,
                            tempoBpm = uiState.tempoBpm,
                            pulseScale = uiState.meter.pulseScale,
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(if (isCompactHeight) 74.dp else 108.dp)
                        )

                        // BPM Stepper & Readout
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            listOf(-5, -1).forEach { delta ->
                                TempoDeltaPill(
                                    label = "$delta",
                                    onClick = {
                                        viewModel.handleIntent(MetronomeIntent.AdjustTempo(delta))
                                    }
                                )
                            }

                            Column(
                                horizontalAlignment = Alignment.CenterHorizontally,
                                modifier = Modifier.padding(horizontal = 8.dp)
                            ) {
                                Text(
                                    text = "${sliderDraftBpm.roundToInt()}",
                                    color = GuitarTheme.ink,
                                    fontSize = if (isCompactHeight) 30.sp else 38.sp,
                                    fontWeight = FontWeight.Black
                                )
                                Text(
                                    text = "BPM",
                                    color = GuitarTheme.teal,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.ExtraBold
                                )
                            }

                            listOf(1, 5).forEach { delta ->
                                TempoDeltaPill(
                                    label = "+$delta",
                                    onClick = {
                                        viewModel.handleIntent(MetronomeIntent.AdjustTempo(delta))
                                    }
                                )
                            }
                        }

                        Slider(
                            value = sliderDraftBpm,
                            onValueChange = { nextVal ->
                                sliderDraftBpm = nextVal
                                if (!uiState.isRunning) {
                                    viewModel.handleIntent(MetronomeIntent.SetTempo(nextVal.roundToInt()))
                                }
                            },
                            onValueChangeFinished = {
                                viewModel.handleIntent(MetronomeIntent.SetTempo(sliderDraftBpm.roundToInt()))
                            },
                            valueRange = MIN_BPM.toFloat()..MAX_BPM.toFloat(),
                            colors = SliderDefaults.colors(
                                thumbColor = GuitarTheme.teal,
                                activeTrackColor = GuitarTheme.teal,
                                inactiveTrackColor = GuitarTheme.border
                            ),
                            modifier = Modifier.fillMaxWidth()
                        )

                        GuitarTactileButton(
                            text = if (uiState.isRunning) localized("Dừng nhịp", "Stop") else localized("Bắt đầu đếm nhịp", "Start metronome"),
                            icon = if (uiState.isRunning) Icons.Rounded.Stop else Icons.Rounded.PlayArrow,
                            color = if (uiState.isRunning) GuitarTheme.coralRose else GuitarTheme.primary,
                            lipColor = if (uiState.isRunning) Color(0xFFBE123C) else GuitarTheme.primaryLip,
                            onClick = { viewModel.handleIntent(MetronomeIntent.ToggleRunning) },
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                }

                // Right Column: Meter, Accent 1, Subdivision, and Auto Speed-Up Controls
                GuitarCard(
                    modifier = Modifier
                        .weight(0.48f)
                        .fillMaxHeight(),
                    padding = if (isCompactHeight) 10.dp else 14.dp
                ) {
                    Column(
                        modifier = Modifier
                            .fillMaxSize()
                            .verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        // Meter & Accent First Beat
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(
                                text = localized("Số chỉ nhịp & Phách mạnh", "Time signature & accents"),
                                color = GuitarTheme.ink,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.ExtraBold
                            )
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                MetronomeMeter.entries.forEach { m ->
                                    GuitarPillButton(
                                        text = m.label,
                                        isSelected = uiState.meter == m,
                                        accent = GuitarTheme.teal,
                                        onClick = {
                                            viewModel.handleIntent(MetronomeIntent.SelectMeter(m))
                                        }
                                    )
                                }
                                GuitarPillButton(
                                    text = localized("Nhấn 1", "Accent 1"),
                                    isSelected = uiState.shouldAccentFirstBeat,
                                    accent = GuitarTheme.gold,
                                    onClick = {
                                        viewModel.handleIntent(
                                            MetronomeIntent.ToggleAccentFirst(!uiState.shouldAccentFirstBeat)
                                        )
                                    }
                                )
                            }
                        }

                        // Subdivisions
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Text(
                                text = localized("Chia nhỏ phách (Subdivision)", "Subdivision"),
                                color = GuitarTheme.ink,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.ExtraBold
                            )
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                MetronomeSubdivision.entries.forEach { sub ->
                                    GuitarPillButton(
                                        text = sub.label,
                                        isSelected = uiState.subdivision == sub,
                                        accent = GuitarTheme.sky,
                                        onClick = {
                                            viewModel.handleIntent(MetronomeIntent.SelectSubdivision(sub))
                                        }
                                    )
                                }
                            }
                        }

                        // Auto Speed-Up Trainer
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.AutoMirrored.Rounded.TrendingUp,
                                    contentDescription = null,
                                    tint = GuitarTheme.lavender,
                                    modifier = Modifier.size(16.dp)
                                )
                                Text(
                                    text = localized("Tự động tăng tốc độ (Speed Trainer)", "Speed trainer"),
                                    color = GuitarTheme.ink,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.ExtraBold
                                )
                            }
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                AutoSpeedUpOption.entries.forEach { opt ->
                                    GuitarPillButton(
                                        text = opt.label,
                                        isSelected = uiState.autoSpeedUp == opt,
                                        accent = GuitarTheme.lavender,
                                        onClick = {
                                            viewModel.handleIntent(MetronomeIntent.SelectAutoSpeedUp(opt))
                                        }
                                    )
                                }
                            }
                            if (uiState.autoSpeedUp != AutoSpeedUpOption.OFF) {
                                Text(
                                    text = localized("Đã đếm ${uiState.completedBars} ô nhịp · Cứ mỗi 4 ô nhịp tự tăng +${uiState.autoSpeedUp.bpmStepPerFourBars} BPM", "${uiState.completedBars} bars · +${uiState.autoSpeedUp.bpmStepPerFourBars} BPM every 4 bars"),
                                    color = GuitarTheme.lavender,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.SemiBold
                                )
                            }
                        }

                        Spacer(modifier = Modifier.height(2.dp))

                        // Practice Tip Card
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(GuitarTheme.surfaceRaised)
                                .border(1.dp, GuitarTheme.border, RoundedCornerShape(12.dp))
                                .padding(10.dp)
                        ) {
                            Text(
                                text = localized("Mẹo tập quạt chả: Đặt 70 BPM với chia đôi '♪ Đôi' — quạt XUỐNG vào tiếng phách chính và quạt LÊN vào tiếng phách phụ.", "Try 70 BPM with eighth notes. Strum down on each beat and up on the offbeat."),
                                color = GuitarTheme.inkSecondary,
                                fontSize = 11.sp,
                                lineHeight = 15.sp
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun TempoDeltaPill(
    label: String,
    onClick: () -> Unit
) {
    Box(
        modifier = Modifier
            .defaultMinSize(minWidth = 44.dp, minHeight = 44.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(GuitarTheme.surfaceRaised)
            .border(1.dp, GuitarTheme.borderStrong, RoundedCornerShape(10.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 8.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = label,
            color = GuitarTheme.ink,
            fontSize = 13.sp,
            fontWeight = FontWeight.ExtraBold
        )
    }
}

@Composable
private fun MetronomePendulumCanvas(
    isRunning: Boolean,
    pendulumRight: Boolean,
    tempoBpm: Int,
    pulseScale: Double = 1.0,
    modifier: Modifier = Modifier
) {
    val targetDeg = when {
        !isRunning -> 0f
        pendulumRight -> 34f
        else -> -34f
    }
    val durationMs = ((60_000.0 * pulseScale) / tempoBpm.coerceIn(MIN_BPM, MAX_BPM).toDouble())
        .roundToInt()
        .coerceIn(110, 1400)
    val animatedDeg by animateFloatAsState(
        targetValue = targetDeg,
        animationSpec = tween(durationMillis = durationMs),
        label = "pendulumSwing"
    )

    Canvas(modifier = modifier) {
        val w = size.width
        val h = size.height
        val pivot = Offset(w * 0.5f, h * 0.92f)
        val armLen = minOf(w * 0.36f, h * 0.80f)

        drawArc(
            color = GuitarTheme.border,
            startAngle = 225f,
            sweepAngle = 90f,
            useCenter = false,
            topLeft = Offset(pivot.x - armLen, pivot.y - armLen),
            size = Size(armLen * 2f, armLen * 2f),
            style = Stroke(width = 4.dp.toPx(), cap = StrokeCap.Round)
        )

        val rad = (270f + animatedDeg) * (PI / 180.0)
        val bobCenter = Offset(
            pivot.x + (cos(rad) * armLen).toFloat(),
            pivot.y + (sin(rad) * armLen).toFloat()
        )
        drawLine(
            color = GuitarTheme.ink,
            start = pivot,
            end = bobCenter,
            strokeWidth = 3.5.dp.toPx(),
            cap = StrokeCap.Round
        )
        drawCircle(
            color = if (isRunning) GuitarTheme.gold else GuitarTheme.teal,
            radius = 9.dp.toPx(),
            center = bobCenter
        )
        drawCircle(color = GuitarTheme.ink, radius = 5.dp.toPx(), center = pivot)
    }
}
