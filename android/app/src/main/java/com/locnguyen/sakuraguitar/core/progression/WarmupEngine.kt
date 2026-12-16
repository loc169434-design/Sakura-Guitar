package com.locnguyen.sakuraguitar.core.progression

import com.locnguyen.sakuraguitar.core.audio.GuitarTuning
import com.locnguyen.sakuraguitar.core.audio.SplitMix64Random
import com.locnguyen.sakuraguitar.core.model.ChordShape
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.CurriculumItem
import com.locnguyen.sakuraguitar.core.model.Pitch
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import kotlin.math.abs
import kotlin.math.roundToInt

enum class WarmupPromptKind(val rawValue: String) {
    TAB_TO_FRET("tabToFret"),
    NOTE_NAME("noteName"),
    CHORD_NAME("chordName"),
    STRUM_PATTERN("strumPattern");

    companion object {
        fun forSkill(skill: String): WarmupPromptKind {
            return when (skill) {
                "openStrings", "fretNotes", "tabReading" -> TAB_TO_FRET
                "sheetReading", "melody" -> NOTE_NAME
                "openChords", "chordChanges", "barreChords" -> CHORD_NAME
                "strumming", "rhythm", "fingerpicking" -> STRUM_PATTERN
                else -> TAB_TO_FRET
            }
        }
    }
}

data class FretPosition(
    val string: Int,
    val fret: Int
)

data class WarmupItemStats(
    val lastSeenDay: Int? = null,
    val attempts: Int = 0,
    val correct: Int = 0,
    val recentResults: List<Boolean> = emptyList(),
    val responseTimesMs: List<Int> = emptyList()
) {
    val recentAccuracy: Double
        get() {
            if (recentResults.isEmpty()) return 0.5
            return recentResults.count { it }.toDouble() / recentResults.size.toDouble()
        }

    val medianResponseMs: Double
        get() {
            if (responseTimesMs.isEmpty()) return 2_500.0
            val sorted = responseTimesMs.sorted()
            val mid = sorted.size / 2
            return if (sorted.size % 2 == 1) {
                sorted[mid].toDouble()
            } else {
                (sorted[mid - 1] + sorted[mid]).toDouble() / 2.0
            }
        }

    fun toJsonObject(): JSONObject {
        val obj = JSONObject()
        if (lastSeenDay != null) obj.put("lastSeenDay", lastSeenDay)
        obj.put("attempts", attempts)
        obj.put("correct", correct)
        obj.put("recentResults", JSONArray(recentResults))
        obj.put("responseTimesMs", JSONArray(responseTimesMs))
        return obj
    }

    companion object {
        fun fromJsonObject(obj: JSONObject): WarmupItemStats {
            val resArr = obj.optJSONArray("recentResults") ?: JSONArray()
            val rtArr = obj.optJSONArray("responseTimesMs") ?: JSONArray()
            return WarmupItemStats(
                lastSeenDay = if (obj.has("lastSeenDay") && !obj.isNull("lastSeenDay")) {
                    obj.optInt("lastSeenDay")
                } else {
                    null
                },
                attempts = obj.optInt("attempts", 0),
                correct = obj.optInt("correct", 0),
                recentResults = (0 until resArr.length()).map { resArr.getBoolean(it) },
                responseTimesMs = (0 until rtArr.length()).map { rtArr.getInt(it) }
            )
        }
    }
}

data class WarmupCandidate(
    val itemId: String,
    val skill: String,
    val kind: WarmupPromptKind,
    val predictedRecall: Double,
    val mastery: Double
) {
    val itemID: String
        get() = itemId
}

sealed interface WarmupPromptContent {
    data class TabToFret(
        val string: Int,
        val fret: Int,
        val maxFret: Int
    ) : WarmupPromptContent

    data class NoteNameStaff(
        val writtenMidi: Int,
        val noteLetter: String
    ) : WarmupPromptContent

    data class NoteNameTab(
        val string: Int,
        val fret: Int,
        val noteLetter: String
    ) : WarmupPromptContent

    data class ChordName(
        val chord: ChordShape
    ) : WarmupPromptContent

    data class StrumPattern(
        val strokes: List<String>,
        val rhythmValues: List<String>,
        val lessonId: String?
    ) : WarmupPromptContent
}

data class WarmupPrompt(
    val id: String,
    val promptKey: String,
    val itemId: String,
    val skill: String,
    val kind: WarmupPromptKind,
    val content: WarmupPromptContent,
    val options: List<String>,
    val answerIndex: Int?,
    val answerPosition: FretPosition?,
    val predictedRecall: Double,
    val hint: String
) {
    val itemID: String
        get() = itemId

    val guessProbability: Double
        get() = if (kind == WarmupPromptKind.TAB_TO_FRET) 0.05 else 0.25
}

data class WarmupSummary(
    val points: Int = 0,
    val streakDays: Int = 0,
    val passedToday: Boolean = false,
    val requiredToday: Int = 4,
    val activeToday: Boolean = false,
    val last7Days: List<Boolean> = List(7) { false },
    val longestStreak: Int = 0,
    val milestone: Int? = null,
    val ignitePending: Boolean = false
)

data class StreakState(
    val streakDays: Int = 0,
    val longestStreak: Int = 0,
    val lastActiveDay: Int? = null,
    val activeDays: List<Int> = emptyList(),
    val lastFlameShownDay: Int? = null,
    val ignitePending: Boolean = false
) {
    fun isActiveOn(day: Int): Boolean = activeDays.contains(day)

    fun effectiveStreakOn(day: Int): Int =
        WarmupEngine.effectiveStreak(
            storedStreak = streakDays,
            lastPassedDay = lastActiveDay,
            currentDay = day
        )

    fun last7DaysOn(day: Int): List<Boolean> {
        val activeSet = activeDays.toHashSet()
        return (0 until 7).map { idx -> activeSet.contains(day - (6 - idx)) }
    }

    fun milestoneOn(day: Int): Int? {
        if (!isActiveOn(day)) return null
        val current = effectiveStreakOn(day)
        return if (MILESTONES.contains(current)) current else null
    }

    fun shouldShowDailyFlameOn(day: Int): Boolean =
        ignitePending || lastFlameShownDay != day

    fun recordActivityOn(day: Int): Pair<StreakState, Boolean> {
        if (activeDays.contains(day)) return this to false
        val updatedDays = (activeDays.toSet() + day)
            .filter { it >= day - 400 }
            .sorted()

        val (nextStreak, nextLast) = if (lastActiveDay != null) {
            if (day > lastActiveDay) {
                val missed = maxOf(0, day - lastActiveDay - 1)
                val decayed = maxOf(0, streakDays - 2 * missed)
                (decayed + 1) to day
            } else {
                maxOf(streakDays, 1) to lastActiveDay
            }
        } else {
            1 to day
        }
        val next = copy(
            streakDays = nextStreak,
            longestStreak = maxOf(longestStreak, nextStreak),
            lastActiveDay = nextLast,
            activeDays = updatedDays,
            ignitePending = true
        )
        return next to true
    }

    fun markDailyFlameShownOn(day: Int): StreakState =
        copy(lastFlameShownDay = day, ignitePending = false)

    fun toJsonObject(): JSONObject {
        val obj = JSONObject()
        obj.put("streakDays", streakDays)
        obj.put("longestStreak", longestStreak)
        if (lastActiveDay != null) obj.put("lastActiveDay", lastActiveDay)
        obj.put("activeDays", JSONArray(activeDays))
        if (lastFlameShownDay != null) obj.put("lastFlameShownDay", lastFlameShownDay)
        obj.put("ignitePending", ignitePending)
        return obj
    }

    companion object {
        val MILESTONES: Set<Int> = setOf(3, 7, 14, 30, 60, 90, 100)

        fun fromJsonObject(obj: JSONObject): StreakState {
            val daysArr = obj.optJSONArray("activeDays") ?: JSONArray()
            return StreakState(
                streakDays = obj.optInt("streakDays", 0),
                longestStreak = obj.optInt("longestStreak", 0),
                lastActiveDay = if (obj.has("lastActiveDay") && !obj.isNull("lastActiveDay")) {
                    obj.optInt("lastActiveDay")
                } else {
                    null
                },
                activeDays = (0 until daysArr.length()).map { daysArr.getInt(it) },
                lastFlameShownDay = if (obj.has("lastFlameShownDay") && !obj.isNull("lastFlameShownDay")) {
                    obj.optInt("lastFlameShownDay")
                } else {
                    null
                },
                ignitePending = obj.optBoolean("ignitePending", false)
            )
        }
    }
}

data class WarmupDailyResult(
    val day: Int,
    val passed: Boolean,
    val skipped: Boolean,
    val pointsEarned: Int,
    val correct: Int,
    val total: Int,
    val required: Int
) {
    fun toJsonObject(): JSONObject {
        return JSONObject()
            .put("day", day)
            .put("passed", passed)
            .put("skipped", skipped)
            .put("pointsEarned", pointsEarned)
            .put("correct", correct)
            .put("total", total)
            .put("required", required)
    }

    companion object {
        fun fromJsonObject(obj: JSONObject): WarmupDailyResult {
            return WarmupDailyResult(
                day = obj.optInt("day", 0),
                passed = obj.optBoolean("passed", false),
                skipped = obj.optBoolean("skipped", false),
                pointsEarned = obj.optInt("pointsEarned", 0),
                correct = obj.optInt("correct", 0),
                total = obj.optInt("total", 0),
                required = obj.optInt("required", 4)
            )
        }
    }
}

object WarmupEngine {
    data class DailyReviewOverview(
        val dueCount: Int,
        val dueTitles: List<String>,
        val newSpotlightTitle: String?,
        val weakestSkillLabel: String?
    )

    data class WeakSpotItem(
        val id: String,
        val title: String,
        val subtitle: String,
        val accuracyPercent: Int,
        val itemId: String?,
        val skill: String
    ) {
        val itemID: String?
            get() = itemId
    }

    private data class StrumBankEntry(
        val strokes: List<String>,
        val rhythm: List<String>
    )

    private val NATURAL_LETTERS = listOf("C", "D", "E", "F", "G", "A", "B")

    private val THEORY_SKILL_MAP = mapOf(
        "th-strings" to "openStrings",
        "th-frets" to "fretNotes",
        "th-chord-diagram" to "openChords",
        "th-tab" to "tabReading",
        "th-rhythm" to "rhythm",
        "th-staff" to "sheetReading",
        "th-pima" to "fingerpicking",
        "th-barre" to "barreChords",
        "th-classical-stroke" to "fingerpicking",
        "th-travis" to "fingerpicking",
        "th-strum-pop-ballad" to "strumming",
        "th-strum-valse-bolero" to "strumming",
        "th-strum-latin-flamenco" to "strumming",
        "th-strum-reggae-bossa" to "strumming",
        "th-anchor-fingers" to "chordChanges",
        "th-capo-transpose" to "strumming",
        "th-barre-power" to "barreChords",
        "th-pentatonic-box" to "fretNotes"
    )

    private val VIETNAMESE_SKILL_LABELS = mapOf(
        "openStrings" to "6 Dây buông",
        "fretNotes" to "Nốt trên cần đàn",
        "tabReading" to "Đọc Tab",
        "sheetReading" to "Đọc khuông nhạc",
        "openChords" to "Hợp âm mở",
        "chordChanges" to "Chuyển hợp âm",
        "barreChords" to "Hợp âm chặn",
        "strumming" to "Nhịp & Điệu quạt",
        "rhythm" to "Trường độ nhịp",
        "fingerpicking" to "Rải dây Fingerstyle",
        "melody" to "Giai điệu bài hát"
    )

    private val STRUM_BANK = listOf(
        StrumBankEntry(listOf("d", "d", "d", "d"), listOf("quarter", "quarter", "quarter", "quarter")),
        StrumBankEntry(listOf("d", "d", "u", "u", "d", "u"), listOf("quarter", "eighthPair", "eighthPair", "eighthPair")),
        StrumBankEntry(listOf("d", "u", "d", "u"), listOf("eighthPair", "eighthPair")),
        StrumBankEntry(listOf("d", "d", "u", "d", "u"), listOf("quarter", "quarter", "eighthPair", "quarter")),
        StrumBankEntry(listOf("d", "u", "u", "d", "u"), listOf("eighthPair", "eighthPair", "quarter")),
        StrumBankEntry(listOf("d", "d", "d"), listOf("quarter", "quarter", "quarter")),
        StrumBankEntry(listOf("d", "u", "d", "u", "d", "u"), listOf("eighthPair", "eighthPair", "eighthPair")),
        StrumBankEntry(listOf("d", "d", "u", "d"), listOf("quarter", "eighthPair", "quarter"))
    )

    fun dayNumber(epochMs: Long = System.currentTimeMillis()): Int {
        val epochDay2026 = LocalDate.of(2026, 1, 1)
        val date = Instant.ofEpochMilli(epochMs).atZone(ZoneId.systemDefault()).toLocalDate()
        return ChronoUnit.DAYS.between(epochDay2026, date).toInt()
    }

    fun durationSeconds(skillCount: Int): Int {
        return when {
            skillCount <= 2 -> 30
            skillCount >= 6 -> 60
            else -> 45
        }
    }

    fun dailyTarget(streakDays: Int): Int = minOf(4 + maxOf(0, streakDays), 12)

    fun effectiveStreak(storedStreak: Int, lastPassedDay: Int?, currentDay: Int): Int {
        if (lastPassedDay == null) return 0
        if (lastPassedDay >= currentDay) return maxOf(0, storedStreak)
        val missedDays = maxOf(0, currentDay - lastPassedDay - 1)
        return maxOf(0, storedStreak - 2 * missedDays)
    }

    fun pointsForCorrect(combo: Int): Int = 10 + 2 * combo.coerceIn(0, 5)

    fun isPassed(correct: Int, total: Int, required: Int): Boolean {
        if (total <= 0 || correct < required) return false
        return correct.toDouble() / total.toDouble() >= 0.70
    }

    fun skillLabel(skill: String): String = VIETNAMESE_SKILL_LABELS[skill] ?: skill

    fun arrowString(strokes: List<String>): String =
        strokes.joinToString(" ") { if (it == "u") "↑" else "↓" }

    val STARTER_FALLBACK_ITEM_IDS: Set<String> = linkedSetOf(
        "open-strings-01",
        "q-string-names",
        "th-strings",
        "fret-1234"
    )

    fun hasReviewMaterial(completedIds: Set<String>, tracker: SkillTracker): Boolean {
        return completedIds.isNotEmpty() || tracker.mastery.values.any { it > 0.1 }
    }

    fun skillsForCurriculumItem(id: String, curriculum: Curriculum): List<String> =
        skillsForItem(id, curriculum)

    fun rankedCandidates(
        completedIds: Set<String>,
        tracker: SkillTracker,
        statsByItem: Map<String, WarmupItemStats>,
        userBias: Double,
        currentDay: Int,
        curriculum: Curriculum,
        model: ReviewModel = ReviewModel.HEURISTIC
    ): List<WarmupCandidate> {
        val pairs = mutableListOf<Pair<String, String>>()
        val seenPairs = hashSetOf<String>()
        val coveredSkills = hashSetOf<String>()

        for (itemId in completedIds.sorted()) {
            for (skill in skillsForItem(itemId, curriculum)) {
                if (seenPairs.add("$itemId#$skill")) {
                    pairs.add(itemId to skill)
                    coveredSkills.add(skill)
                }
            }
        }

        for (skill in tracker.mastery.filter { it.value > 0.1 }.keys.sorted()) {
            if (!coveredSkills.contains(skill)) {
                val itemId = fallbackItemId(skill, curriculum)
                if (seenPairs.add("$itemId#$skill")) {
                    pairs.add(itemId to skill)
                    coveredSkills.add(skill)
                }
            }
        }

        val candidates = pairs.map { (itemId, skill) ->
            val kind = WarmupPromptKind.forSkill(skill)
            val mastery = tracker.level(skill)
            val stats = statsByItem[itemId]
            val daysSinceSeen = stats?.lastSeenDay?.let { maxOf(0, currentDay - it).toDouble() } ?: 1.0
            val attempts = stats?.attempts ?: 0
            val recentAcc = if (stats != null && stats.recentResults.isNotEmpty()) stats.recentAccuracy else mastery
            val medianRt = if (stats != null && stats.responseTimesMs.isNotEmpty()) stats.medianResponseMs else 2_500.0
            val features = ReviewFeatures(
                mastery = mastery,
                daysSinceSeen = daysSinceSeen,
                attempts = attempts,
                recentAccuracy = recentAcc,
                medianResponseMs = medianRt,
                kind = kind.rawValue
            )
            val predicted = model.recallProbability(features, userBias = userBias)
            WarmupCandidate(
                itemId = itemId,
                skill = skill,
                kind = kind,
                predictedRecall = predicted,
                mastery = mastery
            )
        }

        val sweetSpot = candidates
            .filter { it.predictedRecall in 0.50..0.85 }
            .sortedWith(
                compareBy<WarmupCandidate> { it.predictedRecall }
                    .thenBy { it.mastery }
                    .thenBy { it.itemId }
                    .thenBy { it.skill }
            )
        val fallback = candidates
            .filter { it.predictedRecall !in 0.50..0.85 }
            .sortedWith(
                compareBy<WarmupCandidate> { it.mastery }
                    .thenBy { it.predictedRecall }
                    .thenBy { it.itemId }
                    .thenBy { it.skill }
            )
        return sweetSpot + fallback
    }

    fun rankedCandidatesWithStarterFallback(
        completedIds: Set<String>,
        tracker: SkillTracker,
        statsByItem: Map<String, WarmupItemStats>,
        userBias: Double,
        currentDay: Int,
        curriculum: Curriculum,
        model: ReviewModel = ReviewModel.HEURISTIC
    ): List<WarmupCandidate> {
        val primary = rankedCandidates(
            completedIds = completedIds,
            tracker = tracker,
            statsByItem = statsByItem,
            userBias = userBias,
            currentDay = currentDay,
            curriculum = curriculum,
            model = model
        )
        if (primary.isNotEmpty()) {
            return primary
        }
        val resolvedSeed = STARTER_FALLBACK_ITEM_IDS.filter { curriculum.item(it) != null }.toSet()
        val fallbackIds = resolvedSeed.ifEmpty { curriculum.lessons.take(2).map { it.id }.toSet() }
        return rankedCandidates(
            completedIds = fallbackIds,
            tracker = tracker,
            statsByItem = statsByItem,
            userBias = userBias,
            currentDay = currentDay,
            curriculum = curriculum,
            model = model
        )
    }

    fun nextPrompt(
        candidates: List<WarmupCandidate>,
        curriculum: Curriculum,
        avoidingPromptKey: String? = null,
        seed: Long = System.nanoTime(),
        avoidingItemSkill: Pair<String, String>? = null
    ): WarmupPrompt? {
        if (candidates.isEmpty()) return null
        val ordered = if (avoidingItemSkill != null && candidates.size > 1) {
            val others = candidates.filterNot {
                it.itemId == avoidingItemSkill.first && it.skill == avoidingItemSkill.second
            }
            val same = candidates.filter {
                it.itemId == avoidingItemSkill.first && it.skill == avoidingItemSkill.second
            }
            others + same
        } else {
            candidates
        }
        val rng = SplitMix64Random(seed)
        var fallback: WarmupPrompt? = null
        for (candidate in ordered) {
            repeat(6) {
                val prompt = makePrompt(candidate, curriculum, avoidingPromptKey, rng)
                if (fallback == null) fallback = prompt
                if (prompt.promptKey != avoidingPromptKey) return prompt
            }
        }
        return fallback
    }

    fun makePrompt(
        candidate: WarmupCandidate,
        curriculum: Curriculum,
        avoidingPromptKey: String?,
        rng: SplitMix64Random
    ): WarmupPrompt {
        val promptId = "${candidate.itemId}-${candidate.skill}-${rng.nextULong()}"
        return when (candidate.kind) {
            WarmupPromptKind.TAB_TO_FRET -> makeTabToFretPrompt(promptId, candidate, curriculum, avoidingPromptKey, rng)
            WarmupPromptKind.NOTE_NAME -> makeNoteNamePrompt(promptId, candidate, curriculum, avoidingPromptKey, rng)
            WarmupPromptKind.CHORD_NAME -> makeChordNamePrompt(promptId, candidate, curriculum, avoidingPromptKey, rng)
            WarmupPromptKind.STRUM_PATTERN -> makeStrumPatternPrompt(promptId, candidate, curriculum, avoidingPromptKey, rng)
        }
    }

    fun dailyReviewOverview(
        curriculum: Curriculum,
        completed: Set<String>,
        itemStats: Map<String, WarmupItemStats>,
        skillMastery: Map<String, Double>,
        today: Int = dayNumber()
    ): DailyReviewOverview {
        data class ScoredDue(val id: String, val title: String, val urgency: Double)
        val scoredDue = mutableListOf<ScoredDue>()
        val poolIds = completed + itemStats.keys

        for (id in poolIds) {
            val item = curriculum.item(id) ?: continue
            val stats = itemStats[id]
            val daysSince = maxOf(0, today - (stats?.lastSeenDay ?: (today - 2))).toDouble()
            val acc = stats?.recentAccuracy ?: 0.65
            val urgency = (1.0 - acc) * 0.65 + minOf(1.0, daysSince / 5.0) * 0.35
            if (daysSince >= 1.0 || acc < 0.85) {
                scoredDue.add(ScoredDue(id, item.title, urgency))
            }
        }

        if (scoredDue.isEmpty()) {
            val starterDefaults = listOf(
                "chords-em-am",
                "strum-tet-festival",
                "song-beo-dat-may-troi",
                "open-strings-01"
            )
            for (id in starterDefaults) {
                curriculum.item(id)?.let { scoredDue.add(ScoredDue(id, it.title, 0.5)) }
            }
        }

        scoredDue.sortWith { a, b ->
            if (abs(a.urgency - b.urgency) > 1e-6) b.urgency.compareTo(a.urgency) else a.id.compareTo(b.id)
        }

        val topTitles = scoredDue.take(3).map { it.title }
        val newSpotlight = curriculum.lessons.firstOrNull { !completed.contains(it.id) }?.title
        val weakestSkill = skillMastery.entries
            .minWithOrNull(compareBy<Map.Entry<String, Double>> { it.value }.thenBy { it.key })
            ?.let { skillLabel(it.key) }

        return DailyReviewOverview(
            dueCount = maxOf(1, scoredDue.size),
            dueTitles = topTitles,
            newSpotlightTitle = newSpotlight,
            weakestSkillLabel = weakestSkill
        )
    }

    fun weakSpots(
        curriculum: Curriculum,
        itemStats: Map<String, WarmupItemStats>,
        skillMastery: Map<String, Double>,
        limit: Int = 3
    ): List<WeakSpotItem> {
        val spots = mutableListOf<Pair<WeakSpotItem, Double>>()

        for ((id, stat) in itemStats) {
            if (stat.attempts <= 0) continue
            val item = curriculum.item(id) ?: continue
            val acc = stat.recentAccuracy
            val medianSec = stat.medianResponseMs / 1000.0
            val score = (1.0 - acc) + minOf(0.45, maxOf(0.0, (medianSec - 1.8) * 0.18))
            if (acc >= 0.88 && medianSec <= 2.2) continue
            val pct = (acc * 100.0).roundToInt()
            val skill = resolvedSkill(item)
            val sub = String.format("Chính xác %d%% · Phản xạ %.1fs", pct, medianSec)
            spots.add(
                WeakSpotItem(
                    id = "item-$id",
                    title = item.title,
                    subtitle = sub,
                    accuracyPercent = pct,
                    itemId = id,
                    skill = skill
                ) to score
            )
        }

        if (spots.size < limit) {
            val sortedSkills = skillMastery.entries.sortedWith(
                compareBy<Map.Entry<String, Double>> { it.value }.thenBy { it.key }
            )
            for ((skill, mastery) in sortedSkills) {
                if (spots.size >= limit * 2) break
                if (spots.any { it.first.skill == skill }) continue
                val pct = (mastery.coerceIn(0.15, 0.95) * 100.0).roundToInt()
                val label = skillLabel(skill)
                val fallbackLesson = curriculum.lessons.firstOrNull { it.skills.contains(skill) }
                spots.add(
                    WeakSpotItem(
                        id = "skill-$skill",
                        title = label,
                        subtitle = "Độ thuần thục $pct% · Nên ôn thêm hôm nay",
                        accuracyPercent = pct,
                        itemId = fallbackLesson?.id,
                        skill = skill
                    ) to (1.0 - mastery)
                )
            }
        }

        if (spots.isEmpty()) {
            val defaults = listOf(
                Triple("chords-anchor-c-am-dm-g7", "chordChanges", "Giữ ngón trụ C ↔ Am để đổi nhanh gấp đôi"),
                Triple("strum-tet-festival", "strumming", "Luyện nhịp quạt Hội Xuân đều cổ tay"),
                Triple("song-beo-dat-may-troi", "fingerpicking", "Rải ngũ cung Dân ca Việt Nam mềm mại")
            )
            for ((lid, sk, hint) in defaults) {
                curriculum.item(lid)?.let { item ->
                    spots.add(
                        WeakSpotItem(
                            id = "seed-$lid",
                            title = item.title,
                            subtitle = hint,
                            accuracyPercent = 65,
                            itemId = lid,
                            skill = sk
                        ) to 0.5
                    )
                }
            }
        }

        return spots
            .sortedWith { a, b ->
                if (abs(a.second - b.second) > 1e-6) b.second.compareTo(a.second) else a.first.id.compareTo(b.first.id)
            }
            .take(maxOf(1, limit))
            .map { it.first }
    }

    private fun skillsForItem(id: String, curriculum: Curriculum): List<String> {
        return when (val item = curriculum.item(id)) {
            is CurriculumItem.Lesson -> {
                if (item.lesson.skills.isNotEmpty()) {
                    item.lesson.skills
                } else {
                    when (item.lesson.track) {
                        "Luyện ngón" -> listOf("fretNotes")
                        "Hợp âm" -> listOf("openChords")
                        "Fingerstyle" -> listOf("fingerpicking")
                        else -> listOf("openStrings")
                    }
                }
            }
            is CurriculumItem.DrillItem -> listOf(item.drill.skill)
            is CurriculumItem.Theory -> listOf(THEORY_SKILL_MAP[item.card.id] ?: "openStrings")
            null -> emptyList()
        }
    }

    private fun resolvedSkill(item: CurriculumItem): String {
        return when (item) {
            is CurriculumItem.Lesson -> item.lesson.skills.firstOrNull() ?: "melody"
            is CurriculumItem.DrillItem -> item.drill.skill
            is CurriculumItem.Theory -> THEORY_SKILL_MAP[item.card.id] ?: "openStrings"
        }
    }

    private fun fallbackItemId(skill: String, curriculum: Curriculum): String {
        curriculum.drills.firstOrNull { it.skill == skill }?.let { return it.id }
        curriculum.lessons.firstOrNull { it.skills.contains(skill) }?.let { return it.id }
        return "skill-$skill"
    }

    private fun makeTabToFretPrompt(
        id: String,
        candidate: WarmupCandidate,
        curriculum: Curriculum,
        avoidingPromptKey: String?,
        rng: SplitMix64Random
    ): WarmupPrompt {
        val positions = linkedSetOf<FretPosition>()
        val lesson = curriculum.lesson(candidate.itemId)
        val drill = curriculum.drill(candidate.itemId)
        if (lesson != null) {
            val singleNotes = lesson.events.filter { it.notes.size == 1 }.flatMap { it.notes }
            val sourceNotes = singleNotes.ifEmpty { lesson.events.flatMap { it.notes } }
            sourceNotes.forEach { positions.add(FretPosition(it.string, it.fret)) }
        } else if (drill != null) {
            val strings = drill.params.strings?.takeIf { it.isNotEmpty() } ?: listOf(1, 2, 3, 4, 5, 6)
            val maxFret = if (candidate.skill == "openStrings") 0 else (drill.params.maxFret ?: 4)
            for (s in strings) {
                for (f in 0..maxOf(0, maxFret)) {
                    positions.add(FretPosition(s, f))
                }
            }
        }

        if (positions.size < 2) {
            val fretRange = if (candidate.skill == "openStrings") 0..0 else 0..4
            for (s in 1..6) {
                for (f in fretRange) {
                    positions.add(FretPosition(s, f))
                }
            }
        }

        val unique = positions.sortedWith(compareBy<FretPosition> { it.string }.thenBy { it.fret })
        val filtered = unique.filter { "tab:${it.string}:${it.fret}" != avoidingPromptKey }
        val pool = filtered.ifEmpty { unique }
        val chosen = pool[rng.nextInt(pool.size)]
        val maxFret = maxOf(4, minOf(12, chosen.fret))
        return WarmupPrompt(
            id = id,
            promptKey = "tab:${chosen.string}:${chosen.fret}",
            itemId = candidate.itemId,
            skill = candidate.skill,
            kind = WarmupPromptKind.TAB_TO_FRET,
            content = WarmupPromptContent.TabToFret(chosen.string, chosen.fret, maxFret),
            options = emptyList(),
            answerIndex = null,
            answerPosition = chosen,
            predictedRecall = candidate.predictedRecall,
            hint = "Dây ${chosen.string}, phím ${chosen.fret}"
        )
    }

    private fun makeNoteNamePrompt(
        id: String,
        candidate: WarmupCandidate,
        curriculum: Curriculum,
        avoidingPromptKey: String?,
        rng: SplitMix64Random
    ): WarmupPrompt {
        data class NoteSample(val string: Int, val fret: Int, val midi: Int)
        val tuning = curriculum.lesson(candidate.itemId)?.tuningMidiByStringFromSixToOne
            ?: GuitarTuning.STANDARD.pitches
        val samples = linkedSetOf<NoteSample>()
        val lesson = curriculum.lesson(candidate.itemId)
        val drill = curriculum.drill(candidate.itemId)

        if (lesson != null) {
            val singleNotes = lesson.events.filter { it.notes.size == 1 }.flatMap { it.notes }
            val sourceNotes = singleNotes.ifEmpty { lesson.events.flatMap { it.notes } }
            sourceNotes.forEach { samples.add(NoteSample(it.string, it.fret, it.midi(tuning))) }
        } else if (drill != null) {
            val low = drill.params.minMidi ?: 52
            val high = drill.params.maxMidi ?: 65
            val naturalOnly = drill.params.naturalOnly ?: true
            for (midi in low..high) {
                if (!naturalOnly || !Pitch.letter(midi).contains("♯")) {
                    val pos = FretMapper.firstPosition(midi, tuning) ?: FretPosition(1, 0)
                    samples.add(NoteSample(pos.string, pos.fret, midi))
                }
            }
        }

        if (samples.map { Pitch.letter(it.midi) }.toSet().size < 2) {
            for (midi in 52..65) {
                if (!Pitch.letter(midi).contains("♯")) {
                    val pos = FretMapper.firstPosition(midi, tuning) ?: FretPosition(1, 0)
                    samples.add(NoteSample(pos.string, pos.fret, midi))
                }
            }
        }

        val unique = samples.sortedBy { it.midi }
        val useStaff = candidate.skill == "sheetReading" || (rng.nextBoolean() && candidate.skill != "melody")
        val prefix = if (useStaff) "staff" else "noteTab"
        val filtered = unique.filter { "$prefix:${it.midi}:${Pitch.letter(it.midi)}" != avoidingPromptKey }
        val poolSamples = filtered.ifEmpty { unique }
        val chosen = poolSamples[rng.nextInt(poolSamples.size)]
        val letter = Pitch.letter(chosen.midi)
        val optionPool = if (letter.contains("♯")) Pitch.NAMES else NATURAL_LETTERS
        val (options, idx) = fourOptions(letter, optionPool, rng)
        val content = if (useStaff) {
            WarmupPromptContent.NoteNameStaff(writtenMidi = chosen.midi + 12, noteLetter = letter)
        } else {
            WarmupPromptContent.NoteNameTab(string = chosen.string, fret = chosen.fret, noteLetter = letter)
        }
        return WarmupPrompt(
            id = id,
            promptKey = "$prefix:${chosen.midi}:$letter",
            itemId = candidate.itemId,
            skill = candidate.skill,
            kind = WarmupPromptKind.NOTE_NAME,
            content = content,
            options = options,
            answerIndex = idx,
            answerPosition = null,
            predictedRecall = candidate.predictedRecall,
            hint = "Nốt $letter"
        )
    }

    private fun makeChordNamePrompt(
        id: String,
        candidate: WarmupCandidate,
        curriculum: Curriculum,
        avoidingPromptKey: String?,
        rng: SplitMix64Random
    ): WarmupPrompt {
        val allChords = curriculum.chords
        val targetNames = when {
            curriculum.lesson(candidate.itemId) != null ->
                curriculum.lesson(candidate.itemId)!!.events.mapNotNull { it.chord }.distinct()
            curriculum.drill(candidate.itemId)?.params?.chords != null ->
                curriculum.drill(candidate.itemId)!!.params.chords!!
            candidate.skill == "barreChords" ->
                allChords.filter { it.barre != null || it.name == "F" }.map { it.name }
            else -> emptyList()
        }

        val targetPool = allChords.filter { targetNames.contains(it.name) }.let {
            if (it.size < 2) allChords else it
        }
        val filtered = targetPool.filter { "chord:${it.name}" != avoidingPromptKey }
        val pool = filtered.ifEmpty { targetPool }
        val chosen = pool[rng.nextInt(pool.size)]
        val distractorPool = if (targetPool.size >= 4) targetPool.map { it.name } else allChords.map { it.name }
        val (options, idx) = fourOptions(chosen.name, distractorPool, rng)

        return WarmupPrompt(
            id = id,
            promptKey = "chord:${chosen.name}",
            itemId = candidate.itemId,
            skill = candidate.skill,
            kind = WarmupPromptKind.CHORD_NAME,
            content = WarmupPromptContent.ChordName(chosen),
            options = options,
            answerIndex = idx,
            answerPosition = null,
            predictedRecall = candidate.predictedRecall,
            hint = "Hợp âm ${chosen.name}"
        )
    }

    private fun makeStrumPatternPrompt(
        id: String,
        candidate: WarmupCandidate,
        curriculum: Curriculum,
        avoidingPromptKey: String?,
        rng: SplitMix64Random
    ): WarmupPrompt {
        val chosen = STRUM_BANK.filter {
            "strum:${it.strokes.joinToString("-")}" != avoidingPromptKey
        }.ifEmpty { STRUM_BANK }.let { it[rng.nextInt(it.size)] }

        val answer = arrowString(chosen.strokes)
        val pool = STRUM_BANK.map { arrowString(it.strokes) }
        val (options, idx) = fourOptions(answer, pool, rng)
        val audioLessonId = curriculum.lessons.firstOrNull { lesson ->
            val barRange = lesson.ticksInBar(0)
            lesson.events.filter { it.startTick in barRange }.mapNotNull { it.stroke } == chosen.strokes
        }?.id

        return WarmupPrompt(
            id = id,
            promptKey = "strum:${chosen.strokes.joinToString("-")}",
            itemId = candidate.itemId,
            skill = candidate.skill,
            kind = WarmupPromptKind.STRUM_PATTERN,
            content = WarmupPromptContent.StrumPattern(
                strokes = chosen.strokes,
                rhythmValues = chosen.rhythm,
                lessonId = audioLessonId
            ),
            options = options,
            answerIndex = idx,
            answerPosition = null,
            predictedRecall = candidate.predictedRecall,
            hint = answer
        )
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
