package com.locnguyen.sakuraguitar.gl3d

import com.locnguyen.sakuraguitar.ui.localized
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
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

private const val DEFAULT_HIT_X_FRACTION = 0.24f
private const val DEFAULT_BOARD_TOP_FRACTION = 0.36f
private const val DEFAULT_BOARD_BOTTOM_FRACTION = 0.83f
private const val DEFAULT_FAR_SCALE = 0.84f
private const val PARTICLE_LIFETIME_SEC = 0.60
private const val JUDGEMENT_LIFETIME_SEC = 0.70
private const val LANE_FLASH_DURATION_SEC = 0.28
private const val STRING_VIBRATION_DURATION_SEC = 0.32
private const val HIT_PULSE_DURATION_SEC = 0.18
private const val PAUSE_DETECTION_SEC = 0.14
private const val SKY_MOTE_COUNT = 24
private const val STRING_VIBRATION_STEPS = 28
private const val CHORD_SLAB_LIFT_DP = 14f
private const val SINGLE_NOTE_SLAB_LIFT_DP = 13f
private const val CHEVRON_SLAB_WIDTH_RATIO = 0.52f
private const val BALL_CONTACT_LIFT_FACTOR = 0.68f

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

/**
 * Perspective top-face quadrilateral geometry for extruded 3D chord & single-note slabs.
 * Places chord names, rotated vector strum chevrons, single-note fret numbers, and pinch connectors
 * directly on the perspective centerline (`topMid -> botMid`), equidistant from `topLeft..botLeft`
 * and `topRight..botRight` at every perspective slant.
 */
class SlabTopFace(
    private val proj: HighwayProjection,
    beat: Double,
    currentBeat: Double,
    val dTop: Float,
    val dBot: Float,
    val halfWidthPx: Float,
    val liftHeightPx: Float
) {
    val sTop: Float = proj.scaleForDepth(dTop)
    val sBot: Float = proj.scaleForDepth(dBot)
    val pTopBase: Offset = proj.point(beat = beat, currentBeat = currentBeat, depth = dTop)
    val pBotBase: Offset = proj.point(beat = beat, currentBeat = currentBeat, depth = dBot)
    val topMid: Offset = Offset(pTopBase.x, pTopBase.y - liftHeightPx * sTop)
    val botMid: Offset = Offset(pBotBase.x, pBotBase.y - liftHeightPx * sBot)
    val topLeft: Offset = Offset(topMid.x - halfWidthPx * sTop, topMid.y)
    val topRight: Offset = Offset(topMid.x + halfWidthPx * sTop, topMid.y)
    val botLeft: Offset = Offset(botMid.x - halfWidthPx * sBot, botMid.y)
    val botRight: Offset = Offset(botMid.x + halfWidthPx * sBot, botMid.y)
    val spanPx: Float
    val alongDown: Offset

    init {
        val dx = botMid.x - topMid.x
        val dy = botMid.y - topMid.y
        val len = max(1e-4f, hypot(dx, dy))
        spanPx = len
        alongDown = Offset(dx / len, dy / len)
    }

    fun depthAt(t: Float): Float = dTop + (dBot - dTop) * t

    fun scaleAt(t: Float): Float = proj.scaleForDepth(depthAt(t))

    fun centerlinePoint(t: Float): Offset = Offset(
        x = topMid.x + (botMid.x - topMid.x) * t,
        y = topMid.y + (botMid.y - topMid.y) * t
    )

    fun widthAt(t: Float): Float = 2f * halfWidthPx * scaleAt(t)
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
        val maxArc = 120f * density
        return (gapBeats.toFloat() * pxPerBeat * 0.35f).coerceIn(minArc, maxArc)
    }

    fun height(t: Double, arcPx: Float): Float {
        val clamped = t.coerceIn(0.0, 1.0)
        return (4.0 * clamped * (1.0 - clamped)).toFloat() * arcPx
    }
}

private data class GroupHitSpec(
    val dTop: Float,
    val dBot: Float,
    val liftPx: Float
) {
    companion object {
        fun interpolated(a: GroupHitSpec, b: GroupHitSpec, t: Float): GroupHitSpec = GroupHitSpec(
            dTop = a.dTop + (b.dTop - a.dTop) * t,
            dBot = a.dBot + (b.dBot - a.dBot) * t,
            liftPx = a.liftPx + (b.liftPx - a.liftPx) * t
        )
    }
}

private data class HitSurfacePoint(
    val point: Offset,
    val scale: Float
)

private data class HitLineEndpoints(
    val top: Offset,
    val bottom: Offset
)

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
    problemString: Int? = null,
    problemFlashToken: Int = 0,
    modifier: Modifier = Modifier,
    isPaused: Boolean = false,
    shouldShowMinimap: Boolean = true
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

    // Stage animation loop: freezes cleanly without idle churn when paused & all transient effects settle
    LaunchedEffect(isPaused) {
        var baseNanos = 0L
        while (true) {
            withFrameNanos { nanos ->
                if (baseNanos == 0L) {
                    baseNanos = nanos - (nowSec * 1e9).toLong()
                }
                nowSec = (nanos - baseNanos) * 1e-9
            }
            if (isPaused) {
                val hasActiveEffects = particles.any { nowSec - it.createdAtSec < PARTICLE_LIFETIME_SEC } ||
                    judgements.any { nowSec - it.createdAtSec < JUDGEMENT_LIFETIME_SEC } ||
                    laneFlashes.values.any { nowSec - it < LANE_FLASH_DURATION_SEC } ||
                    stringVibrations.values.any { nowSec - it < STRING_VIBRATION_DURATION_SEC }
                if (!hasActiveEffects) {
                    break
                }
            }
        }
    }

    // Track whether playback is stationary (paused or waiting on a pending note)
    LaunchedEffect(currentBeat) {
        if (abs(currentBeat - lastObservedBeat) > 1e-4) {
            lastObservedBeat = currentBeat
            lastBeatMoveSec = nowSec
        }
    }

    LaunchedEffect(problemFlashToken, problemString) {
        if (problemString != null && problemString in 1..6) {
            laneFlashes[problemString] = nowSec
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
                    HitGrade.PERFECT -> localized("Tuyệt!", "Perfect!") to GuitarTheme.mint
                    HitGrade.GOOD -> localized("Tốt!", "Good!") to GuitarTheme.oceanBlue
                    HitGrade.MISS -> localized("Trượt", "Miss") to GuitarTheme.coralRose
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
    val isBeatStationary = isPaused || (nowSec - lastBeatMoveSec) > PAUSE_DETECTION_SEC
    val isWaitingAtPendingNote = !isPaused &&
        isBeatStationary &&
        nextPendingGroupIndex != null &&
        nextPendingGroupIndex in groups.indices &&
        abs(currentBeat - groups[nextPendingGroupIndex].beat) <= 0.04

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
            stringVibrations = stringVibrations,
            problemString = problemString
        )
        drawGlowingHitLine(
            proj = proj,
            currentBeat = currentBeat,
            slab = slab,
            capoFret = capoFret,
            nowSec = nowSec,
            stringVibrations = stringVibrations,
            problemString = problemString,
            paints = textPaints
        )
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
            isWaitingAtPendingNote = isWaitingAtPendingNote,
            nowSec = nowSec,
            proj = proj
        )
        if (shouldShowMinimap) {
            drawMinimap(
                groups = groups,
                results = results,
                currentBeat = currentBeat,
                totalBeats = track.totalBeats,
                slab = slab
            )
        }
        drawParticlesAndJudgements(
            particles = particles,
            judgements = judgements,
            currentBeat = currentBeat,
            nowSec = nowSec,
            proj = proj,
            slab = slab,
            paints = textPaints
        )
    }
}

// -----------------------------------------------------------------------------
// Sky Band Layout (Top HUD Floor < Judgement Pill < "Ô nhịp N" < String-1 Caps)
// -----------------------------------------------------------------------------

private fun highestBlockTopY(proj: HighwayProjection, density: Float): Float {
    return proj.laneYForDepth(-0.07f) - CHORD_SLAB_LIFT_DP * density * proj.scaleForDepth(-0.07f)
}

private fun barLabelCenterY(proj: HighwayProjection, density: Float): Float {
    return max(56f * density, highestBlockTopY(proj, density) - 12f * density)
}

private fun hitLineEndpoints(
    proj: HighwayProjection,
    currentBeat: Double,
    slab: BoardSlab
): HitLineEndpoints {
    val pFar = proj.point(beat = currentBeat, currentBeat = currentBeat, depth = 0f)
    val pNear = proj.point(beat = currentBeat, currentBeat = currentBeat, depth = 1f)
    val dy = max(1f, pNear.y - pFar.y)
    val tTop = (slab.topY - pFar.y) / dy
    val tBot = (slab.bottomY - pFar.y) / dy
    return HitLineEndpoints(
        top = Offset(x = pFar.x + (pNear.x - pFar.x) * tTop, y = slab.topY),
        bottom = Offset(x = pFar.x + (pNear.x - pFar.x) * tBot, y = slab.bottomY)
    )
}

private fun singleNoteTopFace(
    proj: HighwayProjection,
    beat: Double,
    currentBeat: Double,
    minGap: Double,
    string: Int,
    density: Float
): SlabTopFace {
    val dCenter = proj.depthForString(string)
    val dTop = max(-0.07f, dCenter - 0.072f)
    val dBot = min(1.07f, dCenter + 0.072f)
    val slotPx = proj.pxPerBeat * max(0.25f, minGap.toFloat())
    val halfW = (slotPx * 0.36f).coerceIn(12f * density, 18f * density)
    return SlabTopFace(
        proj = proj,
        beat = beat,
        currentBeat = currentBeat,
        dTop = dTop,
        dBot = dBot,
        halfWidthPx = halfW,
        liftHeightPx = SINGLE_NOTE_SLAB_LIFT_DP * density
    )
}

private fun chordTopFace(
    proj: HighwayProjection,
    beat: Double,
    currentBeat: Double,
    minGap: Double,
    minS: Int,
    maxS: Int,
    density: Float
): SlabTopFace {
    val dTop = max(-0.07f, proj.depthForString(minS) - 0.068f)
    val dBot = min(1.07f, proj.depthForString(maxS) + 0.068f)
    val slotPx = proj.pxPerBeat * max(0.25f, minGap.toFloat())
    val halfW = (slotPx * 0.42f).coerceIn(14f * density, 24f * density)
    return SlabTopFace(
        proj = proj,
        beat = beat,
        currentBeat = currentBeat,
        dTop = dTop,
        dBot = dBot,
        halfWidthPx = halfW,
        liftHeightPx = CHORD_SLAB_LIFT_DP * density
    )
}

/**
 * Stroked 2-segment vector chevron aligned with `alongDown` (the slab's slanted perspective centerline).
 * `isDown == true` points along `+alongDown` (`∨` toward string 6 / player);
 * `isDown == false` points along `-alongDown` (`∧` toward string 1 / top edge).
 */
internal fun chevronPath(
    center: Offset,
    alongDown: Offset,
    halfSpan: Float,
    halfHeight: Float,
    isDown: Boolean
): Path {
    val perp = Offset(alongDown.y, -alongDown.x)
    val dir = if (isDown) alongDown else Offset(-alongDown.x, -alongDown.y)
    val tip = Offset(
        x = center.x + dir.x * halfHeight,
        y = center.y + dir.y * halfHeight
    )
    val leftWing = Offset(
        x = center.x - perp.x * halfSpan - dir.x * halfHeight,
        y = center.y - perp.y * halfSpan - dir.y * halfHeight
    )
    val rightWing = Offset(
        x = center.x + perp.x * halfSpan - dir.x * halfHeight,
        y = center.y + perp.y * halfSpan - dir.y * halfHeight
    )
    return Path().apply {
        moveTo(leftWing.x, leftWing.y)
        lineTo(tip.x, tip.y)
        lineTo(rightWing.x, rightWing.y)
    }
}

private fun fitChordLabelTextSizePx(
    paint: Paint,
    label: String,
    scale: Float,
    slabWidthPx: Float,
    density: Float
): Float {
    val basePx = 19f * density * scale
    val charCount = label.length
    val heuristicPx = when {
        charCount <= 2 -> basePx
        charCount == 3 -> min(basePx, slabWidthPx * 0.44f)
        else -> min(basePx, max(10f * density, (slabWidthPx - 4f * density) / (charCount * 0.58f)))
    }
    val initialPx = max(11f * density, heuristicPx)
    paint.textSize = initialPx
    val maxAllowedWidth = max(12f * density, slabWidthPx - 4f * density)
    val measuredWidth = paint.measureText(label)
    if (measuredWidth > maxAllowedWidth && measuredWidth > 1f) {
        val shrunk = max(10f * density, initialPx * (maxAllowedWidth / measuredWidth))
        paint.textSize = shrunk
        return shrunk
    }
    return initialPx
}

// -----------------------------------------------------------------------------
// Stage & Fretboard Rendering
// -----------------------------------------------------------------------------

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
    val labelCenterY = barLabelCenterY(proj, d)

    paints.barPaint.textSize = 11f * d
    paints.barPaint.color = GuitarTheme.ink.copy(alpha = 0.72f).toArgb()
    val barTextShift = (paints.barPaint.descent() + paints.barPaint.ascent()) * 0.5f

    for (beatIdx in firstBeat..lastBeat) {
        val pFar = proj.point(beat = beatIdx.toDouble(), currentBeat = currentBeat, depth = 0f)
        val pNear = proj.point(beat = beatIdx.toDouble(), currentBeat = currentBeat, depth = 1f)
        val dy = max(1f, pNear.y - pFar.y)
        val tTop = (slab.topY - pFar.y) / dy
        val tBot = (slab.bottomY - pFar.y) / dy
        val xTop = pFar.x + (pNear.x - pFar.x) * tTop
        val xBot = pFar.x + (pNear.x - pFar.x) * tBot
        if (xBot < slab.nearLeft - 4f * d || xBot > slab.nearRight + 4f * d) continue

        val isBar = beatIdx % bpb == 0
        if (isBar) {
            // Short vertical bar flag-guide below the judgement/HUD sky band down to fretboard top binding
            val guideTopY = max(48f * d, labelCenterY - 7f * d)
            val guideBotY = slab.topY - 2f * d
            if (guideBotY > guideTopY) {
                drawLine(
                    color = Color.White.copy(alpha = 0.36f),
                    start = Offset(xTop, guideTopY),
                    end = Offset(xTop, guideBotY),
                    strokeWidth = 1.3f * d
                )
            }
        }

        drawLine(
            color = if (isBar) BAR_WIRE_SILVER.copy(alpha = 0.54f) else Color.White.copy(alpha = 0.12f),
            start = Offset(xTop, slab.topY),
            end = Offset(xBot, slab.bottomY),
            strokeWidth = (if (isBar) 1.8f else 1.0f) * d
        )

        if (isBar) {
            val barNumber = beatIdx / bpb + 1
            drawContext.canvas.nativeCanvas.drawText(
                localized("Ô nhịp $barNumber", "Bar $barNumber"),
                xTop + 5f * d,
                labelCenterY - barTextShift,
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
    stringVibrations: Map<Int, Double>,
    problemString: Int? = null
) {
    val d = density
    val boardSpanY = max(1f, slab.bottomY - slab.topY)
    for (string in 1..6) {
        val depth = proj.depthForString(string)
        val y = proj.laneYForDepth(depth)
        val s = proj.scaleForDepth(depth)
        val uMid = (y - slab.topY) / boardSpanY
        val leftX = slab.farLeft + (slab.nearLeft - slab.farLeft) * uMid
        val rightX = slab.farRight + (slab.nearRight - slab.farRight) * uMid
        val isProblemLane = problemString == string

        val flashAt = laneFlashes[string]
        val isTransientFlash = flashAt != null && nowSec - flashAt in 0.0..LANE_FLASH_DURATION_SEC
        if (isProblemLane || isTransientFlash) {
            val alpha = if (isProblemLane) {
                0.34f
            } else {
                (0.34 * (1.0 - (nowSec - (flashAt ?: nowSec)) / LANE_FLASH_DURATION_SEC)).toFloat()
            }
            val bandHalfH = (if (isProblemLane) 8.5f else 7f) * d * s
            val y0 = max(slab.topY, y - bandHalfH)
            val y1 = min(slab.bottomY, y + bandHalfH)
            val u0 = (y0 - slab.topY) / boardSpanY
            val u1 = (y1 - slab.topY) / boardSpanY
            val bandPath = Path().apply {
                moveTo(slab.farLeft + (slab.nearLeft - slab.farLeft) * u0, y0)
                lineTo(slab.farRight + (slab.nearRight - slab.farRight) * u0, y0)
                lineTo(slab.farRight + (slab.nearRight - slab.farRight) * u1, y1)
                lineTo(slab.farLeft + (slab.nearLeft - slab.farLeft) * u1, y1)
                close()
            }
            drawPath(
                path = bandPath,
                color = GuitarTheme.pink.copy(alpha = alpha.coerceIn(0f, 1f))
            )
        }

        val isWound = string >= 4
        val stringColor = when {
            isProblemLane -> GuitarTheme.pink
            isWound -> WOUND_BRONZE_STRING.copy(alpha = 0.86f)
            else -> TREBLE_STEEL_STRING.copy(alpha = 0.84f)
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
            // Always draw the physical string underneath so it never fades to invisible as decay -> 0
            drawPath(
                path = vibPath,
                color = stringColor,
                style = Stroke(width = thickness, cap = StrokeCap.Round)
            )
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
            if (isProblemLane) {
                drawLine(
                    color = GuitarTheme.pink.copy(alpha = 0.42f),
                    start = Offset(leftX, y),
                    end = Offset(rightX, y),
                    strokeWidth = thickness + 3.6f * d,
                    cap = StrokeCap.Round
                )
            }
            drawLine(
                color = stringColor,
                start = Offset(leftX, y),
                end = Offset(rightX, y),
                strokeWidth = if (isProblemLane) thickness + 0.9f * d else thickness
            )
        }
    }
}

private fun DrawScope.drawGlowingHitLine(
    proj: HighwayProjection,
    currentBeat: Double,
    slab: BoardSlab,
    capoFret: Int,
    nowSec: Double,
    stringVibrations: Map<Int, Double>,
    problemString: Int? = null,
    paints: HighwayTextPaints
) {
    val d = density
    val endpoints = hitLineEndpoints(proj = proj, currentBeat = currentBeat, slab = slab)
    val pTop = endpoints.top
    val pBottom = endpoints.bottom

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
        val pillX = max(8f * d, capoTop.x - pillW - 6f * d)
        val pillY = capoTop.y + 4f * d
        drawRoundRect(
            color = GuitarTheme.starGold.copy(alpha = 0.90f),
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

    var hitPulse = 0f
    for (hitAt in stringVibrations.values) {
        val dt = nowSec - hitAt
        if (dt in 0.0..HIT_PULSE_DURATION_SEC) {
            hitPulse = max(hitPulse, (1.0 - dt / HIT_PULSE_DURATION_SEC).toFloat())
        }
    }

    val outerW = (12f + 4.5f * hitPulse) * d
    val midW = (5.5f + 1.8f * hitPulse) * d
    drawLine(
        color = GuitarTheme.primary.copy(alpha = (0.24f + 0.16f * hitPulse).coerceIn(0f, 1f)),
        start = pTop,
        end = pBottom,
        strokeWidth = outerW,
        cap = StrokeCap.Round
    )
    drawLine(
        color = GuitarTheme.primary.copy(alpha = (0.56f + 0.18f * hitPulse).coerceIn(0f, 1f)),
        start = pTop,
        end = pBottom,
        strokeWidth = midW,
        cap = StrokeCap.Round
    )
    drawLine(
        color = Color.White.copy(alpha = 0.96f),
        start = pTop,
        end = pBottom,
        strokeWidth = 2.6f * d,
        cap = StrokeCap.Round
    )

    // Place all 6 string dots strictly collinear along the hit-line segment AND each string's laneY
    val spanY = max(1f, pBottom.y - pTop.y)
    for (string in 1..6) {
        val stringY = proj.laneYForString(string)
        val u = (stringY - pTop.y) / spanY
        val stringX = pTop.x + (pBottom.x - pTop.x) * u
        val s = proj.scaleForString(string)
        val isProblemDot = problemString == string
        val isPlucked = stringVibrations[string]?.let { nowSec - it in 0.0..HIT_PULSE_DURATION_SEC } ?: false
        val r = when {
            isProblemDot -> 5.0f
            isPlucked -> 4.4f
            else -> 3.4f
        } * d * s
        val center = Offset(stringX, stringY)
        if (isProblemDot) {
            drawCircle(
                color = GuitarTheme.pink.copy(alpha = 0.32f),
                radius = r * 1.55f,
                center = center
            )
            drawCircle(
                color = GuitarTheme.pink,
                radius = r,
                center = center
            )
            drawCircle(
                color = Color.White,
                radius = r,
                center = center,
                style = Stroke(width = 1.6f * d)
            )
        } else {
            drawCircle(
                color = if (isPlucked) Color.White else GuitarTheme.primary,
                radius = r,
                center = center
            )
            if (isPlucked) {
                drawCircle(
                    color = GuitarTheme.primary,
                    radius = r,
                    center = center,
                    style = Stroke(width = 1.5f * d)
                )
            }
        }
    }
}

// -----------------------------------------------------------------------------
// Extruded 3D Blocks & Perspective Top-Face Centerline Labels / Chevrons
// -----------------------------------------------------------------------------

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
            // Multi-note fingerstyle pinch: connector strictly linking top-face centers + individual gems
            val startCenter = singleNoteTopFace(
                proj = proj,
                beat = group.beat,
                currentBeat = currentBeat,
                minGap = minGap,
                string = minS,
                density = d
            ).centerlinePoint(0.5f)
            val endCenter = singleNoteTopFace(
                proj = proj,
                beat = group.beat,
                currentBeat = currentBeat,
                minGap = minGap,
                string = maxS,
                density = d
            ).centerlinePoint(0.5f)
            val connColor = if (isNextPending) GuitarTheme.mint else Color.White
            drawLine(
                color = connColor.copy(alpha = (0.55f * alpha).coerceIn(0f, 1f)),
                start = startCenter,
                end = endCenter,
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
    val face = singleNoteTopFace(
        proj = proj,
        beat = beat,
        currentBeat = currentBeat,
        minGap = minGap,
        string = string,
        density = d
    )
    val dMid = face.depthAt(0.5f)
    val sMid = face.scaleAt(0.5f)

    if (beats > 1.0) {
        val tailBeats = min(beats - 0.15, 2.2)
        val pHead = proj.point(beat = beat, currentBeat = currentBeat, depth = dMid)
        val pTail = proj.point(beat = beat + tailBeats, currentBeat = currentBeat, depth = dMid)
        val headX = min(pTail.x, pHead.x + face.halfWidthPx * sMid * 0.85f)
        val lift = 7f * d * sMid
        val ribbonH = 9f * d * sMid
        val tailPath = Path().apply {
            moveTo(headX, pHead.y - lift - ribbonH * 0.5f)
            lineTo(pTail.x, pTail.y - lift - ribbonH * 0.5f)
            lineTo(pTail.x, pTail.y - lift + ribbonH * 0.5f)
            lineTo(headX, pHead.y - lift + ribbonH * 0.5f)
            close()
        }
        drawPath(
            path = tailPath,
            color = fillColor.copy(alpha = (0.32f * alpha).coerceIn(0f, 1f))
        )
    }

    drawExtruded3DSlab(
        proj = proj,
        face = face,
        fillColor = fillColor,
        alpha = alpha,
        isNextPending = isNextPending
    )

    val labelCenter = face.centerlinePoint(0.5f)
    val fontSizePx = max(13f * d, 16f * d * sMid)
    paints.blockLabelPaint.textSize = fontSizePx
    paints.blockLabelPaint.color = Color.White.copy(alpha = alpha.coerceIn(0f, 1f)).toArgb()
    val textOffsetY = (paints.blockLabelPaint.descent() + paints.blockLabelPaint.ascent()) * 0.5f
    drawContext.canvas.nativeCanvas.drawText(
        label,
        labelCenter.x,
        labelCenter.y - textOffsetY,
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
    val face = chordTopFace(
        proj = proj,
        beat = group.beat,
        currentBeat = currentBeat,
        minGap = minGap,
        minS = minS,
        maxS = maxS,
        density = d
    )

    drawExtruded3DSlab(
        proj = proj,
        face = face,
        fillColor = fillColor,
        alpha = alpha,
        isNextPending = isNextPending
    )

    val strokeCode = group.stroke?.lowercase()
    if (strokeCode == "d" || strokeCode == "u") {
        val isDown = strokeCode == "d"
        val nameT = if (face.spanPx < 125f * d) 0.30f else 0.33f
        val chevronTs = when {
            face.spanPx < 74f * d -> floatArrayOf(0.70f)
            face.spanPx < 125f * d -> floatArrayOf(0.58f, 0.80f)
            else -> floatArrayOf(0.58f, 0.77f)
        }

        val nameCenter = face.centerlinePoint(nameT)
        val sName = face.scaleAt(nameT)
        val wName = face.widthAt(nameT)
        fitChordLabelTextSizePx(
            paint = paints.blockLabelPaint,
            label = group.label,
            scale = sName,
            slabWidthPx = wName,
            density = d
        )
        paints.blockLabelPaint.color = Color.White.copy(alpha = alpha.coerceIn(0f, 1f)).toArgb()
        val nameCenterShift = (paints.blockLabelPaint.descent() + paints.blockLabelPaint.ascent()) * 0.5f
        drawContext.canvas.nativeCanvas.drawText(
            group.label,
            nameCenter.x,
            nameCenter.y - nameCenterShift,
            paints.blockLabelPaint
        )

        val heightCap = face.spanPx * (if (chevronTs.size == 1) 0.13f else 0.082f)
        for (idx in chevronTs.indices) {
            val t = chevronTs[idx]
            val chevCenter = face.centerlinePoint(t)
            val sChev = face.scaleAt(t)
            val slabW = face.widthAt(t)
            val chevronWidth = slabW * CHEVRON_SLAB_WIDTH_RATIO
            val halfSpan = chevronWidth * 0.5f
            val halfHeight = min(halfSpan * 0.56f, max(4.2f * d, heightCap))
            val path = chevronPath(
                center = chevCenter,
                alongDown = face.alongDown,
                halfSpan = halfSpan,
                halfHeight = halfHeight,
                isDown = isDown
            )

            val strokeW = max(2.8f * d, 3.6f * d * sChev)
            val isLeading = chevronTs.size == 1 || (if (isDown) idx == chevronTs.lastIndex else idx == 0)
            val fgAlpha = (if (isLeading) 1.0f else 0.88f) * alpha

            // Subtle dark contrast backing stroke so arrows pop even on bright gold slabs
            drawPath(
                path = path,
                color = Color.Black.copy(alpha = (0.22f * alpha).coerceIn(0f, 1f)),
                style = Stroke(
                    width = strokeW + 1.5f * d * sChev,
                    cap = StrokeCap.Round,
                    join = StrokeJoin.Round
                )
            )
            drawPath(
                path = path,
                color = Color.White.copy(alpha = fgAlpha.coerceIn(0f, 1f)),
                style = Stroke(
                    width = strokeW,
                    cap = StrokeCap.Round,
                    join = StrokeJoin.Round
                )
            )
        }
    } else {
        val sounding = if (capoFret > 0) {
            Hand3DPoseEngine.transposedChordName(group.label, capoFret)
        } else {
            group.label
        }
        if (capoFret > 0 && sounding != group.label && face.spanPx >= 44f * d) {
            val topCenter = face.centerlinePoint(0.39f)
            val sTopLabel = face.scaleAt(0.39f)
            val wTopLabel = face.widthAt(0.39f)
            fitChordLabelTextSizePx(
                paint = paints.blockLabelPaint,
                label = group.label,
                scale = sTopLabel,
                slabWidthPx = wTopLabel,
                density = d
            )
            paints.blockLabelPaint.color = Color.White.copy(alpha = alpha.coerceIn(0f, 1f)).toArgb()
            val nameShift = (paints.blockLabelPaint.descent() + paints.blockLabelPaint.ascent()) * 0.5f
            drawContext.canvas.nativeCanvas.drawText(
                group.label,
                topCenter.x,
                topCenter.y - nameShift,
                paints.blockLabelPaint
            )

            val subCenter = face.centerlinePoint(0.67f)
            val sSub = face.scaleAt(0.67f)
            paints.subCapoPaint.textSize = max(9.5f * d, 10.5f * d * sSub)
            paints.subCapoPaint.color = Color.White.copy(alpha = (0.85f * alpha).coerceIn(0f, 1f)).toArgb()
            val subShift = (paints.subCapoPaint.descent() + paints.subCapoPaint.ascent()) * 0.5f
            drawContext.canvas.nativeCanvas.drawText(
                "→$sounding",
                subCenter.x,
                subCenter.y - subShift,
                paints.subCapoPaint
            )
        } else {
            val midCenter = face.centerlinePoint(0.5f)
            val sMid = face.scaleAt(0.5f)
            val wMid = face.widthAt(0.5f)
            fitChordLabelTextSizePx(
                paint = paints.blockLabelPaint,
                label = group.label,
                scale = sMid,
                slabWidthPx = wMid,
                density = d
            )
            paints.blockLabelPaint.color = Color.White.copy(alpha = alpha.coerceIn(0f, 1f)).toArgb()
            val nameShift = (paints.blockLabelPaint.descent() + paints.blockLabelPaint.ascent()) * 0.5f
            drawContext.canvas.nativeCanvas.drawText(
                group.label,
                midCenter.x,
                midCenter.y - nameShift,
                paints.blockLabelPaint
            )
        }
    }
}

private fun DrawScope.drawExtruded3DSlab(
    proj: HighwayProjection,
    face: SlabTopFace,
    fillColor: Color,
    alpha: Float,
    isNextPending: Boolean
) {
    val d = density
    val topCenter = face.pTopBase
    val botCenter = face.pBotBase
    val hwTop = face.halfWidthPx * face.sTop
    val hwBot = face.halfWidthPx * face.sBot

    val tl = face.topLeft
    val tr = face.topRight
    val br = face.botRight
    val bl = face.botLeft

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

// -----------------------------------------------------------------------------
// Bouncing Rhythm Ball & Dotted Parabolic Future Hop Arcs
// -----------------------------------------------------------------------------

private fun hitSpecForGroup(
    group: HighwayGroup,
    proj: HighwayProjection,
    density: Float
): GroupHitSpec {
    val minS = group.strings.minOrNull()
    val maxS = group.strings.maxOrNull()
    if (minS == null || maxS == null) {
        return GroupHitSpec(dTop = 0.43f, dBot = 0.57f, liftPx = SINGLE_NOTE_SLAB_LIFT_DP * density)
    }
    return if (group.isChord) {
        GroupHitSpec(
            dTop = max(-0.07f, proj.depthForString(minS) - 0.068f),
            dBot = min(1.07f, proj.depthForString(maxS) + 0.068f),
            liftPx = CHORD_SLAB_LIFT_DP * density
        )
    } else {
        GroupHitSpec(
            dTop = max(-0.07f, proj.depthForString(minS) - 0.072f),
            dBot = min(1.07f, proj.depthForString(maxS) + 0.072f),
            liftPx = SINGLE_NOTE_SLAB_LIFT_DP * density
        )
    }
}

private fun hitSurfaceCenter(
    beat: Double,
    currentBeat: Double,
    spec: GroupHitSpec,
    proj: HighwayProjection
): HitSurfacePoint {
    val pTop = proj.point(beat = beat, currentBeat = currentBeat, depth = spec.dTop)
    val pBot = proj.point(beat = beat, currentBeat = currentBeat, depth = spec.dBot)
    val sTop = proj.scaleForDepth(spec.dTop)
    val sBot = proj.scaleForDepth(spec.dBot)
    val topMidY = pTop.y - spec.liftPx * sTop
    val botMidY = pBot.y - spec.liftPx * sBot
    return HitSurfacePoint(
        point = Offset(x = (pTop.x + pBot.x) * 0.5f, y = (topMidY + botMidY) * 0.5f),
        scale = (sTop + sBot) * 0.5f
    )
}

private fun DrawScope.drawFutureArcsAndBouncingBall(
    groups: List<HighwayGroup>,
    groupBeats: DoubleArray,
    nextPendingGroupIndex: Int?,
    currentBeat: Double,
    isWaitingAtPendingNote: Boolean,
    nowSec: Double,
    proj: HighwayProjection
) {
    if (groups.isEmpty()) return
    val d = density
    val phase = BounceBall.phase(currentBeat = currentBeat, beats = groupBeats)

    // Dotted future arcs: include remaining portion of active hop plus the next 3 hops
    val firstHop = if (phase.from >= 0 && phase.from < phase.to) phase.from else max(0, phase.to)
    val endIdx = min(groups.lastIndex, max(0, phase.to) + 3)
    if (firstHop < endIdx) {
        for (idx in firstHop until endIdx) {
            val g0 = groups[idx]
            val g1 = groups[idx + 1]
            val spec0 = hitSpecForGroup(g0, proj, d)
            val spec1 = hitSpecForGroup(g1, proj, d)
            val gap = max(0.25, g1.beat - g0.beat)
            val arc = BounceBall.arcHeight(gapBeats = gap, pxPerBeat = proj.pxPerBeat, density = d)
            val isActiveHop = idx == phase.from && phase.from < phase.to

            val steps = 8
            for (step in 1 until steps) {
                val u = step.toDouble() / steps.toDouble()
                if (isActiveHop && u <= phase.t + 0.08) continue
                val beat = g0.beat + (g1.beat - g0.beat) * u
                val spec = GroupHitSpec.interpolated(spec0, spec1, u.toFloat())
                val surf = hitSurfaceCenter(beat = beat, currentBeat = currentBeat, spec = spec, proj = proj)
                val ballR = 11.5f * d * surf.scale
                val y = max(
                    12f * d,
                    surf.point.y - ballR * BALL_CONTACT_LIFT_FACTOR - BounceBall.height(t = u, arcPx = arc)
                )
                val r = 2.6f * d * surf.scale
                val hopDistance = max(0, idx - max(0, phase.to))
                val opacity = max(0.35f, 0.88f - hopDistance * 0.16f)

                drawCircle(
                    color = Color.Black.copy(alpha = (0.14f * opacity).coerceIn(0f, 1f)),
                    radius = r * 1.2f,
                    center = Offset(surf.point.x, y)
                )
                drawCircle(
                    color = Color.White.copy(alpha = opacity.coerceIn(0f, 1f)),
                    radius = r,
                    center = Offset(surf.point.x, y)
                )
            }
        }
    }

    // Ball surface point, perspective scale, and bounce offset (freezes mid-arc when paused)
    val ballSpec: GroupHitSpec
    val bounceOffset: Float
    when {
        isWaitingAtPendingNote -> {
            val targetIdx = (nextPendingGroupIndex ?: max(0, phase.to)).coerceIn(0, groups.lastIndex)
            ballSpec = hitSpecForGroup(groups[targetIdx], proj, d)
            bounceOffset = (abs(sin(nowSec * 3.8)) * 9.0).toFloat() * d
        }
        phase.from < 0 -> {
            ballSpec = hitSpecForGroup(groups[0], proj, d)
            val arc = BounceBall.arcHeight(
                gapBeats = max(0.5, groups[0].beat),
                pxPerBeat = proj.pxPerBeat,
                density = d
            ) * 0.65f
            bounceOffset = BounceBall.height(t = phase.t, arcPx = arc)
        }
        phase.from == phase.to -> {
            ballSpec = hitSpecForGroup(groups[phase.from.coerceIn(0, groups.lastIndex)], proj, d)
            bounceOffset = 0f
        }
        else -> {
            val g0 = groups[phase.from]
            val g1 = groups[phase.to]
            val spec0 = hitSpecForGroup(g0, proj, d)
            val spec1 = hitSpecForGroup(g1, proj, d)
            ballSpec = GroupHitSpec.interpolated(spec0, spec1, phase.t.toFloat())
            val gap = max(0.25, g1.beat - g0.beat)
            val arc = BounceBall.arcHeight(gapBeats = gap, pxPerBeat = proj.pxPerBeat, density = d)
            bounceOffset = BounceBall.height(t = phase.t, arcPx = arc)
        }
    }

    val ballSurface = hitSurfaceCenter(beat = currentBeat, currentBeat = currentBeat, spec = ballSpec, proj = proj)
    val ballScale = ballSurface.scale
    val baseTopY = ballSurface.point.y
    val ballX = ballSurface.point.x
    val ballRadius = 11.5f * d * ballScale
    val ballY = max(ballRadius + 6f * d, baseTopY - bounceOffset - ballRadius * BALL_CONTACT_LIFT_FACTOR)

    // Contact shadow ellipse centered on the exact top-face landing point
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
            radius = ballRadius * 1.20f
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

// -----------------------------------------------------------------------------
// Bottom Minimap & Sky-Tier Particles / Judgements
// -----------------------------------------------------------------------------

private fun DrawScope.drawMinimap(
    groups: List<HighwayGroup>,
    results: Map<Int, HitGrade>,
    currentBeat: Double,
    totalBeats: Double,
    slab: BoardSlab
) {
    val d = density
    val padX = 20f * d
    val w = max(40f * d, size.width - padX * 2f)
    val barH = 10f * d
    val slabBottom = slab.bottomY + 12f * d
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
    val fillW = w * progress
    if (fillW >= 1f * d) {
        drawRoundRect(
            color = GuitarTheme.primary.copy(alpha = 0.45f),
            topLeft = Offset(padX, barY),
            size = Size(fillW, barH),
            cornerRadius = cr
        )
    }

    // Capsule end padding + adaptive tick width so dense songs never smear outside rounded caps
    val endInset = max(4f * d, barH * 0.5f)
    val trackSpan = max(1f, w - endInset * 2f)
    val tickW = ((trackSpan / max(1, groups.size).toFloat()) * 0.62f).coerceIn(2.0f * d, 4.0f * d)
    val tickHalfW = tickW * 0.5f

    for (group in groups) {
        val frac = (group.beat / denom).coerceIn(0.0, 1.0).toFloat()
        val segX = padX + endInset + trackSpan * frac
        val grade = group.noteIds.firstOrNull()?.let { results[it] }
        val tickColor = when (grade) {
            HitGrade.PERFECT, HitGrade.GOOD -> GuitarTheme.mint
            HitGrade.MISS -> Color.Gray.copy(alpha = 0.55f)
            null -> HIGHWAY_LANE_COLORS[group.colorIndex % HIGHWAY_LANE_COLORS.size]
        }
        drawRoundRect(
            color = tickColor,
            topLeft = Offset(segX - tickHalfW, barY - 2f * d),
            size = Size(tickW, barH + 4f * d),
            cornerRadius = CornerRadius(tickHalfW, tickHalfW)
        )
    }

    val cursorX = padX + endInset + trackSpan * progress
    drawRoundRect(
        color = Color.White,
        topLeft = Offset(cursorX - 3f * d, barY - 4f * d),
        size = Size(6f * d, barH + 8f * d),
        cornerRadius = CornerRadius(3f * d, 3f * d)
    )
}

private fun DrawScope.drawParticlesAndJudgements(
    particles: List<HighwayParticle>,
    judgements: List<HighwayJudgement>,
    currentBeat: Double,
    nowSec: Double,
    proj: HighwayProjection,
    slab: BoardSlab,
    paints: HighwayTextPaints
) {
    val d = density
    val hitEndpoints = hitLineEndpoints(proj = proj, currentBeat = currentBeat, slab = slab)
    val hitSpanY = max(1f, hitEndpoints.bottom.y - hitEndpoints.top.y)

    for (p in particles) {
        val dt = nowSec - p.createdAtSec
        if (dt < 0.0 || dt >= PARTICLE_LIFETIME_SEC) continue
        val progress = (dt / PARTICLE_LIFETIME_SEC).toFloat()
        val stringY = proj.laneYForString(p.string)
        val u = (stringY - hitEndpoints.top.y) / hitSpanY
        val hitXAtString = hitEndpoints.top.x + (hitEndpoints.bottom.x - hitEndpoints.top.x) * u
        val s = proj.scaleForString(p.string)
        val lift = 10f * d * s
        val dtF = dt.toFloat()
        val px = hitXAtString + p.velocityDpX * d * dtF * s
        val py = (stringY - lift) + p.velocityDpY * d * dtF * s + (120f * d * dtF * dtF)
        val r = 4.5f * d * (1f - progress) * s
        if (r > 0.2f) {
            drawCircle(
                color = p.color.copy(alpha = (1f - progress).coerceIn(0f, 1f)),
                radius = r,
                center = Offset(px, py)
            )
        }
    }

    // Render ONLY the latest active judgement pill in a dedicated sky band strictly
    // between the top HUD floor and the "Ô nhịp N" bar label row — zero overlap with either!
    val latestJudgement = judgements.lastOrNull {
        val dt = nowSec - it.createdAtSec
        dt >= 0.0 && dt < JUDGEMENT_LIFETIME_SEC
    }
    if (latestJudgement != null) {
        val dt = nowSec - latestJudgement.createdAtSec
        val fadeProgress = max(0.0, (dt - 0.30) / 0.40)
        val alpha = (1.0 - fadeProgress * fadeProgress).toFloat().coerceIn(0f, 1f)

        val isShortStage = size.height < 460f * d
        val isMediumStage = size.height < 500f * d
        val pillW = 82f * d
        val pillH = (if (isShortStage) 24f else 26f) * d
        val halfH = pillH * 0.5f
        val hudFloorY = (if (isMediumStage) 52f else 80f) * d
        val barLabelTopY = barLabelCenterY(proj, d) - 8f * d

        val minCenterY = hudFloorY + halfH + 2f * d
        val maxCenterY = max(minCenterY, barLabelTopY - halfH - 4f * d)
        val startY = min(maxCenterY, barLabelTopY - halfH - (if (isMediumStage) 5f else 14f) * d)
        val drift = (if (isMediumStage) 9f else 14f) * d
        val y = max(minCenterY, startY - (dt.toFloat() / JUDGEMENT_LIFETIME_SEC.toFloat()) * drift)

        val minPillX = 72f * d + pillW * 0.5f
        val maxPillX = max(minPillX, size.width - 180f * d)
        val x = (hitEndpoints.top.x + 20f * d).coerceIn(minPillX, maxPillX)

        val pillTopLeft = Offset(x - pillW * 0.5f, y - halfH)
        val pillCr = CornerRadius(halfH, halfH)

        drawRoundRect(
            color = Color.White.copy(alpha = (0.96f * alpha).coerceIn(0f, 1f)),
            topLeft = pillTopLeft,
            size = Size(pillW, pillH),
            cornerRadius = pillCr
        )
        drawRoundRect(
            color = latestJudgement.color.copy(alpha = (0.38f * alpha).coerceIn(0f, 1f)),
            topLeft = pillTopLeft,
            size = Size(pillW, pillH),
            cornerRadius = pillCr,
            style = Stroke(width = 1.5f * d)
        )

        paints.judgementPaint.textSize = 13.5f * d
        paints.judgementPaint.color = latestJudgement.color.copy(alpha = alpha).toArgb()
        val textShift = (paints.judgementPaint.descent() + paints.judgementPaint.ascent()) * 0.5f
        drawContext.canvas.nativeCanvas.drawText(
            latestJudgement.text,
            x,
            y - textShift,
            paints.judgementPaint
        )
    }
}
