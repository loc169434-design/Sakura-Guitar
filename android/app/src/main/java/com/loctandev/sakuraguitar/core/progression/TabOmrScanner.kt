package com.loctandev.sakuraguitar.core.progression

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import android.os.ParcelFileDescriptor
import com.loctandev.sakuraguitar.core.audio.GuitarTuning
import com.loctandev.sakuraguitar.core.model.GuitarLesson
import com.loctandev.sakuraguitar.core.model.GuitarNote
import com.loctandev.sakuraguitar.core.model.TabEvent
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.util.UUID
import kotlin.math.abs
import kotlin.math.roundToInt

enum class OmrScanMode(val title: String) {
    AUTO("Tự động"),
    TAB("Tab"),
    SHEET("Khuông")
}

data class OmrOverlayBox(
    val pageIndex: Int,
    val x: Double,
    val y: Double,
    val width: Double,
    val height: Double,
    val label: String,
    val confidence: Float,
    val startTick: Int
)

data class OmrScanResult(
    val lesson: GuitarLesson,
    val sourceKind: String,
    val warnings: List<String>,
    val overlayBoxes: List<OmrOverlayBox>
)

data class DetectedStaff(
    val lineYs: List<Double>,
    val spacing: Double,
    val left: Int,
    val right: Int,
    val slope: Double = 0.0,
    val referenceX: Double = 0.0
) {
    val lineCount: Int
        get() = lineYs.size

    fun stringIndexForY(y: Double, x: Double? = null, toleranceFactor: Double = 0.72): Int? {
        if (lineYs.size != 6) return null
        val yShift = x?.let { slope * (it - referenceX) } ?: 0.0
        var bestIdx = 0
        var bestDist = Double.MAX_VALUE
        lineYs.forEachIndexed { idx, ly ->
            val d = abs(y - (ly + yShift))
            if (d < bestDist) {
                bestDist = d
                bestIdx = idx
            }
        }
        return if (bestDist <= spacing * toleranceFactor) bestIdx + 1 else null
    }

    fun staffNoteMidiForY(y: Double, x: Double? = null): Int? {
        if (lineYs.size != 5) return null
        val yShift = x?.let { slope * (it - referenceX) } ?: 0.0
        val bottomLineY = lineYs[4] + yShift // Treble staff bottom line = E4 (written MIDI 64, guitar sounds octave lower = 52)
        val halfSpace = maxOf(2.0, spacing * 0.5)
        val stepFromBottom = ((bottomLineY - y) / halfSpace).roundToInt()
        if (stepFromBottom !in -5..14) return null
        // Diatonic steps relative to E4 (sounding E3 = MIDI 52 on guitar)
        val cMajorSemitones = intArrayOf(0, 2, 4, 5, 7, 9, 11)
        val baseDiatonicIndex = 2 + stepFromBottom // E is index 2 in C major (C=0, D=1, E=2)
        val octaveShift = Math.floorDiv(baseDiatonicIndex, 7)
        val degree = Math.floorMod(baseDiatonicIndex, 7)
        return (48 + octaveShift * 12 + cMajorSemitones[degree]).coerceIn(40, 84)
    }
}

data class GrayscalePageRaster(
    val width: Int,
    val height: Int,
    val pixels: IntArray, // 0..255, normalized dark ink (<128) on bright paper (>=160)
    val wasInverted: Boolean
)

class TabOmrScanner(private val context: Context? = null) {
    suspend fun scanUri(
        ctx: Context,
        uri: Uri,
        title: String = "Tab đã quét",
        mode: OmrScanMode = OmrScanMode.AUTO
    ): GuitarLesson = scanUriDetailed(ctx, uri, title, mode).lesson

    suspend fun scanUri(
        uri: Uri,
        title: String = "Tab đã quét",
        mode: OmrScanMode = OmrScanMode.AUTO
    ): GuitarLesson {
        val ctx = context ?: throw IllegalStateException("Context required to read content Uri")
        return scanUriDetailed(ctx, uri, title, mode).lesson
    }

    suspend fun scanUriDetailed(
        ctx: Context,
        uri: Uri,
        title: String = "Tab đã quét",
        mode: OmrScanMode = OmrScanMode.AUTO
    ): OmrScanResult = withContext(Dispatchers.Default) {
        val mimeType = ctx.contentResolver.getType(uri)?.lowercase().orEmpty()
        val isPdf = mimeType.contains("pdf") || uri.toString().lowercase().endsWith(".pdf")
        val bitmaps = if (isPdf) {
            decodePdfPages(ctx, uri)
        } else {
            listOfNotNull(decodeBitmap(ctx, uri))
        }
        if (bitmaps.isEmpty()) {
            throw IllegalArgumentException("Không mở được tệp ảnh hoặc PDF. Hãy thử chọn ảnh rõ nét hơn.")
        }
        try {
            val rasters = bitmaps.mapNotNull { bitmapToGrayscaleRaster(it) }
            scanRasters(rasters = rasters, title = title, mode = mode)
        } finally {
            bitmaps.forEach { runCatching { it.recycle() } }
        }
    }

    suspend fun scanBitmap(
        bitmap: Bitmap,
        title: String = "Tab đã quét",
        mode: OmrScanMode = OmrScanMode.AUTO
    ): GuitarLesson = withContext(Dispatchers.Default) {
        val raster = bitmapToGrayscaleRaster(bitmap)
            ?: throw IllegalArgumentException("Ảnh quá nhỏ để nhận dạng tab hoặc khuông nhạc.")
        scanRasters(rasters = listOf(raster), title = title, mode = mode).lesson
    }

    fun scanRasters(
        rasters: List<GrayscalePageRaster>,
        title: String = "Tab đã quét",
        mode: OmrScanMode = OmrScanMode.AUTO
    ): OmrScanResult {
        if (rasters.isEmpty()) {
            throw IllegalArgumentException("Không tìm thấy trang nhạc hợp lệ.")
        }

        if (mode == OmrScanMode.TAB || mode == OmrScanMode.AUTO) {
            val tabAttempt = recognizeTabPages(rasters, title)
            if (tabAttempt != null && tabAttempt.lesson.events.isNotEmpty()) {
                return tabAttempt
            }
            if (mode == OmrScanMode.TAB) {
                throw IllegalArgumentException("Không tìm thấy 6 dòng Tab rõ ràng. Hãy chụp thẳng và đủ sáng.")
            }
        }

        val sheetAttempt = recognizeSheetPages(rasters, title)
        if (sheetAttempt != null && sheetAttempt.lesson.events.isNotEmpty()) {
            return sheetAttempt
        }
        throw IllegalArgumentException("Không tìm thấy tab hoặc khuông nhạc rõ. Hãy chụp thẳng, đủ sáng.")
    }

    private fun recognizeTabPages(
        rasters: List<GrayscalePageRaster>,
        title: String
    ): OmrScanResult? {
        val mergedEvents = mutableListOf<TabEvent>()
        val mergedBoxes = mutableListOf<OmrOverlayBox>()
        val warnings = mutableListOf<String>()
        var runningTick = 0
        var anyInverted = false

        rasters.forEachIndexed { pageIndex, raster ->
            if (raster.wasInverted) anyInverted = true
            val staffs = findLineGroups(raster, expectedLineCount = 6)
            for (staff in staffs) {
                val blobs = findForegroundGlyphsOnStaff(raster, staff)
                if (blobs.isEmpty()) continue

                val clusterTol = maxOf(4.0, staff.spacing * 0.85)
                val clusters = mutableListOf<MutableList<GlyphBlob>>()
                for (blob in blobs.sortedBy { it.centerX }) {
                    val last = clusters.lastOrNull()
                    if (last != null) {
                        val anchorX = last.map { it.centerX }.average()
                        if (abs(blob.centerX - anchorX) <= clusterTol) {
                            last.add(blob)
                            continue
                        }
                    }
                    clusters.add(mutableListOf(blob))
                }

                val gaps = (0 until maxOf(0, clusters.size - 1)).mapNotNull { k ->
                    val dx = clusters[k + 1].map { it.centerX }.average() -
                        clusters[k].map { it.centerX }.average()
                    if (dx > staff.spacing * 0.35) dx else null
                }.sorted()
                val medianGap = if (gaps.isEmpty()) {
                    maxOf(12.0, staff.spacing * 2.2)
                } else {
                    maxOf(8.0, gaps[gaps.size / 2])
                }

                clusters.forEachIndexed { idx, group ->
                    if (mergedEvents.size >= 1024 || runningTick >= 16 * 64) return@forEachIndexed
                    val currX = group.map { it.centerX }.average()
                    val durationTicks = if (idx + 1 < clusters.size) {
                        val nextX = clusters[idx + 1].map { it.centerX }.average()
                        val ratio = maxOf(0.25, (nextX - currX) / medianGap)
                        snapTicks(ratio * 4.0)
                    } else {
                        4
                    }

                    val byString = linkedMapOf<Int, GlyphBlob>()
                    for (g in group) {
                        val s = staff.stringIndexForY(g.centerY, g.centerX) ?: continue
                        val existing = byString[s]
                        if (existing == null || g.confidence > existing.confidence) {
                            byString[s] = g
                        }
                    }

                    val notes = mutableListOf<GuitarNote>()
                    for ((stringNum, glyph) in byString.entries.sortedBy { it.key }) {
                        mergedBoxes.add(
                            OmrOverlayBox(
                                pageIndex = pageIndex,
                                x = glyph.minX.toDouble() / raster.width.toDouble(),
                                y = glyph.minY.toDouble() / raster.height.toDouble(),
                                width = glyph.width.toDouble() / raster.width.toDouble(),
                                height = glyph.height.toDouble() / raster.height.toDouble(),
                                label = if (glyph.isMuted) "x" else glyph.fret.toString(),
                                confidence = glyph.confidence,
                                startTick = runningTick
                            )
                        )
                        if (!glyph.isMuted) {
                            notes.add(GuitarNote(string = stringNum, fret = glyph.fret.coerceIn(0, 24)))
                        }
                    }

                    if (notes.isNotEmpty()) {
                        mergedEvents.add(
                            TabEvent(
                                startTick = runningTick,
                                durationTick = durationTicks,
                                notes = notes,
                                chord = null,
                                stroke = if (notes.size >= 4) "d" else null
                            )
                        )
                        runningTick += durationTicks
                    }
                }
            }
        }

        if (mergedEvents.isEmpty()) return null
        if (anyInverted) warnings.add("Đã tự đảo màu nền tối để nhận dạng.")
        warnings.add("Nhịp được ước lượng tự động từ khoảng cách ngang; hãy nghe thử ở tốc độ chậm.")

        val cleanTitle = title.trim().ifEmpty { "Tab đã quét" }
        val lesson = GuitarLesson(
            id = "import-${UUID.randomUUID().toString().lowercase()}",
            title = cleanTitle,
            track = "Cơ bản",
            detail = "${mergedEvents.size} nốt/hợp âm · Tab nhận dạng trên máy",
            coaching = "Nghe thử tốc độ chậm 50–75% và luyện từng ô nhịp trên bàn tay 3D.",
            tempo = 92,
            ticksPerBeat = 4,
            meter = listOf(4, 4),
            tuningMidiByStringFromSixToOne = GuitarTuning.STANDARD.pitches,
            events = mergedEvents,
            unit = "imported",
            skills = listOf("tabReading"),
            stage = 1
        )
        return OmrScanResult(
            lesson = lesson,
            sourceKind = "tab",
            warnings = warnings,
            overlayBoxes = mergedBoxes
        )
    }

    private fun recognizeSheetPages(
        rasters: List<GrayscalePageRaster>,
        title: String
    ): OmrScanResult? {
        val slices = mutableListOf<FretMapper.MidiTabSlice>()
        val boxes = mutableListOf<OmrOverlayBox>()
        var runningTick = 0

        rasters.forEachIndexed { pageIndex, raster ->
            val staffs = findLineGroups(raster, expectedLineCount = 5)
            for (staff in staffs) {
                val blobs = findNoteheadsOnFiveLineStaff(raster, staff)
                if (blobs.isEmpty()) continue
                val sorted = blobs.sortedBy { it.centerX }
                for (blob in sorted) {
                    if (slices.size >= 512) break
                    val midi = staff.staffNoteMidiForY(blob.centerY, blob.centerX) ?: continue
                    slices.add(
                        FretMapper.MidiTabSlice(
                            startTick = runningTick,
                            durationTick = 4,
                            midis = listOf(midi)
                        )
                    )
                    boxes.add(
                        OmrOverlayBox(
                            pageIndex = pageIndex,
                            x = blob.minX.toDouble() / raster.width.toDouble(),
                            y = blob.minY.toDouble() / raster.height.toDouble(),
                            width = blob.width.toDouble() / raster.width.toDouble(),
                            height = blob.height.toDouble() / raster.height.toDouble(),
                            label = com.loctandev.sakuraguitar.core.model.Pitch.letter(midi),
                            confidence = blob.confidence,
                            startTick = runningTick
                        )
                    )
                    runningTick += 4
                }
            }
        }

        val events = FretMapper.tab(slices, GuitarTuning.STANDARD.pitches)
        if (events.isEmpty()) return null
        val cleanTitle = title.trim().ifEmpty { "Khuông nhạc đã quét" }
        val lesson = GuitarLesson(
            id = "import-${UUID.randomUUID().toString().lowercase()}",
            title = cleanTitle,
            track = "Cơ bản",
            detail = "${events.size} nốt · Chuyển tự động từ khuông sang Tab",
            coaching = "Các nốt khuông nhạc đã được tối ưu sang thế bấm đầu bằng thuật toán Viterbi.",
            tempo = 88,
            ticksPerBeat = 4,
            meter = listOf(4, 4),
            tuningMidiByStringFromSixToOne = GuitarTuning.STANDARD.pitches,
            events = events,
            unit = "imported",
            skills = listOf("sheetReading", "tabReading"),
            stage = 1
        )
        return OmrScanResult(
            lesson = lesson,
            sourceKind = "sheet",
            warnings = listOf("Đã chuyển khuông nhạc sang Tab thế bấm đầu tự động."),
            overlayBoxes = boxes
        )
    }

    private data class GlyphBlob(
        val minX: Int,
        val minY: Int,
        val maxX: Int,
        val maxY: Int,
        val fret: Int,
        val isMuted: Boolean,
        val confidence: Float
    ) {
        val width: Int get() = maxX - minX + 1
        val height: Int get() = maxY - minY + 1
        val centerX: Double get() = (minX + maxX) * 0.5
        val centerY: Double get() = (minY + maxY) * 0.5
    }

    private fun findForegroundGlyphsOnStaff(
        raster: GrayscalePageRaster,
        staff: DetectedStaff
    ): List<GlyphBlob> {
        val w = raster.width
        val h = raster.height
        val s = staff.spacing
        val topY = (staff.lineYs.first() - s * 1.1).toInt().coerceIn(0, h - 1)
        val botY = (staff.lineYs.last() + s * 1.1).toInt().coerceIn(0, h - 1)
        val leftX = (staff.left + (s * 1.4).toInt()).coerceIn(0, w - 1)
        val rightX = (staff.right - (s * 0.4).toInt()).coerceIn(0, w - 1)
        if (rightX <= leftX + 8 || botY <= topY + 8) return emptyList()

        // Mask out thin horizontal staff lines so fret digits stand out as isolated connected components
        val subW = rightX - leftX + 1
        val subH = botY - topY + 1
        val fg = BooleanArray(subW * subH)
        for (y in topY..botY) {
            for (x in leftX..rightX) {
                val p = raster.pixels[y * w + x]
                if (p < 142) {
                    val up = raster.pixels[maxOf(0, y - 3) * w + x]
                    val dn = raster.pixels[minOf(h - 1, y + 3) * w + x]
                    val isThinStaffLine = (up - p >= 26 && dn - p >= 26)
                    if (!isThinStaffLine) {
                        fg[(y - topY) * subW + (x - leftX)] = true
                    }
                }
            }
        }

        return extractBlobs(fg, subW, subH, leftX, topY, staff, raster)
    }

    private fun findNoteheadsOnFiveLineStaff(
        raster: GrayscalePageRaster,
        staff: DetectedStaff
    ): List<GlyphBlob> {
        val w = raster.width
        val h = raster.height
        val s = staff.spacing
        val topY = (staff.lineYs.first() - s * 2.2).toInt().coerceIn(0, h - 1)
        val botY = (staff.lineYs.last() + s * 2.2).toInt().coerceIn(0, h - 1)
        val leftX = (staff.left + (s * 2.2).toInt()).coerceIn(0, w - 1)
        val rightX = (staff.right - (s * 0.5).toInt()).coerceIn(0, w - 1)
        if (rightX <= leftX + 8 || botY <= topY + 8) return emptyList()

        val subW = rightX - leftX + 1
        val subH = botY - topY + 1
        val fg = BooleanArray(subW * subH)
        for (y in topY..botY) {
            for (x in leftX..rightX) {
                val p = raster.pixels[y * w + x]
                if (p < 130) {
                    val up = raster.pixels[maxOf(0, y - 3) * w + x]
                    val dn = raster.pixels[minOf(h - 1, y + 3) * w + x]
                    if (!(up - p >= 28 && dn - p >= 28)) {
                        fg[(y - topY) * subW + (x - leftX)] = true
                    }
                }
            }
        }
        return extractBlobs(fg, subW, subH, leftX, topY, staff, raster)
    }

    private fun extractBlobs(
        fg: BooleanArray,
        subW: Int,
        subH: Int,
        offsetX: Int,
        offsetY: Int,
        staff: DetectedStaff,
        raster: GrayscalePageRaster
    ): List<GlyphBlob> {
        val visited = BooleanArray(fg.size)
        val queue = IntArray(fg.size)
        val blobs = mutableListOf<GlyphBlob>()
        val minDim = maxOf(3, (staff.spacing * 0.36).roundToInt())
        val maxH = maxOf(minDim + 4, (staff.spacing * 1.65).roundToInt())
        val maxW = maxOf(minDim + 4, (staff.spacing * 2.10).roundToInt())

        for (sy in 0 until subH) {
            for (sx in 0 until subW) {
                val startIdx = sy * subW + sx
                if (!fg[startIdx] || visited[startIdx]) continue
                var head = 0
                var tail = 0
                queue[tail++] = startIdx
                visited[startIdx] = true

                var minX = sx
                var maxX = sx
                var minY = sy
                var maxY = sy
                var area = 0

                while (head < tail) {
                    val curr = queue[head++]
                    val cy = curr / subW
                    val cx = curr % subW
                    area += 1
                    if (cx < minX) minX = cx
                    if (cx > maxX) maxX = cx
                    if (cy < minY) minY = cy
                    if (cy > maxY) maxY = cy

                    for (dy in -1..1) {
                        val ny = cy + dy
                        if (ny !in 0 until subH) continue
                        for (dx in -1..1) {
                            val nx = cx + dx
                            if (nx !in 0 until subW) continue
                            val nIdx = ny * subW + nx
                            if (fg[nIdx] && !visited[nIdx]) {
                                visited[nIdx] = true
                                queue[tail++] = nIdx
                            }
                        }
                    }
                }

                val bw = maxX - minX + 1
                val bh = maxY - minY + 1
                // Reject vertical barlines (spanning >= 3.2 * spacing) and tiny dust specks
                if (bh in minDim..maxH && bw in 2..maxW && area >= minDim * 2) {
                    val pageMinX = offsetX + minX
                    val pageMinY = offsetY + minY
                    val pageMaxX = offsetX + maxX
                    val pageMaxY = offsetY + maxY
                    val (fret, isMuted, conf) = classifyDigitFeatures(
                        raster = raster,
                        minX = pageMinX,
                        minY = pageMinY,
                        maxX = pageMaxX,
                        maxY = pageMaxY
                    )
                    blobs.add(
                        GlyphBlob(
                            minX = pageMinX,
                            minY = pageMinY,
                            maxX = pageMaxX,
                            maxY = pageMaxY,
                            fret = fret,
                            isMuted = isMuted,
                            confidence = conf
                        )
                    )
                }
            }
        }
        return blobs
    }

    /**
     * Structural topological & zoning classifier for printed TAB fret digits (0..12, x)
     * using aspect ratio, center-cavity brightness, and quadrant ink density.
     */
    private fun classifyDigitFeatures(
        raster: GrayscalePageRaster,
        minX: Int,
        minY: Int,
        maxX: Int,
        maxY: Int
    ): Triple<Int, Boolean, Float> {
        val bw = (maxX - minX + 1).coerceAtLeast(1)
        val bh = (maxY - minY + 1).coerceAtLeast(1)
        val aspect = bw.toDouble() / bh.toDouble()

        // Very narrow vertical stem -> '1'
        if (aspect < 0.44) {
            return Triple(1, false, 0.86f)
        }

        // Wide double-digit box ('10' or '12') -> split left '1' and right digit
        if (aspect > 1.18 && bw >= 8) {
            val midSplit = minX + (bw * 0.42).roundToInt()
            val (rightDigit, _, rightConf) = classifyDigitFeatures(raster, midSplit, minY, maxX, maxY)
            return Triple((10 + rightDigit).coerceIn(10, 15), false, rightConf * 0.85f)
        }

        var topLeft = 0
        var topRight = 0
        var botLeft = 0
        var botRight = 0
        var centerInk = 0
        var centerCount = 0
        var totalInk = 0
        val totalPixels = bw * bh

        for (y in minY..maxY) {
            val ny = (y - minY).toDouble() / maxOf(1, bh - 1).toDouble()
            for (x in minX..maxX) {
                val nx = (x - minX).toDouble() / maxOf(1, bw - 1).toDouble()
                val dark = raster.pixels[y * raster.width + x] < 145
                if (dark) {
                    totalInk += 1
                    if (ny < 0.5) {
                        if (nx < 0.5) topLeft += 1 else topRight += 1
                    } else {
                        if (nx < 0.5) botLeft += 1 else botRight += 1
                    }
                }
                if (nx in 0.33..0.67 && ny in 0.33..0.67) {
                    centerCount += 1
                    if (dark) centerInk += 1
                }
            }
        }

        val centerFill = if (centerCount > 0) centerInk.toDouble() / centerCount.toDouble() else 0.5
        val fillRatio = totalInk.toDouble() / totalPixels.toDouble()

        // Hollow center oval -> '0'
        if (centerFill < 0.24 && fillRatio in 0.25..0.68) {
            return Triple(0, false, 0.88f)
        }
        // Diagonal cross with high center intersection and symmetric corners -> 'x' or '4'
        if (aspect in 0.75..1.15 && centerFill > 0.72 && fillRatio < 0.46 &&
            abs(topLeft - topRight) <= 2 && abs(botLeft - botRight) <= 2
        ) {
            return Triple(0, true, 0.74f)
        }

        return when {
            topRight > topLeft + 2 && botLeft >= botRight -> Triple(2, false, 0.80f)
            topRight >= topLeft && botRight > botLeft + 1 -> Triple(3, false, 0.79f)
            topLeft > topRight + 1 && botRight >= botLeft -> Triple(5, false, 0.77f)
            botLeft > topRight + 2 && centerFill >= 0.35 -> Triple(4, false, 0.75f)
            topRight > botLeft + 2 && fillRatio < 0.44 -> Triple(7, false, 0.75f)
            else -> Triple(0, false, 0.68f)
        }
    }

    fun findLineGroups(
        raster: GrayscalePageRaster,
        expectedLineCount: Int = 6
    ): List<DetectedStaff> {
        val w = raster.width
        val h = raster.height
        if (w < 64 || h < 48) return emptyList()

        val refX = w.toDouble() * 0.5
        val probeOffset = 4
        val isValley = ByteArray(w * h)

        for (y in probeOffset until (h - probeOffset)) {
            val rowStart = y * w
            val rUpA = (y - 3) * w
            val rUpB = (if (y - 5 >= 0) y - 5 else y - 4) * w
            val rDnA = (y + 3) * w
            val rDnB = (if (y + 5 < h) y + 5 else y + 4) * w
            for (x in 0 until w) {
                val p = raster.pixels[rowStart + x]
                val above = maxOf(raster.pixels[rUpA + x], raster.pixels[rUpB + x])
                val below = maxOf(raster.pixels[rDnA + x], raster.pixels[rDnB + x])
                if (above - p >= 9 && below - p >= 9) {
                    isValley[rowStart + x] = 1
                }
            }
        }

        val sampleCols = minOf(220, w)
        val colStep = maxOf(1, w / sampleCols)
        var bestSlope = 0.0
        var bestEnergy = -1.0
        var sVal = -0.028
        while (sVal <= 0.0285) {
            var energy = 0.0
            for (y in 0 until h) {
                var count = 0
                var sampled = 0
                var x = 0
                while (x < w) {
                    val sy = y + ((x.toDouble() - refX) * sVal).toInt()
                    if (sy in 0 until h) {
                        count += isValley[sy * w + x].toInt()
                    }
                    sampled += 1
                    x += colStep
                }
                val frac = count.toDouble() / maxOf(1, sampled).toDouble()
                if (frac >= 0.28) energy += frac * frac
            }
            if (energy > bestEnergy) {
                bestEnergy = energy
                bestSlope = sVal
            }
            sVal += 0.0035
        }

        data class CandidateRow(val y: Int, val count: Int, val left: Int, val right: Int)
        val minDarkCount = maxOf(24, (w.toDouble() * 0.25).toInt())
        val minRunRequired = maxOf(8, w / 30)
        val shearOffsets = IntArray(w) { x -> ((x.toDouble() - refX) * bestSlope).roundToInt() }
        val rawRows = mutableListOf<CandidateRow>()

        for (y in 0 until h) {
            var count = 0
            var firstX = -1
            var lastX = -1
            var maxRun = 0
            var run = 0
            for (x in 0 until w) {
                val sy = y + shearOffsets[x]
                val hit = sy in 0 until h && (
                    isValley[sy * w + x].toInt() != 0 ||
                        (sy > 0 && isValley[(sy - 1) * w + x].toInt() != 0) ||
                        (sy + 1 < h && isValley[(sy + 1) * w + x].toInt() != 0)
                    )
                if (hit) {
                    count += 1
                    if (firstX < 0) firstX = x
                    lastX = x
                    run += 1
                    if (run > maxRun) maxRun = run
                } else {
                    run = 0
                }
            }
            if (count >= minDarkCount && maxRun >= minRunRequired) {
                rawRows.add(CandidateRow(y, count, firstX, lastX))
            }
        }

        if (rawRows.size < expectedLineCount) return emptyList()

        data class DetectedLine(val y: Double, val left: Int, val right: Int)
        val mergeGap = (h / 200).coerceIn(2, 5)
        val lines = mutableListOf<DetectedLine>()
        var grpStart = 0
        while (grpStart < rawRows.size) {
            var grpEnd = grpStart
            while (grpEnd + 1 < rawRows.size && rawRows[grpEnd + 1].y - rawRows[grpEnd].y <= mergeGap) {
                grpEnd += 1
            }
            var weightSum = 0.0
            var ySum = 0.0
            var minL = w
            var maxR = 0
            for (k in grpStart..grpEnd) {
                val r = rawRows[k]
                val wt = r.count.toDouble()
                ySum += r.y.toDouble() * wt
                weightSum += wt
                minL = minOf(minL, r.left)
                maxR = maxOf(maxR, r.right)
            }
            lines.add(DetectedLine(ySum / maxOf(1.0, weightSum), minL, maxR))
            grpStart = grpEnd + 1
        }
        if (lines.size < expectedLineCount) return emptyList()

        val results = mutableListOf<DetectedStaff>()
        var i = 0
        val minSpacing = 6.0
        val maxSpacing = maxOf(40.0, h.toDouble() / 5.5)

        while (i + expectedLineCount - 1 < lines.size) {
            val group = lines.subList(i, i + expectedLineCount)
            val gaps = (0 until (expectedLineCount - 1)).map { group[it + 1].y - group[it].y }
            val minG = gaps.minOrNull() ?: 0.0
            val maxG = gaps.maxOrNull() ?: 1.0
            if (minG < minSpacing || maxG > maxSpacing || maxG / minG > 1.35) {
                i += 1
                continue
            }

            val widths = group.map { (it.right - it.left).toDouble() }
            val minW = widths.minOrNull() ?: 0.0
            val maxW = widths.maxOrNull() ?: 1.0
            if (minW < w.toDouble() * 0.25 || maxW / maxOf(1.0, minW) > 1.45) {
                i += 1
                continue
            }

            val sortedGaps = gaps.sorted()
            val spacing = sortedGaps[sortedGaps.size / 2]

            if (i + expectedLineCount < lines.size) {
                val extraGap = lines[i + expectedLineCount].y - group.last().y
                if (abs(extraGap - spacing) <= spacing * 0.25) {
                    i += 1
                    continue
                }
            }

            results.add(
                DetectedStaff(
                    lineYs = group.map { it.y },
                    spacing = spacing,
                    left = group.minOf { it.left },
                    right = group.maxOf { it.right },
                    slope = bestSlope,
                    referenceX = refX
                )
            )
            i += expectedLineCount
        }
        return results
    }

    private fun snapTicks(rawTicks: Double): Int {
        val allowed = intArrayOf(1, 2, 4, 6, 8, 12, 16)
        return allowed.minByOrNull { abs(it.toDouble() - rawTicks) } ?: 4
    }

    private fun decodeBitmap(ctx: Context, uri: Uri): Bitmap? {
        return ctx.contentResolver.openInputStream(uri)?.use { stream ->
            BitmapFactory.decodeStream(stream)
        }
    }

    private fun decodePdfPages(ctx: Context, uri: Uri): List<Bitmap> {
        val tempFile = File(ctx.cacheDir, "omr-scan-${System.currentTimeMillis()}.pdf")
        ctx.contentResolver.openInputStream(uri)?.use { input ->
            tempFile.outputStream().use { output -> input.copyTo(output) }
        } ?: return emptyList()

        val bitmaps = mutableListOf<Bitmap>()
        var pfd: ParcelFileDescriptor? = null
        var renderer: PdfRenderer? = null
        try {
            pfd = ParcelFileDescriptor.open(tempFile, ParcelFileDescriptor.MODE_READ_ONLY)
            renderer = PdfRenderer(pfd)
            val pageLimit = minOf(4, renderer.pageCount)
            for (pageIndex in 0 until pageLimit) {
                renderer.openPage(pageIndex).use { page ->
                    val scale = minOf(2.2f, 1800f / maxOf(1, maxOf(page.width, page.height)).toFloat())
                    val bmpW = maxOf(64, (page.width * scale).roundToInt())
                    val bmpH = maxOf(64, (page.height * scale).roundToInt())
                    val bitmap = Bitmap.createBitmap(bmpW, bmpH, Bitmap.Config.ARGB_8888)
                    val canvas = Canvas(bitmap)
                    canvas.drawColor(Color.WHITE)
                    page.render(bitmap, null, null, PdfRenderer.Page.RENDER_MODE_FOR_DISPLAY)
                    bitmaps.add(bitmap)
                }
            }
        } finally {
            runCatching { renderer?.close() }
            runCatching { pfd?.close() }
            runCatching { tempFile.delete() }
        }
        return bitmaps
    }

    companion object {
        fun bitmapToGrayscaleRaster(bitmap: Bitmap, maxDimension: Int = 1800): GrayscalePageRaster? {
            if (bitmap.width < 32 || bitmap.height < 32) return null
            val longest = maxOf(bitmap.width, bitmap.height)
            val scaled = if (longest > maxDimension) {
                val ratio = maxDimension.toDouble() / longest.toDouble()
                val nw = maxOf(32, (bitmap.width * ratio).roundToInt())
                val nh = maxOf(32, (bitmap.height * ratio).roundToInt())
                Bitmap.createScaledBitmap(bitmap, nw, nh, true)
            } else {
                bitmap
            }

            val w = scaled.width
            val h = scaled.height
            val argb = IntArray(w * h)
            scaled.getPixels(argb, 0, w, 0, 0, w, h)
            if (scaled !== bitmap) {
                runCatching { scaled.recycle() }
            }

            val gray = IntArray(w * h)
            var sum = 0L
            for (i in argb.indices) {
                val c = argb[i]
                val a = (c ushr 24) and 0xFF
                val r = (c ushr 16) and 0xFF
                val g = (c ushr 8) and 0xFF
                val b = c and 0xFF
                val lum = if (a < 32) {
                    255
                } else {
                    ((r * 77 + g * 150 + b * 29) shr 8).coerceIn(0, 255)
                }
                gray[i] = lum
                sum += lum.toLong()
            }

            val meanLum = sum.toDouble() / gray.size.toDouble()
            val inverted = meanLum < 110.0
            if (inverted) {
                for (i in gray.indices) {
                    gray[i] = 255 - gray[i]
                }
            }
            return GrayscalePageRaster(width = w, height = h, pixels = gray, wasInverted = inverted)
        }
    }
}
