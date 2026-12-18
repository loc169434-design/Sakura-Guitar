package com.loctandev.sakuraguitar.core.progression

import android.content.Context
import com.loctandev.sakuraguitar.core.model.Curriculum
import com.loctandev.sakuraguitar.ui.localized
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import kotlin.math.exp
import kotlin.math.ln
import kotlin.math.roundToInt

data class SkillTracker(
    val mastery: Map<String, Double> = emptyMap()
) {
    fun level(skill: String): Double = mastery[skill] ?: 0.1

    fun observe(
        skill: String,
        correct: Int,
        total: Int,
        guess: Double = 0.2
    ): SkillTracker {
        if (total <= 0) return this
        val cappedTotal = minOf(total, 10)
        val cappedCorrect = if (total <= 10) {
            correct.coerceIn(0, total)
        } else {
            ((correct.toDouble() / total.toDouble()) * 10.0).roundToInt().coerceIn(0, 10)
        }

        val slip = 0.1
        val g = guess.coerceIn(0.01, 0.99)
        var p = level(skill).coerceIn(0.01, 0.99)

        for (idx in 0 until cappedTotal) {
            p = if (idx < cappedCorrect) {
                val num = p * (1.0 - slip)
                num / (num + (1.0 - p) * g)
            } else {
                val num = p * slip
                num / (num + (1.0 - p) * (1.0 - g))
            }
            p += (1.0 - p) * 0.1
            p = p.coerceIn(0.01, 0.99)
        }
        return copy(mastery = mastery + (skill to p))
    }

    fun weakest(skills: List<String>, limit: Int): List<String> {
        if (limit <= 0) return emptyList()
        return skills.distinct()
            .sortedWith(compareBy<String> { level(it) }.thenBy { it })
            .take(limit)
    }

    fun encodeToJson(): String {
        val obj = JSONObject()
        for ((k, v) in mastery) {
            obj.put(k, v)
        }
        return obj.toString()
    }

    companion object {
        const val STORAGE_KEY = "guitar.skills.v1"

        fun decodeFromJson(raw: String): SkillTracker {
            if (raw.isBlank()) return SkillTracker()
            return runCatching {
                val obj = JSONObject(raw)
                val map = linkedMapOf<String, Double>()
                val keys = obj.keys()
                while (keys.hasNext()) {
                    val key = keys.next()
                    map[key] = obj.optDouble(key, 0.1).coerceIn(0.01, 0.99)
                }
                SkillTracker(mastery = map)
            }.getOrDefault(SkillTracker())
        }
    }
}

data class PlacementFeatures(
    val experience: Double = 0.0,
    val chordsKnown: Double = 0.0,
    val readsTab: Double = 0.0,
    val quizFret: Double = 0.0,
    val quizTab: Double = 0.0,
    val quizStaff: Double = 0.0,
    val quizChord: Double = 0.0,
    val quizRhythm: Double = 0.0,
    val responseTime: Double = 2.5,
    val micOpenStrings: Double = 0.0,
    val micFretted: Double = 0.0,
    val micMelody: Double = 0.0,
    val micStrum: Double = 0.0,
    val micTaken: Double = 0.0
) {
    val vector: List<Double>
        get() = listOf(
            experience,
            chordsKnown,
            readsTab,
            quizFret,
            quizTab,
            quizStaff,
            quizChord,
            quizRhythm,
            responseTime,
            micOpenStrings,
            micFretted,
            micMelody,
            micStrum,
            micTaken
        )

    fun toJsonObject(): JSONObject {
        val obj = JSONObject()
        FEATURE_NAMES.zip(vector).forEach { (k, v) -> obj.put(k, v) }
        return obj
    }

    companion object {
        val FEATURE_NAMES = listOf(
            "experience",
            "chordsKnown",
            "readsTab",
            "quizFret",
            "quizTab",
            "quizStaff",
            "quizChord",
            "quizRhythm",
            "responseTime",
            "micOpenStrings",
            "micFretted",
            "micMelody",
            "micStrum",
            "micTaken"
        )

        fun fromJsonObject(obj: JSONObject): PlacementFeatures {
            return PlacementFeatures(
                experience = obj.optDouble("experience", 0.0),
                chordsKnown = obj.optDouble("chordsKnown", 0.0),
                readsTab = obj.optDouble("readsTab", 0.0),
                quizFret = obj.optDouble("quizFret", 0.0),
                quizTab = obj.optDouble("quizTab", 0.0),
                quizStaff = obj.optDouble("quizStaff", 0.0),
                quizChord = obj.optDouble("quizChord", 0.0),
                quizRhythm = obj.optDouble("quizRhythm", 0.0),
                responseTime = obj.optDouble("responseTime", 2.5),
                micOpenStrings = obj.optDouble("micOpenStrings", 0.0),
                micFretted = obj.optDouble("micFretted", 0.0),
                micMelody = obj.optDouble("micMelody", 0.0),
                micStrum = obj.optDouble("micStrum", 0.0),
                micTaken = obj.optDouble("micTaken", 0.0)
            )
        }
    }
}

data class PlacementSnapshot(
    val features: PlacementFeatures,
    val level: Int,
    val probabilities: List<Double>,
    val epochMs: Long = System.currentTimeMillis()
) {
    fun encodeToJson(): String {
        val obj = JSONObject()
        obj.put("features", features.toJsonObject())
        obj.put("level", level)
        obj.put("probabilities", JSONArray(probabilities))
        obj.put("epochMs", epochMs)
        return obj.toString()
    }

    companion object {
        const val STORAGE_KEY = "guitar.placement.v1"

        fun decodeFromJson(raw: String): PlacementSnapshot? {
            if (raw.isBlank()) return null
            return runCatching {
                val obj = JSONObject(raw)
                val probsArr = obj.optJSONArray("probabilities") ?: JSONArray()
                val probs = (0 until probsArr.length()).map { probsArr.getDouble(it) }
                PlacementSnapshot(
                    features = PlacementFeatures.fromJsonObject(obj.getJSONObject("features")),
                    level = obj.getInt("level"),
                    probabilities = probs,
                    epochMs = obj.optLong("epochMs", System.currentTimeMillis())
                )
            }.getOrNull()
        }
    }
}

data class PlacementModel(
    val schemaVersion: Int,
    val features: List<String>,
    val mean: List<Double>,
    val scale: List<Double>,
    val weights: List<List<Double>>,
    val bias: List<Double>,
    val levels: List<String>,
    val checks: List<Check>
) {
    data class Check(
        val features: List<Double>,
        val probabilities: List<Double>
    )

    fun predict(features: PlacementFeatures): List<Double> = predictVector(features.vector)

    fun predictVector(x: List<Double>): List<Double> {
        if (x.size != mean.size || scale.size != mean.size || weights.isEmpty()) {
            return listOf(0.7, 0.2, 0.08, 0.02)
        }
        val z = DoubleArray(x.size) { i ->
            val s = if (scale[i] == 0.0) 1.0 else scale[i]
            (x[i] - mean[i]) / s
        }

        val logits = DoubleArray(weights.size) { k ->
            var sum = bias.getOrElse(k) { 0.0 }
            val w = weights[k]
            for (i in 0 until minOf(w.size, z.size)) {
                sum += w[i] * z[i]
            }
            sum
        }

        val maxLogit = logits.maxOrNull() ?: 0.0
        val exps = DoubleArray(logits.size) { exp(logits[it] - maxLogit) }
        val total = exps.sum()
        return if (total > 0.0) exps.map { it / total } else logits.toList()
    }

    fun levelFor(features: PlacementFeatures): Int {
        val probs = predict(features)
        return probs.indices.maxByOrNull { probs[it] } ?: 0
    }

    companion object {
        const val ASSET_FILE_NAME = "placement-model.json"

        fun loadFromAssets(context: Context): PlacementModel {
            val text = context.assets.open(ASSET_FILE_NAME).bufferedReader(Charsets.UTF_8).use {
                it.readText()
            }
            return loadFromJson(text)
        }

        fun loadFromJson(jsonText: String): PlacementModel {
            val root = JSONObject(jsonText)
            val weightsArr = root.getJSONArray("weights")
            val weights = (0 until weightsArr.length()).map { r ->
                val row = weightsArr.getJSONArray(r)
                (0 until row.length()).map { c -> row.getDouble(c) }
            }
            val checksArr = root.optJSONArray("checks") ?: JSONArray()
            val checks = (0 until checksArr.length()).map { idx ->
                val cObj = checksArr.getJSONObject(idx)
                Check(
                    features = cObj.getJSONArray("features").toDoubleList(),
                    probabilities = cObj.getJSONArray("probabilities").toDoubleList()
                )
            }
            return PlacementModel(
                schemaVersion = root.optInt("schemaVersion", 1),
                features = root.getJSONArray("features").toStringList(),
                mean = root.getJSONArray("mean").toDoubleList(),
                scale = root.getJSONArray("scale").toDoubleList(),
                weights = weights,
                bias = root.getJSONArray("bias").toDoubleList(),
                levels = root.getJSONArray("levels").toStringList(),
                checks = checks
            )
        }

        fun initialMastery(features: PlacementFeatures, level: Int): SkillTracker {
            val clampedLevel = level.coerceIn(0, 3)
            val prior = listOf(0.10, 0.35, 0.60, 0.80)[clampedLevel]
            val hasMic = features.micTaken > 0.5

            fun blend(evidence: Double?): Double {
                val raw = evidence?.let { 0.5 * prior + 0.5 * it } ?: prior
                return raw.coerceIn(0.01, 0.99)
            }

            val map = linkedMapOf(
                "openStrings" to blend(if (hasMic) features.micOpenStrings else null),
                "fretNotes" to blend(
                    if (hasMic) 0.5 * (features.quizFret + features.micFretted) else features.quizFret
                ),
                "tabReading" to blend(features.quizTab),
                "sheetReading" to blend(features.quizStaff),
                "openChords" to blend(features.quizChord),
                "rhythm" to blend(
                    if (hasMic) 0.5 * (features.quizRhythm + features.micMelody) else features.quizRhythm
                ),
                "melody" to blend(
                    if (hasMic) 0.5 * (features.micFretted + features.micMelody) else null
                ),
                "strumming" to blend(if (hasMic) features.micStrum else null),
                "chordChanges" to blend(if (hasMic) features.micStrum else null),
                "fingerpicking" to (prior * 0.7).coerceIn(0.01, 0.99),
                "barreChords" to (prior * 0.7).coerceIn(0.01, 0.99)
            )
            return SkillTracker(mastery = map)
        }
    }
}

data class ReviewFeatures(
    val mastery: Double,
    val daysSinceSeen: Double,
    val attempts: Int,
    val recentAccuracy: Double,
    val medianResponseMs: Double,
    val kind: String
)

class ReviewModel private constructor(
    private val parameters: Parameters?
) {
    data class Check(
        val mastery: Double,
        val daysSinceSeen: Double,
        val attempts: Int,
        val recentAccuracy: Double,
        val medianResponseMs: Double,
        val kind: String,
        val probability: Double
    ) {
        val features: ReviewFeatures
            get() = ReviewFeatures(
                mastery = mastery,
                daysSinceSeen = daysSinceSeen,
                attempts = attempts,
                recentAccuracy = recentAccuracy,
                medianResponseMs = medianResponseMs,
                kind = kind
            )
    }

    data class Parameters(
        val schemaVersion: Int,
        val features: List<String>,
        val rtLogMean: Double,
        val rtLogStd: Double,
        val clampMin: List<Double>,
        val clampMax: List<Double>,
        val mean: List<Double>,
        val scale: List<Double>,
        val weights: List<Double>,
        val bias: Double,
        val checks: List<Check>
    )

    val checks: List<Check>
        get() = parameters?.checks ?: emptyList()

    fun recallProbability(f: ReviewFeatures, userBias: Double = 0.0): Double {
        val p = parameters
        if (p == null) {
            val decay = exp(-f.daysSinceSeen / maxOf(1.0, 2.0 + f.attempts.toDouble()))
            val base = (0.25 + 0.7 * (0.6 * f.mastery + 0.4 * f.recentAccuracy) * decay).coerceIn(0.01, 0.99)
            if (userBias == 0.0) return base
            val logit = (ln(base / (1.0 - base)) + userBias).coerceIn(-30.0, 30.0)
            return (1.0 / (1.0 + exp(-logit))).coerceIn(0.01, 0.99)
        }

        val logDays = ln(1.0 + maxOf(0.0, f.daysSinceSeen))
        val logAttempts = ln(1.0 + maxOf(0.0, f.attempts.toDouble()))
        val rtLog = ln(1.0 + maxOf(0.0, f.medianResponseMs))
        val rtStdSafe = if (p.rtLogStd > 1e-9) p.rtLogStd else 1.0
        val responseTimeZ = (rtLog - p.rtLogMean) / rtStdSafe

        val raw = doubleArrayOf(
            f.mastery,
            logDays,
            logAttempts,
            f.recentAccuracy,
            responseTimeZ,
            if (f.kind == "tabToFret") 1.0 else 0.0,
            if (f.kind == "noteName") 1.0 else 0.0,
            if (f.kind == "chordName") 1.0 else 0.0,
            if (f.kind == "strumPattern") 1.0 else 0.0,
            f.mastery * logDays
        )

        var logit = p.bias + userBias
        for (i in raw.indices) {
            val clampedX = raw[i].coerceIn(p.clampMin[i], p.clampMax[i])
            val s = if (p.scale[i] == 0.0) 1.0 else p.scale[i]
            val z = (clampedX - p.mean[i]) / s
            logit += p.weights[i] * z
        }

        val boundedLogit = logit.coerceIn(-30.0, 30.0)
        return 1.0 / (1.0 + exp(-boundedLogit))
    }

    fun updatedBias(bias: Double, predicted: Double, correct: Boolean): Double {
        val target = if (correct) 1.0 else 0.0
        return (bias + 0.05 * (target - predicted)).coerceIn(-1.0, 1.0)
    }

    companion object {
        const val ASSET_FILE_NAME = "review-model.json"
        val HEURISTIC = ReviewModel(parameters = null)

        fun loadFromAssets(context: Context): ReviewModel {
            return runCatching {
                val text = context.assets.open(ASSET_FILE_NAME).bufferedReader(Charsets.UTF_8).use {
                    it.readText()
                }
                loadFromJson(text)
            }.getOrDefault(HEURISTIC)
        }

        fun loadFromJson(jsonText: String): ReviewModel {
            val root = JSONObject(jsonText)
            val checksArr = root.optJSONArray("checks") ?: JSONArray()
            val checks = (0 until checksArr.length()).map { idx ->
                val cObj = checksArr.getJSONObject(idx)
                Check(
                    mastery = cObj.getDouble("mastery"),
                    daysSinceSeen = cObj.getDouble("daysSinceSeen"),
                    attempts = cObj.getInt("attempts"),
                    recentAccuracy = cObj.getDouble("recentAccuracy"),
                    medianResponseMs = cObj.getDouble("medianResponseMs"),
                    kind = cObj.getString("kind"),
                    probability = cObj.getDouble("probability")
                )
            }
            val params = Parameters(
                schemaVersion = root.optInt("schemaVersion", 1),
                features = root.getJSONArray("features").toStringList(),
                rtLogMean = root.getDouble("rtLogMean"),
                rtLogStd = root.getDouble("rtLogStd"),
                clampMin = root.getJSONArray("clampMin").toDoubleList(),
                clampMax = root.getJSONArray("clampMax").toDoubleList(),
                mean = root.getJSONArray("mean").toDoubleList(),
                scale = root.getJSONArray("scale").toDoubleList(),
                weights = root.getJSONArray("weights").toDoubleList(),
                bias = root.getDouble("bias"),
                checks = checks
            )
            require(
                params.features.size == 10 &&
                    params.clampMin.size == 10 &&
                    params.clampMax.size == 10 &&
                    params.mean.size == 10 &&
                    params.scale.size == 10 &&
                    params.weights.size == 10
            ) { "Invalid review-model.json dimensions" }
            return ReviewModel(parameters = params)
        }
    }
}

data class ProgramPlan(
    val length: Int = 90,
    val level: Int = 0,
    val weekdays: Set<Int> = setOf(2, 4, 6), // 1 = Sun, 2 = Mon ... 7 = Sat (matching iOS Calendar.weekday)
    val minutes: Int = 20,
    val reminderMinutes: Int? = null,
    val startDateIso: String = LocalDate.now().toString(),
    val startStage: Int = startStageForLevel(level),
    val pointer: Int = 0,
    val completedDays: Set<Int> = emptySet(),
    val checkins: List<Checkin> = emptyList(),
    val history: Map<String, Double> = emptyMap()
) {
    data class Checkin(
        val dayIndex: Int,
        val level: Int,
        val accuracy: Double
    )

    data class Session(
        val newItems: List<String>,
        val reviewItem: String?,
        val remedialItem: String?
    ) {
        val items: List<String>
            get() = buildList {
                remedialItem?.let { add(it) }
                addAll(newItems)
                reviewItem?.let { add(it) }
            }
    }

    val newPerSession: Int
        get() {
            val base = when (minutes) {
                10 -> 1
                30 -> 3
                else -> 2
            }
            return base + if (length == 60) 1 else 0
        }

    fun sequence(curriculum: Curriculum): List<String> {
        return curriculum.stages
            .filter { it.index >= startStage }
            .sortedBy { it.index }
            .flatMap { it.items }
    }

    fun dayIndex(onDate: LocalDate = LocalDate.now()): Int? {
        val start = runCatching { LocalDate.parse(startDateIso) }.getOrDefault(onDate)
        val day = ChronoUnit.DAYS.between(start, onDate).toInt()
        return if (day in 0 until length) day else null
    }

    fun scheduledDays(): List<Int> {
        val start = runCatching { LocalDate.parse(startDateIso) }.getOrDefault(LocalDate.now())
        return (0 until length).filter { offset ->
            val date = start.plusDays(offset.toLong())
            val iosWeekday = (date.dayOfWeek.value % 7) + 1
            weekdays.contains(iosWeekday)
        }
    }

    fun currentStageIndex(curriculum: Curriculum): Int {
        val seq = sequence(curriculum)
        if (seq.isEmpty()) return startStage
        val targetId = if (pointer < seq.size) seq[pointer] else seq.last()
        return curriculum.stages.firstOrNull { it.items.contains(targetId) }?.index ?: startStage
    }

    fun todaySession(
        tracker: SkillTracker,
        curriculum: Curriculum,
        makeUp: Boolean = true,
        onDate: LocalDate = LocalDate.now()
    ): Session? {
        if (dayIndex(onDate) == null && !makeUp) return null
        if (!makeUp) {
            val iosWeekday = (onDate.dayOfWeek.value % 7) + 1
            if (!weekdays.contains(iosWeekday)) return null
        }

        val seq = sequence(curriculum)
        val newItems = if (pointer < seq.size) {
            seq.subList(pointer, minOf(seq.size, pointer + newPerSession))
        } else {
            emptyList()
        }

        var remedialItem: String? = null
        if (pointer in 1..seq.size) {
            val lastFinishedId = seq[pointer - 1]
            val stage = curriculum.stages.firstOrNull { it.items.contains(lastFinishedId) }
            if (stage != null && stage.skills.isNotEmpty()) {
                val meanMastery = stage.skills.map { tracker.level(it) }.average()
                if (meanMastery < 0.5) {
                    val candidates = stage.items.filter { !newItems.contains(it) }
                    val recorded = candidates.filter { history.containsKey(it) }
                    remedialItem = recorded.minByOrNull { history[it] ?: 1.0 } ?: candidates.firstOrNull()
                }
            }
        }

        val stageIdx = currentStageIndex(curriculum)
        val reachedSkills = curriculum.stages.filter { it.index <= stageIdx }.flatMap { it.skills }
        val weakest = tracker.weakest(reachedSkills, limit = 2).toSet()
        var reviewItem: String? = null
        if (weakest.isNotEmpty()) {
            val excluded = (newItems + listOfNotNull(remedialItem)).toSet()
            reviewItem = curriculum.drills.firstOrNull {
                weakest.contains(it.skill) && !excluded.contains(it.id)
            }?.id ?: curriculum.lessons.firstOrNull { lesson ->
                lesson.skills.any { weakest.contains(it) } && !excluded.contains(lesson.id)
            }?.id
        }

        val session = Session(newItems = newItems, reviewItem = reviewItem, remedialItem = remedialItem)
        return if (session.items.isEmpty()) null else session
    }

    fun complete(
        session: Session,
        results: Map<String, Double>,
        curriculum: Curriculum,
        onDate: LocalDate = LocalDate.now()
    ): ProgramPlan {
        val nextHistory = history.toMutableMap()
        for ((id, score) in results) {
            nextHistory[id] = maxOf(nextHistory[id] ?: 0.0, score)
        }
        val seqCount = sequence(curriculum).size
        val nextPointer = minOf(seqCount, pointer + session.newItems.size)
        val nextCompleted = dayIndex(onDate)?.let { completedDays + it } ?: completedDays
        return copy(
            pointer = nextPointer,
            completedDays = nextCompleted,
            history = nextHistory
        )
    }

    fun behindCount(onDate: LocalDate = LocalDate.now()): Int {
        val dayIdx = dayIndex(onDate) ?: return 0
        val scheduledSoFar = scheduledDays().count { it < dayIdx }
        val expectedPointer = scheduledSoFar * newPerSession
        val gap = expectedPointer - pointer
        return if (gap > newPerSession) maxOf(1, gap / maxOf(1, newPerSession)) else 0
    }

    fun isCheckinDue(onDate: LocalDate = LocalDate.now()): Boolean {
        val dayIdx = dayIndex(onDate) ?: return false
        val week = dayIdx / 7
        if (week < 1) return false
        if (checkins.any { it.dayIndex / 7 == week }) return false
        val weekRange = ((week - 1) * 7) until (week * 7)
        return completedDays.any { it in weekRange }
    }

    fun encodeToJson(): String {
        val obj = JSONObject()
        obj.put("length", length)
        obj.put("level", level)
        obj.put("weekdays", JSONArray(weekdays.sorted()))
        obj.put("minutes", minutes)
        if (reminderMinutes != null) obj.put("reminderMinutes", reminderMinutes)
        obj.put("startDateIso", startDateIso)
        obj.put("startStage", startStage)
        obj.put("pointer", pointer)
        obj.put("completedDays", JSONArray(completedDays.sorted()))
        val checkinsArr = JSONArray()
        for (c in checkins) {
            checkinsArr.put(
                JSONObject()
                    .put("dayIndex", c.dayIndex)
                    .put("level", c.level)
                    .put("accuracy", c.accuracy)
            )
        }
        obj.put("checkins", checkinsArr)
        val histObj = JSONObject()
        history.forEach { (k, v) -> histObj.put(k, v) }
        obj.put("history", histObj)
        return obj.toString()
    }

    companion object {
        const val STORAGE_KEY = "guitar.program.v1"

        fun startStageForLevel(level: Int): Int {
            return listOf(1, 4, 7, 9)[level.coerceIn(0, 3)]
        }

        fun decodeFromJson(raw: String): ProgramPlan? {
            if (raw.isBlank()) return null
            return runCatching {
                val obj = JSONObject(raw)
                val weekdaysArr = obj.optJSONArray("weekdays") ?: JSONArray()
                val weekdays = (0 until weekdaysArr.length()).mapTo(linkedSetOf()) { weekdaysArr.getInt(it) }
                val doneArr = obj.optJSONArray("completedDays") ?: JSONArray()
                val doneDays = (0 until doneArr.length()).mapTo(linkedSetOf()) { doneArr.getInt(it) }
                val checkinsArr = obj.optJSONArray("checkins") ?: JSONArray()
                val parsedCheckins = (0 until checkinsArr.length()).mapNotNull { idx ->
                    val cObj = checkinsArr.optJSONObject(idx) ?: return@mapNotNull null
                    Checkin(
                        dayIndex = cObj.optInt("dayIndex", 0),
                        level = cObj.optInt("level", 0),
                        accuracy = cObj.optDouble("accuracy", 0.0)
                    )
                }
                val histObj = obj.optJSONObject("history") ?: JSONObject()
                val hist = linkedMapOf<String, Double>()
                val keys = histObj.keys()
                while (keys.hasNext()) {
                    val k = keys.next()
                    hist[k] = histObj.optDouble(k, 0.0)
                }
                val lvl = obj.optInt("level", 0).coerceIn(0, 3)
                ProgramPlan(
                    length = if (obj.optInt("length", 90) == 60) 60 else 90,
                    level = lvl,
                    weekdays = if (weekdays.isEmpty()) setOf(2, 4, 6) else weekdays,
                    minutes = obj.optInt("minutes", 20),
                    reminderMinutes = if (obj.has("reminderMinutes") && !obj.isNull("reminderMinutes")) {
                        obj.optInt("reminderMinutes")
                    } else {
                        null
                    },
                    startDateIso = obj.optString("startDateIso", LocalDate.now().toString()),
                    startStage = obj.optInt("startStage", startStageForLevel(lvl)),
                    pointer = obj.optInt("pointer", 0),
                    completedDays = doneDays,
                    checkins = parsedCheckins,
                    history = hist
                )
            }.getOrNull()
        }
    }
}

object TutorScript {
    val STYLE_EXPLANATIONS: Map<String, String> = mapOf(
        "pop" to localized("Điệu Pop nhịp 4/4 sôi nổi, quạt đều tay xuống, xuống, lên, lên, xuống, lên.", "Upbeat 4/4 pop. Strum down, down, up, up, down, up."),
        "ballad" to localized("Điệu Ballad nhẹ nhàng, nhấn êm ở phách mạnh và nối hợp âm mượt mà.", "Play the ballad gently, emphasize the strong beats, and connect chords smoothly."),
        "slowrock" to localized("Điệu Slow Rock nhịp 6/8 chia ba, rải hoặc quạt đều theo từng chùm ba nốt.", "Slow rock is in 6/8. Keep an even feel across each group of three notes."),
        "valse" to localized("Điệu Valse nhịp 3/4, đếm một hai ba với nốt bass rõ ở phách một.", "Waltz is in 3/4. Count one, two, three, with a clear bass note on beat one."),
        "bolero" to localized("Điệu Bolero chậm rãi, giữ bass dẫn ở phách một rồi búng gọn dây cao.", "Play bolero slowly, lead with the bass on beat one, then pick the high strings cleanly."),
        "rumba" to localized("Điệu Rumba có nhấn đảo phách nhẹ nhàng, cổ tay thả lỏng theo nhịp.", "Add gentle syncopation to the rumba and keep your wrist relaxed."),
        "flamenco" to localized("Điệu Flamenco dứt khoát, quạt ngón sắc nét và giữ nhịp thật chắc.", "Play flamenco with crisp finger strums and a steady beat."),
        "reggae" to localized("Điệu Reggae nhấn gọn ở phách nghịch và ngắt tiếng nhanh sau mỗi cú quạt.", "Accent the offbeats in reggae and mute quickly after each strum."),
        "bossa" to localized("Điệu Bossa Nova ngón cái giữ bass đều, các ngón cao móc đảo phách nhẹ.", "In bossa nova, keep a steady bass with your thumb and add light syncopation on the treble strings."),
        "travis" to localized("Kiểu Travis ngón cái luân phiên dây bass đều đặn, ngón cao xen giai điệu.", "For Travis picking, alternate the bass steadily with your thumb while your fingers add the melody."),
        "pima" to localized("Kiểu rải P-I-M-A phân ngón cái đánh bass và ba ngón trỏ, giữa, áp út gảy dây cao.", "For P-I-M-A picking, use your thumb for bass and index, middle, and ring fingers for the treble strings."),
        "classical" to localized("Phong cách cổ điển gảy rõ từng nốt giai điệu và giữ âm vang tự nhiên.", "For classical style, pick each melody note clearly and let it ring naturally.")
    )

    fun warmupIntro(required: Int, seconds: Int, seed: Int = 0): String {
        return pick(
            listOf(
                localized("Ôn bài $seconds giây. Cần đúng $required câu.", "Review for $seconds seconds. Get $required answers right."),
                localized("Khởi động $seconds giây nào. Mục tiêu $required câu đúng.", "Let's warm up for $seconds seconds. Aim for $required correct answers."),
                localized("Cùng ôn nhanh trong $seconds giây, cần $required câu chuẩn.", "Let's review for $seconds seconds. Get $required answers right.")
            ),
            seed
        )
    }

    fun correct(streak: Int, seed: Int = 0): String {
        if (streak == 3) {
            return pick(
                listOf(
                    localized("Chuỗi 3 câu đúng rồi!", "That's three correct in a row!"),
                    localized("Ba câu liên tiếp chuẩn xác!", "Three answers right in a row!"),
                    localized("Tuyệt, 3 câu liền không sai!", "Great, three correct without a mistake!")
                ),
                seed
            )
        }
        if (streak >= 5 && streak % 5 == 0) {
            return pick(
                listOf(
                    localized("Quá đỉnh, chuỗi $streak câu đúng!", "Amazing, $streak correct in a row!"),
                    localized("$streak câu liên tiếp chuẩn xác!", "$streak answers right in a row!"),
                    localized("Giữ phong độ, $streak câu liền rồi!", "Keep it up, that's $streak in a row!")
                ),
                seed
            )
        }
        return pick(listOf(
            localized("Đúng rồi!", "That's right!"),
            localized("Chuẩn xác!", "Correct!"),
            localized("Tuyệt vời!", "Excellent!"),
            localized("Hay lắm!", "Well done!"),
            localized("Chính xác!", "Exactly!")
        ), seed)
    }

    fun wrong(hint: String?, seed: Int = 0): String {
        val trimmed = hint?.trim().orEmpty()
        return if (trimmed.isNotEmpty()) {
            pick(
                listOf(
                    localized("Chưa đúng. $trimmed.", "Not quite. $trimmed."),
                    localized("Gần đúng rồi. $trimmed.", "Almost there. $trimmed."),
                    localized("Thử lại nhé: $trimmed.", "Try again: $trimmed."),
                    localized("Xem lại nào: $trimmed.", "Let's review: $trimmed.")
                ),
                seed
            )
        } else {
            pick(
                listOf(
                    localized("Chưa đúng, thử lại nhé.", "Not quite. Try again."),
                    localized("Gần đúng rồi, nghe kỹ hơn một chút.", "Almost there. Listen a little more carefully."),
                    localized("Thử lại lần nữa nào.", "Let's try once more."),
                    localized("Chậm lại một nhịp nhé.", "Slow down a little.")
                ),
                seed
            )
        }
    }

    fun lessonIntro(title: String, coaching: String, seed: Int = 0): String {
        val cleanTitle = title.trim()
        val cleanCoaching = coaching.trim()
        val opener = pick(
                listOf(localized("Bài $cleanTitle.", "Lesson: $cleanTitle."), localized("Cùng tập $cleanTitle.", "Let's practice $cleanTitle."), localized("Bắt đầu bài $cleanTitle.", "Starting $cleanTitle.")),
            seed
        )
        return if (cleanCoaching.isEmpty()) opener else "$opener $cleanCoaching"
    }

    fun playAlongSummary(accuracy: Double, stars: Int, seed: Int = 0): String {
        val percent = (accuracy.coerceIn(0.0, 1.0) * 100.0).roundToInt()
        return when {
            stars >= 3 -> pick(
                listOf(
                    localized("Xuất sắc! Đạt $percent phần trăm, trọn 3 sao!", "Excellent! $percent percent. Three stars!"),
                    localized("Tuyệt vời, $percent phần trăm và 3 sao vàng!", "Great! $percent percent and three stars!"),
                    localized("Chơi rất mượt, $percent phần trăm, 3 sao luôn!", "Smooth playing! $percent percent. Three stars!")
                ),
                seed
            )
            stars == 2 -> pick(
                listOf(
                    localized("Tốt lắm! Đạt $percent phần trăm, được 2 sao.", "Well done! $percent percent. Two stars."),
                    localized("Khá chắc nhịp, $percent phần trăm và 2 sao!", "Steady playing! $percent percent and two stars."),
                    localized("Rất ổn, $percent phần trăm, chút nữa là 3 sao.", "Nice work! $percent percent. Nearly three stars.")
                ),
                seed
            )
            stars == 1 -> pick(
                listOf(
                    localized("Hoàn thành bài với $percent phần trăm, 1 sao.", "Lesson complete! $percent percent. One star."),
                    localized("Đạt $percent phần trăm, tập thêm chút nữa nhé.", "$percent percent. Keep practicing.")
                ),
                seed
            )
            else -> pick(
                listOf(
                    localized("Đạt $percent phần trăm, giảm tốc độ tập lại nhé.", "$percent percent. Try again at a slower speed."),
                    localized("Mới được $percent phần trăm, thử chậm hơn một nhịp nào.", "$percent percent. Try a slower tempo.")
                ),
                seed
            )
        }
    }

    fun sampleLine(seed: Int = 0): String {
        return pick(
            listOf(
                localized("Xin chào, cùng luyện đàn với Sakura Guitar nhé.", "Hello! Let's practice guitar with Sakura Guitar."),
                localized("Sẵn sàng giữ nhịp và gảy thật tròn tiếng nào.", "Get ready to keep time and play each note clearly."),
                localized("Chào bạn, bắt đầu buổi tập hôm nay nhé.", "Hi! Let's start today's practice.")
            ),
            seed
        )
    }

    private fun pick(options: List<String>, seed: Int): String {
        if (options.isEmpty()) return ""
        val count = options.size
        val idx = ((seed % count) + count) % count
        return options[idx]
    }
}

private fun JSONArray.toDoubleList(): List<Double> = (0 until length()).map { getDouble(it) }
private fun JSONArray.toStringList(): List<String> = (0 until length()).map { getString(it) }
