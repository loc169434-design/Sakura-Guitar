package com.loctandev.sakuraguitar.core.progression

import com.loctandev.sakuraguitar.core.audio.LiveTutorEngine
import kotlin.math.abs
import kotlin.math.roundToInt

enum class HitGrade {
    PERFECT, GOOD, NEAR_MISS, MISS;

    companion object {
        // The scorer already checked the outer -150/+250 ms window.
        fun matched(offsetMs: Double) = when {
            abs(offsetMs) < 80.0 - 1e-7 -> PERFECT
            offsetMs < LiveTutorEngine.TIMING_EARLY_THRESHOLD_MS - 1e-7 ||
                offsetMs > LiveTutorEngine.TIMING_LATE_THRESHOLD_MS + 1e-7 -> NEAR_MISS
            else -> GOOD
        }
    }
}

enum class PracticeIssue { MISSED, EARLY, LATE, STRUM }

data class BarFeedback(val bar: Int, val issue: PracticeIssue, val count: Int, val total: Int)

/** One expected attack, irrespective of how many strings sound together. */
data class PlayStroke(
    val beat: Double,
    val bar: Int,
    val grade: HitGrade,
    val offsetMs: Double?,
    val directionMatched: Boolean?,
    val segment: Int,
    val phrase: Int = 0
) {
    val timingIssue: PracticeIssue?
        get() = when {
            grade == HitGrade.MISS -> PracticeIssue.MISSED
            offsetMs == null || grade == HitGrade.PERFECT -> null
            offsetMs < 0 -> PracticeIssue.EARLY
            else -> PracticeIssue.LATE
        }
}

data class PlayAlongResult(
    val strokes: List<PlayStroke>,
    val maxCombo: Int,
    val accuracy: Double,
    val noteCount: Int,
    val isScored: Boolean = true
) {
    val total = strokes.size
    val waitHits = strokes.count { it.offsetMs == null && it.grade != HitGrade.MISS }
    val perfect = strokes.count { it.offsetMs != null && it.grade == HitGrade.PERFECT }
    val good = strokes.count { it.offsetMs != null && it.grade == HitGrade.GOOD }
    val nearMiss = strokes.count { it.offsetMs != null && it.grade == HitGrade.NEAR_MISS }
    val miss = strokes.count { it.grade == HitGrade.MISS }
    val matchedStrumDirections = strokes.count { it.directionMatched == true }
    val checkedStrumDirections = strokes.count { it.directionMatched != null }
    val stars = when {
        !isScored -> 0
        accuracy >= 0.90 -> 3
        accuracy >= 0.75 -> 2
        accuracy >= 0.50 -> 1
        else -> 0
    }

    val smoothness: Int? = if (isScored) measureSmoothness(strokes) else null
    val focusBars = strokes.groupBy { it.bar }.mapNotNull { (bar, items) ->
        val issues = items.mapNotNull { it.timingIssue } +
            items.filter { it.directionMatched == false }.map { PracticeIssue.STRUM }
        val main = issues.groupingBy { it }.eachCount().maxByOrNull { it.value }
            ?: return@mapNotNull null
        BarFeedback(bar, main.key, main.value, items.size)
    }.sortedWith(compareByDescending<BarFeedback> { it.count }
        .thenBy { it.total }.thenBy { it.bar }).take(3)

    companion object {
        fun combine(phrases: List<PlayAlongResult>): PlayAlongResult {
            val notes = phrases.sumOf { it.noteCount }
            val scored = phrases.all { it.isScored }
            return PlayAlongResult(
                strokes = if (scored) phrases.flatMapIndexed { index, phrase ->
                    phrase.strokes.map { it.copy(phrase = index) }
                } else emptyList(),
                maxCombo = phrases.maxOfOrNull { it.maxCombo } ?: 0,
                accuracy = phrases.sumOf { it.accuracy * it.noteCount } / notes.coerceAtLeast(1),
                noteCount = notes,
                isScored = scored
            )
        }

        // Difference of offsets = played interval minus written interval, including syncopation.
        // Ignore boundaries (pause, speed change, new phrase) and never bridge a missing beat.
        private fun measureSmoothness(strokes: List<PlayStroke>): Int? {
            val intervals = strokes.zipWithNext { a, b ->
                if (a.phrase != b.phrase || a.segment != b.segment || a.offsetMs == null || b.offsetMs == null ||
                    b.beat <= a.beat) null
                else abs(b.offsetMs - a.offsetMs)
            }.filterNotNull()
            if (intervals.size < 2) return null
            val regularity = intervals.map { (1.0 - it / 160.0).coerceAtLeast(0.0) }.average()
            val timed = strokes.count { it.offsetMs != null }
            val misses = strokes.count { it.grade == HitGrade.MISS }
            return (100 * regularity * timed / (timed + misses)).roundToInt()
        }
    }
}
