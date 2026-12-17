package com.locnguyen.sakuraguitar.feature.studio

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.locnguyen.sakuraguitar.core.audio.*
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.ui.*
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext

@Composable
fun RhythmPracticeScreen(
    sound: PracticeSoundEngine,
    tuning: GuitarTuning,
    capo: Int,
    instrument: GuitarInstrument,
    onBack: () -> Unit,
    forceDemoAutoPlay: Boolean = false
) {
    var playing by remember(forceDemoAutoPlay) { mutableStateOf(forceDemoAutoPlay) }
    var pattern by remember { mutableStateOf(PracticePattern.SURF) }
    var bpm by remember { mutableIntStateOf(96) }
    var step by remember { mutableIntStateOf(0) }
    val latestBpm by rememberUpdatedState(bpm)

    LaunchedEffect(forceDemoAutoPlay) {
        if (!forceDemoAutoPlay) return@LaunchedEffect
        val demoPatterns = listOf(PracticePattern.SURF, PracticePattern.BOLERO, PracticePattern.BALLAD, PracticePattern.DISCO)
        var idx = 0
        while (true) {
            pattern = demoPatterns[idx % demoPatterns.size]
            delay(2400L)
            idx += 1
        }
    }

    LifecycleResumeEffect(sound) {
        onPauseOrDispose { playing = false; sound.stop() }
    }
    LaunchedEffect(playing, pattern, tuning, capo, instrument) {
        sound.stop()
        step = 0
        if (!playing) return@LaunchedEffect
        while (true) {
            val tempo = latestBpm
            val clock = pattern.clock(tempo)
            val pcm = withContext(Dispatchers.Default) {
                RhythmPractice.render(pattern, tempo, capo, sound.referenceA4, instrument, tuning)
            }
            sound.playSamples(pcm, loop = true)
            var lastBar = 0L
            while (true) {
                delay(16)
                val frame = sound.playbackFrames()
                step = clock.stepAt(frame)
                val bar = frame / (clock.frames / if (pattern == PracticePattern.SPIDER) 6 else 1)
                if (bar != lastBar && latestBpm != tempo) break
                lastBar = bar
            }
        }
    }

    BoxWithConstraints(
        Modifier.fillMaxSize().background(GuitarTheme.background).padding(horizontal = 14.dp, vertical = 6.dp)
    ) {
        val landscape = maxWidth > maxHeight
        Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(
                Modifier.fillMaxWidth().defaultMinSize(minHeight = 48.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                Box(
                    Modifier.size(48.dp).clip(CircleShape).clickable(onClick = onBack),
                    contentAlignment = Alignment.Center
                ) {
                    SakuraIcon(SakuraIconName.Back, tint = GuitarTheme.ink, contentDescription = localized("Quay lại", "Back"))
                }
                Column(Modifier.weight(1f)) {
                    Text(localized("Nhịp & ngón", "Rhythm & fingers"), fontWeight = FontWeight.Bold,
                        fontSize = 19.sp, color = GuitarTheme.ink)
                    Text("${tuning.title} · Capo $capo", color = GuitarTheme.inkSecondary, fontSize = 12.sp)
                }
            }
            if (landscape) {
                Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    Column(
                        Modifier.weight(0.43f).fillMaxHeight().verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        PatternPicker(pattern) { pattern = it }
                        TempoControls(bpm, playing, { bpm = it }) { playing = !playing }
                    }
                    Column(
                        Modifier.weight(0.57f).fillMaxHeight().verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        RhythmGuide(pattern, step, playing)
                    }
                }
            } else {
                Column(
                    Modifier.fillMaxSize().verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    PatternPicker(pattern) { pattern = it }
                    RhythmGuide(pattern, step, playing)
                    TempoControls(bpm, playing, { bpm = it }) { playing = !playing }
                }
            }
        }
    }
}

private fun patternLabel(pattern: PracticePattern): String = when (pattern) {
    PracticePattern.SURF -> localized("Slow Surf", "Slow Surf")
    PracticePattern.BOLERO -> "Bolero"
    PracticePattern.WALTZ -> "Waltz"
    PracticePattern.DISCO -> "Disco"
    PracticePattern.FOX -> "Fox"
    PracticePattern.BALLAD -> "Ballad"
    PracticePattern.SPIDER -> localized("Spider Walk · 4 ngón", "Spider Walk · 4 fingers")
}

@Composable
private fun PatternPicker(pattern: PracticePattern, onSelect: (PracticePattern) -> Unit) {
    var expanded by remember { mutableStateOf(false) }
    Box(Modifier.fillMaxWidth()) {
        Row(
            Modifier.fillMaxWidth().defaultMinSize(minHeight = 48.dp)
                .clip(RoundedCornerShape(12.dp)).background(GuitarTheme.surface)
                .border(1.dp, GuitarTheme.border, RoundedCornerShape(12.dp))
                .clickable { expanded = true }.padding(horizontal = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            SakuraIcon(SakuraIconName.Metronome, tint = GuitarTheme.primary, size = 22.dp)
            Text(patternLabel(pattern), Modifier.weight(1f), color = GuitarTheme.ink, fontWeight = FontWeight.Bold)
            Text(pattern.meter, color = GuitarTheme.inkSecondary, fontSize = 13.sp)
            Text("▾", color = GuitarTheme.inkSecondary)
        }
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            PracticePattern.entries.forEach { option ->
                DropdownMenuItem(
                    text = { Text("${patternLabel(option)} · ${option.meter}") },
                    onClick = { onSelect(option); expanded = false },
                    modifier = Modifier.heightIn(min = 48.dp)
                )
            }
        }
    }
}

@Composable
private fun TempoControls(bpm: Int, playing: Boolean, onBpm: (Int) -> Unit, onPlay: () -> Unit) {
    GuitarCard(Modifier.fillMaxWidth(), padding = 12.dp) {
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(
                Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                TempoButton("−5") { onBpm((bpm - 5).coerceAtLeast(50)) }
                Text("$bpm BPM", Modifier.weight(1f), color = GuitarTheme.ink,
                    fontWeight = FontWeight.Bold, fontSize = 17.sp,
                    textAlign = androidx.compose.ui.text.style.TextAlign.Center)
                TempoButton("+5") { onBpm((bpm + 5).coerceAtMost(160)) }
            }
            Row(
                Modifier.fillMaxWidth().heightIn(min = 48.dp)
                    .clip(RoundedCornerShape(12.dp)).background(GuitarTheme.primary).clickable(onClick = onPlay),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.Center
            ) {
                SakuraIcon(if (playing) SakuraIconName.Pause else SakuraIconName.Play, tint = Color.White, size = 20.dp)
                Spacer(Modifier.width(8.dp))
                Text(if (playing) localized("Dừng", "Stop") else localized("Phát mẫu", "Play demo"),
                    color = Color.White, fontWeight = FontWeight.Bold)
            }
        }
    }
}

@Composable
private fun TempoButton(label: String, onClick: () -> Unit) {
    Box(
        Modifier.size(48.dp).clip(RoundedCornerShape(12.dp)).background(GuitarTheme.surfaceMuted)
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Text(label, color = GuitarTheme.ink, fontWeight = FontWeight.Bold)
    }
}

@Composable
private fun RhythmGuide(pattern: PracticePattern, step: Int, playing: Boolean) {
    val spider = pattern == PracticePattern.SPIDER
    val safeStep = step.coerceIn(0, pattern.steps.lastIndex)
    GuitarCard(Modifier.fillMaxWidth(), padding = 12.dp) {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (spider) {
                val string = 6 - safeStep / 4
                val finger = safeStep % 4 + 1
                Text(localized("Dây $string · Ngón $finger", "String $string · Finger $finger"),
                    color = GuitarTheme.ink, fontWeight = FontWeight.Bold, fontSize = 16.sp)
                SpiderFretboard(string, finger, playing)
                Text(localized("Dây 6 → 1 · Ngăn 1 → 4", "String 6 → 1 · Frets 1 → 4"),
                    color = GuitarTheme.inkSecondary, fontSize = 13.sp)
            } else {
                Text("${patternLabel(pattern)} · ${pattern.meter}", color = GuitarTheme.ink,
                    fontWeight = FontWeight.Bold, fontSize = 16.sp)
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                    pattern.steps.forEachIndexed { index, action ->
                        val selected = playing && index == safeStep
                        Box(
                            Modifier.weight(1f).heightIn(min = 40.dp)
                                .clip(RoundedCornerShape(8.dp))
                                .background(if (selected) GuitarTheme.primary else GuitarTheme.surfaceMuted),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(when (action) { 'D' -> "↓"; 'U' -> "↑"; 'X' -> "×"; else -> "·" },
                                fontSize = 21.sp, fontWeight = FontWeight.Bold,
                                color = if (selected) Color.White else GuitarTheme.ink)
                        }
                    }
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    StrumDiagram('D', localized("Xuống", "Down"), Modifier.weight(1f))
                    StrumDiagram('U', localized("Lên", "Up"), Modifier.weight(1f))
                    StrumDiagram('X', localized("Chặt", "Mute"), Modifier.weight(1f))
                }
            }
        }
    }
}

/** The six strings run left to right. The numbered dots show the four fretting fingers. */
@Composable
private fun SpiderFretboard(string: Int, finger: Int, playing: Boolean) {
    BoxWithConstraints(Modifier.fillMaxWidth().height(192.dp)) {
        val left = 26.dp
        val top = 28.dp
        val gridWidth = maxWidth - left - 8.dp
        val gridHeight = 150.dp
        val rowGap = gridHeight / 5
        val fretWidth = gridWidth / 4
        Canvas(Modifier.fillMaxSize()) {
            val x0 = left.toPx()
            val y0 = top.toPx()
            val w = gridWidth.toPx()
            val h = gridHeight.toPx()
            drawRect(GuitarTheme.surfaceMuted, Offset(x0, y0), androidx.compose.ui.geometry.Size(w, h))
            for (fret in 0..4) {
                val x = x0 + w * fret / 4
                drawLine(GuitarTheme.borderStrong, Offset(x, y0), Offset(x, y0 + h),
                    if (fret == 0) 3.dp.toPx() else 1.dp.toPx())
            }
            for (row in 0..5) {
                val y = y0 + h * row / 5
                drawLine(GuitarTheme.inkSecondary, Offset(x0, y), Offset(x0 + w, y),
                    (1f + row * 0.23f).dp.toPx())
            }
        }
        for (fret in 1..4) {
            Box(
                Modifier.offset(x = left + fretWidth * (fret - 1) + (fretWidth - 24.dp) / 2, y = 0.dp)
                    .size(24.dp),
                contentAlignment = Alignment.Center
            ) {
                Text("$fret", color = GuitarTheme.inkSecondary, fontSize = 12.sp, fontWeight = FontWeight.Bold)
            }
        }
        for (number in 1..6) {
            val y = top + rowGap * (number - 1)
            Box(Modifier.offset(x = 0.dp, y = y - 11.dp).size(22.dp), contentAlignment = Alignment.Center) {
                Text("$number", color = if (number == string) GuitarTheme.primary else GuitarTheme.inkSecondary,
                    fontSize = 12.sp, fontWeight = FontWeight.Bold)
            }
        }
        for (fret in 1..4) {
            val x = left + fretWidth * (fret - 1) + (fretWidth - 22.dp) / 2
            val y = top + rowGap * (string - 1) - 11.dp
            Box(
                Modifier.offset(x = x, y = y).size(22.dp).clip(CircleShape)
                    .background(if (fret == finger && playing) GuitarTheme.primary else GuitarTheme.ink),
                contentAlignment = Alignment.Center
            ) {
                Text("$fret", color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold)
            }
        }
    }
}

@Composable
private fun StrumDiagram(action: Char, label: String, modifier: Modifier = Modifier) {
    Column(
        modifier.clip(RoundedCornerShape(10.dp)).background(GuitarTheme.surfaceMuted).padding(6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        Canvas(Modifier.fillMaxWidth().height(52.dp)) {
            val left = size.width * 0.15f
            val right = size.width * 0.85f
            val top = size.height * 0.12f
            val bottom = size.height * 0.88f
            for (i in 0..5) {
                val y = top + (bottom - top) * i / 5
                drawLine(GuitarTheme.inkSecondary, Offset(left, y), Offset(right, y), 1.dp.toPx())
            }
            val x = size.width * 0.5f
            val wing = 6.dp.toPx()
            val stroke = 2.5.dp.toPx()
            if (action == 'X') {
                val cy = size.height * 0.5f
                drawLine(GuitarTheme.primary, Offset(x - wing, cy - wing), Offset(x + wing, cy + wing), stroke)
                drawLine(GuitarTheme.primary, Offset(x + wing, cy - wing), Offset(x - wing, cy + wing), stroke)
            } else {
                val tip = if (action == 'D') bottom else top
                val tail = if (action == 'D') top else bottom
                val back = if (action == 'D') tip - wing else tip + wing
                drawLine(GuitarTheme.primary, Offset(x, tail), Offset(x, tip), stroke)
                drawLine(GuitarTheme.primary, Offset(x - wing, back), Offset(x, tip), stroke)
                drawLine(GuitarTheme.primary, Offset(x + wing, back), Offset(x, tip), stroke)
            }
        }
        Text(label, color = GuitarTheme.ink, fontSize = 12.sp, fontWeight = FontWeight.Bold)
    }
}
