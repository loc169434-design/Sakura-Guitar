package com.loctandev.sakuraguitar.core.progression

import com.loctandev.sakuraguitar.core.audio.ChordRecognizer
import com.loctandev.sakuraguitar.core.audio.StrumDirection
import com.loctandev.sakuraguitar.core.model.GuitarLesson
import com.loctandev.sakuraguitar.core.model.Hand3DPoseEngine
import kotlin.math.abs
import kotlin.math.ceil

data class PlayNote(
    val id: Int,
    val beat: Double,
    val beats: Double,
    val string: Int,
    val fret: Int,
    val finger: Int?,
    val midi: Int,
    val chordId: Int?,
    val stroke: String?
) {
    val chordID: Int?
        get() = chordId
}

data class PlayChordGroup(
    val id: Int,
    val name: String,
    val beat: Double,
    val stroke: String?,
    val noteIds: List<Int>,
    val pitchClasses: Set<Int>
) {
    val noteIDs: List<Int>
        get() = noteIds
}

data class PlayTrack(
    val notes: List<PlayNote>,
    val tempo: Int,
    val beatsPerBar: Double,
    val totalBeats: Double,
    val chords: Map<Int, PlayChordGroup>
) {
    constructor(lesson: GuitarLesson) : this(
        notes = buildTrackData(lesson).notes,
        tempo = lesson.tempo,
        beatsPerBar = buildTrackData(lesson).beatsPerBar,
        totalBeats = buildTrackData(lesson).totalBeats,
        chords = buildTrackData(lesson).chords
    )

    val barCount: Int
        get() = maxOf(1, ceil((totalBeats - 1e-6) / maxOf(1e-6, beatsPerBar)).toInt())

    fun guidedPhraseRanges(barsPerPhrase: Int = 2): List<IntRange> {
        val totalBars = barCount
        val step = maxOf(1, barsPerPhrase)
        val ranges = ArrayList<IntRange>()
        var start = 0
        while (start < totalBars) {
            val end = minOf(totalBars - 1, start + step - 1)
            ranges.add(start..end)
            start += step
        }
        return ranges
    }

    fun sliced(bars: IntRange): PlayTrack {
        val clampedLower = maxOf(0, bars.first)
        val clampedUpper = maxOf(clampedLower, bars.last)
        val startBeat = clampedLower.toDouble() * beatsPerBar
        val endBeat = (clampedUpper + 1).toDouble() * beatsPerBar

        val keptNotes = notes.mapNotNull { note ->
            if (note.beat >= startBeat - 1e-6 && note.beat < endBeat - 1e-6) {
                note.copy(beat = maxOf(0.0, note.beat - startBeat))
            } else {
                null
            }
        }
        val keptIds = keptNotes.mapTo(hashSetOf()) { it.id }

        val keptChords = linkedMapOf<Int, PlayChordGroup>()
        for ((id, group) in chords) {
            if (group.beat < startBeat - 1e-6 || group.beat >= endBeat - 1e-6) continue
            val filteredIds = group.noteIds.filter { keptIds.contains(it) }
            if (filteredIds.isEmpty()) continue
            keptChords[id] = group.copy(
                beat = maxOf(0.0, group.beat - startBeat),
                noteIds = filteredIds
            )
        }

        return PlayTrack(
            notes = keptNotes,
            tempo = tempo,
            beatsPerBar = beatsPerBar,
            totalBeats = maxOf(beatsPerBar, endBeat - startBeat),
            chords = keptChords
        )
    }

    private data class BuiltTrackData(
        val notes: List<PlayNote>,
        val beatsPerBar: Double,
        val totalBeats: Double,
        val chords: Map<Int, PlayChordGroup>
    )

    companion object {
        fun fromLesson(lesson: GuitarLesson): PlayTrack = PlayTrack(lesson)

        private fun buildTrackData(lesson: GuitarLesson): BuiltTrackData {
            val num = lesson.meter.getOrElse(0) { 4 }.toDouble()
            val den = lesson.meter.getOrElse(1) { 4 }.coerceAtLeast(1).toDouble()
            val beatsPerBar = num * 4.0 / den
            val tpb = lesson.ticksPerBeat.coerceAtLeast(1).toDouble()

            val builtNotes = mutableListOf<PlayNote>()
            val builtChords = linkedMapOf<Int, PlayChordGroup>()
            var nextId = 0
            var maxBeat = beatsPerBar

            lesson.events.forEachIndexed { eventIdx, event ->
                val beat = event.startTick.toDouble() / tpb
                val beats = event.durationTick.toDouble() / tpb
                maxBeat = maxOf(maxBeat, beat + beats)

                val isChordGroup = event.notes.count { !it.isMuted } > 1
                val groupId = if (isChordGroup) eventIdx else null
                val groupNoteIds = mutableListOf<Int>()
                val pitchClasses = linkedSetOf<Int>()

                for (note in event.notes.filterNot { it.isMuted }) {
                    val midi = note.midi(lesson.tuningMidiByStringFromSixToOne)
                    val playNote = PlayNote(
                        id = nextId,
                        beat = beat,
                        beats = beats,
                        string = note.string,
                        fret = note.fret,
                        finger = note.finger,
                        midi = midi,
                        chordId = groupId,
                        stroke = event.stroke
                    )
                    builtNotes.add(playNote)
                    groupNoteIds.add(nextId)
                    pitchClasses.add(((midi % 12) + 12) % 12)
                    nextId += 1
                }

                if (isChordGroup) {
                    builtChords[eventIdx] = PlayChordGroup(
                        id = eventIdx,
                        name = event.chord ?: "",
                        beat = beat,
                        stroke = event.stroke,
                        noteIds = groupNoteIds,
                        pitchClasses = pitchClasses
                    )
                }
            }

            return BuiltTrackData(
                notes = builtNotes,
                beatsPerBar = beatsPerBar,
                totalBeats = maxBeat,
                chords = builtChords
            )
        }
    }
}

data class PlayAlongHitOutcome(
    val hitNoteIds: List<Int>,
    val grade: HitGrade
)

class PlayAlongScorer(
    val track: PlayTrack,
    speed: Double = 1.0,
    waitMode: Boolean = false,
    var capoFret: Int = 0,
    private val barOffset: Int = 0
) {
    private var segment = 0
    fun breakTimingSequence() { segment++ }

    var speed = speed
        set(value) {
            if (value != field) breakTimingSequence()
            field = value
        }
    var waitMode = waitMode
        set(value) {
            if (value != field) breakTimingSequence()
            field = value
        }

    private val midiById = track.notes.associate { it.id to it.midi }
    private val mutableResults = linkedMapOf<Int, HitGrade>()
    private var snapshot: Map<Int, HitGrade>? = null
    val results: Map<Int, HitGrade>
        get() = snapshot ?: mutableResults.toMap().also { snapshot = it }
    private val strokes = mutableListOf<PlayStroke>()
    val latestStroke get() = strokes.lastOrNull()
    private var hasSyntheticInput = false

    var combo: Int = 0
        private set

    var maxCombo: Int = 0
        private set

    var lastTimingOffsetMs: Double? = null
        private set

    var matchedStrumDirections: Int = 0
        private set

    var checkedStrumDirections: Int = 0
        private set

    var lastStrumDirectionMatched: Boolean? = null
        private set

    fun songTimeForBeat(beat: Double): Double {
        return beat * 60.0 / (track.tempo.toDouble() * maxOf(0.25, speed))
    }

    fun songTime(beat: Double): Double = songTimeForBeat(beat)

    fun beatForSongTime(timeSec: Double): Double {
        return timeSec * (track.tempo.toDouble() * maxOf(0.25, speed)) / 60.0
    }

    val nextPendingBeat: Double?
        get() = track.notes.firstOrNull { !mutableResults.containsKey(it.id) }?.beat

    val nextPendingNotes: List<PlayNote>
        get() {
            val beat = nextPendingBeat ?: return emptyList()
            return track.notes.filter { !mutableResults.containsKey(it.id) && abs(it.beat - beat) < 1e-6 }
        }

    val isFinished: Boolean
        get() = track.notes.isNotEmpty() && mutableResults.size == track.notes.size

    fun summary(scored: Boolean = true): PlayAlongResult {
        // Keep the existing lesson progression weights, including the former outer Good window.
        val points = mutableResults.values.sumOf {
            when (it) {
                HitGrade.PERFECT -> 1.0
                HitGrade.GOOD, HitGrade.NEAR_MISS -> 0.7
                HitGrade.MISS -> 0.0
            }
        }
        val eligible = scored && !hasSyntheticInput
        // Misses can be confirmed after a faster subsequent hit.
        val ordered = strokes.sortedBy { it.beat }
        var streak = 0
        val longest = ordered.maxOfOrNull {
            streak = if (it.grade == HitGrade.MISS) 0 else streak + 1
            streak
        } ?: 0
        return PlayAlongResult(
            strokes = if (eligible) ordered else emptyList(),
            maxCombo = longest,
            accuracy = points / track.notes.size.coerceAtLeast(1),
            noteCount = track.notes.size,
            isScored = eligible && strokes.isNotEmpty()
        )
    }

    private fun record(note: PlayNote, grade: HitGrade, offsetMs: Double?, direction: Boolean?) {
        snapshot = null
        val bar = barOffset + (note.beat / track.beatsPerBar).toInt() + 1
        strokes.add(PlayStroke(note.beat, bar, grade, offsetMs, direction, segment))
    }

    fun input(
        time: Double,
        midi: Int?,
        isOnset: Boolean,
        chroma: FloatArray?,
        strumDirection: String?
    ): PlayAlongHitOutcome? {
        return input(
            time = time,
            midi = midi,
            isOnset = isOnset,
            chroma = chroma?.toList(),
            strumDirection = StrumDirection.fromStroke(strumDirection)
        )
    }

    fun input(
        time: Double,
        midi: Int?,
        isOnset: Boolean,
        chroma: List<Float>? = null,
        strumDirection: StrumDirection? = null,
        synthetic: Boolean = false
    ): PlayAlongHitOutcome? {
        if (!isOnset || !time.isFinite()) return null
        val visitedChords = hashSetOf<Int>()
        val shift = capoFret.coerceIn(0, 12)

        var nearest: PlayNote? = null
        var distance = Double.POSITIVE_INFINITY
        for (note in track.notes) {
            if (mutableResults.containsKey(note.id)) continue
            val delta = time - songTimeForBeat(note.beat)
            if (delta < -0.15 - 1e-9) break
            if (delta > 0.25 + 1e-9 || abs(delta) >= distance - 1e-9) continue
            if (waitMode && note.beat != nextPendingBeat) break
            if (note.chordId != null) {
                if (!visitedChords.add(note.chordId)) continue
                val group = track.chords[note.chordId] ?: continue
                val expected = Hand3DPoseEngine.transposedPitchClasses(group.pitchClasses, capoFret = shift)
                if (!synthetic && expected.size == 1) {
                    // Octaves collapse into one chroma bin. Require both a written pitch
                    // and a dominant matching bin. This measures the attack, not each string.
                    if (midi == null || group.noteIds.none { midiById[it] == midi - shift } ||
                        chroma == null || chroma.size != 12 || chroma.any { !it.isFinite() || it < 0f } ||
                        chroma[expected.single()] != chroma.maxOrNull() ||
                        ChordRecognizer.score(chroma, expected) < 0.60f
                    ) continue
                } else if (!synthetic && !AttemptGate.hasChordEvidence(chroma, expected)) continue
            } else if (midi != note.midi + shift) continue
            distance = abs(delta)
            nearest = note
        }
        val note = nearest ?: return null
        val group = note.chordId?.let { track.chords[it] }
        val expected = StrumDirection.fromStroke(group?.stroke)
        lastStrumDirectionMatched = if (expected != null &&
            strumDirection != null && strumDirection != StrumDirection.UNKNOWN
        ) {
            checkedStrumDirections++
            if (expected == strumDirection) matchedStrumDirections++
            expected == strumDirection
        } else null
        val offset = (time - songTimeForBeat(note.beat)) * 1000.0
        val grade = HitGrade.matched(offset)
        val ids = group?.noteIds ?: listOf(note.id)
        ids.forEach { mutableResults[it] = grade }
        combo++
        maxCombo = maxOf(maxCombo, combo)
        lastTimingOffsetMs = offset
        if (synthetic) hasSyntheticInput = true
        record(note, grade, offset.takeUnless { waitMode || synthetic }, lastStrumDirectionMatched)
        return PlayAlongHitOutcome(ids, grade)
    }

    /** Demo events carry synthetic evidence and never use microphone state. */
    fun demoInput(note: PlayNote, time: Double): PlayAlongHitOutcome? {
        val shift = capoFret.coerceIn(0, 12)
        val group = note.chordId?.let { track.chords[it] }
        val bins = group?.let {
            val chroma = MutableList(12) { 0f }
            Hand3DPoseEngine.transposedPitchClasses(it.pitchClasses, capoFret = shift)
                .forEach { pc -> chroma[pc] = 1f }
            chroma
        }
        return input(time, note.midi + shift, true, bins, StrumDirection.fromStroke(group?.stroke ?: note.stroke), synthetic = true)
    }

    fun advance(toTime: Double): List<PlayNote> {
        if (waitMode) return emptyList()
        val missed = mutableListOf<PlayNote>()
        for (note in track.notes) {
            if (mutableResults.containsKey(note.id)) continue
            val targetTime = songTimeForBeat(note.beat)
            if (targetTime + 0.25 + 1e-9 >= toTime) break
            mutableResults[note.id] = HitGrade.MISS
            if (note.chordId == null || track.chords[note.chordId]?.noteIds?.first() == note.id) {
                record(note, HitGrade.MISS, null, null)
                combo = 0
            }
            missed.add(note)
        }
        return missed
    }

    fun markAutoHitAtBeat(beat: Double): PlayAlongHitOutcome? {
        for (note in track.notes) {
            if (mutableResults.containsKey(note.id)) continue
            if (note.beat <= beat + 0.05) {
                val chordId = note.chordId
                val ids = if (chordId != null) {
                    track.chords[chordId]?.noteIds ?: listOf(note.id)
                } else {
                    listOf(note.id)
                }
                for (id in ids) {
                    mutableResults[id] = HitGrade.PERFECT
                }
                combo += 1
                maxCombo = maxOf(maxCombo, combo)
                lastTimingOffsetMs = 0.0
                hasSyntheticInput = true
                record(note, HitGrade.PERFECT, null, null)
                return PlayAlongHitOutcome(ids, HitGrade.PERFECT)
            }
        }
        return null
    }

    fun reset() {
        mutableResults.clear()
        combo = 0
        maxCombo = 0
        lastTimingOffsetMs = null
        matchedStrumDirections = 0
        checkedStrumDirections = 0
        lastStrumDirectionMatched = null
        strokes.clear()
        snapshot = null
        hasSyntheticInput = false
        segment = 0
    }
}
