package com.locnguyen.sakuraguitar.gl3d

import android.graphics.Paint
import android.graphics.Typeface
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import com.locnguyen.sakuraguitar.core.model.Hand3DPoseEngine
import com.locnguyen.sakuraguitar.core.progression.HitGrade
import com.locnguyen.sakuraguitar.core.progression.PlayNote
import com.locnguyen.sakuraguitar.core.progression.PlayTrack
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

private const val DEFAULT_HIT_X_FRACTION = 0.24f
private const val DEFAULT_BOARD_TOP_FRACTION = 0.36f
private const val DEFAULT_BOARD_BOTTOM_FRACTION = 0.83f
private const val DEFAULT_FAR_SCALE = 0.84f
private const val PARTICLE_LIFETIME_SEC = 0.60
private const val JUDGEMENT_LIFETIME_SEC = 0.72
private const val LANE_FLASH_DURATION_SEC = 0.28
private const val STRING_VIBRATION_DURATION_SEC = 0.32
private const val PAUSE_DETECTION_SEC = 0.14
private const val SKY_MOTE_COUNT = 24
private const val STRING_VIBRATION_STEPS = 28

private val FRETBOARD_TOP_WOOD = Color(0xFF34241D)
private val FRETBOARD_BOTTOM_WOOD = Color(0xFF241813)
private val FRETBOARD_LIP_TOP = Color(0xFF18100C)
private val FRETBOARD_LIP_BOTTOM = Color(0xFF100A07)
private val BAR_WIRE_SILVER = Color(0xFFC9CED6)
private val WOUND_BRONZE_STRING = Color(0xFFD9A55B)
private val TREBLE_STEEL_STRING = Color(0xFFE6E6E6)
private val BALL_MINT_SHADE = Color(0xFFEFFAF2)
private val CAPO_GOLD_TOP = Color(0xFFE6B44C)
private val CAPO_GOLD_DEEP = Color(0xFFB7791F)

private val HIGHWAY_LANE_COLORS: List<Color> = listOf(
    Color(0xFF66C242), // 0: Leaf Green
    Color(0xFF2294E6), // 1: Sky Blue
    Color(0xFFF59322), // 2: Tangerine
    Color(0xFF9B51E0), // 3: Berry Violet
    Color(0xFFF24E6E), // 4: Coral Rose
    Color(0xFFEAB308)  // 5: Sunbeam Gold
)

data class HighwayGroup(
    val index: Int,
    val beat: Double,
    val beats: Double,
    val strings: List<Int>,
    val frets: List<Int>,
    val noteIds: List<Int>,
    val label: String,
    val isChord: Boolean,
    val stroke: String?,
    val colorIndex: Int
)

object HighwayLayout {
    fun colorIndexForChordName(name: String): Int {
        var sum = 0
        for (ch in name) {
            sum += ch.code
        }
        return ((sum % 6) + 6) % 6
    }

    fun groups(from: PlayTrack): List<HighwayGroup> {
        val chordBuckets = LinkedHashMap<Int, MutableList<PlayNote>>()
        val rawGroups = ArrayList<Pair<Int?, List<PlayNote>>>()

        for (note in from.notes) {
            val cId = note.chordId
            if (cId != null) {
                chordBuckets.getOrPut(cId) { ArrayList() }.add(note)
            } else {
                rawGroups.add(null to listOf(note))
            }
        }
        for ((cId, bucket) in chordBuckets) {
            rawGroups.add(cId to bucket)
        }

        class PreparedEntry(
            val beat: Double,
            val chordOrder: Int,
            val firstString: Int,
            val firstId: Int,
            val chordId: Int?,
            val notes: List<PlayNote>
        )

        val prepared = ArrayList<PreparedEntry>(rawGroups.size)
        for ((cId, rawNotes) in rawGroups) {
            val sortedNotes = rawNotes.sortedWith(
                compareBy<PlayNote> { it.string }.thenBy { it.id }
            )
            val first = sortedNotes.firstOrNull() ?: continue
            prepared.add(
                PreparedEntry(
                    beat = first.beat,
                    chordOrder = cId ?: Int.MAX_VALUE,
                    firstString = first.string,
                    firstId = first.id,
                    chordId = cId,
                    notes = sortedNotes
                )
            )
        }

        prepared.sortWith(
            compareBy<PreparedEntry> { it.beat }
                .thenBy { it.chordOrder }
                .thenBy { it.firstString }
                .thenBy { it.firstId }
        )

        return prepared.mapIndexed { idx, item ->
            val notes = item.notes
            val first = notes[0]
            val chordGroup = item.chordId?.let { from.chords[it] }
            val chordName = chordGroup?.name.orEmpty()
            val isChord = chordName.isNotEmpty()
            val label = when {
                isChord -> chordName
                notes.size == 1 -> "${first.fret}"
                else -> ""
            }
            val colorIdx = if (isChord) {
                colorIndexForChordName(chordName)
            } else {
                (first.string - 1).coerceIn(0, 5)
            }
            HighwayGroup(
                index = idx,
                beat = first.beat,
                beats = notes.maxOfOrNull { it.beats } ?: first.beats,
                strings = notes.map { it.string },
                frets = notes.map { it.fret },
                noteIds = notes.map { it.id },
                label = label,
                isChord = isChord,
                stroke = notes.firstNotNullOfOrNull { it.stroke } ?: chordGroup?.stroke,
                colorIndex = colorIdx
            )
        }
    }
}

class HighwayProjection(
    val widthPx: Float,
    val heightPx: Float,
    val density: Float,
    val pxPerBeat: Float,
    val hitXFraction: Float = DEFAULT_HIT_X_FRACTION,
    val boardTop: Float = DEFAULT_BOARD_TOP_FRACTION,
    val boardBottom: Float = DEFAULT_BOARD_BOTTOM_FRACTION,
    val farScale: Float = DEFAULT_FAR_SCALE,
    val vanishX: Float = widthPx * 0.5f
) {
    val hitX: Float
        get() = widthPx * hitXFraction

    fun depthForString(string: Int): Float = (string - 1).toFloat() / 5.0f

    fun scaleForDepth(depth: Float): Float = farScale + (1.0f - farScale) * depth

    fun scaleForString(string: Int): Float = scaleForDepth(depthForString(string))

    fun laneYForDepth(depth: Float): Float {
        val top = heightPx * boardTop
        val span = heightPx * (boardBottom - boardTop)
        return top + span * (farScale * depth + (1.0f - farScale) * depth * depth)
    }

    fun laneYForString(string: Int): Float = laneYForDepth(depthForString(string))

    fun point(beat: Double, currentBeat: Double, depth: Float): Offset {
        val worldX = hitX + ((beat - currentBeat) * pxPerBeat.toDouble()).toFloat()
        val s = scaleForDepth(depth)
        val x = vanishX + (worldX - vanishX) * s
        val y = laneYForDepth(depth)
        return Offset(x, y)
    }

    fun point(beat: Double, currentBeat: Double, string: Int): Offset =
        point(beat, currentBeat, depthForString(string))
}

object BounceBall {
    data class Phase(val from: Int, val to: Int, val t: Double)

    fun phase(currentBeat: Double, beats: DoubleArray): Phase {
        if (beats.isEmpty()) return Phase(-1, -1, 0.0)
        val last = beats.lastIndex
        if (currentBeat < beats[0]) {
            val t = if (beats[0] > 0.0 && currentBeat > 0.0) {
                (currentBeat / beats[0]).coerceIn(0.0, 1.0)
            } else {
                0.0
            }
            return Phase(-1, 0, t)
        }
        if (currentBeat >= beats[last]) {
            return Phase(last, last, 1.0)
        }
        for (i in 0 until last) {
            if (currentBeat >= beats[i] && currentBeat < beats[i + 1]) {
                val span = beats[i + 1] - beats[i]
                val t = if (span > 0.0) (currentBeat - beats[i]) / span else 0.0
                return Phase(i, i + 1, t)
            }
        }
        return Phase(last, last, 1.0)
    }

    fun arcHeight(gapBeats: Double, pxPerBeat: Float, density: Float): Float {
        val minArc = 28f * density
        val maxArc = 118f * density
        return (gapBeats.toFloat() * pxPerBeat * 0.35f).coerceIn(minArc, maxArc)
    }

    fun height(t: Double, arcPx: Float): Float {
        val clamped = t.coerceIn(0.0, 1.0)
        return (4.0 * clamped * (1.0 - clamped)).toFloat() * arcPx
    }
}

private data class HighwayParticle(
    val string: Int,
    val velocityDpX: Float,
    val velocityDpY: Float,
    val color: Color,
    val createdAtSec: Double
)

private data class HighwayJudgement(
    val text: String,
    val color: Color,
    val string: Int,
    val createdAtSec: Double
)

private class BoardSlab(
    val farLeft: Float,
    val farRight: Float,
    val nearLeft: Float,
    val nearRight: Float,
    val topY: Float,
    val bottomY: Float,
    val topPath: Path
)

private class HighwayTextPaints {
    val barPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = Typeface.create("sans-serif-medium", Typeface.BOLD)
        textAlign = Paint.Align.LEFT
    }
    val blockLabelPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = Typeface.create("sans-serif", Typeface.BOLD)
        textAlign = Paint.Align.CENTER
    }
    val subCapoPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = Typeface.create("sans-serif", Typeface.BOLD)
        textAlign = Paint.Align.CENTER
    }
    val judgementPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = Typeface.create("sans-serif", Typeface.BOLD)
        textAlign = Paint.Align.CENTER
    }
    val capoBadgePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        typeface = Typeface.create("sans-serif", Typeface.BOLD)
        textAlign = Paint.Align.LEFT
    }
}

@Composable
fun Highway3DCanvas(
    track: PlayTrack,
    currentBeat: Double,
    results: Map<Int, HitGrade>,
    combo: Int,
    capoFret: Int = 0,
    modifier: Modifier = Modifier
) {
    val groups = remember(track) { HighwayLayout.groups(track) }
    val groupBeats = remember(groups) { DoubleArray(groups.size) { groups[it].beat } }
    val noteById = remember(track) { track.notes.associateBy { it.id } }
    val minGap = remember(track) {
        val distinctBeats = track.notes.map { it.beat }.distinct().sorted()
        val smallest = distinctBeats.zipWithNext { a, b -> b - a }.minOrNull() ?: 1.0
        max(0.25, smallest)
    }

    val textPaints = remember { HighwayTextPaints() }
    var nowSec by remember { mutableDoubleStateOf(0.0) }
    var lastObservedBeat by remember { mutableDoubleStateOf(currentBeat) }
    var lastBeatMoveSec by remember { mutableDoubleStateOf(0.0) }

    val seenResults = remember(track) { HashMap<Int, HitGrade>() }
    val particles = remember(track) { mutableStateListOf<HighwayParticle>() }
    val judgements = remember(track) { mutableStateListOf<HighwayJudgement>() }
    val laneFlashes = remember(track) { mutableStateMapOf<Int, Double>() }
    val stringVibrations = remember(track) { mutableStateMapOf<Int, Double>() }

    // Continuous 60 FPS stage animation loop
    LaunchedEffect(Unit) {
        var baseNanos = 0L
        while (true) {
            withFrameNanos { nanos ->
                if (baseNanos == 0L) baseNanos = nanos
                nowSec = (nanos - baseNanos) * 1e-9
            }
        }
    }

    // Track whether playback is paused or waiting on a note
    LaunchedEffect(currentBeat) {
        if (abs(currentBeat - lastObservedBeat) > 1e-4) {
            lastObservedBeat = currentBeat
            lastBeatMoveSec = nowSec
        }
    }

    // Spawn hit sparkles, string standing-wave vibrations, miss flashes, and Vietnamese judgements
    LaunchedEffect(results, track) {
        if (results.isEmpty()) {
            seenResults.clear()
            particles.clear()
            judgements.clear()
            laneFlashes.clear()
            stringVibrations.clear()
            return@LaunchedEffect
        }

        val timestamp = nowSec
        val newlyGraded = ArrayList<Pair<PlayNote, HitGrade>>()
        for ((noteId, grade) in results) {
            if (seenResults[noteId] != grade) {
                seenResults[noteId] = grade
                noteById[noteId]?.let { note -> newlyGraded.add(note to grade) }
            }
        }
        if (newlyGraded.isEmpty()) return@LaunchedEffect

        // Prune expired effects to keep lists compact
        particles.removeAll { timestamp - it.createdAtSec >= PARTICLE_LIFETIME_SEC }
        judgements.removeAll { timestamp - it.createdAtSec >= JUDGEMENT_LIFETIME_SEC }

        val emittedChordJudgements = HashSet<Int>()
        for ((idx, pair) in newlyGraded.withIndex()) {
            val (note, grade) = pair
            val str = note.string.coerceIn(1, 6)
            when (grade) {
                HitGrade.PERFECT, HitGrade.GOOD -> {
                    stringVibrations[str] = timestamp
                    val sparkleColor = if (grade == HitGrade.PERFECT) {
                        GuitarTheme.starGold
                    } else {
                        GuitarTheme.primary
                    }
                    for (k in 0 until 4) {
                        val angle = (-PI * 0.82 + (PI * 0.64) * ((k + (idx % 2) * 0.5) / 3.5))
                        val speed = 68f + (k * 22f)
                        particles.add(
                            HighwayParticle(
                                string = str,
                                velocityDpX = (cos(angle) * speed).toFloat(),
                                velocityDpY = (sin(angle) * speed - 42f).toFloat(),
                                color = if (k % 2 == 0) sparkleColor else Color.White,
                                createdAtSec = timestamp
                            )
                        )
                    }
                }
                HitGrade.MISS -> {
                    laneFlashes[str] = timestamp
                }
            }

            val groupKey = note.chordId ?: (-10_000 - note.id)
            if (emittedChordJudgements.add(groupKey)) {
                val (label, pillTint) = when (grade) {
                    HitGrade.PERFECT -> "Tuyệt!" to GuitarTheme.mint
                    HitGrade.GOOD -> "Tốt!" to GuitarTheme.oceanBlue
                    HitGrade.MISS -> "Trượt" to GuitarTheme.coralRose
                }
                judgements.add(
                    HighwayJudgement(
                        text = label,
                        color = pillTint,
                        string = str,
                        createdAtSec = timestamp
                    )
                )
            }
        }
    }

    val nextPendingGroupIndex = remember(groups, results) {
        groups.firstOrNull { g ->
            val firstId = g.noteIds.firstOrNull()
            firstId != null && results[firstId] == null
        }?.index
    }
    val isPausedOrWaiting = (nowSec - lastBeatMoveSec) > PAUSE_DETECTION_SEC

    Canvas(modifier = modifier) {
        if (size.width <= 24f || size.height <= 40f) return@Canvas
        val d = density
        val pxPerBeat = min(
            size.width / 1.4f,
            max(
                86f * d,
                max(size.width / 4.4f, (30f * d) / max(0.25f, minGap.toFloat()))
            )
        )
        val proj = HighwayProjection(
            widthPx = size.width,
            heightPx = size.height,
            density = d,
            pxPerBeat = pxPerBeat
        )
        val visibleBeats = ((size.width - proj.hitX) / (proj.farScale * pxPerBeat)).toDouble() + 1.5

        drawSunnyMeadowSky(proj = proj, nowSec = nowSec)
        val slab = drawRosewoodFretboardSlab(proj = proj, combo = combo, nowSec = nowSec)
        drawBeatAndBarLines(
            proj = proj,
            beatsPerBar = track.beatsPerBar,
            currentBeat = currentBeat,
            visibleBeats = visibleBeats,
            slab = slab,
            paints = textPaints
        )
        drawStringsAndVibrations(
            proj = proj,
            slab = slab,
            nowSec = nowSec,
            laneFlashes = laneFlashes,
            stringVibrations = stringVibrations
        )
        drawGlowingHitLine(proj = proj, currentBeat = currentBeat, capoFret = capoFret, paints = textPaints)
        drawHighwayBlocks(
            groups = groups,
            results = results,
            nextPendingGroupIndex = nextPendingGroupIndex,
            minGap = minGap,
            currentBeat = currentBeat,
            visibleBeats = visibleBeats,
            capoFret = capoFret,
            proj = proj,
            paints = textPaints
        )
        drawFutureArcsAndBouncingBall(
            groups = groups,
            groupBeats = groupBeats,
            nextPendingGroupIndex = nextPendingGroupIndex,
            currentBeat = currentBeat,
            isPausedOrWaiting = isPausedOrWaiting,
            nowSec = nowSec,
            proj = proj
        )
        drawMinimap(
            groups = groups,
            results = results,
            currentBeat = currentBeat,
            totalBeats = track.totalBeats
        )
        drawParticlesAndJudgements(
            particles = particles,
            judgements = judgements,
            currentBeat = currentBeat,
            nowSec = nowSec,
            proj = proj,
            paints = textPaints
        )
    }
}

private fun DrawScope.drawSunnyMeadowSky(proj: HighwayProjection, nowSec: Double) {
    drawRect(
        brush = Brush.verticalGradient(
            colors = listOf(
                GuitarTheme.meadowTop,
                GuitarTheme.meadowMid,
                GuitarTheme.meadowBottom
            ),
            startY = 0f,
            endY = size.height
        ),
        size = size
    )

    val d = density
    val horizonY = size.height * proj.boardTop
    val glowHalf = 36f * d
    drawRect(
        brush = Brush.verticalGradient(
            colors = listOf(
                Color.Transparent,
                Color.White.copy(alpha = 0.28f),
                Color.Transparent
            ),
            startY = horizonY - glowHalf,
            endY = horizonY + glowHalf
        ),
        topLeft = Offset(0f, horizonY - glowHalf),
        size = Size(size.width, glowHalf * 2f)
    )

    for (i in 0 until SKY_MOTE_COUNT) {
        val fx = ((i * 73 + 19) % 100).toFloat() / 100.0f
        val fy = ((i * 41 + 7) % 100).toFloat() / 100.0f
        val speed = 0.006f + (i % 4) * 0.003f
        var shiftedX = (fx - (nowSec.toFloat() * speed)) % 1.0f
        if (shiftedX < 0f) shiftedX += 1.0f
        val x = shiftedX * size.width
        val y = 12f * d + fy * max(20f * d, horizonY - 24f * d)
        val radius = (if (i % 4 == 0) 2.6f else 1.6f) * d
        val twinkle = (0.35 + 0.45 * abs(sin(nowSec * (0.9 + (i % 3) * 0.4) + i.toDouble()))).toFloat()
        drawCircle(
            color = Color.White.copy(alpha = (twinkle * 0.72f).coerceIn(0f, 1f)),
            radius = radius,
            center = Offset(x, y)
        )
    }
}

private fun DrawScope.drawRosewoodFretboardSlab(
    proj: HighwayProjection,
    combo: Int,
    nowSec: Double
): BoardSlab {
    val d = density
    val nearLeft = size.width * 0.02f
    val nearRight = size.width * 0.98f
    val farLeft = proj.vanishX + (nearLeft - proj.vanishX) * proj.farScale
    val farRight = proj.vanishX + (nearRight - proj.vanishX) * proj.farScale

    val topY = proj.laneYForDepth(0f) - 10f * d * proj.farScale
    val bottomY = proj.laneYForDepth(1f) + 10f * d

    val topPath = Path().apply {
        moveTo(farLeft, topY)
        lineTo(farRight, topY)
        lineTo(nearRight, bottomY)
        lineTo(nearLeft, bottomY)
        close()
    }

    drawPath(
        path = topPath,
        brush = Brush.verticalGradient(
            colors = listOf(FRETBOARD_TOP_WOOD, FRETBOARD_BOTTOM_WOOD),
            startY = topY,
            endY = bottomY
        )
    )

    // Subtle warm rosewood wood-grain lines
    for (idx in 1..4) {
        val t = idx.toFloat() / 5.0f
        val y = topY + (bottomY - topY) * t
        val lx = farLeft + (nearLeft - farLeft) * t
        val rx = farRight + (nearRight - farRight) * t
        drawLine(
            color = Color.Black.copy(alpha = 0.18f),
            start = Offset(lx, y),
            end = Offset(rx, y),
            strokeWidth = 1f * d
        )
    }

    // Solid dark-wood 3D front lip
    val frontEdgeH = 12f * d
    drawRect(
        brush = Brush.verticalGradient(
            colors = listOf(FRETBOARD_LIP_TOP, FRETBOARD_LIP_BOTTOM),
            startY = bottomY,
            endY = bottomY + frontEdgeH
        ),
        topLeft = Offset(nearLeft, bottomY),
        size = Size(nearRight - nearLeft, frontEdgeH)
    )

    // Warm maple top & bottom edge binding
    drawLine(
        color = GuitarTheme.mapleEdge.copy(alpha = 0.92f),
        start = Offset(farLeft, topY),
        end = Offset(farRight, topY),
        strokeWidth = 2.4f * d
    )
    drawLine(
        color = GuitarTheme.mapleEdge.copy(alpha = 0.95f),
        start = Offset(nearLeft, bottomY),
        end = Offset(nearRight, bottomY),
        strokeWidth = 2.8f * d
    )

    // Combo >= 10 golden/fiery fever rails
    if (combo >= 10) {
        val feverColor = if (combo >= 20) GuitarTheme.tangerine else GuitarTheme.starGold
        val pulse = (0.62 + 0.36 * abs(sin(nowSec * 5.2))).toFloat()
        val rails = Path().apply {
            moveTo(farLeft, topY); lineTo(nearLeft, bottomY)
            moveTo(farRight, topY); lineTo(nearRight, bottomY)
            moveTo(farLeft, topY); lineTo(farRight, topY)
        }
        drawPath(
            path = rails,
            color = feverColor.copy(alpha = (0.22f * pulse).coerceIn(0f, 1f)),
            style = Stroke(width = 10f * d, cap = StrokeCap.Round)
        )
        drawPath(
            path = rails,
            color = feverColor.copy(alpha = (0.55f * pulse).coerceIn(0f, 1f)),
            style = Stroke(width = 4.5f * d, cap = StrokeCap.Round)
        )
        drawPath(
            path = rails,
            color = feverColor.copy(alpha = (0.95f * pulse).coerceIn(0f, 1f)),
            style = Stroke(width = 2.0f * d, cap = StrokeCap.Round)
        )
    }

    return BoardSlab(
        farLeft = farLeft,
        farRight = farRight,
        nearLeft = nearLeft,
        nearRight = nearRight,
        topY = topY,
        bottomY = bottomY,
        topPath = topPath
    )
}

private fun DrawScope.drawBeatAndBarLines(
    proj: HighwayProjection,
    beatsPerBar: Double,
    currentBeat: Double,
    visibleBeats: Double,
    slab: BoardSlab,
    paints: HighwayTextPaints
) {
    val d = density
    val firstBeat = max(0, floor(currentBeat - 1.5).toInt())
    val lastBeat = max(firstBeat, ceil(currentBeat + visibleBeats).toInt())
    val bpb = max(1, beatsPerBar.roundToInt())

    paints.barPaint.textSize = 11f * d
    paints.barPaint.color = GuitarTheme.ink.copy(alpha = 0.68f).toArgb()

    for (beatIdx in firstBeat..lastBeat) {
        val pFar = proj.point(beat = beatIdx.toDouble(), currentBeat = currentBeat, depth = 0f)
        val pNear = proj.point(beat = beatIdx.toDouble(), currentBeat = currentBeat, depth = 1f)
        if (pNear.x < slab.nearLeft - 4f * d || pNear.x > slab.nearRight + 4f * d) continue

        val isBar = beatIdx % bpb == 0
        if (isBar) {
            drawLine(
                color = Color.White.copy(alpha = 0.32f),
                start = Offset(pFar.x, 18f * d),
                end = Offset(pFar.x, max(18f * d, slab.topY - 2f * d)),
                strokeWidth = 1.2f * d
            )
        }

        drawLine(
            color = if (isBar) BAR_WIRE_SILVER.copy(alpha = 0.52f) else Color.White.copy(alpha = 0.12f),
            start = Offset(pFar.x, slab.topY),
            end = Offset(pNear.x, slab.bottomY),
            strokeWidth = (if (isBar) 1.8f else 1.0f) * d
        )

        if (isBar) {
            val barNumber = beatIdx / bpb + 1
            val labelY = max(16f * d, slab.topY - 8f * d)
            drawContext.canvas.nativeCanvas.drawText(
                "Ô nhịp $barNumber",
                pFar.x + 6f * d,
                labelY,
                paints.barPaint
            )
        }
    }
}

private fun DrawScope.drawStringsAndVibrations(
    proj: HighwayProjection,
    slab: BoardSlab,
    nowSec: Double,
    laneFlashes: Map<Int, Double>,
    stringVibrations: Map<Int, Double>
) {
    val d = density
    for (string in 1..6) {
        val depth = proj.depthForString(string)
        val y = proj.laneYForDepth(depth)
        val s = proj.scaleForDepth(depth)
        val leftX = proj.vanishX + (slab.nearLeft - proj.vanishX) * s
        val rightX = proj.vanishX + (slab.nearRight - proj.vanishX) * s

        val flashAt = laneFlashes[string]
        if (flashAt != null && nowSec - flashAt in 0.0..LANE_FLASH_DURATION_SEC) {
            val alpha = (0.34 * (1.0 - (nowSec - flashAt) / LANE_FLASH_DURATION_SEC)).toFloat()
            val bandH = 14f * d * s
            drawRect(
                color = GuitarTheme.coralRose.copy(alpha = alpha.coerceIn(0f, 1f)),
                topLeft = Offset(leftX, y - bandH * 0.5f),
                size = Size(rightX - leftX, bandH)
            )
        }

        val isWound = string >= 4
        val stringColor = if (isWound) {
            WOUND_BRONZE_STRING.copy(alpha = 0.86f)
        } else {
            TREBLE_STEEL_STRING.copy(alpha = 0.84f)
        }
        val thickness = (1.1f + (string - 1) * 0.42f) * d

        val hitAt = stringVibrations[string]
        if (hitAt != null && nowSec - hitAt in 0.0..STRING_VIBRATION_DURATION_SEC) {
            val dt = nowSec - hitAt
            val progress = dt / STRING_VIBRATION_DURATION_SEC
            val decay = ((1.0 - progress) * (1.0 - progress)).toFloat()
            val amp = 5.4f * d * decay * s
            val oscillation = sin(dt * 92.0 + string * 0.7).toFloat()

            val vibPath = Path()
            for (step in 0..STRING_VIBRATION_STEPS) {
                val u = step.toFloat() / STRING_VIBRATION_STEPS.toFloat()
                val x = leftX + (rightX - leftX) * u
                val standing = (sin(u * PI) * 0.82 + sin(u * PI * 2.0) * 0.30).toFloat()
                val dy = oscillation * amp * standing
                if (step == 0) {
                    vibPath.moveTo(x, y + dy)
                } else {
                    vibPath.lineTo(x, y + dy)
                }
            }
            drawPath(
                path = vibPath,
                color = GuitarTheme.primary.copy(alpha = (0.45f * decay).coerceIn(0f, 1f)),
                style = Stroke(width = thickness + 3.2f * d, cap = StrokeCap.Round)
            )
            drawPath(
                path = vibPath,
                color = Color.White.copy(alpha = (0.95f * decay).coerceIn(0f, 1f)),
                style = Stroke(width = thickness + 0.6f * d, cap = StrokeCap.Round)
            )
        } else {
            drawLine(
                color = stringColor,
                start = Offset(leftX, y),
                end = Offset(rightX, y),
                strokeWidth = thickness
            )
        }
    }
}

private fun DrawScope.drawGlowingHitLine(
    proj: HighwayProjection,
    currentBeat: Double,
    capoFret: Int,
    paints: HighwayTextPaints
) {
    val d = density
    val pTop = proj.point(beat = currentBeat, currentBeat = currentBeat, depth = -0.05f)
    val pBottom = proj.point(beat = currentBeat, currentBeat = currentBeat, depth = 1.05f)

    // If virtual Capo is clamped (1..7), render a brushed-gold 3D Capo bar just left of the hit-line
    if (capoFret > 0) {
        val capoTop = Offset(pTop.x - 16f * d * proj.farScale, pTop.y + 2f * d)
        val capoBot = Offset(pBottom.x - 16f * d, pBottom.y - 2f * d)
        drawLine(
            color = CAPO_GOLD_DEEP.copy(alpha = 0.55f),
            start = capoTop,
            end = capoBot,
            strokeWidth = 9f * d,
            cap = StrokeCap.Round
        )
        drawLine(
            color = CAPO_GOLD_TOP,
            start = capoTop,
            end = capoBot,
            strokeWidth = 5f * d,
            cap = StrokeCap.Round
        )
        paints.capoBadgePaint.textSize = 10f * d
        paints.capoBadgePaint.color = GuitarTheme.brownAmber.toArgb()
        val pillW = 54f * d
        val pillH = 18f * d
        val pillX = max(8f * d, capoTop.x - pillW * 0.5f)
        val pillY = max(8f * d, capoTop.y - pillH - 6f * d)
        drawRoundRect(
            color = GuitarTheme.starGold.copy(alpha = 0.88f),
            topLeft = Offset(pillX, pillY),
            size = Size(pillW, pillH),
            cornerRadius = CornerRadius(pillH * 0.5f, pillH * 0.5f)
        )
        drawContext.canvas.nativeCanvas.drawText(
            "Capo $capoFret",
            pillX + 8f * d,
            pillY + pillH * 0.72f,
            paints.capoBadgePaint
        )
    }

    drawLine(
        color = GuitarTheme.primary.copy(alpha = 0.24f),
        start = pTop,
        end = pBottom,
        strokeWidth = 12f * d,
        cap = StrokeCap.Round
    )
    drawLine(
        color = GuitarTheme.primary.copy(alpha = 0.55f),
        start = pTop,
        end = pBottom,
        strokeWidth = 5.5f * d,
        cap = StrokeCap.Round
    )
    drawLine(
        color = Color.White.copy(alpha = 0.95f),
        start = pTop,
        end = pBottom,
        strokeWidth = 2.6f * d,
        cap = StrokeCap.Round
    )

    for (string in 1..6) {
        val p = proj.point(beat = currentBeat, currentBeat = currentBeat, string = string)
        val r = 3.4f * d * proj.scaleForString(string)
        drawCircle(
            color = GuitarTheme.primary,
            radius = r,
            center = p
        )
    }
}

private fun DrawScope.drawHighwayBlocks(
    groups: List<HighwayGroup>,
    results: Map<Int, HitGrade>,
    nextPendingGroupIndex: Int?,
    minGap: Double,
    currentBeat: Double,
    visibleBeats: Double,
    capoFret: Int,
    proj: HighwayProjection,
    paints: HighwayTextPaints
) {
    val d = density
    for (group in groups) {
        if (group.beat + group.beats < currentBeat - 1.5 || group.beat > currentBeat + visibleBeats) {
            continue
        }
        val minS = group.strings.minOrNull() ?: continue
        val maxS = group.strings.maxOrNull() ?: continue

        val firstNoteId = group.noteIds.firstOrNull()
        val grade = firstNoteId?.let { results[it] }
        val isNextPending = group.index == nextPendingGroupIndex
        val baseColor = HIGHWAY_LANE_COLORS[group.colorIndex % HIGHWAY_LANE_COLORS.size]

        val fillColor: Color
        val alpha: Float
        when (grade) {
            HitGrade.PERFECT, HitGrade.GOOD -> {
                fillColor = GuitarTheme.mint
                val past = max(0.0, currentBeat - group.beat).toFloat()
                alpha = max(0.18f, 1.0f - past * 0.85f)
            }
            HitGrade.MISS -> {
                fillColor = Color.Gray
                alpha = 0.40f
            }
            null -> {
                fillColor = baseColor
                alpha = 1.0f
            }
        }

        if (group.isChord) {
            drawChordBlock(
                proj = proj,
                group = group,
                minS = minS,
                maxS = maxS,
                minGap = minGap,
                currentBeat = currentBeat,
                capoFret = capoFret,
                fillColor = fillColor,
                alpha = alpha,
                isNextPending = isNextPending,
                paints = paints
            )
        } else if (group.noteIds.size == 1) {
            drawSingleNoteBlock(
                proj = proj,
                beat = group.beat,
                beats = group.beats,
                string = minS,
                label = group.label,
                minGap = minGap,
                currentBeat = currentBeat,
                fillColor = fillColor,
                alpha = alpha,
                isNextPending = isNextPending,
                paints = paints
            )
        } else {
            // Multi-note fingerstyle pinch: connector line + individual numbered 3D fret gems
            val pStart = proj.point(beat = group.beat, currentBeat = currentBeat, string = minS)
            val pEnd = proj.point(beat = group.beat, currentBeat = currentBeat, string = maxS)
            val liftStart = 13f * d * proj.scaleForString(minS)
            val liftEnd = 13f * d * proj.scaleForString(maxS)
            val connColor = if (isNextPending) GuitarTheme.mint else Color.White
            drawLine(
                color = connColor.copy(alpha = (0.55f * alpha).coerceIn(0f, 1f)),
                start = Offset(pStart.x, pStart.y - liftStart),
                end = Offset(pEnd.x, pEnd.y - liftEnd),
                strokeWidth = 2.5f * d
            )
            for (i in group.strings.indices) {
                drawSingleNoteBlock(
                    proj = proj,
                    beat = group.beat,
                    beats = group.beats,
                    string = group.strings[i],
                    label = "${group.frets[i]}",
                    minGap = minGap,
                    currentBeat = currentBeat,
                    fillColor = fillColor,
                    alpha = alpha,
                    isNextPending = isNextPending,
                    paints = paints
                )
            }
        }
    }
}

private fun DrawScope.drawSingleNoteBlock(
    proj: HighwayProjection,
    beat: Double,
    beats: Double,
    string: Int,
    label: String,
    minGap: Double,
    currentBeat: Double,
    fillColor: Color,
    alpha: Float,
    isNextPending: Boolean,
    paints: HighwayTextPaints
) {
    val d = density
    val dCenter = proj.depthForString(string)
    val dTop = max(-0.07f, dCenter - 0.072f)
    val dBot = min(1.07f, dCenter + 0.072f)
    val slotPx = proj.pxPerBeat * max(0.25f, minGap.toFloat())
    val halfW = (slotPx * 0.36f).coerceIn(12f * d, 18f * d)

    if (beats > 1.0) {
        val tailBeats = min(beats - 0.15, 2.2)
        val pHead = proj.point(beat = beat, currentBeat = currentBeat, depth = dCenter)
        val pTail = proj.point(beat = beat + tailBeats, currentBeat = currentBeat, depth = dCenter)
        val sCenter = proj.scaleForDepth(dCenter)
        val lift = 7f * d * sCenter
        val ribbonH = 9f * d * sCenter
        val tailPath = Path().apply {
            moveTo(pHead.x, pHead.y - lift - ribbonH * 0.5f)
            lineTo(pTail.x, pTail.y - lift - ribbonH * 0.5f)
            lineTo(pTail.x, pTail.y - lift + ribbonH * 0.5f)
            lineTo(pHead.x, pHead.y - lift + ribbonH * 0.5f)
            close()
        }
        drawPath(
            path = tailPath,
            color = fillColor.copy(alpha = (0.32f * alpha).coerceIn(0f, 1f))
        )
    }

    drawExtruded3DSlab(
        proj = proj,
        beat = beat,
        currentBeat = currentBeat,
        dTop = dTop,
        dBot = dBot,
        halfWidthPx = halfW,
        liftHeightPx = 13f * d,
        fillColor = fillColor,
        alpha = alpha,
        isNextPending = isNextPending
    )

    val center = proj.point(beat = beat, currentBeat = currentBeat, depth = dCenter)
    val s = proj.scaleForDepth(dCenter)
    val topY = center.y - 13f * d * s
    val fontSizePx = max(13.5f * d, 15f * d * s)
    paints.blockLabelPaint.textSize = fontSizePx
    paints.blockLabelPaint.color = Color.White.copy(alpha = alpha.coerceIn(0f, 1f)).toArgb()
    val textOffsetY = (paints.blockLabelPaint.descent() + paints.blockLabelPaint.ascent()) * 0.5f
    drawContext.canvas.nativeCanvas.drawText(
        label,
        center.x,
        topY - textOffsetY,
        paints.blockLabelPaint
    )
}

private fun DrawScope.drawChordBlock(
    proj: HighwayProjection,
    group: HighwayGroup,
    minS: Int,
    maxS: Int,
    minGap: Double,
    currentBeat: Double,
    capoFret: Int,
    fillColor: Color,
    alpha: Float,
    isNextPending: Boolean,
    paints: HighwayTextPaints
) {
    val d = density
    val dTop = max(-0.07f, proj.depthForString(minS) - 0.068f)
    val dBot = min(1.07f, proj.depthForString(maxS) + 0.068f)
    val slotPx = proj.pxPerBeat * max(0.25f, minGap.toFloat())
    val halfW = (slotPx * 0.42f).coerceIn(14f * d, 24f * d)
    val liftH = 14f * d

    drawExtruded3DSlab(
        proj = proj,
        beat = group.beat,
        currentBeat = currentBeat,
        dTop = dTop,
        dBot = dBot,
        halfWidthPx = halfW,
        liftHeightPx = liftH,
        fillColor = fillColor,
        alpha = alpha,
        isNextPending = isNextPending
    )

    val dMid = (dTop + dBot) * 0.5f
    val midPt = proj.point(beat = group.beat, currentBeat = currentBeat, depth = dMid)
    val sMid = proj.scaleForDepth(dMid)
    val topFaceCenterY = midPt.y - liftH * sMid

    val nameSizePx = max(15f * d, 18f * d * sMid)
    paints.blockLabelPaint.textSize = nameSizePx
    paints.blockLabelPaint.color = Color.White.copy(alpha = alpha.coerceIn(0f, 1f)).toArgb()
    val nameCenterShift = (paints.blockLabelPaint.descent() + paints.blockLabelPaint.ascent()) * 0.5f

    val pTop = proj.point(beat = group.beat, currentBeat = currentBeat, depth = dTop)
    val pBot = proj.point(beat = group.beat, currentBeat = currentBeat, depth = dBot)
    val topLiftY = pTop.y - liftH * proj.scaleForDepth(dTop)
    val botLiftY = pBot.y - liftH * proj.scaleForDepth(dBot)
    val span = max(28f * d, botLiftY - topLiftY)

    val strokeCode = group.stroke?.lowercase()
    if (strokeCode == "d" || strokeCode == "u") {
        val labelY = topFaceCenterY - span * 0.14f - nameCenterShift
        drawContext.canvas.nativeCanvas.drawText(
            group.label,
            midPt.x,
            labelY,
            paints.blockLabelPaint
        )

        // Crisp double vector strum chevrons (↓ downstroke "d" / ↑ upstroke "u")
        val isDown = strokeCode == "d"
        val chevHalfW = 5.2f * d * sMid
        val chevHalfH = 2.8f * d * sMid
        val chevColor = Color.White.copy(alpha = (0.95f * alpha).coerceIn(0f, 1f))
        val chevStroke = Stroke(
            width = max(1.8f * d, 2.3f * d * sMid),
            cap = StrokeCap.Round,
            join = StrokeJoin.Round
        )
        for (idx in 0 until 2) {
            val cy = topFaceCenterY + span * (0.12f + idx * 0.16f)
            val chevPath = Path().apply {
                if (isDown) {
                    moveTo(midPt.x - chevHalfW, cy - chevHalfH)
                    lineTo(midPt.x, cy + chevHalfH)
                    lineTo(midPt.x + chevHalfW, cy - chevHalfH)
                } else {
                    moveTo(midPt.x - chevHalfW, cy + chevHalfH)
                    lineTo(midPt.x, cy - chevHalfH)
                    lineTo(midPt.x + chevHalfW, cy + chevHalfH)
                }
            }
            drawPath(path = chevPath, color = chevColor, style = chevStroke)
        }
    } else {
        val sounding = if (capoFret > 0) {
            Hand3DPoseEngine.transposedChordName(group.label, capoFret)
        } else {
            group.label
        }
        if (capoFret > 0 && sounding != group.label && span >= 44f * d) {
            drawContext.canvas.nativeCanvas.drawText(
                group.label,
                midPt.x,
                topFaceCenterY - span * 0.09f - nameCenterShift,
                paints.blockLabelPaint
            )
            paints.subCapoPaint.textSize = max(9.5f * d, 10.5f * d * sMid)
            paints.subCapoPaint.color = Color.White.copy(alpha = (0.85f * alpha).coerceIn(0f, 1f)).toArgb()
            val subShift = (paints.subCapoPaint.descent() + paints.subCapoPaint.ascent()) * 0.5f
            drawContext.canvas.nativeCanvas.drawText(
                "→$sounding",
                midPt.x,
                topFaceCenterY + span * 0.16f - subShift,
                paints.subCapoPaint
            )
        } else {
            drawContext.canvas.nativeCanvas.drawText(
                group.label,
                midPt.x,
                topFaceCenterY - nameCenterShift,
                paints.blockLabelPaint
            )
        }
    }
}

private fun DrawScope.drawExtruded3DSlab(
    proj: HighwayProjection,
    beat: Double,
    currentBeat: Double,
    dTop: Float,
    dBot: Float,
    halfWidthPx: Float,
    liftHeightPx: Float,
    fillColor: Color,
    alpha: Float,
    isNextPending: Boolean
) {
    val d = density
    val topCenter = proj.point(beat = beat, currentBeat = currentBeat, depth = dTop)
    val botCenter = proj.point(beat = beat, currentBeat = currentBeat, depth = dBot)
    val sTop = proj.scaleForDepth(dTop)
    val sBot = proj.scaleForDepth(dBot)

    val hwTop = halfWidthPx * sTop
    val hwBot = halfWidthPx * sBot
    val liftTop = liftHeightPx * sTop
    val liftBot = liftHeightPx * sBot

    val tl = Offset(topCenter.x - hwTop, topCenter.y - liftTop)
    val tr = Offset(topCenter.x + hwTop, topCenter.y - liftTop)
    val br = Offset(botCenter.x + hwBot, botCenter.y - liftBot)
    val bl = Offset(botCenter.x - hwBot, botCenter.y - liftBot)

    val baseBL = Offset(botCenter.x - hwBot, botCenter.y)
    val baseBR = Offset(botCenter.x + hwBot, botCenter.y)

    val clampedAlpha = alpha.coerceIn(0f, 1f)

    // 1. Front extruded 3D face
    val frontFace = Path().apply {
        moveTo(bl.x, bl.y)
        lineTo(br.x, br.y)
        lineTo(baseBR.x, baseBR.y)
        lineTo(baseBL.x, baseBL.y)
        close()
    }
    drawPath(path = frontFace, color = fillColor.copy(alpha = clampedAlpha))
    drawPath(path = frontFace, color = Color.Black.copy(alpha = (0.42f * clampedAlpha).coerceIn(0f, 1f)))

    // 2. Side bevel facing vanishX for authentic perspective depth
    if (topCenter.x > proj.vanishX + 12f * d) {
        val baseTL = Offset(topCenter.x - hwTop, topCenter.y)
        val leftFace = Path().apply {
            moveTo(tl.x, tl.y)
            lineTo(bl.x, bl.y)
            lineTo(baseBL.x, baseBL.y)
            lineTo(baseTL.x, baseTL.y)
            close()
        }
        drawPath(path = leftFace, color = fillColor.copy(alpha = clampedAlpha))
        drawPath(path = leftFace, color = Color.Black.copy(alpha = (0.28f * clampedAlpha).coerceIn(0f, 1f)))
    } else if (topCenter.x < proj.vanishX - 12f * d) {
        val baseTR = Offset(topCenter.x + hwTop, topCenter.y)
        val rightFace = Path().apply {
            moveTo(tr.x, tr.y)
            lineTo(br.x, br.y)
            lineTo(baseBR.x, baseBR.y)
            lineTo(baseTR.x, baseTR.y)
            close()
        }
        drawPath(path = rightFace, color = fillColor.copy(alpha = clampedAlpha))
        drawPath(path = rightFace, color = Color.Black.copy(alpha = (0.28f * clampedAlpha).coerceIn(0f, 1f)))
    }

    // 3. Top face with candy-matte highlight & glossy top stripe
    val topFace = Path().apply {
        moveTo(tl.x, tl.y)
        lineTo(tr.x, tr.y)
        lineTo(br.x, br.y)
        lineTo(bl.x, bl.y)
        close()
    }
    drawPath(path = topFace, color = fillColor.copy(alpha = clampedAlpha))
    drawPath(path = topFace, color = Color.White.copy(alpha = (0.14f * clampedAlpha).coerceIn(0f, 1f)))

    val gloss = Path().apply {
        moveTo(tl.x + 2f * d, tl.y + 1f * d)
        lineTo(tr.x - 2f * d, tr.y + 1f * d)
        lineTo(tr.x + (br.x - tr.x) * 0.24f, tr.y + (br.y - tr.y) * 0.24f)
        lineTo(tl.x + (bl.x - tl.x) * 0.24f, tl.y + (bl.y - tl.y) * 0.24f)
        close()
    }
    drawPath(path = gloss, color = Color.White.copy(alpha = (0.18f * clampedAlpha).coerceIn(0f, 1f)))

    if (isNextPending) {
        drawPath(
            path = topFace,
            color = GuitarTheme.starGold.copy(alpha = 0.45f),
            style = Stroke(width = 6.5f * d, join = StrokeJoin.Round)
        )
        drawPath(
            path = topFace,
            color = Color.White.copy(alpha = 0.95f),
            style = Stroke(width = 2.2f * d, join = StrokeJoin.Round)
        )
    } else {
        drawPath(
            path = topFace,
            color = Color.White.copy(alpha = (0.28f * clampedAlpha).coerceIn(0f, 1f)),
            style = Stroke(width = 1.2f * d, join = StrokeJoin.Round)
        )
    }
}

private fun DrawScope.drawFutureArcsAndBouncingBall(
    groups: List<HighwayGroup>,
    groupBeats: DoubleArray,
    nextPendingGroupIndex: Int?,
    currentBeat: Double,
    isPausedOrWaiting: Boolean,
    nowSec: Double,
    proj: HighwayProjection
) {
    if (groups.isEmpty()) return
    val d = density
    val phase = BounceBall.phase(currentBeat = currentBeat, beats = groupBeats)

    fun groupDepth(group: HighwayGroup): Float {
        val minS = group.strings.minOrNull() ?: return 0.5f
        val maxS = group.strings.maxOrNull() ?: return 0.5f
        val midString = (minS + maxS).toFloat() * 0.5f
        return (midString - 1.0f) / 5.0f
    }

    fun topFaceY(depth: Float): Float {
        return proj.laneYForDepth(depth) - 14f * d * proj.scaleForDepth(depth)
    }

    // Dotted future parabolic hop arcs for the next 3 transitions
    val startIdx = max(0, phase.to)
    val endIdx = min(groups.lastIndex, startIdx + 3)
    if (startIdx < endIdx) {
        for (idx in startIdx until endIdx) {
            val g0 = groups[idx]
            val g1 = groups[idx + 1]
            val d0 = groupDepth(g0)
            val d1 = groupDepth(g1)
            val gap = max(0.25, g1.beat - g0.beat)
            val arc = BounceBall.arcHeight(gapBeats = gap, pxPerBeat = proj.pxPerBeat, density = d)

            val steps = 8
            for (step in 1 until steps) {
                val u = step.toDouble() / steps.toDouble()
                val beat = g0.beat + (g1.beat - g0.beat) * u
                val depth = d0 + (d1 - d0) * u.toFloat()
                val pt = proj.point(beat = beat, currentBeat = currentBeat, depth = depth)
                val s = proj.scaleForDepth(depth)
                val y = max(12f * d, topFaceY(depth) - BounceBall.height(t = u, arcPx = arc))
                val r = 2.6f * d * s
                val opacity = max(0.35f, 0.88f - (idx - startIdx) * 0.16f)

                drawCircle(
                    color = Color.Black.copy(alpha = (0.14f * opacity).coerceIn(0f, 1f)),
                    radius = r * 1.2f,
                    center = Offset(pt.x, y)
                )
                drawCircle(
                    color = Color.White.copy(alpha = opacity.coerceIn(0f, 1f)),
                    radius = r,
                    center = Offset(pt.x, y)
                )
            }
        }
    }

    val ballDepth: Float
    val bounceOffset: Float
    when {
        isPausedOrWaiting -> {
            val targetIdx = (nextPendingGroupIndex ?: max(0, phase.to)).coerceIn(0, groups.lastIndex)
            ballDepth = groupDepth(groups[targetIdx])
            bounceOffset = (abs(sin(nowSec * 3.8)) * 10.0).toFloat() * d
        }
        phase.from < 0 -> {
            ballDepth = groupDepth(groups[0])
            val arc = BounceBall.arcHeight(
                gapBeats = max(0.5, groups[0].beat),
                pxPerBeat = proj.pxPerBeat,
                density = d
            ) * 0.65f
            bounceOffset = BounceBall.height(t = phase.t, arcPx = arc)
        }
        phase.from == phase.to -> {
            ballDepth = groupDepth(groups[phase.from.coerceIn(0, groups.lastIndex)])
            bounceOffset = 0f
        }
        else -> {
            val g0 = groups[phase.from]
            val g1 = groups[phase.to]
            val d0 = groupDepth(g0)
            val d1 = groupDepth(g1)
            ballDepth = d0 + (d1 - d0) * phase.t.toFloat()
            val gap = max(0.25, g1.beat - g0.beat)
            val arc = BounceBall.arcHeight(gapBeats = gap, pxPerBeat = proj.pxPerBeat, density = d)
            bounceOffset = BounceBall.height(t = phase.t, arcPx = arc)
        }
    }

    val ballSurfacePt = proj.point(beat = currentBeat, currentBeat = currentBeat, depth = ballDepth)
    val ballScale = proj.scaleForDepth(ballDepth)
    val baseTopY = topFaceY(ballDepth)
    val ballX = ballSurfacePt.x
    val ballRadius = 11.5f * d * ballScale
    val ballY = max(ballRadius + 6f * d, baseTopY - bounceOffset - ballRadius * 0.5f)

    // Contact shadow ellipse on top block plane
    val shadowScale = max(0.45f, 1.0f - bounceOffset / (150f * d))
    val shadowW = 24f * d * ballScale * shadowScale
    val shadowH = 7f * d * ballScale * shadowScale
    drawOval(
        color = Color.Black.copy(alpha = (0.42f * shadowScale).coerceIn(0f, 1f)),
        topLeft = Offset(ballX - shadowW * 0.5f, baseTopY - shadowH * 0.5f),
        size = Size(shadowW, shadowH)
    )

    // Sunlit outer halo + crisp Simply-Guitar radial-shaded bouncing rhythm ball
    drawCircle(
        color = Color.White.copy(alpha = 0.34f),
        radius = ballRadius * 1.65f,
        center = Offset(ballX, ballY)
    )
    drawCircle(
        brush = Brush.radialGradient(
            colors = listOf(Color.White, BALL_MINT_SHADE),
            center = Offset(ballX - ballRadius * 0.25f, ballY - ballRadius * 0.25f),
            radius = ballRadius * 1.25f
        ),
        radius = ballRadius,
        center = Offset(ballX, ballY)
    )
    drawCircle(
        color = GuitarTheme.ink.copy(alpha = 0.22f),
        radius = ballRadius,
        center = Offset(ballX, ballY),
        style = Stroke(width = 1.5f * d)
    )
}

private fun DrawScope.drawMinimap(
    groups: List<HighwayGroup>,
    results: Map<Int, HitGrade>,
    currentBeat: Double,
    totalBeats: Double
) {
    val d = density
    val padX = 20f * d
    val w = max(40f * d, size.width - padX * 2f)
    val barH = 8f * d
    val slabBottom = size.height * DEFAULT_BOARD_BOTTOM_FRACTION + 24f * d
    val preferredY = size.height * 0.945f - barH * 0.5f
    val barY = min(size.height - barH - 6f * d, max(slabBottom + 4f * d, preferredY))
    val cr = CornerRadius(barH * 0.5f, barH * 0.5f)

    drawRoundRect(
        color = GuitarTheme.background.copy(alpha = 0.78f),
        topLeft = Offset(padX, barY),
        size = Size(w, barH),
        cornerRadius = cr
    )

    val denom = max(1.0, totalBeats)
    val progress = (currentBeat / denom).coerceIn(0.0, 1.0).toFloat()
    drawRoundRect(
        color = GuitarTheme.primary.copy(alpha = 0.45f),
        topLeft = Offset(padX, barY),
        size = Size(w * progress, barH),
        cornerRadius = cr
    )

    for (group in groups) {
        val frac = (group.beat / denom).coerceIn(0.0, 1.0).toFloat()
        val segX = padX + w * frac
        val grade = group.noteIds.firstOrNull()?.let { results[it] }
        val tickColor = when (grade) {
            HitGrade.PERFECT, HitGrade.GOOD -> GuitarTheme.mint
            HitGrade.MISS -> Color.Gray.copy(alpha = 0.55f)
            null -> HIGHWAY_LANE_COLORS[group.colorIndex % HIGHWAY_LANE_COLORS.size]
        }
        drawRoundRect(
            color = tickColor,
            topLeft = Offset(segX - 1.8f * d, barY - 1.5f * d),
            size = Size(3.6f * d, barH + 3f * d),
            cornerRadius = CornerRadius(1.8f * d, 1.8f * d)
        )
    }

    val cursorX = padX + w * progress
    drawRoundRect(
        color = Color.White,
        topLeft = Offset(cursorX - 2.8f * d, barY - 3f * d),
        size = Size(5.6f * d, barH + 6f * d),
        cornerRadius = CornerRadius(2.8f * d, 2.8f * d)
    )
}

private fun DrawScope.drawParticlesAndJudgements(
    particles: List<HighwayParticle>,
    judgements: List<HighwayJudgement>,
    currentBeat: Double,
    nowSec: Double,
    proj: HighwayProjection,
    paints: HighwayTextPaints
) {
    val d = density
    for (p in particles) {
        val dt = nowSec - p.createdAtSec
        if (dt < 0.0 || dt >= PARTICLE_LIFETIME_SEC) continue
        val progress = (dt / PARTICLE_LIFETIME_SEC).toFloat()
        val origin = proj.point(beat = currentBeat, currentBeat = currentBeat, string = p.string)
        val s = proj.scaleForString(p.string)
        val lift = 13f * d * s
        val dtF = dt.toFloat()
        val px = origin.x + p.velocityDpX * d * dtF * s
        val py = (origin.y - lift) + p.velocityDpY * d * dtF * s + (120f * d * dtF * dtF)
        val r = 4.5f * d * (1f - progress) * s
        if (r > 0.2f) {
            drawCircle(
                color = p.color.copy(alpha = (1f - progress).coerceIn(0f, 1f)),
                radius = r,
                center = Offset(px, py)
            )
        }
    }

    for (j in judgements) {
        val dt = nowSec - j.createdAtSec
        if (dt < 0.0 || dt >= JUDGEMENT_LIFETIME_SEC) continue
        val alpha = (1.0 - dt / JUDGEMENT_LIFETIME_SEC).toFloat().coerceIn(0f, 1f)
        val origin = proj.point(beat = currentBeat, currentBeat = currentBeat, string = j.string)
        val s = proj.scaleForString(j.string)
        val x = origin.x + 48f * d * s
        val skyRowY = proj.laneYForDepth(0f) - 24f * d
        val y = max(24f * d, min(skyRowY, origin.y - 26f * d * s) - (dt.toFloat() * 20f * d))

        val pillW = 76f * d
        val pillH = 26f * d
        val pillTopLeft = Offset(x - pillW * 0.5f, y - pillH * 0.5f)
        val pillCr = CornerRadius(pillH * 0.5f, pillH * 0.5f)

        drawRoundRect(
            color = Color.White.copy(alpha = 0.94f * alpha),
            topLeft = pillTopLeft,
            size = Size(pillW, pillH),
            cornerRadius = pillCr
        )
        drawRoundRect(
            color = GuitarTheme.ink.copy(alpha = 0.14f * alpha),
            topLeft = pillTopLeft,
            size = Size(pillW, pillH),
            cornerRadius = pillCr,
            style = Stroke(width = 1f * d)
        )

        paints.judgementPaint.textSize = 13.5f * d
        paints.judgementPaint.color = j.color.copy(alpha = alpha).toArgb()
        val textShift = (paints.judgementPaint.descent() + paints.judgementPaint.ascent()) * 0.5f
        drawContext.canvas.nativeCanvas.drawText(
            j.text,
            x,
            y - textShift,
            paints.judgementPaint
        )
    }
}
