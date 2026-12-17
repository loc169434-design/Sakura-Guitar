package com.locnguyen.sakuraguitar.ui

import android.content.Context
import android.graphics.BitmapFactory
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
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
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.zIndex
import com.locnguyen.sakuraguitar.core.model.ChordShape
import com.locnguyen.sakuraguitar.core.model.GuitarLesson
import com.locnguyen.sakuraguitar.core.model.GuitarNote
import com.locnguyen.sakuraguitar.core.model.TabTechnique
import com.locnguyen.sakuraguitar.core.model.TabEvent
import com.locnguyen.sakuraguitar.core.progression.LessonArtwork
import com.locnguyen.sakuraguitar.core.progression.LessonCoverStyle
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.max
import kotlin.math.min

private val PITCH_NAMES_SHARP = listOf("C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B")
private val STANDARD_TUNING_MIDI = listOf(40, 45, 50, 55, 59, 64)

private object ComposerPortraitCache {
    private val cache = ConcurrentHashMap<String, ImageBitmap>()
    private val missing = ConcurrentHashMap.newKeySet<String>()

    fun load(context: Context, assetName: String?): ImageBitmap? {
        val raw = assetName?.trim()?.removeSuffix(".jpg")?.removePrefix("composers/") ?: return null
        if (raw.isEmpty() || missing.contains(raw)) return null
        cache[raw]?.let { return it }
        return try {
            context.assets.open("composers/$raw.jpg").use { stream ->
                val bmp = BitmapFactory.decodeStream(stream)?.asImageBitmap()
                if (bmp != null) {
                    cache[raw] = bmp
                } else {
                    missing.add(raw)
                }
                bmp
            }
        } catch (_: Exception) {
            missing.add(raw)
            null
        }
    }
}

fun midiNoteLetter(midi: Int): String {
    return PITCH_NAMES_SHARP[((midi % 12) + 12) % 12]
}

fun midiNoteFullName(midi: Int): String {
    val letter = midiNoteLetter(midi)
    val octave = (midi / 12) - 1
    return "$letter$octave"
}

@Composable
fun ComposerAssetPortrait(
    assetName: String?,
    modifier: Modifier = Modifier,
    contentDescription: String? = null,
    fallbackTint: Color = GuitarTheme.gold
) {
    val context = LocalContext.current
    val bitmap = remember(assetName) { ComposerPortraitCache.load(context, assetName) }

    if (bitmap != null) {
        Image(
            bitmap = bitmap,
            contentDescription = contentDescription,
            contentScale = ContentScale.Crop,
            modifier = modifier
        )
    } else {
        Box(
            modifier = modifier.background(
                Brush.linearGradient(
                    colors = listOf(GuitarTheme.surfaceSubtle, GuitarTheme.surfaceMuted)
                )
            ),
            contentAlignment = Alignment.Center
        ) {
            SakuraIcon(
                name = SakuraIconName.Songs,
                tint = fallbackTint,
                size = 22.dp
            )
        }
    }
}

@Composable
fun LessonArtComposable(
    spec: LessonCoverStyle,
    height: Dp = 96.dp,
    modifier: Modifier = Modifier,
    cornerRadius: Dp = 14.dp,
    tint: Color = GuitarTheme.primary
) {
    val shape = RoundedCornerShape(cornerRadius)
    BoxWithConstraints(
        modifier = Modifier
            .fillMaxWidth()
            .height(height)
            .then(modifier)
            .clip(shape)
            .border(1.dp, GuitarTheme.border.copy(alpha = 0.85f), shape)
    ) {
        val widthDp = maxWidth
        val heightDp = maxHeight
        when (spec) {
            is LessonCoverStyle.ComposerPortrait -> ComposerPortraitCover(
                asset = spec.asset,
                artist = spec.artist,
                year = spec.year,
                widthDp = widthDp,
                heightDp = heightDp
            )
            is LessonCoverStyle.MasterTrio -> MasterTrioCover(
                widthDp = widthDp,
                heightDp = heightDp
            )
            is LessonCoverStyle.ChordCards -> ChordCardsVectorCover(
                names = spec.names,
                barreFret = spec.barreFret,
                widthDp = widthDp,
                heightDp = heightDp
            )
            is LessonCoverStyle.FretboardNotes -> FretboardNotesVectorCover(
                mode = spec.mode,
                heightDp = heightDp
            )
            is LessonCoverStyle.StrumPattern -> StrumPatternVectorCover(
                style = spec.style,
                arrows = spec.arrows,
                meter = spec.meter,
                widthDp = widthDp,
                heightDp = heightDp
            )
            is LessonCoverStyle.FingerstylePattern -> FingerstyleVectorCover(
                label = spec.label,
                pattern = spec.pattern,
                widthDp = widthDp,
                heightDp = heightDp
            )
            is LessonCoverStyle.SheetAndTab -> SheetAndTabVectorCover(
                mode = spec.mode,
                heightDp = heightDp
            )
            is LessonCoverStyle.StudioVector -> StudioToolVectorCover(
                tool = spec.tool,
                tint = tint,
                heightDp = heightDp
            )
        }
    }
}

@Composable
private fun ComposerPortraitCover(
    asset: String,
    artist: String,
    year: Int?,
    widthDp: Dp,
    heightDp: Dp
) {
    val isCompact = heightDp < 96.dp
    val isNarrow = widthDp < 148.dp
    val isTightRight = widthDp < 210.dp
    val portraitSize = min(
        heightDp.value * (if (isCompact) 0.72f else 0.76f),
        if (isNarrow) widthDp.value * 0.76f else if (isTightRight) widthDp.value * 0.32f else widthDp.value * 0.36f
    ).dp

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(
                Brush.linearGradient(
                    colors = listOf(GuitarTheme.parchmentLight, GuitarTheme.parchmentDark)
                )
            ),
        contentAlignment = Alignment.Center
    ) {
        // Subtle 5-line archival staff watermark
        Canvas(modifier = Modifier.fillMaxSize()) {
            val baseY = size.height * 0.34f
            val step = max(4.dp.toPx(), size.height * 0.08f)
            for (i in 0 until 5) {
                val y = baseY + i * step
                drawLine(
                    color = GuitarTheme.lip.copy(alpha = 0.45f),
                    start = Offset(0f, y),
                    end = Offset(size.width, y),
                    strokeWidth = 1.dp.toPx()
                )
            }
        }

        if (isNarrow) {
            Box(contentAlignment = Alignment.BottomEnd) {
                ComposerAssetPortrait(
                    assetName = asset,
                    modifier = Modifier
                        .size(portraitSize)
                        .shadow(4.dp, CircleShape)
                        .clip(CircleShape)
                        .border(2.5.dp, Color.White, CircleShape)
                )
                if (year != null) {
                    Text(
                        text = year.toString(),
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Bold,
                        color = Color.White,
                        modifier = Modifier
                            .offset(x = 4.dp, y = 2.dp)
                            .background(GuitarTheme.gold, RoundedCornerShape(50))
                            .padding(horizontal = 6.dp, vertical = 2.dp)
                    )
                }
            }
        } else {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = if (isCompact) 8.dp else 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(if (isCompact) 8.dp else 10.dp)
            ) {
                ComposerAssetPortrait(
                    assetName = asset,
                    modifier = Modifier
                        .size(portraitSize)
                        .shadow(4.dp, CircleShape)
                        .clip(CircleShape)
                        .border(2.5.dp, Color.White, CircleShape)
                )

                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(if (isCompact) 2.dp else 4.dp)
                ) {
                    if (year != null) {
                        Text(
                            text = "NĂM $year",
                            fontSize = if (isTightRight) 8.5.sp else if (isCompact) 9.sp else 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = GuitarTheme.brownAmber,
                            maxLines = 1,
                            modifier = Modifier
                                .background(GuitarTheme.starGold.copy(alpha = 0.34f), RoundedCornerShape(50))
                                .padding(horizontal = 7.dp, vertical = 2.dp)
                        )
                    }
                    Text(
                        text = artist,
                        fontFamily = FontFamily.Serif,
                        fontWeight = FontWeight.Bold,
                        fontSize = if (isCompact) 10.5.sp else 12.sp,
                        lineHeight = if (isCompact) 13.sp else 15.sp,
                        color = GuitarTheme.ink,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }
    }
}

@Composable
private fun MasterTrioCover(
    widthDp: Dp,
    heightDp: Dp
) {
    val diameter = min(heightDp.value * 0.68f, widthDp.value * 0.30f).dp
    val overlap = (diameter.value * 0.22f).dp
    val portraits = remember {
        listOf("composer_vn_beodat", "composer_beethoven_1820", "composer_vivaldi_1723")
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(
                Brush.linearGradient(
                    colors = listOf(Color(0xFFF8FAFC), Color(0xFFF1F5F9))
                )
            )
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            for (i in 0 until 5) {
                val y = size.height * 0.25f + i * (size.height * 0.11f)
                drawLine(
                    color = GuitarTheme.gold.copy(alpha = 0.16f),
                    start = Offset(0f, y),
                    end = Offset(size.width, y - size.height * 0.12f),
                    strokeWidth = 1.2.dp.toPx()
                )
            }
        }

        Row(
            modifier = Modifier
                .align(Alignment.Center)
                .offset(y = (-4).dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            portraits.forEachIndexed { idx, asset ->
                val itemSize = if (idx == 1) diameter * 1.08f else diameter * 0.96f
                val xOffset = when (idx) {
                    0 -> overlap * 0.5f
                    2 -> -overlap * 0.5f
                    else -> 0.dp
                }
                ComposerAssetPortrait(
                    assetName = asset,
                    modifier = Modifier
                        .offset(x = xOffset)
                        .zIndex(if (idx == 1) 2f else 1f)
                        .size(itemSize)
                        .shadow(4.dp, CircleShape)
                        .clip(CircleShape)
                        .border(2.5.dp, Color.White, CircleShape)
                )
            }
        }

        Text(
            text = "DÂN CA · TẾT · CỔ ĐIỂN",
            fontSize = 9.5.sp,
            fontWeight = FontWeight.Bold,
            color = GuitarTheme.brownAmber,
            modifier = Modifier
                .align(Alignment.BottomEnd)
                .padding(7.dp)
                .background(Color.White.copy(alpha = 0.92f), RoundedCornerShape(50))
                .padding(horizontal = 8.dp, vertical = 3.dp)
        )
    }
}

@Composable
private fun ChordCardsVectorCover(
    names: List<String>,
    barreFret: Int?,
    widthDp: Dp,
    heightDp: Dp
) {
    val maxCards = if (widthDp < 210.dp) 2 else min(3, names.size.coerceAtLeast(1))
    val visibleNames = names.take(maxCards)
    val isCompact = heightDp < 84.dp
    val boardWidth = min(54f, max(36f, (widthDp.value - 36f) / max(1, visibleNames.size) - 8f)).dp
    val boardHeight = min(heightDp.value * (if (isCompact) 0.56f else 0.54f), 56f).dp

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(
                Brush.linearGradient(
                    colors = listOf(Color(0xFFF8FAFC), Color(0xFFEFF6FF))
                )
            ),
        contentAlignment = Alignment.Center
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(if (isCompact) 8.dp else 12.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            visibleNames.forEachIndexed { idx, name ->
                val isBarre = barreFret != null && (idx == 0 || name.contains("chặn") || name.contains("B"))
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(if (isCompact) 3.dp else 5.dp)
                ) {
                    MiniRosewoodFretboard(
                        width = boardWidth,
                        height = boardHeight,
                        seed = idx,
                        isBarre = isBarre
                    )
                    Text(
                        text = name,
                        fontSize = if (isCompact) 10.sp else 11.sp,
                        fontWeight = FontWeight.Bold,
                        color = GuitarTheme.ink,
                        maxLines = 1,
                        modifier = Modifier
                            .background(Color.White, RoundedCornerShape(50))
                            .border(1.dp, GuitarTheme.border, RoundedCornerShape(50))
                            .padding(horizontal = 7.dp, vertical = 2.dp)
                    )
                }
            }
        }
    }
}

@Composable
private fun MiniRosewoodFretboard(
    width: Dp,
    height: Dp,
    seed: Int,
    isBarre: Boolean
) {
    Canvas(
        modifier = Modifier
            .size(width, height)
            .shadow(2.dp, RoundedCornerShape(5.dp))
    ) {
        val cr = CornerRadius(5.dp.toPx(), 5.dp.toPx())
        drawRoundRect(color = GuitarTheme.rosewood, cornerRadius = cr)
        drawRoundRect(
            color = GuitarTheme.mapleEdge,
            cornerRadius = cr,
            style = Stroke(width = 1.5.dp.toPx())
        )
        drawRect(
            color = GuitarTheme.ivoryPaper,
            topLeft = Offset.Zero,
            size = Size(size.width, 3.5.dp.toPx())
        )

        for (f in 1..3) {
            val y = f * (size.height / 4f)
            drawLine(
                color = Color.White.copy(alpha = 0.35f),
                start = Offset(2.dp.toPx(), y),
                end = Offset(size.width - 2.dp.toPx(), y),
                strokeWidth = 1.dp.toPx()
            )
        }

        val pad = 5.dp.toPx()
        for (s in 0 until 6) {
            val x = pad + s * ((size.width - pad * 2f) / 5f)
            drawLine(
                color = if (s < 3) GuitarTheme.mapleEdge.copy(alpha = 0.85f) else Color.White.copy(alpha = 0.75f),
                start = Offset(x, 3.dp.toPx()),
                end = Offset(x, size.height - 2.dp.toPx()),
                strokeWidth = if (s < 3) 1.1.dp.toPx() else 0.8.dp.toPx()
            )
        }

        val dotR = min(4.2.dp.toPx(), size.width * 0.085f)
        if (isBarre) {
            val barY = size.height * 0.14f
            drawRoundRect(
                color = GuitarTheme.skyBright,
                topLeft = Offset(3.5.dp.toPx(), barY - dotR * 0.7f),
                size = Size(size.width - 7.dp.toPx(), dotR * 1.4f),
                cornerRadius = CornerRadius(dotR, dotR)
            )
            val pts = listOf(2 to 3, 3 to 3, 4 to 2)
            pts.forEachIndexed { i, (col, row) ->
                val cx = pad + col * ((size.width - pad * 2f) / 5f)
                val cy = row * (size.height / 4f) - size.height * 0.12f
                drawCircle(
                    color = GuitarTheme.fingerColors[(i + 1) % 4],
                    radius = dotR,
                    center = Offset(cx, cy)
                )
            }
        } else {
            val presets = listOf(
                listOf(1 to 2, 2 to 2),
                listOf(1 to 2, 2 to 2, 3 to 1),
                listOf(0 to 3, 1 to 2, 5 to 3)
            )
            val dots = presets[seed % presets.size]
            dots.forEachIndexed { i, (col, row) ->
                val cx = pad + col * ((size.width - pad * 2f) / 5f)
                val cy = row * (size.height / 4f) - size.height * 0.12f
                drawCircle(
                    color = GuitarTheme.fingerColors[i % 4],
                    radius = dotR,
                    center = Offset(cx, cy)
                )
            }
        }
    }
}

@Composable
private fun FretboardNotesVectorCover(
    mode: String,
    heightDp: Dp
) {
    val isCompact = heightDp < 84.dp

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(
                Brush.linearGradient(
                    colors = listOf(Color(0xFFEDF5FF), GuitarTheme.background)
                )
            ),
        contentAlignment = Alignment.Center
    ) {
        if (mode == "chordGrid18") {
            val rows = remember {
                listOf(
                    listOf("C", "G", "Am", "Em"),
                    listOf("F", "Dm", "D", "A")
                )
            }
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp),
                verticalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                rows.forEachIndexed { rIdx, row ->
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(5.dp)
                    ) {
                        row.forEachIndexed { cIdx, chord ->
                            val idx = rIdx * 4 + cIdx
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(if (isCompact) 22.dp else 28.dp)
                                    .background(
                                        GuitarTheme.fingerColors[idx % 4],
                                        RoundedCornerShape(7.dp)
                                    ),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = chord,
                                    fontSize = if (isCompact) 10.sp else 12.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Color.White
                                )
                            }
                        }
                    }
                }
            }
        } else {
            Canvas(modifier = Modifier.fillMaxSize()) {
                val padX = 14.dp.toPx()
                val padY = max(8.dp.toPx(), size.height * 0.16f)
                val neckW = size.width - padX * 2f
                val neckH = size.height - padY * 2f
                val cr = CornerRadius(8.dp.toPx(), 8.dp.toPx())

                drawRoundRect(
                    color = GuitarTheme.rosewood,
                    topLeft = Offset(padX, padY),
                    size = Size(neckW, neckH),
                    cornerRadius = cr
                )
                drawRoundRect(
                    color = GuitarTheme.mapleEdge,
                    topLeft = Offset(padX, padY),
                    size = Size(neckW, neckH),
                    cornerRadius = cr,
                    style = Stroke(width = 2.dp.toPx())
                )

                // Ivory nut
                val nutW = 6.dp.toPx()
                drawRect(
                    color = GuitarTheme.ivoryPaper,
                    topLeft = Offset(padX, padY + 1.dp.toPx()),
                    size = Size(nutW, neckH - 2.dp.toPx())
                )

                // 5 frets
                val fretCount = 5
                val cellW = (neckW - 8.dp.toPx()) / fretCount.toFloat()
                for (f in 1 until fretCount) {
                    val x = padX + nutW + f * cellW
                    drawLine(
                        color = Color.White.copy(alpha = 0.35f),
                        start = Offset(x, padY + 2.dp.toPx()),
                        end = Offset(x, padY + neckH - 2.dp.toPx()),
                        strokeWidth = 1.3.dp.toPx()
                    )
                }

                // 6 strings
                val topStrPad = 7.dp.toPx()
                for (s in 0 until 6) {
                    val y = padY + topStrPad + s * ((neckH - topStrPad * 2f) / 5f)
                    drawLine(
                        color = if (s >= 3) GuitarTheme.mapleEdge.copy(alpha = 0.9f) else Color.White.copy(alpha = 0.8f),
                        start = Offset(padX + 3.dp.toPx(), y),
                        end = Offset(padX + neckW - 3.dp.toPx(), y),
                        strokeWidth = if (s >= 3) 1.5.dp.toPx() else 1.dp.toPx()
                    )
                }

                // Gold Virtual Capo clamp for capoFret2 mode
                val points: List<Triple<Int, Int, Color>> = when (mode) {
                    "openStrings" -> (0 until 6).map { s ->
                        Triple(0, s, GuitarTheme.fingerColors[s % 4])
                    }
                    "frets1234" -> listOf(
                        Triple(1, 5, GuitarTheme.fingerColors[0]),
                        Triple(2, 5, GuitarTheme.fingerColors[1]),
                        Triple(3, 4, GuitarTheme.fingerColors[2]),
                        Triple(4, 3, GuitarTheme.fingerColors[3]),
                        Triple(2, 1, GuitarTheme.fingerColors[1])
                    )
                    "pentatonicBox" -> listOf(
                        Triple(1, 5, GuitarTheme.tangerine),
                        Triple(4, 5, GuitarTheme.skyBright),
                        Triple(1, 4, GuitarTheme.skyBright),
                        Triple(3, 4, GuitarTheme.skyBright),
                        Triple(1, 3, GuitarTheme.skyBright),
                        Triple(3, 3, GuitarTheme.tangerine),
                        Triple(1, 2, GuitarTheme.skyBright),
                        Triple(3, 2, GuitarTheme.skyBright),
                        Triple(1, 1, GuitarTheme.skyBright),
                        Triple(4, 1, GuitarTheme.skyBright),
                        Triple(1, 0, GuitarTheme.tangerine),
                        Triple(4, 0, GuitarTheme.skyBright)
                    )
                    "capoFret2" -> {
                        val capoX = padX + nutW + 1.62f * cellW
                        val capoW = 9.dp.toPx()
                        val capoTop = Offset(capoX - capoW * 0.5f, padY - 3.dp.toPx())
                        val capoSize = Size(capoW, neckH + 6.dp.toPx())
                        val capoCr = CornerRadius(4.5.dp.toPx(), 4.5.dp.toPx())
                        drawRoundRect(
                            color = GuitarTheme.gold,
                            topLeft = capoTop,
                            size = capoSize,
                            cornerRadius = capoCr
                        )
                        drawRoundRect(
                            color = Color.White,
                            topLeft = capoTop,
                            size = capoSize,
                            cornerRadius = capoCr,
                            style = Stroke(width = 1.4.dp.toPx())
                        )
                        listOf(
                            Triple(4, 4, GuitarTheme.fingerColors[2]),
                            Triple(3, 1, GuitarTheme.fingerColors[0]),
                            Triple(4, 3, GuitarTheme.fingerColors[1])
                        )
                    }
                    else -> listOf(
                        Triple(3, 4, GuitarTheme.primary),
                        Triple(0, 3, GuitarTheme.skyBright),
                        Triple(2, 3, GuitarTheme.skyBright),
                        Triple(3, 3, GuitarTheme.skyBright),
                        Triple(0, 2, GuitarTheme.skyBright),
                        Triple(2, 2, GuitarTheme.skyBright),
                        Triple(0, 1, GuitarTheme.skyBright),
                        Triple(1, 1, GuitarTheme.primary)
                    )
                }

                val r = min(6.5.dp.toPx(), max(4.2.dp.toPx(), neckH * 0.085f))
                points.forEach { (fret, str, dotColor) ->
                    val cx = if (fret == 0) {
                        padX + 3.dp.toPx()
                    } else {
                        padX + nutW + (fret - 0.5f) * cellW
                    }
                    val cy = padY + topStrPad + str * ((neckH - topStrPad * 2f) / 5f)
                    drawCircle(color = dotColor, radius = r, center = Offset(cx, cy))
                    drawCircle(
                        color = Color.White,
                        radius = r,
                        center = Offset(cx, cy),
                        style = Stroke(width = 1.dp.toPx())
                    )
                }
            }
        }
    }
}

@Composable
private fun StrumPatternVectorCover(
    style: String,
    arrows: List<String>,
    meter: String,
    widthDp: Dp,
    heightDp: Dp
) {
    val isCompact = heightDp < 84.dp
    val tokens = arrows.take(if (widthDp < 190.dp) 4 else 6)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(
                Brush.linearGradient(
                    colors = listOf(Color(0xFFF8FAFC), Color(0xFFF1F5F9))
                )
            )
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val center = Offset(size.width * 0.5f, size.height * 0.52f)
            val holeR = min(size.width, size.height) * 0.34f
            drawCircle(
                color = GuitarTheme.rosewoodDeep.copy(alpha = 0.86f),
                radius = holeR,
                center = center
            )
            drawCircle(
                color = GuitarTheme.mapleEdge,
                radius = holeR + 4.dp.toPx(),
                center = center,
                style = Stroke(width = 2.5.dp.toPx())
            )
            drawCircle(
                color = GuitarTheme.gold.copy(alpha = 0.45f),
                radius = holeR + 9.dp.toPx(),
                center = center,
                style = Stroke(width = 1.5.dp.toPx())
            )

            for (s in 0 until 6) {
                val y = size.height * 0.20f + s * (size.height * 0.12f)
                drawLine(
                    color = if (s >= 3) GuitarTheme.mapleEdge.copy(alpha = 0.75f) else Color.White.copy(alpha = 0.65f),
                    start = Offset(0f, y),
                    end = Offset(size.width, y),
                    strokeWidth = 1.2.dp.toPx()
                )
            }
        }

        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(top = if (isCompact) 6.dp else 8.dp, bottom = if (isCompact) 6.dp else 10.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.SpaceBetween
        ) {
            Row(
                modifier = Modifier
                    .background(Color.White.copy(alpha = 0.92f), RoundedCornerShape(50))
                    .padding(horizontal = 7.dp, vertical = 2.5.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                Text(
                    text = style.uppercase(),
                    fontSize = 9.sp,
                    fontWeight = FontWeight.Bold,
                    color = Color(0xFF78350F)
                )
                Text(
                    text = meter,
                    fontSize = 9.sp,
                    fontWeight = FontWeight.Bold,
                    color = Color.White,
                    modifier = Modifier
                        .background(GuitarTheme.ink.copy(alpha = 0.78f), RoundedCornerShape(50))
                        .padding(horizontal = 5.dp, vertical = 1.dp)
                )
            }

            Row(
                modifier = Modifier.padding(horizontal = 6.dp),
                horizontalArrangement = Arrangement.spacedBy(if (isCompact) 4.dp else 5.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                tokens.forEach { token ->
                    val isSparkleAccent = token.any { it.code >= 0x1F300 }
                    val cleanToken = if (isSparkleAccent) "" else token
                    Box(
                        modifier = Modifier
                            .shadow(2.dp, RoundedCornerShape(8.dp))
                            .background(strumArrowColor(token), RoundedCornerShape(8.dp))
                            .padding(horizontal = if (cleanToken.length > 1) 6.dp else 0.dp)
                            .size(
                                width = if (cleanToken.length > 1) Dp.Unspecified else if (isCompact) 22.dp else 27.dp,
                                height = if (isCompact) 24.dp else 30.dp
                            ),
                        contentAlignment = Alignment.Center
                    ) {
                        if (isSparkleAccent) {
                            SakuraIcon(
                                name = SakuraIconName.Sparkles,
                                size = if (isCompact) 13.dp else 15.dp,
                                tint = Color.White
                            )
                        } else {
                            Text(
                                text = cleanToken,
                                fontSize = if (isCompact) 11.sp else 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = Color.White,
                                modifier = Modifier.padding(horizontal = if (cleanToken.length > 1) 2.dp else 0.dp)
                            )
                        }
                    }
                }
            }
        }
    }
}

private fun strumArrowColor(token: String): Color {
    return when {
        token.any { it.code >= 0x1F300 } || token.contains("✕") || token == "x" -> GuitarTheme.pink
        token.contains("⇣") -> GuitarTheme.gold
        token.contains("↓↑") -> GuitarTheme.slateActive
        token.contains("↑") -> GuitarTheme.teal
        token == "p" || token.contains("Bùm") || token.contains("ima") -> GuitarTheme.amberDeep
        else -> GuitarTheme.primary
    }
}

@Composable
private fun FingerstyleVectorCover(
    label: String,
    pattern: List<String>,
    widthDp: Dp,
    heightDp: Dp
) {
    val isCompact = heightDp < 84.dp
    val tokens = pattern.take(if (widthDp < 190.dp) 4 else 6)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(
                Brush.linearGradient(
                    colors = listOf(Color(0xFFF8FAFC), Color(0xFFF1F5F9))
                )
            ),
        contentAlignment = Alignment.Center
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val center = Offset(size.width * 0.24f, size.height * 0.5f)
            val r = min(size.width, size.height) * 0.30f
            drawCircle(
                color = GuitarTheme.rosewoodDeep.copy(alpha = 0.85f),
                radius = r,
                center = center
            )
            drawCircle(
                color = GuitarTheme.pink.copy(alpha = 0.5f),
                radius = r + 5.dp.toPx(),
                center = center,
                style = Stroke(width = 2.5.dp.toPx())
            )
            for (s in 0 until 6) {
                val y = size.height * 0.20f + s * (size.height * 0.12f)
                drawLine(
                    color = GuitarTheme.lip.copy(alpha = 0.55f),
                    start = Offset(0f, y),
                    end = Offset(size.width, y),
                    strokeWidth = 1.2.dp.toPx()
                )
            }
        }

        Column(
            modifier = Modifier.padding(horizontal = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(if (isCompact) 4.dp else 7.dp)
        ) {
            Text(
                text = label,
                fontSize = if (isCompact) 10.sp else 11.sp,
                fontWeight = FontWeight.Bold,
                color = GuitarTheme.pink,
                maxLines = 1,
                modifier = Modifier
                    .background(Color.White.copy(alpha = 0.92f), RoundedCornerShape(50))
                    .padding(horizontal = 8.dp, vertical = 3.dp)
            )
            Row(horizontalArrangement = Arrangement.spacedBy(if (isCompact) 4.dp else 6.dp)) {
                tokens.forEachIndexed { idx, tok ->
                    val circleSize = if (isCompact) 23.dp else 28.dp
                    val cleanTok = tok.filter { it.code < 0x2600 }.ifEmpty { "${idx + 1}" }
                    Box(
                        modifier = Modifier
                            .size(circleSize)
                            .shadow(2.dp, CircleShape)
                            .background(GuitarTheme.fingerColors[idx % 4], CircleShape)
                            .border(1.5.dp, Color.White, CircleShape),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = cleanTok,
                            fontSize = if (isCompact) 10.sp else 12.sp,
                            fontWeight = FontWeight.Bold,
                            color = GuitarTheme.fingerForeground((idx % 4) + 1),
                            maxLines = 1
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SheetAndTabVectorCover(
    mode: String,
    heightDp: Dp
) {
    val isCompact = heightDp < 84.dp

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(GuitarTheme.ivoryPaper)
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val isTab = mode == "tab"
            val lineCount = if (isTab) 6 else 5
            val padX = 14.dp.toPx()
            val padY = size.height * 0.22f
            val step = (size.height - padY * 2f) / (lineCount - 1).toFloat()

            for (i in 0 until lineCount) {
                val y = padY + i * step
                drawLine(
                    color = GuitarTheme.ink.copy(alpha = 0.32f),
                    start = Offset(padX, y),
                    end = Offset(size.width - padX, y),
                    strokeWidth = 1.2.dp.toPx()
                )
            }

            listOf(0f, 0.5f, 1f).forEach { frac ->
                val x = padX + (size.width - padX * 2f) * frac
                drawLine(
                    color = GuitarTheme.ink.copy(alpha = 0.55f),
                    start = Offset(x, padY),
                    end = Offset(x, padY + (lineCount - 1) * step),
                    strokeWidth = 1.5.dp.toPx()
                )
            }

            if (!isTab) {
                val xs = listOf(0.24f, 0.40f, 0.58f, 0.74f, 0.88f)
                val rows = listOf(3, 2, 1, 2, 0)
                xs.forEachIndexed { idx, xf ->
                    val cx = padX + (size.width - padX * 2f) * xf
                    val cy = padY + rows[idx] * step
                    val noteColor = if (idx == 2) GuitarTheme.teal else GuitarTheme.ink
                    drawOval(
                        color = noteColor,
                        topLeft = Offset(cx - 6.dp.toPx(), cy - 4.5.dp.toPx()),
                        size = Size(12.dp.toPx(), 9.dp.toPx())
                    )
                    drawLine(
                        color = noteColor,
                        start = Offset(cx + 5.dp.toPx(), cy),
                        end = Offset(cx + 5.dp.toPx(), max(6.dp.toPx(), cy - 22.dp.toPx())),
                        strokeWidth = 2.dp.toPx()
                    )
                }
            }
        }

        if (mode == "tab") {
            Row(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(horizontal = 18.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween
            ) {
                Text(
                    text = "T\nA\nB",
                    fontSize = if (isCompact) 9.sp else 11.sp,
                    lineHeight = if (isCompact) 10.sp else 12.sp,
                    fontWeight = FontWeight.Bold,
                    color = GuitarTheme.teal,
                    textAlign = TextAlign.Center
                )
                Row(horizontalArrangement = Arrangement.spacedBy(if (isCompact) 8.dp else 12.dp)) {
                    listOf("0", "2", "3", "0").forEach { fret ->
                        Box(
                            modifier = Modifier
                                .size(if (isCompact) 20.dp else 24.dp)
                                .background(GuitarTheme.teal, CircleShape),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = fret,
                                fontSize = if (isCompact) 11.sp else 13.sp,
                                fontWeight = FontWeight.Bold,
                                color = Color.White
                            )
                        }
                    }
                }
            }
        } else if (mode == "rhythm") {
            Text(
                text = "1 · 2 · 3 · 4",
                fontSize = 10.sp,
                fontWeight = FontWeight.Bold,
                color = GuitarTheme.mint,
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(8.dp)
                    .background(GuitarTheme.mintSoft, RoundedCornerShape(50))
                    .padding(horizontal = 8.dp, vertical = 3.dp)
            )
        }
    }
}

@Composable
private fun StudioToolVectorCover(
    tool: String,
    tint: Color,
    heightDp: Dp
) {
    val isCompact = heightDp < 84.dp

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(
                Brush.linearGradient(
                    colors = listOf(GuitarTheme.surfaceSubtle, GuitarTheme.surfaceMuted)
                )
            ),
        contentAlignment = Alignment.Center
    ) {
        when (tool) {
            "chordTrainer" -> {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(if (isCompact) 8.dp else 12.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .size(if (isCompact) 34.dp else 44.dp)
                            .background(GuitarTheme.slateActive, RoundedCornerShape(11.dp)),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = "Em",
                            fontSize = if (isCompact) 12.sp else 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color.White
                        )
                    }
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        SakuraIcon(
                            name = SakuraIconName.Refresh,
                            tint = GuitarTheme.mint,
                            size = if (isCompact) 15.dp else 18.dp
                        )
                        Text(
                            text = "60s",
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = GuitarTheme.ink
                        )
                    }
                    Box(
                        modifier = Modifier
                            .size(if (isCompact) 34.dp else 44.dp)
                            .background(GuitarTheme.primary, RoundedCornerShape(11.dp)),
                        contentAlignment = Alignment.Center
                    ) {
                        Text(
                            text = "Am",
                            fontSize = if (isCompact) 12.sp else 16.sp,
                            fontWeight = FontWeight.Bold,
                            color = Color.White
                        )
                    }
                }
            }
            "metronome" -> {
                Canvas(modifier = Modifier.fillMaxSize()) {
                    val cx = size.width * 0.5f
                    val topY = size.height * 0.16f
                    val botY = size.height * 0.86f
                    val topW = min(22.dp.toPx(), size.width * 0.14f)
                    val botW = min(56.dp.toPx(), size.width * 0.36f)
                    val trap = Path().apply {
                        moveTo(cx - topW * 0.5f, topY)
                        lineTo(cx + topW * 0.5f, topY)
                        lineTo(cx + botW * 0.5f, botY)
                        lineTo(cx - botW * 0.5f, botY)
                        close()
                    }
                    drawPath(trap, color = GuitarTheme.rosewood)
                    drawPath(trap, color = GuitarTheme.mapleEdge, style = Stroke(width = 2.dp.toPx()))
                    drawLine(
                        color = GuitarTheme.starGold,
                        start = Offset(cx, botY - 8.dp.toPx()),
                        end = Offset(cx + botW * 0.42f, topY + 6.dp.toPx()),
                        strokeWidth = 3.dp.toPx()
                    )
                    val wx = cx + botW * 0.24f
                    val wy = (botY + topY) * 0.52f
                    drawRoundRect(
                        color = GuitarTheme.primary,
                        topLeft = Offset(wx - 6.dp.toPx(), wy - 4.dp.toPx()),
                        size = Size(12.dp.toPx(), 8.dp.toPx()),
                        cornerRadius = CornerRadius(2.dp.toPx(), 2.dp.toPx())
                    )
                }
            }
            "scaleJam" -> FretboardNotesVectorCover(mode = "pentatonicBox", heightDp = heightDp)
            "earTrainer" -> {
                Box(contentAlignment = Alignment.Center) {
                    Canvas(modifier = Modifier.fillMaxSize()) {
                        val minDim = min(size.width, size.height)
                        for (ring in 0 until 3) {
                            drawCircle(
                                color = GuitarTheme.ink.copy(alpha = 0.18f - ring * 0.05f),
                                radius = minDim * (0.27f + ring * 0.11f),
                                style = Stroke(width = 1.6.dp.toPx())
                            )
                        }
                    }
                    SakuraIcon(
                        name = SakuraIconName.Ear,
                        tint = GuitarTheme.ink,
                        size = if (isCompact) 24.dp else 30.dp
                    )
                }
            }
            else -> {
                SakuraIcon(
                    name = SakuraIconName.Guitar,
                    tint = tint,
                    size = 26.dp
                )
            }
        }
    }
}

// ============================================================================
// Handcrafted Wooden Chord Diagram (1:1 port of iOS ChordDiagramView.swift)
// ============================================================================

@Composable
fun ChordDiagramComposable(
    chord: ChordShape,
    showFingers: Boolean = true,
    modifier: Modifier = Modifier,
    size: Dp = 96.dp,
    problemString: Int? = null,
    verifiedStrings: Map<Int, Boolean> = emptyMap()
) {
    ChordDiagramComposable(
        shape = chord,
        modifier = modifier,
        size = size,
        useFingerColors = showFingers,
        problemString = problemString,
        verifiedStrings = verifiedStrings
    )
}

@Composable
fun ChordDiagramComposable(
    shape: ChordShape,
    modifier: Modifier = Modifier,
    size: Dp = 132.dp,
    accent: Color = GuitarTheme.mint,
    useFingerColors: Boolean = true,
    problemString: Int? = null,
    verifiedStrings: Map<Int, Boolean> = emptyMap()
) {
    val textMeasurer = rememberTextMeasurer()
    val frettedValues = remember(shape) { shape.frets.filterNotNull().filter { it > 0 } }
    val baseFret = remember(frettedValues) {
        val maxF = frettedValues.maxOrNull() ?: 1
        val minF = frettedValues.minOrNull() ?: 1
        if (maxF <= 5) 1 else minF
    }
    val height = size * 1.15f

    Canvas(
        modifier = modifier.size(width = size, height = height)
    ) {
        val w = this.size.width
        val h = this.size.height
        val leftPad = w * 0.16f
        val rightPad = w * 0.10f
        val topPad = h * 0.18f
        val bottomPad = h * 0.08f
        val gridW = w - leftPad - rightPad
        val gridH = h - topPad - bottomPad
        val colW = gridW / 5f
        val rowH = gridH / 5f

        // Rosewood fingerboard backing with warm maple border
        val woodTopLeft = Offset(leftPad - 4.dp.toPx(), topPad)
        val woodSize = Size(gridW + 8.dp.toPx(), gridH)
        val woodCr = CornerRadius(6.dp.toPx(), 6.dp.toPx())
        drawRoundRect(
            brush = Brush.verticalGradient(
                colors = listOf(GuitarTheme.rosewood, GuitarTheme.rosewoodDeep),
                startY = topPad,
                endY = topPad + gridH
            ),
            topLeft = woodTopLeft,
            size = woodSize,
            cornerRadius = woodCr
        )
        drawRoundRect(
            color = GuitarTheme.mapleEdge,
            topLeft = woodTopLeft,
            size = woodSize,
            cornerRadius = woodCr,
            style = Stroke(width = 1.5.dp.toPx())
        )

        // Mother-of-pearl inlay dots on frets 3, 5, 7, 9
        for (row in 1..5) {
            val actualFret = baseFret + row - 1
            if (actualFret == 3 || actualFret == 5 || actualFret == 7 || actualFret == 9) {
                val y = topPad + (row - 0.5f) * rowH
                drawCircle(
                    color = Color.White.copy(alpha = 0.28f),
                    radius = max(2.2.dp.toPx(), w * 0.022f),
                    center = Offset(leftPad + gridW * 0.5f, y)
                )
            }
        }

        // Ivory bone nut or base fret label
        if (baseFret == 1) {
            val nutTop = Offset(leftPad - 4.dp.toPx(), topPad - 3.dp.toPx())
            val nutSize = Size(gridW + 8.dp.toPx(), 5.5.dp.toPx())
            drawRoundRect(
                color = Color(0xFFFAF3E3),
                topLeft = nutTop,
                size = nutSize,
                cornerRadius = CornerRadius(2.dp.toPx(), 2.dp.toPx())
            )
        } else {
            val fretText = textMeasurer.measure(
                text = "${baseFret}fr",
                style = TextStyle(
                    fontSize = max(9f, size.value * 0.085f).sp,
                    fontWeight = FontWeight.Bold,
                    color = GuitarTheme.ink
                )
            )
            drawText(
                textLayoutResult = fretText,
                topLeft = Offset(
                    (leftPad * 0.42f - fretText.size.width * 0.5f).coerceAtLeast(0f),
                    topPad + rowH * 0.5f - fretText.size.height * 0.5f
                )
            )
        }

        // 6 vertical strings (with live diagnostic coral/emerald string highlights)
        for (col in 0 until 6) {
            val stringNum = 6 - col
            val x = leftPad + col * colW
            val isProblemStr = problemString == stringNum || verifiedStrings[stringNum] == false
            val isVerifiedStr = !isProblemStr && verifiedStrings[stringNum] == true
            if (isProblemStr) {
                drawLine(
                    color = GuitarTheme.pink.copy(alpha = 0.30f),
                    start = Offset(x, topPad),
                    end = Offset(x, topPad + gridH),
                    strokeWidth = max(4.5.dp.toPx(), colW * 0.34f),
                    cap = StrokeCap.Round
                )
            } else if (isVerifiedStr) {
                drawLine(
                    color = GuitarTheme.mint.copy(alpha = 0.22f),
                    start = Offset(x, topPad),
                    end = Offset(x, topPad + gridH),
                    strokeWidth = max(3.5.dp.toPx(), colW * 0.24f),
                    cap = StrokeCap.Round
                )
            }
            val strTint = when {
                isProblemStr -> GuitarTheme.pink
                isVerifiedStr -> GuitarTheme.tactileGreen
                col < 3 -> GuitarTheme.bronzeString.copy(alpha = 0.88f)
                else -> GuitarTheme.silverString.copy(alpha = 0.84f)
            }
            val baseStroke = max(1.dp.toPx(), (2.1f - col * 0.18f).dp.toPx())
            drawLine(
                color = strTint,
                start = Offset(x, topPad),
                end = Offset(x, topPad + gridH),
                strokeWidth = if (isProblemStr) max(2.2.dp.toPx(), baseStroke * 1.35f) else baseStroke
            )
        }

        // 6 horizontal silver fret wires
        for (row in 0..5) {
            val y = topPad + row * rowH
            drawLine(
                color = Color(0xFFC9CED6).copy(alpha = if (row == 0) 0.72f else 0.45f),
                start = Offset(leftPad - 3.dp.toPx(), y),
                end = Offset(leftPad + gridW + 3.dp.toPx(), y),
                strokeWidth = 1.2.dp.toPx()
            )
        }

        // Barre capsule if present
        shape.barre?.let { barre ->
            val relFret = barre.fret - baseFret + 1
            if (relFret in 1..5) {
                val leftCol = (6 - barre.to).coerceIn(0, 5)
                val rightCol = (6 - barre.from).coerceIn(0, 5)
                val minCol = min(leftCol, rightCol)
                val maxCol = max(leftCol, rightCol)
                val y = topPad + (relFret - 0.5f) * rowH
                val barH = min(rowH * 0.62f, colW * 0.78f)
                val x1 = leftPad + minCol * colW - barH * 0.45f
                val x2 = leftPad + maxCol * colW + barH * 0.45f
                val barreFinger = shape.frets.zip(shape.fingers)
                    .firstOrNull { (f, fg) -> f == barre.fret && fg > 0 }?.second ?: 1
                val barreFill = if (useFingerColors) GuitarTheme.fingerColor(barreFinger, accent) else accent
                drawRoundRect(
                    color = barreFill,
                    topLeft = Offset(x1, y - barH * 0.5f),
                    size = Size(x2 - x1, barH),
                    cornerRadius = CornerRadius(barH * 0.5f, barH * 0.5f)
                )
            }
        }

        // Open / muted markers, verified emerald ticks, and finger dots (+ coral problem halo)
        val dotSize = min(rowH * 0.68f, colW * 0.82f)
        val headerY = topPad * 0.42f
        for (col in 0 until min(6, shape.frets.size)) {
            val stringNum = 6 - col
            val x = leftPad + col * colW
            val fret = shape.frets[col]
            val finger = shape.fingers.getOrElse(col) { 0 }
            val isProblemStr = problemString == stringNum || verifiedStrings[stringNum] == false
            val isVerifiedStr = !isProblemStr && verifiedStrings[stringNum] == true

            if (fret == null) {
                if (isProblemStr) {
                    val haloR = max(5.2.dp.toPx(), w * 0.052f)
                    drawCircle(
                        color = GuitarTheme.pink.copy(alpha = 0.20f),
                        radius = haloR * 1.25f,
                        center = Offset(x, headerY)
                    )
                    drawCircle(
                        color = GuitarTheme.pink,
                        radius = haloR,
                        center = Offset(x, headerY),
                        style = Stroke(width = 1.8.dp.toPx())
                    )
                }
                val xLabel = textMeasurer.measure(
                    text = "×",
                    style = TextStyle(
                        fontSize = max(10f, size.value * 0.10f).sp,
                        fontWeight = FontWeight.ExtraBold,
                        color = if (isProblemStr) GuitarTheme.pink else GuitarTheme.muted
                    )
                )
                drawText(
                    textLayoutResult = xLabel,
                    topLeft = Offset(x - xLabel.size.width * 0.5f, headerY - xLabel.size.height * 0.5f)
                )
            } else if (fret == 0) {
                val r = max(3.2.dp.toPx(), w * 0.034f)
                if (isProblemStr) {
                    drawCircle(
                        color = GuitarTheme.pink.copy(alpha = 0.22f),
                        radius = r * 1.55f,
                        center = Offset(x, headerY)
                    )
                    drawCircle(
                        color = GuitarTheme.pink,
                        radius = r,
                        center = Offset(x, headerY),
                        style = Stroke(width = 2.0.dp.toPx())
                    )
                } else if (isVerifiedStr) {
                    drawCircle(
                        color = GuitarTheme.mint.copy(alpha = 0.22f),
                        radius = r * 1.3f,
                        center = Offset(x, headerY)
                    )
                    drawCircle(
                        color = GuitarTheme.mint,
                        radius = r,
                        center = Offset(x, headerY),
                        style = Stroke(width = 2.0.dp.toPx())
                    )
                } else {
                    drawCircle(
                        color = GuitarTheme.mint,
                        radius = r,
                        center = Offset(x, headerY),
                        style = Stroke(width = 1.8.dp.toPx())
                    )
                }
            } else {
                // Subtle top tick / warning dot above nut for verified or muted fretted strings
                if (isProblemStr) {
                    val warnR = max(2.8.dp.toPx(), w * 0.028f)
                    drawCircle(
                        color = GuitarTheme.pink.copy(alpha = 0.24f),
                        radius = warnR * 1.5f,
                        center = Offset(x, headerY)
                    )
                    drawCircle(
                        color = GuitarTheme.pink,
                        radius = warnR,
                        center = Offset(x, headerY)
                    )
                } else if (isVerifiedStr) {
                    val tickHalf = max(2.6.dp.toPx(), w * 0.026f)
                    val tickPath = Path().apply {
                        moveTo(x - tickHalf, headerY)
                        lineTo(x - tickHalf * 0.2f, headerY + tickHalf * 0.78f)
                        lineTo(x + tickHalf * 1.05f, headerY - tickHalf * 0.75f)
                    }
                    drawPath(
                        path = tickPath,
                        color = GuitarTheme.mint,
                        style = Stroke(
                            width = max(1.5.dp.toPx(), w * 0.015f),
                            cap = StrokeCap.Round,
                            join = StrokeJoin.Round
                        )
                    )
                }

                val rel = fret - baseFret + 1
                if (rel in 1..5) {
                    val y = topPad + (rel - 0.5f) * rowH
                    if (isProblemStr) {
                        drawCircle(
                            color = GuitarTheme.pink.copy(alpha = 0.26f),
                            radius = dotSize * 0.78f,
                            center = Offset(x, y)
                        )
                        drawCircle(
                            color = GuitarTheme.pink,
                            radius = dotSize * 0.64f,
                            center = Offset(x, y),
                            style = Stroke(width = max(1.8.dp.toPx(), dotSize * 0.12f))
                        )
                    }
                    val dotFill = if (useFingerColors) GuitarTheme.fingerColor(finger, accent) else accent
                    val dotFg = if (useFingerColors) GuitarTheme.fingerForeground(finger) else Color.White
                    drawCircle(
                        color = dotFill,
                        radius = dotSize * 0.5f,
                        center = Offset(x, y)
                    )
                    if (finger > 0 && size >= 84.dp) {
                        val fgLabel = textMeasurer.measure(
                            text = finger.toString(),
                            style = TextStyle(
                                fontSize = max(8.5f, (dotSize / density) * 0.54f).sp,
                                fontWeight = FontWeight.Bold,
                                color = dotFg
                            )
                        )
                        drawText(
                            textLayoutResult = fgLabel,
                            topLeft = Offset(x - fgLabel.size.width * 0.5f, y - fgLabel.size.height * 0.5f)
                        )
                    }
                }
            }
        }
    }
}

// ============================================================================
// Interactive 6-String Rosewood Fretboard Diagram (ScaleJam / Quiz / Theory)
// ============================================================================

data class FretHighlightUi(
    val string: Int,
    val fret: Int,
    val label: String? = null,
    val color: Color = GuitarTheme.primary,
    val textColor: Color = Color.White
)

@Composable
fun FretboardDiagramComposable(
    highlightedNotes: List<Pair<Int, Int>>,
    maxFret: Int = 5,
    modifier: Modifier = Modifier,
    problemString: Int? = null,
    heardWrongNote: Pair<Int, Int>? = null
) {
    FretboardDiagramComposable(
        frets = 0..maxFret.coerceAtLeast(3),
        highlights = highlightedNotes.map { (s, f) ->
            FretHighlightUi(string = s, fret = f, label = "?", color = GuitarTheme.primary)
        },
        rowHeight = 16.dp,
        problemString = problemString,
        heardWrongNote = heardWrongNote,
        modifier = modifier
    )
}

@Composable
fun FretboardDiagramComposable(
    frets: IntRange,
    highlights: List<FretHighlightUi>,
    modifier: Modifier = Modifier,
    tuning: List<Int> = STANDARD_TUNING_MIDI,
    rowHeight: Dp = 36.dp,
    problemString: Int? = null,
    heardWrongNote: Pair<Int, Int>? = null,
    onTap: ((string: Int, fret: Int) -> Unit)? = null
) {
    val effectiveFrets = remember(frets, heardWrongNote) {
        val wrongFret = heardWrongNote?.second
        if (wrongFret != null && wrongFret in 0..12) {
            min(frets.first, wrongFret)..max(frets.last, wrongFret)
        } else {
            frets
        }
    }
    val fretList = remember(effectiveFrets) { effectiveFrets.toList() }
    val inlayFrets = remember { setOf(3, 5, 7, 9, 12) }
    val boardHeight = rowHeight * 6
    val resolvedProblemString = problemString ?: heardWrongNote?.first

    Column(
        modifier = modifier.fillMaxWidth(),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        BoxWithConstraints(
            modifier = Modifier
                .fillMaxWidth()
                .height(boardHeight)
        ) {
            val labelW = 26.dp
            val totalW = maxWidth
            val cellW = (totalW - labelW) / max(1, fretList.size)

            Canvas(modifier = Modifier.fillMaxSize()) {
                val labelPx = labelW.toPx()
                val boardW = size.width - labelPx
                val boardH = size.height
                val cellPx = boardW / max(1, fretList.size).toFloat()
                val cr = CornerRadius(10.dp.toPx(), 10.dp.toPx())

                drawRoundRect(
                    brush = Brush.verticalGradient(
                        colors = listOf(GuitarTheme.rosewood, GuitarTheme.rosewoodDeep)
                    ),
                    topLeft = Offset(labelPx, 0f),
                    size = Size(boardW, boardH),
                    cornerRadius = cr
                )
                drawRoundRect(
                    color = GuitarTheme.mapleEdge,
                    topLeft = Offset(labelPx, 0f),
                    size = Size(boardW, boardH),
                    cornerRadius = cr,
                    style = Stroke(width = 1.8.dp.toPx())
                )

                val showNut = effectiveFrets.first == 0
                fretList.forEachIndexed { idx, fret ->
                    val x = labelPx + (idx + 1) * cellPx
                    if (fret == 0 && showNut) {
                        drawRect(
                            color = Color(0xFFFAF3E3),
                            topLeft = Offset(x - 3.dp.toPx(), 1.dp.toPx()),
                            size = Size(6.dp.toPx(), boardH - 2.dp.toPx())
                        )
                    } else {
                        drawLine(
                            color = Color(0xFFC9CED6).copy(alpha = 0.45f),
                            start = Offset(x, 1.dp.toPx()),
                            end = Offset(x, boardH - 1.dp.toPx()),
                            strokeWidth = 1.5.dp.toPx()
                        )
                    }

                    if (inlayFrets.contains(fret)) {
                        val dotX = labelPx + (idx + 0.5f) * cellPx
                        if (fret == 12) {
                            drawCircle(
                                color = Color.White.copy(alpha = 0.32f),
                                radius = 4.dp.toPx(),
                                center = Offset(dotX, boardH * 0.3f)
                            )
                            drawCircle(
                                color = Color.White.copy(alpha = 0.32f),
                                radius = 4.dp.toPx(),
                                center = Offset(dotX, boardH * 0.7f)
                            )
                        } else {
                            drawCircle(
                                color = Color.White.copy(alpha = 0.32f),
                                radius = 4.dp.toPx(),
                                center = Offset(dotX, boardH * 0.5f)
                            )
                        }
                    }
                }

                val widths = listOf(1.0f, 1.2f, 1.5f, 1.8f, 2.2f, 2.6f)
                val rowPx = boardH / 6f
                for (string in 1..6) {
                    val y = (string - 0.5f) * rowPx
                    val isProblemStr = resolvedProblemString == string
                    if (isProblemStr) {
                        drawLine(
                            color = GuitarTheme.pink.copy(alpha = 0.28f),
                            start = Offset(labelPx, y),
                            end = Offset(size.width, y),
                            strokeWidth = max(6.dp.toPx(), rowPx * 0.42f),
                            cap = StrokeCap.Round
                        )
                    }
                    val strColor = when {
                        isProblemStr -> GuitarTheme.pink
                        string >= 4 -> GuitarTheme.bronzeString.copy(alpha = 0.88f)
                        else -> GuitarTheme.silverString.copy(alpha = 0.84f)
                    }
                    drawLine(
                        color = strColor,
                        start = Offset(labelPx, y),
                        end = Offset(size.width, y),
                        strokeWidth = if (isProblemStr) max(2.4.dp.toPx(), widths[string - 1].dp.toPx() * 1.25f) else widths[string - 1].dp.toPx()
                    )
                }
            }

            // String labels + interactive cells & highlights
            Column(modifier = Modifier.fillMaxSize()) {
                for (string in 1..6) {
                    val rawLetter = midiNoteLetter(tuning.getOrElse(6 - string) { 40 })
                    val noteLabel = if (string == 1 && rawLetter == "E") "e" else rawLetter
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(rowHeight),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box(
                            modifier = Modifier
                                .width(labelW)
                                .fillMaxHeight(),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = noteLabel,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                fontFamily = FontFamily.Monospace,
                                color = GuitarTheme.ink
                            )
                        }

                        fretList.forEach { fret ->
                            val hit = highlights.firstOrNull { it.string == string && it.fret == fret }
                            val isWrongCell = heardWrongNote?.first == string && heardWrongNote.second == fret
                            val dotSize = min(rowHeight.value * 0.78f, cellW.value - 4f).coerceIn(14f, 32f).dp
                            Box(
                                modifier = Modifier
                                    .width(cellW)
                                    .fillMaxHeight()
                                    .then(
                                        if (onTap != null) {
                                            Modifier.clickable { onTap(string, fret) }
                                        } else {
                                            Modifier
                                        }
                                    ),
                                contentAlignment = Alignment.Center
                            ) {
                                if (isWrongCell && hit == null) {
                                    Box(
                                        modifier = Modifier
                                            .size((dotSize.value * 1.18f).dp)
                                            .background(GuitarTheme.pink.copy(alpha = 0.24f), CircleShape)
                                            .border(2.dp, GuitarTheme.pink, CircleShape),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size((dotSize.value * 0.82f).dp)
                                                .shadow(2.dp, CircleShape)
                                                .background(GuitarTheme.pink, CircleShape),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            Text(
                                                text = "×",
                                                fontSize = max(9f, dotSize.value * 0.44f).sp,
                                                fontWeight = FontWeight.ExtraBold,
                                                color = Color.White,
                                                maxLines = 1
                                            )
                                        }
                                    }
                                } else if (hit != null) {
                                    Box(
                                        modifier = Modifier
                                            .then(
                                                if (isWrongCell) {
                                                    Modifier
                                                        .size((dotSize.value * 1.22f).dp)
                                                        .background(GuitarTheme.pink.copy(alpha = 0.24f), CircleShape)
                                                        .border(2.dp, GuitarTheme.pink, CircleShape)
                                                } else {
                                                    Modifier
                                                }
                                            ),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(dotSize)
                                                .shadow(3.dp, CircleShape)
                                                .background(hit.color, CircleShape),
                                            contentAlignment = Alignment.Center
                                        ) {
                                            if (!hit.label.isNullOrEmpty()) {
                                                Text(
                                                    text = hit.label,
                                                    fontSize = max(9f, dotSize.value * 0.44f).sp,
                                                    fontWeight = FontWeight.Bold,
                                                    color = hit.textColor,
                                                    maxLines = 1
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // Fret number footer
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(start = 26.dp)
        ) {
            fretList.forEach { fret ->
                Text(
                    text = fret.toString(),
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = GuitarTheme.muted,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.weight(1f)
                )
            }
        }
    }
}

// ============================================================================
// Tab & Staff Score Preview (1:1 port of iOS GuitarScoreView.swift)
// ============================================================================

@Composable
fun TabAndStaffPreviewComposable(
    lesson: GuitarLesson,
    modifier: Modifier = Modifier,
    barIndex: Int = 0,
    showStaff: Boolean = false,
    highlightedTick: Int? = null,
    scrollThrough: Boolean = false,
    onSelectEvent: ((TabEvent) -> Unit)? = null
) {
    val height = if (showStaff) 136.dp else 166.dp
    val shape = RoundedCornerShape(14.dp)
    val frame = modifier.fillMaxWidth().height(height).clip(shape)
        .background(GuitarTheme.ivoryPaper).border(1.dp, GuitarTheme.border, shape)
    if (scrollThrough && !showStaff) {
        val state = rememberLazyListState()
        val density = LocalDensity.current
        val focusBar = ((highlightedTick?.div(lesson.ticksPerBar)) ?: barIndex)
            .coerceIn(0, lesson.barCount - 1)
        LaunchedEffect(lesson.id, focusBar, highlightedTick) {
            val offset = if (highlightedTick == null) 0 else {
                val width = scoreBarWidth(lesson, focusBar)
                val fraction = (highlightedTick - focusBar * lesson.ticksPerBar).toFloat() / lesson.ticksPerBar
                with(density) {
                    (42.dp + 18.dp + (width - 46.dp - 42.dp) * fraction).roundToPx() -
                        state.layoutInfo.viewportSize.width / 2
                }.coerceAtLeast(0)
            }
            state.scrollToItem(focusBar, offset)
        }
        LazyRow(modifier = frame, state = state) {
            items(count = lesson.barCount, key = { it }) { index ->
                TabAndStaffBarComposable(
                    lesson, index, showStaff, highlightedTick, onSelectEvent,
                    Modifier.width(scoreBarWidth(lesson, index)).fillMaxHeight()
                )
            }
        }
    } else {
        val scroll = rememberScrollState()
        val width = scoreBarWidth(lesson, barIndex)
        val density = LocalDensity.current
        LaunchedEffect(lesson.id, barIndex, highlightedTick) {
            if (highlightedTick != null && highlightedTick in lesson.ticksInBar(barIndex)) {
                val fraction = (highlightedTick - barIndex * lesson.ticksPerBar).toFloat() / lesson.ticksPerBar
                val target = with(density) { (width * fraction).roundToPx() }
                scroll.scrollTo((target - scroll.viewportSize / 2).coerceAtLeast(0))
            }
        }
        Box(frame.horizontalScroll(scroll)) {
            TabAndStaffBarComposable(
                lesson, barIndex, showStaff, highlightedTick, onSelectEvent,
                Modifier.width(width).fillMaxHeight()
            )
        }
    }
}

private fun scoreBarWidth(lesson: GuitarLesson, bar: Int): Dp {
    val events = lesson.eventsInBar(bar)
    val gap = events.zipWithNext { a, b -> b.startTick - a.startTick }
        .minOrNull()?.coerceAtLeast(1) ?: lesson.ticksPerBeat
    return max(300f, 92f + 44f * lesson.ticksPerBar / gap).coerceAtMost(2400f).dp
}

@Composable
private fun TabAndStaffBarComposable(
    lesson: GuitarLesson,
    barIndex: Int,
    showStaff: Boolean,
    highlightedTick: Int?,
    onSelectEvent: ((TabEvent) -> Unit)?,
    modifier: Modifier
) {
    val meterTop = lesson.meter.getOrElse(0) { 4 }.coerceAtLeast(1)
    val meterBottom = lesson.meter.getOrElse(1) { 4 }.coerceAtLeast(1)
    val ticksPerBar = (lesson.ticksPerBeat * meterTop * 4) / meterBottom
    val barStart = barIndex * ticksPerBar
    val barEvents = remember(lesson, barIndex) {
        lesson.eventsInBar(barIndex)
    }
    val textMeasurer = rememberTextMeasurer()
    Box(modifier = modifier) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val labelW = if (showStaff) 56.dp.toPx() else 42.dp.toPx()
            val cellPx = 36.dp.toPx()
            val lastX = max(labelW + cellPx, size.width - 10.dp.toPx())
            val noteStartX = labelW + cellPx * 0.5f
            val noteSpan = max(1f, (lastX - cellPx * 0.5f) - noteStartX)

            if (!showStaff) {
                val topY = 26.dp.toPx()
                val spacing = ((size.height - topY - 14.dp.toPx()) / 5f).coerceAtLeast(14.dp.toPx())
                val number = textMeasurer.measure(
                    text = "${barIndex + 1}",
                    style = TextStyle(fontSize = 9.sp, fontFamily = FontFamily.Monospace, color = GuitarTheme.muted)
                )
                drawText(number, topLeft = Offset(8.dp.toPx(), 2.dp.toPx()))

                for (s in 1..6) {
                    val y = topY + (s - 1) * spacing
                    drawLine(
                        color = GuitarTheme.ink.copy(alpha = 0.36f),
                        start = Offset(labelW - 8.dp.toPx(), y),
                        end = Offset(lastX, y),
                        strokeWidth = 1.dp.toPx()
                    )
                    val midi = lesson.tuningMidiByStringFromSixToOne.getOrElse(6 - s) { STANDARD_TUNING_MIDI[6 - s] }
                    val lbl = textMeasurer.measure(
                        text = midiNoteFullName(midi),
                        style = TextStyle(
                            fontSize = 10.sp,
                            fontFamily = FontFamily.Monospace,
                            fontWeight = FontWeight.SemiBold,
                            color = GuitarTheme.muted
                        )
                    )
                    drawText(lbl, topLeft = Offset(8.dp.toPx(), y - lbl.size.height * 0.5f))
                }

                for (beat in 0..meterTop) {
                    val x = when (beat) {
                        0 -> labelW
                        meterTop -> lastX
                        else -> noteStartX + noteSpan * (beat.toFloat() / meterTop.toFloat())
                    }
                    drawLine(
                        color = GuitarTheme.ink.copy(alpha = if (beat == 0 || beat == meterTop) 0.55f else 0.16f),
                        start = Offset(x, topY),
                        end = Offset(x, topY + 5 * spacing),
                        strokeWidth = 1.dp.toPx()
                    )
                }

                val previous = mutableMapOf<Int, Pair<TabEvent, GuitarNote>>()
                for (event in barEvents) {
                    for (note in event.notes) {
                        val technique = note.technique
                        val source = previous[note.string]
                        if (technique?.isLegato == true && source != null) {
                            val x1 = noteStartX + (source.first.startTick - barStart).toFloat() / ticksPerBar * noteSpan + 8.dp.toPx()
                            val x2 = noteStartX + (event.startTick - barStart).toFloat() / ticksPerBar * noteSpan - 8.dp.toPx()
                            val y = topY + (note.string - 1) * spacing
                            if (x2 > x1) {
                                if (technique == TabTechnique.SLIDE) {
                                    val direction = if (note.fret > source.second.fret) 1f else -1f
                                    drawLine(GuitarTheme.teal, Offset(x1, y + 4.dp.toPx() * direction),
                                        Offset(x2, y - 4.dp.toPx() * direction), strokeWidth = 1.2.dp.toPx())
                                } else {
                                    val path = Path().apply {
                                        moveTo(x1, y - 4.dp.toPx())
                                        quadraticTo((x1 + x2) / 2, y - 13.dp.toPx(), x2, y - 4.dp.toPx())
                                    }
                                    drawPath(path, GuitarTheme.teal, style = Stroke(width = 1.2.dp.toPx()))
                                }
                            }
                        }
                        previous[note.string] = event to note
                    }
                }
                barEvents.forEach { ev ->
                    val progress = ((ev.startTick - barStart).toFloat() / ticksPerBar.coerceAtLeast(1).toFloat())
                        .coerceIn(0f, 1f)
                    val x = noteStartX + progress * noteSpan
                    val isSelected = highlightedTick != null && ev.startTick == highlightedTick

                    if (!ev.chord.isNullOrEmpty()) {
                        val chordText = textMeasurer.measure(
                            text = ev.chord,
                            style = TextStyle(
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                color = GuitarTheme.teal
                            )
                        )
                        drawText(chordText, topLeft = Offset(x - chordText.size.width * 0.5f, 4.dp.toPx()))
                    }

                    ev.notes.forEach { note ->
                        val s = note.string.coerceIn(1, 6)
                        val y = topY + (s - 1) * spacing
                        val fretStr = if (note.isMuted) "x" else note.fret.toString()
                        val fretLayout = textMeasurer.measure(
                            text = fretStr,
                            style = TextStyle(
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Bold,
                                color = if (isSelected) GuitarTheme.mint else GuitarTheme.ink
                            )
                        )
                        drawRoundRect(
                            color = if (isSelected) GuitarTheme.mintSoft else GuitarTheme.ivoryPaper,
                            topLeft = Offset(
                                x - fretLayout.size.width * 0.5f - 3.dp.toPx(),
                                y - fretLayout.size.height * 0.5f
                            ),
                            size = Size(
                                fretLayout.size.width + 6.dp.toPx(),
                                fretLayout.size.height.toFloat()
                            ),
                            cornerRadius = CornerRadius(3.dp.toPx(), 3.dp.toPx())
                        )
                        drawText(
                            fretLayout,
                            topLeft = Offset(
                                x - fretLayout.size.width * 0.5f,
                                y - fretLayout.size.height * 0.5f
                            )
                        )
                        val markings = listOfNotNull(
                            note.technique?.takeUnless { note.isMuted }?.symbol,
                            note.pluck?.takeUnless { it == "x" }
                        )
                        markings.forEachIndexed { index, mark ->
                            val markLayout = textMeasurer.measure(
                                text = mark,
                                style = TextStyle(
                                    fontSize = 9.sp,
                                    fontFamily = FontFamily.Monospace,
                                    fontWeight = FontWeight.SemiBold,
                                    color = GuitarTheme.teal
                                )
                            )
                            val yOffset = if (markings.size == 1) 0f else (index - 0.5f) * 11.dp.toPx()
                            drawText(
                                markLayout,
                                topLeft = Offset(x + 10.dp.toPx(), y + yOffset - markLayout.size.height * 0.5f)
                            )
                        }
                    }
                }
            } else {
                val staffTop = 44.dp.toPx()
                val lineSpacing = 10.dp.toPx()
                for (line in 0 until 5) {
                    val y = staffTop + line * lineSpacing
                    drawLine(
                        color = GuitarTheme.ink.copy(alpha = 0.45f),
                        start = Offset(8.dp.toPx(), y),
                        end = Offset(lastX, y),
                        strokeWidth = 1.dp.toPx()
                    )
                }
                drawLine(
                    color = GuitarTheme.ink.copy(alpha = 0.72f),
                    start = Offset(lastX, staffTop),
                    end = Offset(lastX, staffTop + 4 * lineSpacing),
                    strokeWidth = 1.4.dp.toPx()
                )

                val clefText = textMeasurer.measure(
                    text = "𝄞",
                    style = TextStyle(fontSize = 36.sp, color = GuitarTheme.ink)
                )
                drawText(clefText, topLeft = Offset(10.dp.toPx(), staffTop - 8.dp.toPx()))

                val meterText = textMeasurer.measure(
                    text = "$meterTop\n$meterBottom",
                    style = TextStyle(
                        fontSize = 13.sp,
                        lineHeight = 14.sp,
                        fontFamily = FontFamily.Serif,
                        fontWeight = FontWeight.ExtraBold,
                        color = GuitarTheme.ink
                    )
                )
                drawText(meterText, topLeft = Offset(36.dp.toPx(), staffTop + 4.dp.toPx()))

                val bottomLineY = staffTop + 4 * lineSpacing
                barEvents.forEach { ev ->
                    val progress = ((ev.startTick - barStart).toFloat() / ticksPerBar.coerceAtLeast(1).toFloat())
                        .coerceIn(0f, 1f)
                    val x = noteStartX + progress * noteSpan
                    val isSelected = highlightedTick != null && ev.startTick == highlightedTick
                    val headColor = if (isSelected) GuitarTheme.primary else GuitarTheme.ink

                    val soundingMidis = ev.notes
                        .filterNot { it.isMuted }
                        .map { note ->
                            val s = note.string.coerceIn(1, 6)
                            val openMidi = lesson.tuningMidiByStringFromSixToOne.getOrElse(6 - s) {
                                STANDARD_TUNING_MIDI[6 - s]
                            }
                            openMidi + note.fret + 12 // Guitar treble notation is written 1 octave higher
                        }
                        .distinct()
                        .sorted()

                    if (soundingMidis.isNotEmpty()) {
                        val positions = soundingMidis.map { staffDiatonicPosition(it) }
                        val lowest = positions.first()
                        val highest = positions.last()
                        val beats = ev.durationTick.toFloat() / lesson.ticksPerBeat.coerceAtLeast(1).toFloat()
                        val stemUp = (lowest + highest) < 8

                        soundingMidis.zip(positions).forEach { (pitch, pos) ->
                            val y = bottomLineY - pos * (lineSpacing * 0.5f)
                            if (pos < -1) {
                                var ledgerPos = -2
                                while (ledgerPos >= pos) {
                                    val ly = bottomLineY - ledgerPos * (lineSpacing * 0.5f)
                                    drawLine(
                                        color = GuitarTheme.ink.copy(alpha = 0.85f),
                                        start = Offset(x - 8.dp.toPx(), ly),
                                        end = Offset(x + 8.dp.toPx(), ly),
                                        strokeWidth = 1.dp.toPx()
                                    )
                                    ledgerPos -= 2
                                }
                            } else if (pos > 9) {
                                var ledgerPos = 10
                                while (ledgerPos <= pos) {
                                    val ly = bottomLineY - ledgerPos * (lineSpacing * 0.5f)
                                    drawLine(
                                        color = GuitarTheme.ink.copy(alpha = 0.85f),
                                        start = Offset(x - 8.dp.toPx(), ly),
                                        end = Offset(x + 8.dp.toPx(), ly),
                                        strokeWidth = 1.dp.toPx()
                                    )
                                    ledgerPos += 2
                                }
                            }

                            val headSize = Size(10.dp.toPx(), 7.dp.toPx())
                            val headOffset = Offset(x - headSize.width * 0.5f, y - headSize.height * 0.5f)
                            if (beats >= 2f) {
                                drawOval(color = GuitarTheme.ivoryPaper, topLeft = headOffset, size = headSize)
                                drawOval(
                                    color = headColor,
                                    topLeft = headOffset,
                                    size = headSize,
                                    style = Stroke(width = 1.6.dp.toPx())
                                )
                            } else {
                                drawOval(color = headColor, topLeft = headOffset, size = headSize)
                            }
                            if (midiNoteLetter(pitch).contains("♯")) {
                                val sharpLayout = textMeasurer.measure(
                                    text = "♯",
                                    style = TextStyle(fontSize = 11.sp, color = headColor)
                                )
                                drawText(
                                    sharpLayout,
                                    topLeft = Offset(x - 13.dp.toPx(), y - sharpLayout.size.height * 0.5f)
                                )
                            }
                        }

                        if (beats < 4f) {
                            val xStem = x + if (stemUp) 4.5.dp.toPx() else -4.5.dp.toPx()
                            val startY = bottomLineY - (if (stemUp) lowest else highest) * (lineSpacing * 0.5f)
                            val endY = bottomLineY - (if (stemUp) highest else lowest) * (lineSpacing * 0.5f) +
                                if (stemUp) -24.dp.toPx() else 24.dp.toPx()
                            drawLine(
                                color = headColor,
                                start = Offset(xStem, startY),
                                end = Offset(xStem, endY),
                                strokeWidth = 1.4.dp.toPx()
                            )
                        }
                    }
                }
            }
        }
        // Each event has its own accessible touch target over the drawing.
        val labelWidth = if (showStaff) 56.dp else 42.dp
        val span = (scoreBarWidth(lesson, barIndex) - 10.dp - 36.dp - labelWidth).coerceAtLeast(1.dp)
        barEvents.forEach { event ->
            val progress = (event.startTick - barStart).toFloat() / ticksPerBar
            val center = labelWidth + 18.dp + span * progress
            val description = event.notes.joinToString(". ") { note ->
                val fret = if (note.isMuted) "nốt câm" else "phím ${note.fret}"
                val technique = note.technique?.let { ", ${it.label}" } ?: ""
                val pluck = note.pluck?.takeUnless { it == "x" }?.let { ", ngón gảy $it" } ?: ""
                "Dây ${note.string}, $fret$technique$pluck"
            }
            Box(
                Modifier.offset(x = center - 22.dp).width(44.dp).fillMaxHeight()
                    .semantics { contentDescription = description }
                    .then(if (onSelectEvent == null) Modifier else Modifier.clickable { onSelectEvent(event) })
            )
        }
    }
}

private fun staffDiatonicPosition(writtenMidi: Int): Int {
    val letters = intArrayOf(0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6)
    return (writtenMidi / 12 - 1) * 7 + letters[((writtenMidi % 12) + 12) % 12] - (4 * 7 + 2)
}

@Composable
fun SingleTabSnippetComposable(
    string: Int,
    fret: Int,
    modifier: Modifier = Modifier
) {
    SingleTabSnippetComposable(
        events = listOf(listOf(string to fret)),
        modifier = modifier
    )
}

@Composable
fun SingleTabSnippetComposable(
    events: List<List<Pair<Int, Int>>>,
    modifier: Modifier = Modifier,
    highlightColor: Color = GuitarTheme.mint
) {
    val textMeasurer = rememberTextMeasurer()
    Canvas(
        modifier = modifier
            .fillMaxWidth()
            .height(126.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(GuitarTheme.ivoryPaper)
            .border(1.2.dp, GuitarTheme.border, RoundedCornerShape(14.dp))
    ) {
        val padX = 36.dp.toPx()
        val topY = 18.dp.toPx()
        val spacing = (size.height - topY * 2f) / 5f
        val labels = listOf("e", "B", "G", "D", "A", "E")

        for (s in 1..6) {
            val y = topY + (s - 1) * spacing
            drawLine(
                color = GuitarTheme.ink.copy(alpha = 0.35f),
                start = Offset(padX, y),
                end = Offset(size.width - 14.dp.toPx(), y),
                strokeWidth = 1.dp.toPx()
            )
            val lbl = textMeasurer.measure(
                text = labels[s - 1],
                style = TextStyle(
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    fontFamily = FontFamily.Monospace,
                    color = GuitarTheme.muted
                )
            )
            drawText(lbl, topLeft = Offset(14.dp.toPx(), y - lbl.size.height * 0.5f))
        }

        val count = max(1, events.size)
        val usableW = size.width - padX - 24.dp.toPx()
        events.forEachIndexed { idx, group ->
            val x = padX + usableW * ((idx + 0.5f) / count.toFloat())
            group.forEach { (string, fret) ->
                val y = topY + (string.coerceIn(1, 6) - 1) * spacing
                val r = 11.dp.toPx()
                drawCircle(color = highlightColor, radius = r, center = Offset(x, y))
                val fl = textMeasurer.measure(
                    text = fret.toString(),
                    style = TextStyle(
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold,
                        color = Color.White
                    )
                )
                drawText(fl, topLeft = Offset(x - fl.size.width * 0.5f, y - fl.size.height * 0.5f))
            }
        }
    }
}

@Composable
fun SingleStaffNoteComposable(
    writtenMidi: Int,
    modifier: Modifier = Modifier
) {
    val textMeasurer = rememberTextMeasurer()
    Canvas(
        modifier = modifier
            .fillMaxWidth()
            .height(118.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(GuitarTheme.ivoryPaper)
            .border(1.2.dp, GuitarTheme.border, RoundedCornerShape(14.dp))
    ) {
        val staffTop = 36.dp.toPx()
        val spacing = 11.dp.toPx()
        for (i in 0 until 5) {
            val y = staffTop + i * spacing
            drawLine(
                color = GuitarTheme.ink.copy(alpha = 0.45f),
                start = Offset(16.dp.toPx(), y),
                end = Offset(size.width - 16.dp.toPx(), y),
                strokeWidth = 1.2.dp.toPx()
            )
        }
        val clef = textMeasurer.measure(
            text = "𝄞",
            style = TextStyle(fontSize = 38.sp, color = GuitarTheme.ink)
        )
        drawText(clef, topLeft = Offset(20.dp.toPx(), staffTop - 8.dp.toPx()))

        val bottomY = staffTop + 4 * spacing
        val pos = staffDiatonicPosition(writtenMidi)
        val cx = size.width * 0.54f
        val cy = bottomY - pos * (spacing * 0.5f)

        if (pos < -1) {
            var lp = -2
            while (lp >= pos) {
                val ly = bottomY - lp * (spacing * 0.5f)
                drawLine(
                    color = GuitarTheme.ink,
                    start = Offset(cx - 12.dp.toPx(), ly),
                    end = Offset(cx + 12.dp.toPx(), ly),
                    strokeWidth = 1.2.dp.toPx()
                )
                lp -= 2
            }
        } else if (pos > 9) {
            var lp = 10
            while (lp <= pos) {
                val ly = bottomY - lp * (spacing * 0.5f)
                drawLine(
                    color = GuitarTheme.ink,
                    start = Offset(cx - 12.dp.toPx(), ly),
                    end = Offset(cx + 12.dp.toPx(), ly),
                    strokeWidth = 1.2.dp.toPx()
                )
                lp += 2
            }
        }

        drawOval(
            color = GuitarTheme.primary,
            topLeft = Offset(cx - 7.dp.toPx(), cy - 5.dp.toPx()),
            size = Size(14.dp.toPx(), 10.dp.toPx())
        )
        val stemUp = pos < 4
        val stemX = cx + if (stemUp) 6.dp.toPx() else -6.dp.toPx()
        drawLine(
            color = GuitarTheme.primary,
            start = Offset(stemX, cy),
            end = Offset(stemX, cy + if (stemUp) -28.dp.toPx() else 28.dp.toPx()),
            strokeWidth = 2.dp.toPx()
        )
    }
}

@Composable
fun RhythmValuesRowComposable(
    values: List<String>,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier
            .fillMaxWidth()
            .background(GuitarTheme.ivoryPaper, RoundedCornerShape(14.dp))
            .border(1.2.dp, GuitarTheme.border, RoundedCornerShape(14.dp))
            .padding(horizontal = 14.dp, vertical = 12.dp),
        horizontalArrangement = Arrangement.SpaceEvenly,
        verticalAlignment = Alignment.CenterVertically
    ) {
        values.forEach { token ->
            val (glyph, sub) = when (token) {
                "whole" -> "𝅝" to "Tròn"
                "half" -> "𝅗𝅥" to "Trắng"
                "eighth", "eighthPair" -> "♫" to "Đơn"
                "sixteenth" -> "♬" to "Kép"
                else -> "♩" to "Đen"
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Text(
                    text = glyph,
                    fontSize = 26.sp,
                    fontWeight = FontWeight.Bold,
                    color = GuitarTheme.ink
                )
                Text(
                    text = sub,
                    style = MaterialTheme.typography.labelSmall,
                    color = GuitarTheme.muted
                )
            }
        }
    }
}
