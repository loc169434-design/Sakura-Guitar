package com.locnguyen.sakuraguitar.core.progression

import com.locnguyen.sakuraguitar.core.audio.GuitarTuning
import com.locnguyen.sakuraguitar.core.audio.SplitMix64Random
import com.locnguyen.sakuraguitar.core.model.ChordShape
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.Drill
import com.locnguyen.sakuraguitar.core.model.GuitarNote
import com.locnguyen.sakuraguitar.core.model.Pitch
import com.locnguyen.sakuraguitar.core.model.PlacementBank
import com.locnguyen.sakuraguitar.core.model.QuizParams
import com.locnguyen.sakuraguitar.core.model.TabEvent
import kotlin.math.abs

enum class ScaleKind(
    val title: String,
    val intervals: List<Int>,
    val degreeLabels: Map<Int, String>
) {
    MINOR_PENTATONIC(
        title = "Pentatonic Thứ",
        intervals = listOf(0, 3, 5, 7, 10),
        degreeLabels = mapOf(0 to "1", 3 to "♭3", 5 to "4", 7 to "5", 10 to "♭7")
    ),
    MAJOR_PENTATONIC(
        title = "Pentatonic Trưởng",
        intervals = listOf(0, 2, 4, 7, 9),
        degreeLabels = mapOf(0 to "1", 2 to "2", 4 to "3", 7 to "5", 9 to "6")
    ),
    MAJOR(
        title = "Trưởng (Major)",
        intervals = listOf(0, 2, 4, 5, 7, 9, 11),
        degreeLabels = mapOf(0 to "1", 2 to "2", 4 to "3", 5 to "4", 7 to "5", 9 to "6", 11 to "7")
    ),
    NATURAL_MINOR(
        title = "Thứ tự nhiên",
        intervals = listOf(0, 2, 3, 5, 7, 8, 10),
        degreeLabels = mapOf(0 to "1", 2 to "2", 3 to "♭3", 5 to "4", 7 to "5", 8 to "♭6", 10 to "♭7")
    ),
    BLUES(
        title = "Blues",
        intervals = listOf(0, 3, 5, 6, 7, 10),
        degreeLabels = mapOf(0 to "1", 3 to "♭3", 5 to "4", 6 to "♭5", 7 to "5", 10 to "♭7")
    ),
    SPANISH_PHRYGIAN(
        title = "Tây Ban Nha",
        intervals = listOf(0, 1, 4, 5, 7, 8, 10),
        degreeLabels = mapOf(0 to "1", 1 to "♭2", 4 to "3", 5 to "4", 7 to "5", 8 to "♭6", 10 to "♭7")
    )
}

enum class FretBoxPosition(
    val title: String,
    val fretRange: IntRange
) {
    ALL("Toàn cần", 0..12),
    OPEN_BOX("Hộp 1 (0–4)", 0..4),
    MID_BOX("Hộp 2 (4–8)", 4..8),
    HIGH_BOX("Hộp 3 (7–12)", 7..12)
}

data class ScaleNotePosition(
    val string: Int,
    val fret: Int,
    val midi: Int,
    val isRoot: Boolean,
    val noteName: String,
    val degreeLabel: String
) {
    val id: String
        get() = "$string-$fret"
}

object MusicTheoryEngine {
    fun positions(
        rootPitchClass: Int,
        scale: ScaleKind,
        box: FretBoxPosition = FretBoxPosition.ALL,
        tuning: List<Int> = GuitarTuning.STANDARD.pitches
    ): List<ScaleNotePosition> {
        if (tuning.size != 6) return emptyList()
        val normalizedRoot = ((rootPitchClass % 12) + 12) % 12
        val allowedIntervals = scale.intervals.toHashSet()
        val result = mutableListOf<ScaleNotePosition>()

        for (string in 1..6) {
            val openMidi = tuning[6 - string]
            for (fret in box.fretRange) {
                val midi = openMidi + fret
                val semitone = (((midi - normalizedRoot) % 12) + 12) % 12
                if (!allowedIntervals.contains(semitone)) continue
                result.add(
                    ScaleNotePosition(
                        string = string,
                        fret = fret,
                        midi = midi,
                        isRoot = semitone == 0,
                        noteName = Pitch.letter(midi),
                        degreeLabel = scale.degreeLabels[semitone] ?: ""
                    )
                )
            }
        }
        return result
    }
}

data class JamProgression(
    val id: String,
    val title: String,
    val subtitle: String,
    val chordNames: List<String>,
    val recommendedRoot: Int,
    val recommendedScale: ScaleKind,
    val defaultTempo: Int,
    val grooveRaw: String
) {
    companion object {
        val PRESETS: List<JamProgression> = listOf(
            JamProgression(
                id = "pop-c",
                title = "Pop · C–G–Am–F",
                subtitle = "Đô trưởng · Vui tươi",
                chordNames = listOf("C", "G", "Am", "F"),
                recommendedRoot = 0,
                recommendedScale = ScaleKind.MAJOR_PENTATONIC,
                defaultTempo = 96,
                grooveRaw = "pop"
            ),
            JamProgression(
                id = "folk-g",
                title = "Folk · G–D–Em–C",
                subtitle = "Sol trưởng · Mộc mạc",
                chordNames = listOf("G", "D", "Em", "C"),
                recommendedRoot = 7,
                recommendedScale = ScaleKind.MAJOR_PENTATONIC,
                defaultTempo = 92,
                grooveRaw = "folk"
            ),
            JamProgression(
                id = "ballad-am",
                title = "Ballad · Am–F–C–G",
                subtitle = "La thứ · Sâu lắng",
                chordNames = listOf("Am", "F", "C", "G"),
                recommendedRoot = 9,
                recommendedScale = ScaleKind.MINOR_PENTATONIC,
                defaultTempo = 78,
                grooveRaw = "ballad"
            ),
            JamProgression(
                id = "rumba-es",
                title = "Rumba · Am–G–F–E",
                subtitle = "Tây Ban Nha · Cuốn hút",
                chordNames = listOf("Am", "G", "F", "E"),
                recommendedRoot = 4,
                recommendedScale = ScaleKind.SPANISH_PHRYGIAN,
                defaultTempo = 104,
                grooveRaw = "rumba"
            ),
            JamProgression(
                id = "blues-a",
                title = "Blues · A–D–E",
                subtitle = "La Blues · Phóng khoáng",
                chordNames = listOf("A", "D", "E", "A"),
                recommendedRoot = 9,
                recommendedScale = ScaleKind.BLUES,
                defaultTempo = 88,
                grooveRaw = "blues"
            )
        )
    }
}

enum class EarTrainingMode(val title: String, val skillKey: String) {
    CHORD_QUALITY("Trưởng vs Thứ", "openChords"),
    OPEN_CHORDS("Hợp âm mở", "openChords"),
    INTERVALS("Quãng âm", "melody")
}

data class EarQuestion(
    val id: Int,
    val mode: EarTrainingMode,
    val prompt: String,
    val options: List<String>,
    val answerIndex: Int,
    val chordName: String?,
    val firstMidi: Int?,
    val secondMidi: Int?,
    val harmonic: Boolean
)

object EarTrainerEngine {
    private val INTERVAL_BANK = listOf(
        2 to "Quãng 2 trưởng",
        3 to "Quãng 3 thứ",
        4 to "Quãng 3 trưởng",
        5 to "Quãng 4 đúng",
        7 to "Quãng 5 đúng",
        12 to "Quãng 8 đúng"
    )

    fun makeRound(
        mode: EarTrainingMode,
        chords: List<ChordShape>,
        count: Int = 8,
        seed: Long = System.nanoTime(),
        allowQualityRepeats: Boolean = false
    ): List<EarQuestion> {
        if (count <= 0) return emptyList()
        val rng = SplitMix64Random(seed)
        val questions = ArrayList<EarQuestion>(count)
        var previousAnswer: String? = null

        when (mode) {
            EarTrainingMode.CHORD_QUALITY -> {
                val filtered = chords.filter { !it.name.contains("7") && !it.name.contains("add") }
                val majors = filtered.filter { !it.name.endsWith("m") }.map { it.name }
                    .ifEmpty { listOf("C", "G", "D", "E", "A") }
                val minors = filtered.filter { it.name.endsWith("m") }.map { it.name }
                    .ifEmpty { listOf("Em", "Am", "Dm") }
                var previousChordName: String? = null
                var sameQualityRun = 0
                var sawMajor = false
                var sawMinor = false

                for (index in 0 until count) {
                    val wantMinor = if (!allowQualityRepeats) {
                        when (previousAnswer) {
                            "Trưởng" -> true
                            "Thứ" -> false
                            else -> rng.nextBoolean()
                        }
                    } else if (index == count - 1 && count >= 2 && (!sawMajor || !sawMinor)) {
                        !sawMinor
                    } else if (sameQualityRun >= 3 && previousAnswer != null) {
                        previousAnswer == "Trưởng"
                    } else {
                        rng.nextBoolean()
                    }
                    val rawPool = if (wantMinor) minors else majors
                    val distinctPool = rawPool.filter { it != previousChordName }.ifEmpty { rawPool }
                    val chordName = distinctPool[rng.nextInt(distinctPool.size)]
                    val options = listOf("Trưởng", "Thứ")
                    val answerIndex = if (wantMinor) 1 else 0
                    val chosenAnswer = options[answerIndex]
                    if (chosenAnswer == previousAnswer) {
                        sameQualityRun += 1
                    } else {
                        sameQualityRun = 1
                    }
                    if (wantMinor) sawMinor = true else sawMajor = true
                    previousAnswer = chosenAnswer
                    previousChordName = chordName
                    questions.add(
                        EarQuestion(
                            id = index,
                            mode = EarTrainingMode.CHORD_QUALITY,
                            prompt = "Hợp âm này là Trưởng hay Thứ?",
                            options = options,
                            answerIndex = answerIndex,
                            chordName = chordName,
                            firstMidi = null,
                            secondMidi = null,
                            harmonic = true
                        )
                    )
                }
            }

            EarTrainingMode.OPEN_CHORDS -> {
                val openOnly = chords.filter { it.barre == null }.map { it.name }
                val pool = when {
                    openOnly.size >= 4 -> openOnly
                    chords.size >= 4 -> chords.map { it.name }
                    else -> listOf("Em", "Am", "C", "G", "D", "Dm", "E", "A")
                }
                for (index in 0 until count) {
                    val candidates = pool.filter { it != previousAnswer }.ifEmpty { pool }
                    val target = candidates[rng.nextInt(candidates.size)]
                    val (options, answerIdx) = shuffleOptions(target, pool, rng)
                    previousAnswer = target
                    questions.add(
                        EarQuestion(
                            id = index,
                            mode = EarTrainingMode.OPEN_CHORDS,
                            prompt = "Nghe và chọn hợp âm đúng",
                            options = options,
                            answerIndex = answerIdx,
                            chordName = target,
                            firstMidi = null,
                            secondMidi = null,
                            harmonic = true
                        )
                    )
                }
            }

            EarTrainingMode.INTERVALS -> {
                val baseNotes = listOf(45, 48, 50, 52, 55, 57)
                val labels = INTERVAL_BANK.map { it.second }
                for (index in 0 until count) {
                    val candidates = INTERVAL_BANK.filter { it.second != previousAnswer }.ifEmpty { INTERVAL_BANK }
                    val target = candidates[rng.nextInt(candidates.size)]
                    val (options, answerIdx) = shuffleOptions(target.second, labels, rng)
                    val baseMidi = baseNotes[rng.nextInt(baseNotes.size)]
                    previousAnswer = target.second
                    questions.add(
                        EarQuestion(
                            id = index,
                            mode = EarTrainingMode.INTERVALS,
                            prompt = "Nghe và chọn quãng âm đúng",
                            options = options,
                            answerIndex = answerIdx,
                            chordName = null,
                            firstMidi = baseMidi,
                            secondMidi = baseMidi + target.first,
                            harmonic = index % 2 == 1
                        )
                    )
                }
            }
        }
        return questions
    }

    private fun shuffleOptions(
        target: String,
        pool: List<String>,
        rng: SplitMix64Random
    ): Pair<List<String>, Int> {
        val distractors = pool.filter { it != target }.distinct().toMutableList()
        for (i in distractors.lastIndex downTo 1) {
            val j = rng.nextInt(i + 1)
            val tmp = distractors[i]
            distractors[i] = distractors[j]
            distractors[j] = tmp
        }
        val options = (listOf(target) + distractors.take(3)).toMutableList()
        for (i in options.lastIndex downTo 1) {
            val j = rng.nextInt(i + 1)
            val tmp = options[i]
            options[i] = options[j]
            options[j] = tmp
        }
        return options to options.indexOf(target).coerceAtLeast(0)
    }
}

data class AchievementBadge(
    val id: String,
    val title: String,
    val subtitle: String,
    val icon: String,
    val tintName: String,
    val unlocked: Boolean,
    val progress: Double,
    val progressText: String
)

object AchievementEngine {
    fun evaluate(
        completed: Set<String>,
        curriculum: Curriculum?,
        streakDays: Int,
        longestStreak: Int,
        bestChordCpm: Int,
        bestEarPercent: Int
    ): List<AchievementBadge> {
        val bestStreak = maxOf(streakDays, longestStreak)
        val strumDone = curriculum?.unit("strum-styles")?.items?.count { id ->
            completed.contains(id) && curriculum.lesson(id) != null
        } ?: 0
        val songsDone = curriculum?.lessons?.count { lesson ->
            (lesson.unit == "songs" || lesson.credit != null) && completed.contains(lesson.id)
        } ?: 0
        val leadBarreDone = curriculum?.unit("lead-barre")?.items?.count { completed.contains(it) } ?: 0

        return listOf(
            makeBadge("first-lesson", "Bước đầu", "Hoàn thành bài đầu tiên", "walk", "mint", completed.size, 1),
            makeBadge("streak-3", "Giữ lửa 3 ngày", "Chuỗi luyện tập 3 ngày", "flame", "gold", bestStreak, 3, " ngày"),
            makeBadge("streak-7", "Bền bỉ 7 ngày", "Chuỗi luyện tập 7 ngày", "crown", "gold", bestStreak, 7, " ngày"),
            makeBadge("strum-5", "Tay quạt điệu nghệ", "Xong 5 điệu quạt", "guitar", "teal", strumDone, 5),
            makeBadge("songs-4", "Nghệ sĩ độc tấu", "Xong 4 bài hát", "music", "pink", songsDone, 4),
            makeBadge("lead-barre", "Chinh phục Lead & Chặn", "Xong 2 bài Lead & Chặn", "bolt", "gold", leadBarreDone, 2),
            makeBadge("chord-cpm-25", "Chuyển hợp âm 25+", "Đạt 25 lần/phút ở 60s", "speed", "lavender", bestChordCpm, 25, " CPM"),
            makeBadge("golden-ear-80", "Đôi tai vàng", "Đạt ≥ 80% luyện tai nghe", "ear", "mint", bestEarPercent, 80, "%")
        )
    }

    private fun makeBadge(
        id: String,
        title: String,
        subtitle: String,
        icon: String,
        tintName: String,
        value: Int,
        target: Int,
        unitSuffix: String = ""
    ): AchievementBadge {
        val clamped = value.coerceIn(0, target)
        val progress = if (target > 0) clamped.toDouble() / target.toDouble() else 0.0
        return AchievementBadge(
            id = id,
            title = title,
            subtitle = subtitle,
            icon = icon,
            tintName = tintName,
            unlocked = value >= target,
            progress = progress,
            progressText = "$clamped/$target$unitSuffix"
        )
    }
}

object FretMapper {
    fun firstPosition(
        midi: Int,
        tuning: List<Int> = GuitarTuning.STANDARD.pitches
    ): FretPosition? {
        if (tuning.size != 6) return null
        val candidates = mutableListOf<FretPosition>()
        for (string in 1..6) {
            val fret = midi - tuning[6 - string]
            if (fret in 0..20) {
                candidates.add(FretPosition(string, fret))
            }
        }
        if (candidates.isEmpty()) return null
        val openOrFirst = candidates.filter { it.fret <= 4 }
        val pool = openOrFirst.ifEmpty { candidates }
        return pool.minWithOrNull(compareBy<FretPosition> { it.fret }.thenBy { it.string })
    }

    data class MidiTabSlice(
        val startTick: Int,
        val durationTick: Int,
        val midis: List<Int>
    )

    fun tab(
        notes: List<MidiTabSlice>,
        tuning: List<Int> = GuitarTuning.STANDARD.pitches,
        preferOpen: Boolean = true
    ): List<TabEvent> {
        if (tuning.size != 6 || notes.isEmpty()) return emptyList()
        val minPitch = tuning[0]
        val maxPitch = tuning[5] + 20

        fun normalizedPitch(raw: Int): Int {
            var p = raw
            while (p < minPitch) p += 12
            while (p > maxPitch) p -= 12
            return p
        }

        fun positionsFor(midi: Int): List<FretPosition> {
            val target = normalizedPitch(midi)
            val res = (1..6).mapNotNull { s ->
                val f = target - tuning[6 - s]
                if (f in 0..20) FretPosition(s, f) else null
            }
            return res.ifEmpty { listOfNotNull(firstPosition(target, tuning)) }
        }

        fun nodeCost(voicing: List<FretPosition>): Double {
            var cost = 0.0
            val fretted = voicing.map { it.fret }.filter { it > 0 }
            val span = (fretted.maxOrNull() ?: 0) - (fretted.minOrNull() ?: 0)
            cost += if (span > 4) (span - 4).toDouble() * 18.0 else span.toDouble() * 0.9
            for (pos in voicing) {
                cost += if (pos.fret == 0) {
                    if (preferOpen) -1.4 else 0.6
                } else {
                    0.45 * pos.fret.toDouble() + if (pos.fret > 5) 0.55 * (pos.fret - 5).toDouble() else 0.0
                }
            }
            return cost
        }

        fun candidatesFor(midis: List<Int>): List<List<FretPosition>> {
            val unique = midis.map { normalizedPitch(it) }.distinct().sorted()
            if (unique.isEmpty()) return emptyList()
            if (unique.size == 1) {
                return positionsFor(unique[0]).map { listOf(it) }.sortedBy { nodeCost(it) }
            }
            val capped = unique.take(6)
            val options = capped.map { positionsFor(it) }
            val results = mutableListOf<List<FretPosition>>()

            fun backtrack(idx: Int, usedStrings: Set<Int>, current: List<FretPosition>) {
                if (results.size >= 64 && idx < capped.size) return
                if (idx == capped.size) {
                    results.add(current.sortedBy { it.string })
                    return
                }
                for (opt in options[idx]) {
                    if (!usedStrings.contains(opt.string)) {
                        backtrack(idx + 1, usedStrings + opt.string, current + opt)
                    }
                }
            }
            backtrack(0, emptySet(), emptyList())
            if (results.isEmpty()) {
                val used = hashSetOf<Int>()
                val fallback = capped.mapNotNull { m ->
                    positionsFor(m).firstOrNull { !used.contains(it.string) }?.also { used.add(it.string) }
                }
                return if (fallback.isEmpty()) emptyList() else listOf(fallback.sortedBy { it.string })
            }
            return results.sortedBy { nodeCost(it) }.take(12)
        }

        fun meanNeckPos(v: List<FretPosition>): Double {
            val fretted = v.map { it.fret }.filter { it > 0 }
            return if (fretted.isEmpty()) 0.0 else fretted.average()
        }

        fun transitionCost(prev: List<FretPosition>, curr: List<FretPosition>): Double {
            val shift = abs(meanNeckPos(curr) - meanNeckPos(prev)) * 1.15
            if (prev.size == 1 && curr.size == 1) {
                val p = prev[0]
                val c = curr[0]
                val strJump = maxOf(0, abs(p.string - c.string) - 1)
                val repeatBonus = if (p == c) -0.6 else 0.0
                return shift + strJump.toDouble() * 0.35 + repeatBonus
            }
            return shift
        }

        val eventStates = notes.map { candidatesFor(it.midis) }
        val dp = ArrayList<DoubleArray>(notes.size)
        val back = ArrayList<IntArray>(notes.size)

        for (i in eventStates.indices) {
            val states = eventStates[i]
            if (states.isEmpty()) {
                dp.add(doubleArrayOf(0.0))
                back.add(intArrayOf(0))
                continue
            }
            if (i == 0 || eventStates[i - 1].isEmpty()) {
                dp.add(DoubleArray(states.size) { nodeCost(states[it]) })
                back.add(IntArray(states.size))
            } else {
                val prevStates = eventStates[i - 1]
                val prevCosts = dp[i - 1]
                val currCosts = DoubleArray(states.size) { Double.MAX_VALUE }
                val currBack = IntArray(states.size)
                for (cIdx in states.indices) {
                    val nCost = nodeCost(states[cIdx])
                    for (pIdx in prevStates.indices) {
                        val total = prevCosts[pIdx] + transitionCost(prevStates[pIdx], states[cIdx]) + nCost
                        if (total < currCosts[cIdx]) {
                            currCosts[cIdx] = total
                            currBack[cIdx] = pIdx
                        }
                    }
                }
                dp.add(currCosts)
                back.add(currBack)
            }
        }

        val chosen = Array<List<FretPosition>>(notes.size) { emptyList() }
        val lastCosts = dp.lastOrNull()
        if (lastCosts != null && lastCosts.isNotEmpty()) {
            var idx = lastCosts.indices.minByOrNull { lastCosts[it] } ?: 0
            for (t in notes.lastIndex downTo 0) {
                if (idx < eventStates[t].size) {
                    chosen[t] = eventStates[t][idx]
                }
                if (t > 0 && idx < back[t].size) {
                    idx = back[t][idx]
                }
            }
        }

        return notes.mapIndexedNotNull { i, ev ->
            val voicing = chosen[i]
            if (voicing.isEmpty()) {
                null
            } else {
                TabEvent(
                    startTick = ev.startTick,
                    durationTick = maxOf(1, ev.durationTick),
                    notes = voicing.map { GuitarNote(string = it.string, fret = it.fret) }
                )
            }
        }
    }
}

enum class QuizKind(val rawValue: String) {
    STRING_NAME("stringName"),
    FRET_NOTE("fretNote"),
    NOTE_TO_FRET("noteToFret"),
    TAB_READ("tabRead"),
    STAFF_NOTE("staffNote"),
    STAFF_TO_TAB("staffToTab"),
    CHORD_NAME("chordName"),
    RHYTHM_COUNT("rhythmCount"),
    MIXED("mixed");

    companion object {
        fun fromRaw(raw: String): QuizKind? = entries.firstOrNull { it.rawValue == raw }
    }
}

sealed interface QuizPrompt {
    data class Fretboard(val string: Int, val fret: Int) : QuizPrompt
    data class FretTarget(val note: String, val string: Int) : QuizPrompt
    data class Tab(val string: Int, val fret: Int) : QuizPrompt
    data class Staff(val writtenMidi: Int) : QuizPrompt
    data class StaffToTab(val writtenMidi: Int) : QuizPrompt
    data class Chord(val chord: ChordShape) : QuizPrompt
    data class Rhythm(val values: List<String>) : QuizPrompt
    data class StringNumber(val string: Int) : QuizPrompt
}

data class QuizQuestion(
    val id: String,
    val kind: QuizKind,
    val prompt: QuizPrompt,
    val options: List<String>,
    val answerIndex: Int?,
    val answerPosition: FretPosition?,
    val skill: String
)

object QuizEngine {
    private val NATURAL_LETTERS = listOf("C", "D", "E", "F", "G", "A", "B")

    fun make(
        drill: Drill,
        chords: List<ChordShape>,
        count: Int = 8,
        seed: Long = System.nanoTime()
    ): List<QuizQuestion> {
        val kind = QuizKind.fromRaw(drill.quiz) ?: return emptyList()
        val rng = SplitMix64Random(seed)
        if (kind == QuizKind.MIXED) {
            val subKinds = listOf(QuizKind.FRET_NOTE, QuizKind.TAB_READ, QuizKind.STAFF_NOTE, QuizKind.CHORD_NAME)
            return buildList {
                for (sub in subKinds) {
                    for (offset in 0 until 2) {
                        add(
                            singleQuestion(
                                id = "${drill.id}-${sub.rawValue}-$offset",
                                kind = sub,
                                params = drill.params,
                                skill = drill.skill,
                                chords = chords,
                                rng = rng
                            )
                        )
                    }
                }
            }
        }
        return (0 until count).map { idx ->
            singleQuestion(
                id = "${drill.id}-$idx",
                kind = kind,
                params = drill.params,
                skill = drill.skill,
                chords = chords,
                rng = rng
            )
        }
    }

    fun placementQuestions(bank: PlacementBank, chords: List<ChordShape>): List<QuizQuestion> {
        val chordByName = chords.associateBy { it.name }
        return bank.items.mapNotNull { item ->
            val idx = item.options.indexOf(item.answer).coerceAtLeast(0)
            when (item.category) {
                "fret" -> {
                    val s = item.string ?: return@mapNotNull null
                    val f = item.fret ?: return@mapNotNull null
                    QuizQuestion(item.id, QuizKind.FRET_NOTE, QuizPrompt.Fretboard(s, f), item.options, idx, null, "fretNotes")
                }
                "tab" -> {
                    val s = item.string ?: return@mapNotNull null
                    val f = item.fret ?: return@mapNotNull null
                    QuizQuestion(item.id, QuizKind.TAB_READ, QuizPrompt.Tab(s, f), item.options, idx, null, "tabReading")
                }
                "staff" -> {
                    val midi = item.writtenMidi ?: return@mapNotNull null
                    QuizQuestion(item.id, QuizKind.STAFF_NOTE, QuizPrompt.Staff(midi), item.options, idx, null, "sheetReading")
                }
                "chord" -> {
                    val shape = item.chord?.let { chordByName[it] } ?: return@mapNotNull null
                    QuizQuestion(item.id, QuizKind.CHORD_NAME, QuizPrompt.Chord(shape), item.options, idx, null, "openChords")
                }
                "rhythm" -> {
                    val vals = item.values ?: return@mapNotNull null
                    QuizQuestion(item.id, QuizKind.RHYTHM_COUNT, QuizPrompt.Rhythm(vals), item.options, idx, null, "rhythm")
                }
                else -> null
            }
        }
    }

    private fun singleQuestion(
        id: String,
        kind: QuizKind,
        params: QuizParams,
        skill: String,
        chords: List<ChordShape>,
        rng: SplitMix64Random
    ): QuizQuestion {
        val strings = params.strings?.takeIf { it.isNotEmpty() } ?: listOf(1, 2, 3)
        val maxFret = params.maxFret ?: 3
        val naturalOnly = params.naturalOnly ?: true
        val tuning = GuitarTuning.STANDARD.pitches

        return when (kind) {
            QuizKind.STRING_NAME -> {
                val string = rng.nextInt(6) + 1
                val answer = Pitch.letter(GuitarTuning.STANDARD.midiForString(string))
                val (options, index) = fourOptions(answer, listOf("E", "A", "D", "G", "B"), rng)
                QuizQuestion(id, kind, QuizPrompt.StringNumber(string), options, index, null, skill)
            }

            QuizKind.FRET_NOTE -> {
                val candidates = fretCandidates(strings, maxFret, naturalOnly, tuning)
                val chosen = candidates[rng.nextInt(candidates.size)]
                val midi = tuning[6 - chosen.string] + chosen.fret
                val answer = Pitch.letter(midi)
                val pool = if (naturalOnly) NATURAL_LETTERS else Pitch.NAMES
                val (options, index) = fourOptions(answer, pool, rng)
                QuizQuestion(id, kind, QuizPrompt.Fretboard(chosen.string, chosen.fret), options, index, null, skill)
            }

            QuizKind.NOTE_TO_FRET -> {
                val candidates = fretCandidates(strings, maxFret, true, tuning)
                val chosen = candidates[rng.nextInt(candidates.size)]
                val midi = tuning[6 - chosen.string] + chosen.fret
                QuizQuestion(id, kind, QuizPrompt.FretTarget(Pitch.letter(midi), chosen.string), emptyList(), null, chosen, skill)
            }

            QuizKind.TAB_READ -> {
                val s = strings[rng.nextInt(strings.size)]
                val f = rng.nextInt(maxOf(1, maxFret + 1))
                val answer = "Dây $s · phím $f"
                val pool = buildList {
                    for (st in 1..6) {
                        for (fr in 0..maxOf(3, maxFret)) {
                            add("Dây $st · phím $fr")
                        }
                    }
                }
                val (options, index) = fourOptions(answer, pool, rng)
                QuizQuestion(id, kind, QuizPrompt.Tab(s, f), options, index, null, skill)
            }

            QuizKind.STAFF_NOTE -> {
                val low = params.minMidi ?: 52
                val high = params.maxMidi ?: 65
                val valid = (low..high).filter { !naturalOnly || !Pitch.letter(it).contains("♯") }.ifEmpty { listOf(low) }
                val midi = valid[rng.nextInt(valid.size)]
                val answer = Pitch.letter(midi)
                val pool = if (naturalOnly) NATURAL_LETTERS else Pitch.NAMES
                val (options, index) = fourOptions(answer, pool, rng)
                QuizQuestion(id, kind, QuizPrompt.Staff(midi + 12), options, index, null, skill)
            }

            QuizKind.STAFF_TO_TAB -> {
                val low = params.minMidi ?: 52
                val high = params.maxMidi ?: 67
                val valid = (low..high).filter { !naturalOnly || !Pitch.letter(it).contains("♯") }.ifEmpty { listOf(low) }
                val midi = valid[rng.nextInt(valid.size)]
                val pos = FretMapper.firstPosition(midi, tuning) ?: FretPosition(1, 0)
                val answer = "Dây ${pos.string} · phím ${pos.fret}"
                val pool = buildList {
                    for (st in 1..6) {
                        for (fr in 0..4) {
                            add("Dây $st · phím $fr")
                        }
                    }
                }
                val (options, index) = fourOptions(answer, pool, rng)
                QuizQuestion(id, kind, QuizPrompt.StaffToTab(midi + 12), options, index, null, skill)
            }

            QuizKind.CHORD_NAME -> {
                val allowed = (params.chords ?: chords.map { it.name }).toHashSet()
                val targetPool = chords.filter { allowed.contains(it.name) }.ifEmpty { chords }
                val chosen = targetPool[rng.nextInt(targetPool.size)]
                val distractorPool = if (targetPool.size >= 4) targetPool.map { it.name } else chords.map { it.name }
                val (options, index) = fourOptions(chosen.name, distractorPool, rng)
                QuizQuestion(id, kind, QuizPrompt.Chord(chosen), options, index, null, skill)
            }

            QuizKind.RHYTHM_COUNT -> {
                val allowed = params.values ?: listOf("whole", "half", "quarter", "eighthPair", "dottedHalf")
                val value = allowed[rng.nextInt(allowed.size)]
                val beats = when (value) {
                    "whole" -> 4
                    "dottedHalf" -> 3
                    "half" -> 2
                    else -> 1
                }
                val answer = "$beats phách"
                val (options, index) = fourOptions(answer, listOf("1 phách", "2 phách", "3 phách", "4 phách"), rng)
                QuizQuestion(id, kind, QuizPrompt.Rhythm(listOf(value)), options, index, null, skill)
            }

            QuizKind.MIXED -> singleQuestion(id, QuizKind.FRET_NOTE, params, skill, chords, rng)
        }
    }

    private fun fretCandidates(
        strings: List<Int>,
        maxFret: Int,
        naturalOnly: Boolean,
        tuning: List<Int>
    ): List<FretPosition> {
        val result = mutableListOf<FretPosition>()
        for (s in strings) {
            if (s !in 1..6) continue
            for (f in 0..maxOf(0, maxFret)) {
                val midi = tuning[6 - s] + f
                if (!naturalOnly || !Pitch.letter(midi).contains("♯")) {
                    result.add(FretPosition(s, f))
                }
            }
        }
        return result.ifEmpty { listOf(FretPosition(1, 0)) }
    }

    private fun fourOptions(
        answer: String,
        pool: List<String>,
        rng: SplitMix64Random
    ): Pair<List<String>, Int> {
        val remaining = pool.filter { it != answer }.distinct().sorted().toMutableList()
        for (i in remaining.lastIndex downTo 1) {
            val j = rng.nextInt(i + 1)
            val tmp = remaining[i]
            remaining[i] = remaining[j]
            remaining[j] = tmp
        }
        val picked = (listOf(answer) + remaining.take(3)).toMutableList()
        for (i in picked.lastIndex downTo 1) {
            val j = rng.nextInt(i + 1)
            val tmp = picked[i]
            picked[i] = picked[j]
            picked[j] = tmp
        }
        return picked to picked.indexOf(answer).coerceAtLeast(0)
    }
}
