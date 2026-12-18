package com.loctandev.sakuraguitar.core.model

import com.loctandev.sakuraguitar.ui.localized
import kotlin.math.ln
import kotlin.math.pow
import kotlin.math.roundToInt

enum class GuitarInstrument(val title: String) {
    ACOUSTIC("Acoustic"),
    CLASSICAL("Classical");

    val storageValue: String
        get() = when (this) {
            ACOUSTIC -> "acoustic"
            CLASSICAL -> "classical"
        }

    val harmonics: List<Double>
        get() = when (this) {
            ACOUSTIC -> listOf(1.0, 0.62, 0.42, 0.30, 0.22, 0.15, 0.10, 0.07)
            CLASSICAL -> listOf(1.0, 0.38, 0.16, 0.08, 0.04, 0.02)
        }

    val decayBase: Double
        get() = when (this) {
            ACOUSTIC -> 2.0
            CLASSICAL -> 2.8
        }

    val decaySlope: Double
        get() = when (this) {
            ACOUSTIC -> 1.1
            CLASSICAL -> 2.0
        }

    val attackFrames: Double
        get() = when (this) {
            ACOUSTIC -> 110.0
            CLASSICAL -> 220.0
        }

    companion object {
        const val STORAGE_KEY = "guitar.instrument"

        fun fromStorage(raw: String?): GuitarInstrument {
            return when (raw?.trim()?.lowercase()) {
                "classical", "classic" -> CLASSICAL
                else -> ACOUSTIC
            }
        }
    }
}

enum class GuitarUIMode(val title: String) {
    EASY(localized("Chế độ: Dễ", "Easy mode")),
    PRO(localized("Chuyên nghiệp", "Advanced"));

    val shortTitle: String
        get() = when (this) {
            EASY -> localized("Dễ", "Easy")
            PRO -> localized("Chuyên nghiệp", "Advanced")
        }

    val storageValue: String
        get() = when (this) {
            EASY -> "easy"
            PRO -> "pro"
        }

    companion object {
        const val STORAGE_KEY = "guitar.uiMode"

        fun fromStorage(raw: String?): GuitarUIMode {
            return when (raw?.trim()?.lowercase()) {
                "pro" -> PRO
                else -> EASY
            }
        }
    }
}

enum class DifficultyTier(
    val level: Int,
    val title: String,
    val shortTitle: String,
    val subtitle: String
) {
    BEGINNER(
        level = 0,
        title = localized("Cấp 1 · Nhập môn", "Level 1 · First steps"),
        shortTitle = localized("Cấp 1", "Level 1"),
        subtitle = localized("Làm quen đàn, chỉnh dây & hợp âm 2 ngón", "Get to know your guitar, tune it and try two-finger chords")
    ),
    ELEMENTARY(
        level = 1,
        title = localized("Cấp 2 · Cơ bản", "Level 2 · Basics"),
        shortTitle = localized("Cấp 2", "Level 2"),
        subtitle = localized("Hợp âm mở C–G–D & nhịp quạt đầu tiên", "Open C, G and D chords and your first strum")
    ),
    INTERMEDIATE(
        level = 2,
        title = localized("Cấp 3 · Trung cấp", "Level 3 · Intermediate"),
        shortTitle = localized("Cấp 3", "Level 3"),
        subtitle = localized("Fingerstyle p–i–m–a, điệu quạt & bài hát", "Fingerpicking, strumming and songs")
    ),
    ADVANCED(
        level = 3,
        title = localized("Cấp 4 · Nâng cao", "Level 4 · Advanced"),
        shortTitle = localized("Cấp 4", "Level 4"),
        subtitle = localized("Hợp âm chặn F/Bm, Đọc Tab/Sheet & Solo Lead", "F and Bm barre chords, TAB, notation and lead guitar")
    );

    companion object {
        fun fromLevel(level: Int): DifficultyTier {
            return entries.firstOrNull { it.level == level.coerceIn(0, 3) } ?: BEGINNER
        }

        fun tierForUnitId(unitId: String): DifficultyTier {
            return when (unitId) {
                "notes" -> BEGINNER
                "chords" -> ELEMENTARY
                "strum-styles" -> INTERMEDIATE
                "fingerstyle" -> INTERMEDIATE
                "songs" -> ELEMENTARY
                "reading" -> ADVANCED
                "lead-barre" -> ADVANCED
                else -> BEGINNER
            }
        }

        fun forUnit(unitId: String): DifficultyTier = tierForUnitId(unitId)
    }
}

object Pitch {
    val NAMES: List<String> = listOf("C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B")
    val names: List<String>
        get() = NAMES

    private val LN2 = ln(2.0)

    fun frequency(midi: Int, reference: Int = 440): Double {
        return reference.toDouble() * 2.0.pow((midi - 69).toDouble() / 12.0)
    }

    fun midi(frequency: Double, reference: Int = 440): Int {
        if (frequency <= 0.0 || reference <= 0) return 69
        return (69.0 + 12.0 * (ln(frequency / reference.toDouble()) / LN2)).roundToInt()
    }

    fun cents(frequency: Double, from: Double): Double {
        if (frequency <= 0.0 || from <= 0.0) return 0.0
        return 1_200.0 * (ln(frequency / from) / LN2)
    }

    fun letter(midi: Int): String {
        val pitchClass = ((midi % 12) + 12) % 12
        return NAMES[pitchClass]
    }

    fun name(midi: Int): String {
        val pitchClass = ((midi % 12) + 12) % 12
        val octave = (midi - pitchClass) / 12 - 1
        return "${NAMES[pitchClass]}$octave"
    }
}

data class ChordBarre(
    val fret: Int,
    val from: Int,
    val to: Int
)

data class ChordShape(
    val name: String,
    val frets: List<Int?>,
    val fingers: List<Int>,
    val root: Int,
    val barre: ChordBarre? = null
) {
    val id: String
        get() = name
}

/** Articulation of a note. Right-hand fingering is stored separately in [GuitarNote.pluck]. */
enum class TabTechnique(val wireValue: String) {
    SLIDE("slide"), HAMMER_ON("hammerOn"), PULL_OFF("pullOff"), MUTE("mute"), SLAP("slap");

    val isLegato: Boolean get() = this == SLIDE || this == HAMMER_ON || this == PULL_OFF
    val label: String get() = when (this) {
        SLIDE -> localized("Trượt", "Slide")
        HAMMER_ON -> "Hammer-on"
        PULL_OFF -> "Pull-off"
        MUTE -> localized("Nốt câm", "Muted note")
        SLAP -> "Slap"
    }
    val symbol: String get() = when (this) {
        SLIDE -> "/"
        HAMMER_ON -> "H"
        PULL_OFF -> "P"
        MUTE -> "x"
        SLAP -> "S"
    }

    companion object {
        fun fromWire(value: String): TabTechnique? = values().firstOrNull { it.wireValue == value }
    }
}

data class GuitarNote(
    val string: Int,
    val fret: Int,
    val finger: Int? = null,
    val pluck: String? = null,
    val technique: TabTechnique? = null
) {
    val isMuted: Boolean get() = technique == TabTechnique.MUTE || pluck == "x"

    fun midi(tuning: List<Int> = STANDARD_TUNING_MIDI): Int {
        val index = (6 - string).coerceIn(0, tuning.lastIndex)
        return tuning[index] + fret
    }

    companion object {
        val STANDARD_TUNING_MIDI = listOf(40, 45, 50, 55, 59, 64)
    }
}

data class TabEvent(
    val startTick: Int,
    val durationTick: Int,
    val notes: List<GuitarNote>,
    val chord: String? = null,
    val stroke: String? = null
) {
    val id: Int
        get() = startTick
}

data class LessonCredit(
    val title: String? = null,
    val composer: String,
    val arranger: String,
    val license: String,
    val source: String? = null,
    val artist: String? = null,
    val year: Int? = null,
    val portraitAsset: String? = null,
    val eraNote: String? = null
) {
    val displayLine: String
        get() {
            val licenseText = if (license == "public-domain") localized("Phạm vi công cộng", "Public domain") else license
            return localized("$composer · Soạn: $arranger · $licenseText", "$composer · Arr. $arranger · $licenseText")
        }
}

data class GuitarLesson(
    val id: String,
    val title: String,
    val track: String,
    val detail: String,
    val coaching: String,
    val tempo: Int,
    val ticksPerBeat: Int,
    val meter: List<Int>,
    val tuningMidiByStringFromSixToOne: List<Int>,
    val events: List<TabEvent>,
    val unit: String? = null,
    val skills: List<String> = emptyList(),
    val stage: Int = 1,
    val style: String? = null,
    val credit: LessonCredit? = null,
    val schemaVersion: Int = 2
) {
    val ticksPerBar: Int
        get() {
            val num = meter.getOrElse(0) { 4 }.coerceAtLeast(1)
            val den = meter.getOrElse(1) { 4 }.coerceAtLeast(1)
            return (ticksPerBeat * num * 4 / den).coerceAtLeast(1)
        }

    val barCount: Int
        get() {
            var maxEnd = 1
            for (event in events.asReversed()) {
                if (event.startTick + ticksPerBar <= maxEnd) break
                maxEnd = maxOf(maxEnd, event.startTick + event.durationTick)
            }
            return maxOf(1, (maxEnd - 1) / ticksPerBar + 1)
        }

    val noteCount: Int
        get() = events.count { it.notes.size == 1 }

    val isFingerstyle: Boolean
        get() = track.equals("Fingerstyle", ignoreCase = true)

    fun ticksInBar(bar: Int): IntRange {
        val start = bar * ticksPerBar
        return start until (start + ticksPerBar)
    }

    /** Events are sorted by start tick. Locate a bar without scanning an entire long lesson. */
    fun eventsInBar(bar: Int): List<TabEvent> {
        if (bar !in 0 until MAX_BARS) return emptyList()
        val start = bar * ticksPerBar
        val end = start + ticksPerBar
        fun lowerBound(tick: Int): Int {
            var low = 0
            var high = events.size
            while (low < high) {
                val mid = (low + high) ushr 1
                if (events[mid].startTick < tick) low = mid + 1 else high = mid
            }
            return low
        }
        return events.subList(lowerBound(start), lowerBound(end))
    }

    fun eventAtOrBefore(tick: Int): TabEvent? {
        var low = 0
        var high = events.size
        while (low < high) {
            val mid = (low + high) ushr 1
            if (events[mid].startTick <= tick) low = mid + 1 else high = mid
        }
        return if (low > 0) events[low - 1] else null
    }

    val isValid: Boolean
        get() {
            if (schemaVersion !in 1..3 || id.isEmpty() || title.isEmpty()) return false
            if (tempo !in 35..180 || ticksPerBeat !in 1..960) return false
            if (meter.size != 2 || meter[0] !in 1..12 || meter[1] !in setOf(2, 4, 8)) return false
            if ((ticksPerBeat * 4) % meter[1] != 0) return false
            if (tuningMidiByStringFromSixToOne.size != 6) return false
            if (!tuningMidiByStringFromSixToOne.all { it in 36..70 }) return false
            if (events.isEmpty() || events.size > MAX_EVENTS) return false

            var previousEnd = 0
            var previousStart = -1
            val maxTick = ticksPerBar * MAX_BARS
            val lastNotes = arrayOfNulls<Pair<GuitarNote, Int>>(7)
            for (event in events) {
                if (event.startTick <= previousStart || event.startTick >= maxTick) return false
                if (schemaVersion < 3 && event.startTick < previousEnd) return false
                if (event.durationTick <= 0 || event.durationTick > ticksPerBar) return false
                if (event.startTick + event.durationTick > maxTick) return false
                if (event.stroke != null && event.stroke !in setOf("d", "u")) return false
                if (event.notes.isEmpty()) return false
                if (event.notes.map { it.string }.toSet().size != event.notes.size) return false
                val notesOk = event.notes.all { note ->
                    note.string in 1..6 &&
                        note.fret in 0..24 &&
                        (note.finger == null || note.finger in 1..4) &&
                        (note.pluck == null || note.pluck in setOf("p", "i", "m", "a")) &&
                        (schemaVersion >= 3 || note.technique == null)
                }
                if (!notesOk) return false
                if (schemaVersion >= 3) {
                    for (note in event.notes) {
                        val previous = lastNotes[note.string]
                        if (previous != null && previous.second > event.startTick) return false
                        if (note.technique?.isLegato == true) {
                            if (previous == null || previous.second != event.startTick || previous.first.isMuted) return false
                            val from = previous.first.fret
                            if (note.fret == from ||
                                (note.technique == TabTechnique.HAMMER_ON && note.fret <= from) ||
                                (note.technique == TabTechnique.PULL_OFF && note.fret >= from)) return false
                        }
                        lastNotes[note.string] = note to (event.startTick + event.durationTick)
                    }
                }
                previousStart = event.startTick
                previousEnd = event.startTick + event.durationTick
            }
            return true
        }

    companion object {
        const val MAX_BARS = 200
        const val MAX_EVENTS = 16384
    }
}

data class TheorySlide(
    val visual: String,
    val caption: String
)

data class TheoryCard(
    val id: String,
    val unit: String,
    val title: String,
    val slides: List<TheorySlide>
)

data class QuizParams(
    val strings: List<Int>? = null,
    val maxFret: Int? = null,
    val naturalOnly: Boolean? = null,
    val chords: List<String>? = null,
    val values: List<String>? = null,
    val minMidi: Int? = null,
    val maxMidi: Int? = null
)

data class Drill(
    val id: String,
    val unit: String,
    val title: String,
    val quiz: String,
    val params: QuizParams,
    val skill: String
)

data class CourseUnit(
    val id: String,
    val title: String,
    val icon: String,
    val color: String,
    val items: List<String>
)

data class ProgramStage(
    val index: Int,
    val title: String,
    val skills: List<String>,
    val items: List<String>
) {
    val id: Int
        get() = index
}

data class PlacementSelfReport(
    val experience: List<String>,
    val chordsKnown: List<String>,
    val readsTab: List<String>
)

data class PlacementItem(
    val id: String,
    val category: String,
    val difficulty: Double,
    val string: Int? = null,
    val fret: Int? = null,
    val writtenMidi: Int? = null,
    val chord: String? = null,
    val values: List<String>? = null,
    val options: List<String>,
    val answer: String
)

data class PlacementFrettedTarget(
    val midi: Int,
    val string: Int,
    val fret: Int
)

data class PlacementMelodyNote(
    val midi: Int,
    val string: Int,
    val fret: Int
)

data class PlacementOpenStringsTask(
    val difficulty: Double,
    val trials: Int,
    val targets: List<Int>
)

data class PlacementFrettedTask(
    val difficulty: Double,
    val trials: Int,
    val targets: List<PlacementFrettedTarget>
)

data class PlacementMelodyTask(
    val difficulty: Double,
    val trials: Int,
    val tempo: Int,
    val notes: List<PlacementMelodyNote>
)

data class PlacementStrumTask(
    val difficulty: Double,
    val trials: Int,
    val chords: List<String>
)

data class PlacementMicTasks(
    val openStrings: PlacementOpenStringsTask,
    val fretted: PlacementFrettedTask,
    val melody: PlacementMelodyTask,
    val strum: PlacementStrumTask
)

data class PlacementBank(
    val selfReport: PlacementSelfReport,
    val items: List<PlacementItem>,
    val micTasks: PlacementMicTasks
)

sealed interface CurriculumItem {
    val id: String
    val title: String

    data class Lesson(val lesson: GuitarLesson) : CurriculumItem {
        override val id: String get() = lesson.id
        override val title: String get() = lesson.title
    }

    data class Theory(val card: TheoryCard) : CurriculumItem {
        override val id: String get() = card.id
        override val title: String get() = card.title
    }

    data class DrillItem(val drill: Drill) : CurriculumItem {
        override val id: String get() = drill.id
        override val title: String get() = drill.title
    }
}
