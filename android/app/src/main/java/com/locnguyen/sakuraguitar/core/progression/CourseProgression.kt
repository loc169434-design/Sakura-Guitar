package com.locnguyen.sakuraguitar.core.progression

import com.locnguyen.sakuraguitar.ui.localized
import com.locnguyen.sakuraguitar.core.model.CourseUnit
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.CurriculumItem
import com.locnguyen.sakuraguitar.core.model.DifficultyTier
import org.json.JSONObject
import java.time.LocalDate
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.roundToInt

sealed interface SubExercise {
    val shortLabel: String

    data class Hand3D(
        val title: String,
        val chordNames: List<String>,
        val lessonId: String?
    ) : SubExercise {
        val lessonID: String?
            get() = lessonId
        override val shortLabel: String
            get() = "Tay 3D"
    }

    data class Theory(
        val cardId: String
    ) : SubExercise {
        val cardID: String
            get() = cardId
        override val shortLabel: String
            get() = localized("Ghi nhớ", "Remember")
    }

    data class Drill(
        val drillId: String
    ) : SubExercise {
        val drillID: String
            get() = drillId
        override val shortLabel: String
            get() = localized("Kiểm tra", "Quiz")
    }

    data class Practice(
        val lessonId: String
    ) : SubExercise {
        val lessonID: String
            get() = lessonId
        override val shortLabel: String
            get() = localized("Chơi đàn", "Play guitar")
    }

    data class SpacedReview(
        val reviewItemIds: List<String>,
        val currentItemIds: List<String>
    ) : SubExercise {
        val reviewItemIDs: List<String>
            get() = reviewItemIds
        val currentItemIDs: List<String>
            get() = currentItemIds
        override val shortLabel: String
            get() = localized("Ôn bài cũ", "Review")
    }
}

data class SubLesson(
    val id: String,
    val unitId: String,
    val indexInUnit: Int,
    val tier: DifficultyTier,
    val title: String,
    val subtitle: String,
    val coverSpec: LessonCoverStyle,
    val primaryItemIds: List<String>,
    val exercises: List<SubExercise>
) {
    val unitID: String
        get() = unitId
    val primaryItemIDs: List<String>
        get() = primaryItemIds
}

data class SubLessonRecord(
    val stars: Int = 0,
    val bestPercent: Int = 0,
    val completedCount: Int = 0
)

data class StarSummary(
    val earned: Int,
    val max: Int
) {
    val first: Int
        get() = earned
    val second: Int
        get() = max
}

data class StarProgressStore(
    val records: Map<String, SubLessonRecord> = emptyMap()
) {
    fun starsFor(subLessonId: String): Int = records[subLessonId]?.stars ?: 0

    fun stars(subLessonId: String): Int = starsFor(subLessonId)

    fun bestPercentFor(subLessonId: String): Int = records[subLessonId]?.bestPercent ?: 0

    fun recordResult(subLessonId: String, accuracy: Double): StarProgressStore {
        val clamped = accuracy.coerceIn(0.0, 1.0)
        val earned = starsForAccuracy(clamped)
        val pct = (clamped * 100.0).roundToInt()
        val existing = records[subLessonId] ?: SubLessonRecord()
        val updated = existing.copy(
            stars = maxOf(existing.stars, earned),
            bestPercent = maxOf(existing.bestPercent, pct),
            completedCount = existing.completedCount + 1
        )
        return copy(records = records + (subLessonId to updated))
    }

    fun withRecordedResult(subLessonId: String, accuracy: Double): StarProgressStore =
        recordResult(subLessonId, accuracy)

    fun unitStars(unit: CourseUnit, curriculum: Curriculum): StarSummary {
        val subs = CourseProgression.subLessons(unit, curriculum)
        val earned = subs.sumOf { starsFor(it.id) }
        return StarSummary(earned = earned, max = subs.size * 3)
    }

    fun totalStars(curriculum: Curriculum): StarSummary {
        val subs = CourseProgression.allSubLessons(curriculum)
        val earned = subs.sumOf { starsFor(it.id) }
        return StarSummary(earned = earned, max = subs.size * 3)
    }

    fun encodeToJson(): String {
        val root = JSONObject()
        val recsObj = JSONObject()
        for ((key, rec) in records) {
            val obj = JSONObject()
            obj.put("stars", rec.stars)
            obj.put("bestPercent", rec.bestPercent)
            obj.put("completedCount", rec.completedCount)
            recsObj.put(key, obj)
        }
        root.put("records", recsObj)
        return root.toString()
    }

    fun encoded(): String = encodeToJson()

    companion object {
        const val STORAGE_KEY = "guitar.sublessonStars.v1"

        fun load(raw: String): StarProgressStore = decodeFromJson(raw)

        fun starsForAccuracy(accuracy: Double): Int {
            return when {
                accuracy >= 0.90 -> 3
                accuracy >= 0.75 -> 2
                accuracy >= 0.60 -> 1
                else -> 0
            }
        }

        fun decodeFromJson(raw: String): StarProgressStore {
            if (raw.isBlank()) return StarProgressStore()
            return runCatching {
                val root = JSONObject(raw)
                val recsObj = root.optJSONObject("records") ?: return StarProgressStore()
                val parsed = linkedMapOf<String, SubLessonRecord>()
                val keys = recsObj.keys()
                while (keys.hasNext()) {
                    val key = keys.next()
                    val obj = recsObj.optJSONObject(key) ?: continue
                    parsed[key] = SubLessonRecord(
                        stars = obj.optInt("stars", 0),
                        bestPercent = obj.optInt("bestPercent", 0),
                        completedCount = obj.optInt("completedCount", 0)
                    )
                }
                StarProgressStore(records = parsed)
            }.getOrDefault(StarProgressStore())
        }
    }
}

data class HeartsState(
    val hearts: Int = MAX_FREE_HEARTS,
    val isSubscriber: Boolean = false,
    val subscriptionPlan: String? = null,
    val lastRegenAnchorEpochSec: Double? = null
) {
    fun refreshed(nowEpochSec: Double = currentEpochSec()): HeartsState {
        if (isSubscriber) {
            return copy(hearts = MAX_FREE_HEARTS, lastRegenAnchorEpochSec = null)
        }
        if (hearts >= MAX_FREE_HEARTS) {
            return copy(hearts = MAX_FREE_HEARTS, lastRegenAnchorEpochSec = null)
        }
        val anchor = lastRegenAnchorEpochSec ?: return copy(lastRegenAnchorEpochSec = nowEpochSec)
        if (nowEpochSec < anchor) {
            return copy(lastRegenAnchorEpochSec = nowEpochSec)
        }
        val elapsed = maxOf(0.0, nowEpochSec - anchor)
        val gained = (elapsed / REGEN_INTERVAL_SECONDS).toInt()
        return if (gained > 0) {
            val nextHearts = minOf(MAX_FREE_HEARTS, hearts + gained)
            val nextAnchor = if (nextHearts >= MAX_FREE_HEARTS) {
                null
            } else {
                anchor + gained.toDouble() * REGEN_INTERVAL_SECONDS
            }
            copy(hearts = nextHearts, lastRegenAnchorEpochSec = nextAnchor)
        } else {
            this
        }
    }

    fun canStartLesson(nowEpochSec: Double = currentEpochSec()): Boolean {
        if (isSubscriber) return true
        return refreshed(nowEpochSec).hearts > 0
    }

    fun consumeHeart(nowEpochSec: Double = currentEpochSec()): Pair<HeartsState, Boolean> {
        if (isSubscriber) return this to true
        val current = refreshed(nowEpochSec)
        if (current.hearts <= 0) {
            val anchored = if (current.lastRegenAnchorEpochSec == null) {
                current.copy(lastRegenAnchorEpochSec = nowEpochSec)
            } else {
                current
            }
            return anchored to false
        }
        val nextHearts = current.hearts - 1
        val nextAnchor = current.lastRegenAnchorEpochSec ?: nowEpochSec
        return current.copy(hearts = nextHearts, lastRegenAnchorEpochSec = nextAnchor) to true
    }

    fun withConsumedHeart(nowEpochSec: Double = currentEpochSec()): Pair<HeartsState, Boolean> =
        consumeHeart(nowEpochSec)

    fun earnHeart(nowEpochSec: Double = currentEpochSec()): Pair<HeartsState, Boolean> {
        if (isSubscriber) {
            return copy(hearts = MAX_FREE_HEARTS, lastRegenAnchorEpochSec = null) to false
        }
        val current = refreshed(nowEpochSec)
        if (current.hearts >= MAX_FREE_HEARTS) {
            return current.copy(hearts = MAX_FREE_HEARTS, lastRegenAnchorEpochSec = null) to false
        }
        val nextHearts = minOf(MAX_FREE_HEARTS, current.hearts + 1)
        val nextAnchor = if (nextHearts >= MAX_FREE_HEARTS) {
            null
        } else {
            current.lastRegenAnchorEpochSec ?: nowEpochSec
        }
        return current.copy(hearts = nextHearts, lastRegenAnchorEpochSec = nextAnchor) to true
    }

    fun withEarnedHeart(nowEpochSec: Double = currentEpochSec()): Pair<HeartsState, Boolean> =
        earnHeart(nowEpochSec)

    fun refillFull(): HeartsState =
        copy(hearts = MAX_FREE_HEARTS, lastRegenAnchorEpochSec = null)

    fun withRefillFull(): HeartsState = refillFull()

    fun activatePro(plan: String): HeartsState =
        copy(
            isSubscriber = true,
            subscriptionPlan = plan,
            hearts = MAX_FREE_HEARTS,
            lastRegenAnchorEpochSec = null
        )

    fun withActivatedPro(plan: String): HeartsState = activatePro(plan)

    fun deactivateProForTesting(): HeartsState =
        copy(
            isSubscriber = false,
            subscriptionPlan = null,
            hearts = MAX_FREE_HEARTS,
            lastRegenAnchorEpochSec = null
        )

    fun withDeactivatedProForTesting(): HeartsState = deactivateProForTesting()

    fun nextHeartCountdownText(nowEpochSec: Double = currentEpochSec()): String? {
        if (isSubscriber) return null
        val current = refreshed(nowEpochSec)
        if (current.hearts >= MAX_FREE_HEARTS) return null
        val anchor = current.lastRegenAnchorEpochSec ?: nowEpochSec
        val elapsed = maxOf(0.0, nowEpochSec - anchor)
        val remaining = maxOf(1, ceil(REGEN_INTERVAL_SECONDS - elapsed).toInt())
        val h = remaining / 3600
        val m = (remaining % 3600) / 60
        val s = remaining % 60
        return if (h > 0) {
            String.format(Locale.US, "%02d:%02d:%02d", h, m, s)
        } else {
            String.format(Locale.US, "%02d:%02d", m, s)
        }
    }

    fun encodeToJson(): String {
        val obj = JSONObject()
        obj.put("hearts", hearts)
        obj.put("isSubscriber", isSubscriber)
        if (subscriptionPlan != null) obj.put("subscriptionPlan", subscriptionPlan)
        if (lastRegenAnchorEpochSec != null) obj.put("lastRegenAnchor", lastRegenAnchorEpochSec)
        return obj.toString()
    }

    fun encoded(): String = encodeToJson()

    companion object {
        const val MAX_FREE_HEARTS = 5
        const val REGEN_MINUTES = 30
        const val REGEN_INTERVAL_SECONDS = 30.0 * 60.0
        const val STORAGE_KEY = "guitar.hearts.v1"

        fun load(raw: String): HeartsState = decodeFromJson(raw)

        fun currentEpochSec(): Double = System.currentTimeMillis().toDouble() / 1000.0

        fun decodeFromJson(raw: String): HeartsState {
            if (raw.isBlank()) return HeartsState()
            return runCatching {
                val obj = JSONObject(raw)
                HeartsState(
                    hearts = obj.optInt("hearts", MAX_FREE_HEARTS).coerceIn(0, MAX_FREE_HEARTS),
                    isSubscriber = obj.optBoolean("isSubscriber", false),
                    subscriptionPlan = if (obj.has("subscriptionPlan") && !obj.isNull("subscriptionPlan")) {
                        obj.optString("subscriptionPlan")
                    } else {
                        null
                    },
                    lastRegenAnchorEpochSec = if (obj.has("lastRegenAnchor") && !obj.isNull("lastRegenAnchor")) {
                        obj.optDouble("lastRegenAnchor")
                    } else {
                        null
                    }
                )
            }.getOrDefault(HeartsState())
        }
    }
}

class TabScanQuotaStore(
    private val readString: (String) -> String?,
    private val writeString: (String, String) -> Unit,
    private val todayProvider: () -> LocalDate = { LocalDate.now() }
) {
    constructor(
        prefs: android.content.SharedPreferences,
        todayProvider: () -> LocalDate = { LocalDate.now() }
    ) : this(
        readString = { key -> prefs.getString(key, null) },
        writeString = { key, value -> prefs.edit().putString(key, value).apply() },
        todayProvider = todayProvider
    )

    constructor(
        context: android.content.Context,
        todayProvider: () -> LocalDate = { LocalDate.now() }
    ) : this(
        prefs = context.applicationContext.getSharedPreferences(
            PREFS_FILE_NAME,
            android.content.Context.MODE_PRIVATE
        ),
        todayProvider = todayProvider
    )

    fun usedToday(now: LocalDate = todayProvider()): Int {
        val stored = storedDate() ?: return 0
        val count = readString(KEY_COUNT)?.toIntOrNull()?.coerceAtLeast(0) ?: 0
        // Reset only when calendar advances forward; clock rollback preserves current count.
        return if (now.isAfter(stored)) 0 else count
    }

    fun remaining(isPro: Boolean, now: LocalDate = todayProvider()): Int {
        return if (isPro) Int.MAX_VALUE else (FREE_DAILY_LIMIT - usedToday(now)).coerceAtLeast(0)
    }

    fun canScan(isPro: Boolean, now: LocalDate = todayProvider()): Boolean {
        return isPro || remaining(isPro = false, now = now) > 0
    }

    fun recordSuccessfulScan(now: LocalDate = todayProvider()): Int {
        val current = usedToday(now)
        val next = current + 1
        val stored = storedDate()
        val dateToSave = if (stored != null && now.isBefore(stored)) stored else now
        writeString(KEY_DATE, dateToSave.toString())
        writeString(KEY_COUNT, next.toString())
        return next
    }

    private fun storedDate(): LocalDate? {
        return readString(KEY_DATE)?.takeIf { it.isNotBlank() }?.let { raw ->
            runCatching { LocalDate.parse(raw) }.getOrNull()
        }
    }

    companion object {
        const val FREE_DAILY_LIMIT = 3
        const val PREFS_FILE_NAME = "sakura_guitar_ui_prefs"
        const val KEY_DATE = "guitar.tabScanQuota.date.v1"
        const val KEY_COUNT = "guitar.tabScanQuota.count.v1"

        fun inMemory(todayProvider: () -> LocalDate = { LocalDate.now() }): TabScanQuotaStore {
            val map = LinkedHashMap<String, String>()
            return TabScanQuotaStore(
                readString = { map[it] },
                writeString = { key, value -> map[key] = value },
                todayProvider = todayProvider
            )
        }
    }
}

object CourseProgression {
    private data class Blueprint(
        val tier: DifficultyTier,
        val title: String,
        val subtitle: String,
        val handTitle: String,
        val chords: List<String>,
        val handLessonId: String?,
        val itemIds: List<String>,
        val reviewIds: List<String>
    )

    private val BLUEPRINTS_BY_UNIT: Map<String, List<Blueprint>>
        get() = mapOf(
        "notes" to listOf(
            Blueprint(
                tier = DifficultyTier.BEGINNER,
                title = localized("Làm quen 6 dây buông", "Meet the six open strings"),
                subtitle = localized("Tên dây E–A–D–G–B–e & gảy đều tay phải", "Learn E–A–D–G–B–e and pick evenly"),
                handTitle = localized("Tư thế ôm đàn & 6 dây buông", "Posture and open strings"),
                chords = emptyList(),
                handLessonId = "open-strings-01",
                itemIds = listOf("th-strings", "q-string-names", "open-strings-01"),
                reviewIds = listOf("q-string-names", "open-strings-01")
            ),
            Blueprint(
                tier = DifficultyTier.BEGINNER,
                title = localized("Chuyển 6 dây nhịp đều", "Switch strings in time"),
                subtitle = localized("Giữ phách ổn định khi đổi dây liên tiếp", "Keep a steady beat across all six strings"),
                handTitle = localized("Giữ tay trái thả lỏng & đổi dây", "Relax your fretting hand"),
                chords = emptyList(),
                handLessonId = "open-strings-02",
                itemIds = listOf("th-thumb-neck", "open-strings-02"),
                reviewIds = listOf("open-strings-01", "q-string-names")
            ),
            Blueprint(
                tier = DifficultyTier.BEGINNER,
                title = localized("Luyện 4 ngón 1–2–3–4", "Four-finger exercise"),
                subtitle = localized("Đặt đầu ngón vuông góc sát thanh phím", "Press with your fingertips just behind the fret"),
                handTitle = localized("Mô phỏng 4 ngón phím 1–2–3–4", "Fingers 1–2–3–4 in 3D"),
                chords = emptyList(),
                handLessonId = "fret-1234",
                itemIds = listOf("th-arch-no-mute", "th-frets", "fret-1234"),
                reviewIds = listOf("open-strings-01", "open-strings-02")
            ),
            Blueprint(
                tier = DifficultyTier.BEGINNER,
                title = localized("Nốt trên dây 1 & 2", "Notes on strings 1 and 2"),
                subtitle = localized("Đọc & bấm các nốt tự nhiên phím 0–3", "Play natural notes on frets 0–3"),
                handTitle = localized("Đặt ngón trên dây 1 & dây 2", "Finger placement on strings 1 and 2"),
                chords = emptyList(),
                handLessonId = "notes-s1",
                itemIds = listOf("q-notes-s12", "notes-s1", "notes-s2"),
                reviewIds = listOf("fret-1234", "q-string-names")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = localized("Bản đồ nốt phím 1–3", "Fret map · 1–3"),
                subtitle = localized("Phản xạ nhanh nốt dây 3–4 & cần đàn", "Find notes on strings 3 and 4"),
                handTitle = localized("Ôn vị trí nốt trên 4 dây đầu", "Review the first four strings"),
                chords = listOf("Am", "C"),
                handLessonId = "notes-s2",
                itemIds = listOf("q-notes-s34", "q-find-notes"),
                reviewIds = listOf("q-notes-s12", "notes-s1", "fret-1234")
            )
        ),
        "chords" to listOf(
            Blueprint(
                tier = DifficultyTier.BEGINNER,
                title = localized("Hợp âm 2 ngón Em & Am", "Em and Am chords"),
                subtitle = localized("Đọc sơ đồ & đặt ngón tay 3D chính xác", "Read a chord diagram and follow the 3D hand"),
                handTitle = localized("Mô phỏng 3D hợp âm Em & Am", "Em and Am in 3D"),
                chords = listOf("Em", "Am"),
                handLessonId = "chords-em-am",
                itemIds = listOf("th-chord-diagram", "q-chords-1", "chords-em-am"),
                reviewIds = listOf("open-strings-01", "q-string-names")
            ),
            Blueprint(
                tier = DifficultyTier.BEGINNER,
                title = localized("Quạt nhịp 4/4 với Em – Am", "Strum Em and Am in 4/4"),
                subtitle = localized("Chuyển tay đúng phách 1 không bị trễ", "Land the change on beat one"),
                handTitle = localized("Chuyển nhanh Em ↔ Am", "Quick changes · Em ↔ Am"),
                chords = listOf("Em", "Am"),
                handLessonId = "strum-em-am-quarters",
                itemIds = listOf("th-strum-wrist", "strum-em-am-quarters"),
                reviewIds = listOf("chords-em-am", "q-chords-1")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = localized("Bộ hợp âm mở C – G – D", "Open chords · C, G and D"),
                subtitle = localized("3 hợp âm phổ biến nhất cho đệm hát", "Three chords for accompanying songs"),
                handTitle = localized("Mô phỏng 3D hợp âm C, G & D", "C, G and D in 3D"),
                chords = listOf("C", "G", "D"),
                handLessonId = "strum-g-d-em-c",
                itemIds = listOf("q-chords-2", "strum-c-g", "strum-g-d-em-c"),
                reviewIds = listOf("chords-em-am", "strum-em-am-quarters")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = localized("Bí quyết Ngón trụ C–Am–Dm–G7", "Anchor fingers · C–Am–Dm–G7"),
                subtitle = localized("Giữ ngón trỏ làm trụ đổi hợp âm nhanh gấp đôi", "Keep your index finger down when possible"),
                handTitle = localized("Ngón trụ giữ nguyên khi đổi C ↔ Am ↔ G7", "Find the common finger in C, Am and G7"),
                chords = listOf("C", "Am", "Dm", "G7"),
                handLessonId = "chords-anchor-c-am-dm-g7",
                itemIds = listOf("th-anchor-fingers", "chords-anchor-c-am-dm-g7", "q-capo-anchor"),
                reviewIds = listOf("strum-c-g", "q-chords-2")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = localized("Vòng hợp âm Am – Dm – E", "Am–Dm–E progression"),
                subtitle = localized("Mở rộng sang thế tay Am, Dm, E & A", "Try Am, Dm, E and A shapes"),
                handTitle = localized("Thế tay hợp âm Am, Dm & E", "Am, Dm and E fingerings"),
                chords = listOf("Am", "Dm", "E"),
                handLessonId = "strum-am-dm-e",
                itemIds = listOf("q-chords-3", "q-chords-4", "strum-am-dm-e"),
                reviewIds = listOf("q-chords-2", "strum-g-d-em-c")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = localized("Bước đầu Hợp âm chặn F", "Your first F barre"),
                subtitle = localized("Xoay nhẹ ngón trỏ chặn đều 6 dây", "Roll the index finger slightly across six strings"),
                handTitle = localized("Kỹ thuật chặn ngón trỏ hợp âm F", "Index placement for F"),
                chords = listOf("F·chặn", "F"),
                handLessonId = "strum-f-barre",
                itemIds = listOf("th-barre", "strum-f-barre"),
                reviewIds = listOf("q-chords-3", "strum-am-dm-e")
            )
        ),
        "strum-styles" to listOf(
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = localized("Điệu Pop & Ballad 4/4", "Pop and ballad in 4/4"),
                subtitle = localized("Quạt D–DU–UDU đều tay cho bài hát hiện đại", "Play a steady D–DU–UDU strum"),
                handTitle = localized("Thế tay vòng G – D – Em – C", "G–D–Em–C shapes"),
                chords = listOf("G", "D", "Em", "C"),
                handLessonId = "strum-style-pop",
                itemIds = listOf("th-strum-pop-ballad", "strum-style-pop", "strum-style-ballad"),
                reviewIds = listOf("strum-g-d-em-c", "q-chords-2")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = localized("Điệu Quạt Countdown Tết Tây", "New Year countdown strum"),
                subtitle = localized("Quạt Pop G–D–Em–C sôi động đêm đếm ngược Năm Mới", "A lively G–D–Em–C pop pattern"),
                handTitle = localized("Vòng hợp âm Countdown G – D – Em – C", "Countdown chords · G–D–Em–C"),
                chords = listOf("G", "D", "Em", "C"),
                handLessonId = "strum-newyear-countdown",
                itemIds = listOf("strum-newyear-countdown"),
                reviewIds = listOf("strum-style-pop", "strum-g-d-em-c")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = localized("Kẹp Capo & Quạt Nhạc Tết", "Capo and spring songs"),
                subtitle = localized("Nâng tông theo giọng hát & quạt hội xuân rộn ràng", "Match the key to your voice"),
                handTitle = localized("Kẹp Capo & vòng C – G – Am – F đón Xuân", "Capo shapes · C–G–Am–F"),
                chords = listOf("C", "G", "Am", "F"),
                handLessonId = "strum-tet-festival",
                itemIds = listOf("th-capo-transpose", "strum-tet-festival"),
                reviewIds = listOf("strum-newyear-countdown", "chords-anchor-c-am-dm-g7")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Slow Rock 6/8 & Valse 3/4",
                subtitle = localized("Nhấn phách bass đầu ô nhịp 3/4 và 6/8", "Accent the bass in 3/4 and 6/8"),
                handTitle = localized("Chuyển hợp âm C – Am – F – G", "Changes · C–Am–F–G"),
                chords = listOf("C", "Am", "F", "G"),
                handLessonId = "strum-style-valse",
                itemIds = listOf("strum-style-slow-rock", "th-strum-valse-bolero", "strum-style-valse"),
                reviewIds = listOf("strum-style-pop", "strum-style-ballad")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = localized("Điệu Bolero Trữ Tình", "Bolero"),
                subtitle = localized("Bass dẫn kết hợp luyến xuống-lên đặc trưng", "Lead with the bass, then brush down and up"),
                handTitle = localized("Thế tay vòng Am – Dm – E7", "Am–Dm–E7 shapes"),
                chords = listOf("Am", "Dm", "E7"),
                handLessonId = "strum-style-bolero",
                itemIds = listOf("strum-style-bolero"),
                reviewIds = listOf("strum-style-valse", "strum-am-dm-e")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Reggae & Bossa Nova",
                subtitle = localized("Quạt phách nghịch & móc dây p+ima", "Syncopation and p+ima picking"),
                handTitle = localized("Hợp âm ngắt tiếng Reggae & Bossa", "Muted reggae and bossa chords"),
                chords = listOf("Am", "Dm", "G", "C"),
                handLessonId = "strum-style-reggae",
                itemIds = listOf("th-strum-reggae-bossa", "strum-style-reggae", "strum-style-bossa-nova"),
                reviewIds = listOf("strum-style-bolero", "strum-style-pop")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Rumba & Flamenco Rasgueado",
                subtitle = localized("Tiết tấu 16 Tây Ban Nha & bung ngón nhanh", "Spanish sixteenths and quick finger rolls"),
                handTitle = localized("Vòng hợp âm Tây Ban Nha Am–G–F–E", "Spanish chords · Am–G–F–E"),
                chords = listOf("Am", "G", "F", "E"),
                handLessonId = "strum-style-rumba",
                itemIds = listOf("th-strum-latin-flamenco", "strum-style-rumba", "strum-style-flamenco"),
                reviewIds = listOf("strum-style-bossa-nova", "strum-style-bolero")
            )
        ),
        "fingerstyle" to listOf(
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = localized("Rải dây p–i–m–a căn bản", "P–i–m–a basics"),
                subtitle = localized("Kỹ thuật móc dây tirando & ép dây apoyando", "Free strokes and rest strokes"),
                handTitle = localized("Thế tay rải dây p–i–m–a", "P–i–m–a finger placement"),
                chords = listOf("Em", "C", "G"),
                handLessonId = "fingerstyle-pima",
                itemIds = listOf("th-pima", "fingerstyle-pima", "th-classical-stroke"),
                reviewIds = listOf("chords-em-am", "open-strings-02")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Arpeggio C–Am–G–Em & Canon",
                subtitle = localized("Chuyển hợp âm mượt trong tiếng đàn rải", "Smooth arpeggio changes"),
                handTitle = localized("Đặt ngón rải C, Am, G, Em", "C, Am, G and Em fingerpicking"),
                chords = listOf("C", "Am", "G", "Em"),
                handLessonId = "fs-arpeggio-c-am-g-em",
                itemIds = listOf("fs-arpeggio-c-am-g-em", "song-pachelbel-canon"),
                reviewIds = listOf("fingerstyle-pima", "strum-c-g")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = localized("Ngũ cung & Dân ca Quan họ", "Pentatonic folk melodies"),
                subtitle = localized("Gảy mềm mại Bèo Dạt Mây Trôi & Cây Trúc Xinh", "Play Bèo Dạt Mây Trôi and Cây Trúc Xinh softly"),
                handTitle = localized("Thế tay ngũ cung C–Am–F–G dân ca Việt", "Vietnamese folk shapes · C–Am–F–G"),
                chords = listOf("C", "Am", "F", "G"),
                handLessonId = "song-beo-dat-may-troi",
                itemIds = listOf("fs-vn-pentatonic", "song-beo-dat-may-troi", "song-cay-truc-xinh"),
                reviewIds = listOf("fs-arpeggio-c-am-g-em", "fingerstyle-pima")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = localized("Bass giai điệu & Travis Picking", "Melody bass and Travis picking"),
                subtitle = localized("Ngón cái p giữ bass luân phiên đều đặn", "Keep an alternating thumb bass"),
                handTitle = localized("Hợp âm Travis Picking C & G", "C and G for Travis picking"),
                chords = listOf("C", "G"),
                handLessonId = "fs-travis-c-g",
                itemIds = listOf("fingerstyle-bass-melody", "th-travis", "fs-travis-c-g"),
                reviewIds = listOf("fs-arpeggio-c-am-g-em", "song-pachelbel-canon")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = localized("Folk & Ballad cổ điển", "Folk and classic ballads"),
                subtitle = "House of the Rising Sun, Greensleeves & Scarborough Fair",
                handTitle = localized("Thế tay rải Am–C–D–F", "Am–C–D–F arpeggios"),
                chords = listOf("Am", "C", "D", "F"),
                handLessonId = "song-rising-sun",
                itemIds = listOf("song-rising-sun", "song-greensleeves", "song-scarborough-fair"),
                reviewIds = listOf("fs-travis-c-g", "q-chords-3")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = localized("Bach & Beethoven kinh điển", "Bach and Beethoven"),
                subtitle = "Londonderry Air, Minuet in G & Für Elise",
                handTitle = localized("Thế tay giai điệu cổ điển", "Classical melody shapes"),
                chords = listOf("Am", "G", "C", "E7"),
                handLessonId = "song-fur-elise",
                itemIds = listOf("song-londonderry-air", "song-minuet-in-g", "song-fur-elise"),
                reviewIds = listOf("song-greensleeves", "song-scarborough-fair")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = localized("Tárrega & Romance Tây Ban Nha", "Tárrega and Spanish Romance"),
                subtitle = localized("Lágrima, Adelita & khúc Romance bất hủ", "Lágrima, Adelita and Romance"),
                handTitle = localized("Thế tay Lágrima & Adelita", "Lágrima and Adelita shapes"),
                chords = listOf("G", "Em", "B7"),
                handLessonId = "song-lagrima",
                itemIds = listOf("song-lagrima", "song-adelita", "song-romance-intro"),
                reviewIds = listOf("song-minuet-in-g", "song-fur-elise")
            )
        ),
        "reading" to listOf(
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = localized("Đọc Tab 6 dây Guitar", "Read six-string TAB"),
                subtitle = localized("Hiểu 6 dòng dây & vị trí phím trên cần đàn", "Match the lines to strings and frets"),
                handTitle = localized("Đối chiếu Tab trên bàn tay 3D", "Match TAB to the 3D hand"),
                chords = emptyList(),
                handLessonId = "fret-1234",
                itemIds = listOf("th-tab", "q-tab-1"),
                reviewIds = listOf("q-string-names", "q-notes-s12")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = localized("Trường độ & Đếm nhịp", "Note duration and counting"),
                subtitle = localized("Nốt tròn, trắng, đen, đơn & giữ nhịp đều", "Whole, half, quarter and eighth notes"),
                handTitle = localized("Giữ nhịp quạt 4 phách", "Strum four steady beats"),
                chords = listOf("Em", "Am"),
                handLessonId = "strum-em-am-quarters",
                itemIds = listOf("th-rhythm", "q-rhythm-1"),
                reviewIds = listOf("q-tab-1", "strum-em-am-quarters")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = localized("Khuông nhạc & Khóa Sol", "Staff and treble clef"),
                subtitle = localized("Đọc nốt trên 5 dòng kẻ & chuyển sang Tab", "Read staff notes and find them on TAB"),
                handTitle = localized("Vị trí nốt khuông nhạc phím 0–3", "Staff notes on frets 0–3"),
                chords = emptyList(),
                handLessonId = "notes-s1",
                itemIds = listOf("th-staff", "q-staff-1", "q-staff-tab"),
                reviewIds = listOf("q-notes-s34", "q-rhythm-1")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = localized("Tổng hợp Đọc nhạc nâng cao", "Advanced sight-reading"),
                subtitle = localized("Phối hợp Tab, cao độ, nhịp & hợp âm", "Combine TAB, pitch, rhythm and chords"),
                handTitle = localized("Ôn lại nốt & hợp âm tổng hợp", "Review notes and chords"),
                chords = listOf("C", "G", "D", "Am"),
                handLessonId = "song-ode-to-joy",
                itemIds = listOf("q-final-mix"),
                reviewIds = listOf("q-staff-1", "q-staff-tab", "q-rhythm-1")
            )
        ),
        "songs" to listOf(
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = localized("Đêm Giao Thừa Tết Tây & Năm Mới", "New Year melodies"),
                subtitle = localized("Auld Lang Syne, Hành Khúc Năm Mới Radetzky & Pháo Hoa Giao Thừa", "Auld Lang Syne, Radetzky March and New Year fireworks"),
                handTitle = localized("Thế tay giai điệu Giao Thừa Tết Tây", "New Year melody positions"),
                chords = listOf("C", "G", "D", "Am"),
                handLessonId = "song-radetzky-new-year",
                itemIds = listOf("song-auld-lang-syne", "song-radetzky-new-year", "song-handel-fireworks"),
                reviewIds = listOf("strum-newyear-countdown", "notes-s1")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = localized("Dân ca Quan họ & Bắc Bộ", "Folk songs from northern Vietnam"),
                subtitle = "Bèo Dạt Mây Trôi, Trống Cơm & Cây Trúc Xinh",
                handTitle = localized("Thế tay ngũ cung Dân ca Bắc Bộ", "Northern pentatonic patterns"),
                chords = listOf("C", "Am", "Dm", "G"),
                handLessonId = "song-beo-dat-may-troi",
                itemIds = listOf("song-beo-dat-may-troi", "song-trong-com", "song-cay-truc-xinh"),
                reviewIds = listOf("fs-vn-pentatonic", "chords-anchor-c-am-dm-g7")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = localized("Dân ca Nam Bộ & Hội Xuân", "Southern folk and spring festivals"),
                subtitle = "Lý Cây Bông, Lý Ngựa Ô & Khúc Hội Xuân",
                handTitle = localized("Thế tay rộn ràng Dân ca & Khúc Hội Xuân", "Festival folk fingerings"),
                chords = listOf("C", "G", "Am", "F"),
                handLessonId = "song-tet-hoi-xuan",
                itemIds = listOf("song-ly-cay-bong", "song-ly-ngua-o", "song-tet-hoi-xuan"),
                reviewIds = listOf("strum-tet-festival", "song-beo-dat-may-troi")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = localized("Giai điệu nhập môn", "First melodies"),
                subtitle = "Ode to Joy, Twinkle & Jingle Bells",
                handTitle = localized("Đặt tay giai điệu đơn giản phím 0–3", "Simple tunes on frets 0–3"),
                chords = listOf("C", "G"),
                handLessonId = "song-ode-to-joy",
                itemIds = listOf("song-ode-to-joy", "song-twinkle", "song-jingle-bells"),
                reviewIds = listOf("notes-s1", "notes-s2")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = localized("Ca khúc lễ hội & Vũ khúc Xuân", "Festive songs and spring dances"),
                subtitle = "The First Noel, Happy Birthday & Valse Strauss",
                handTitle = localized("Vị trí ngón tay thế bấm đầu & nhịp 3/4", "First position and 3/4 time"),
                chords = listOf("G", "C", "D"),
                handLessonId = "song-first-noel",
                itemIds = listOf("song-first-noel", "song-happy-birthday", "song-strauss-spring-waltz"),
                reviewIds = listOf("song-auld-lang-syne", "song-ode-to-joy")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = localized("Ballad dịu êm & Thánh ca", "Ballads and hymns"),
                subtitle = "Brahms' Lullaby, Amazing Grace & Silent Night",
                handTitle = localized("Đệm & rải hợp âm G – C – D – A7", "Strum and pick G, C, D and A7"),
                chords = listOf("G", "C", "D", "A7"),
                handLessonId = "song-amazing-grace",
                itemIds = listOf("song-brahms-lullaby", "song-amazing-grace", "song-silent-night"),
                reviewIds = listOf("song-first-noel", "q-chords-2")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = localized("Canon & Dân ca Folk Mỹ", "Canon and American folk"),
                subtitle = "Canon in D & House of the Rising Sun",
                handTitle = "Arpeggio Canon & Am–C–D–F",
                chords = listOf("Am", "C", "D", "F"),
                handLessonId = "song-rising-sun",
                itemIds = listOf("song-pachelbel-canon", "song-rising-sun"),
                reviewIds = listOf("song-silent-night", "fs-arpeggio-c-am-g-em")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = localized("Dân ca Anh & Ireland", "English and Irish folk"),
                subtitle = "Greensleeves, Scarborough Fair & Londonderry Air",
                handTitle = localized("Thế tay dân ca cổ điển", "Classic folk fingerings"),
                chords = listOf("Am", "G", "C", "Em"),
                handLessonId = "song-greensleeves",
                itemIds = listOf("song-greensleeves", "song-scarborough-fair", "song-londonderry-air"),
                reviewIds = listOf("song-pachelbel-canon", "song-rising-sun")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = localized("Kiệt tác Vivaldi, Bach & Beethoven", "Vivaldi, Bach and Beethoven"),
                subtitle = localized("Mùa Xuân Vivaldi, Minuet in G & Für Elise", "Spring, Minuet in G and Für Elise"),
                handTitle = localized("Thế bấm Vivaldi, Minuet in G & Für Elise", "Classical fingerings for three pieces"),
                chords = listOf("G", "D", "Am", "E7"),
                handLessonId = "song-fur-elise",
                itemIds = listOf("song-vivaldi-spring", "song-minuet-in-g", "song-fur-elise"),
                reviewIds = listOf("song-greensleeves", "song-londonderry-air")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = localized("Guitar cổ điển Tây Ban Nha", "Spanish classical guitar"),
                subtitle = "Lágrima, Adelita & Romance",
                handTitle = localized("Thế tay cổ điển Tây Ban Nha", "Spanish guitar fingerings"),
                chords = listOf("Em", "B7", "G"),
                handLessonId = "song-lagrima",
                itemIds = listOf("song-lagrima", "song-adelita", "song-romance-intro"),
                reviewIds = listOf("song-minuet-in-g", "song-fur-elise")
            )
        ),
        "lead-barre" to listOf(
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = localized("Chinh phục F chặn", "Master the F barre"),
                subtitle = localized("Vòng Pop F·chặn – C – Am – G chắc tiếng", "Clean changes · F–C–Am–G"),
                handTitle = localized("Đặt ngón chặn phím 1 với F·chặn", "Barre across fret one"),
                chords = listOf("F·chặn", "C", "Am", "G"),
                handLessonId = "barre-f-c-am-g",
                itemIds = listOf("th-barre-power", "barre-f-c-am-g"),
                reviewIds = listOf("strum-f-barre", "q-chords-3")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = localized("Bm phím 2 & Hợp âm mở rộng", "Bm and extended chords"),
                subtitle = localized("Làm chủ Bm, F#m, B7 & Cadd9", "Master Bm, F#m, B7 and Cadd9"),
                handTitle = localized("Thế bấm Bm, F#m, B7 & Cadd9", "Bm, F#m, B7 and Cadd9 shapes"),
                chords = listOf("Bm", "F#m", "B7", "Cadd9"),
                handLessonId = "barre-bm-g-d-a",
                itemIds = listOf("barre-bm-g-d-a", "q-barre-lead"),
                reviewIds = listOf("barre-f-c-am-g", "strum-f-barre")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = localized("Âm giai C Trưởng & Am Pentatonic", "C major and Am pentatonic"),
                subtitle = localized("Di chuyển ngón linh hoạt ở hộp phím 5", "Move freely around fifth position"),
                handTitle = localized("Đặt tay hộp phím 5 Am Pentatonic", "Am pentatonic in fifth position"),
                chords = listOf("Am", "C"),
                handLessonId = "scale-am-pentatonic",
                itemIds = listOf("th-pentatonic-box", "scale-am-pentatonic", "scale-c-major-open"),
                reviewIds = listOf("fret-1234", "q-barre-lead")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = "Riff Blues & Solo Pentatonic",
                subtitle = localized("Câu solo kết hợp nốt blue & bass A", "Blue notes over an A bass"),
                handTitle = localized("Thế tay Solo Blues phím 5–8", "Blues solo on frets 5–8"),
                chords = listOf("Am", "D", "E7"),
                handLessonId = "lead-blues-riff",
                itemIds = listOf("lead-blues-riff"),
                reviewIds = listOf("scale-am-pentatonic", "scale-c-major-open", "barre-bm-g-d-a")
            )
        )
    )

    fun subLessons(unit: CourseUnit, curriculum: Curriculum): List<SubLesson> {
        val blueprints = BLUEPRINTS_BY_UNIT[unit.id]
        if (blueprints != null) {
            val result = mutableListOf<SubLesson>()
            val covered = linkedSetOf<String>()
            blueprints.forEachIndexed { offset, bp ->
                val resolvedItems = bp.itemIds.filter { curriculum.item(it) != null }
                if (resolvedItems.isNotEmpty()) {
                    covered.addAll(resolvedItems)
                    val reviewItems = bp.reviewIds.filter { curriculum.item(it) != null }
                    val exercises = buildExercises(
                        handTitle = bp.handTitle,
                        chords = bp.chords,
                        handLessonId = bp.handLessonId,
                        itemIds = resolvedItems,
                        reviewIds = reviewItems,
                        curriculum = curriculum
                    )
                    val coverItem = resolvedItems.lastOrNull()?.let { curriculum.item(it) }
                    val coverSpec = coverItem?.let { LessonArtwork.coverSpecForItem(it) }
                        ?: LessonArtwork.coverSpecForUnit(unit.id)
                    result.add(
                        SubLesson(
                            id = "sub-${unit.id}-${result.size + 1}",
                            unitId = unit.id,
                            indexInUnit = result.size + 1,
                            tier = bp.tier,
                            title = bp.title,
                            subtitle = bp.subtitle,
                            coverSpec = coverSpec,
                            primaryItemIds = resolvedItems,
                            exercises = exercises
                        )
                    )
                }
            }
            val leftover = unit.items.filter { curriculum.item(it) != null && !covered.contains(it) }
            if (leftover.isNotEmpty()) {
                result.add(
                    buildFallbackSubLesson(
                        unitId = unit.id,
                        index = result.size + 1,
                        tier = DifficultyTier.tierForUnitId(unit.id),
                        itemIds = leftover,
                        priorReview = covered.take(2),
                        curriculum = curriculum
                    )
                )
            }
            return result
        }

        val chunks = chunkItems(unit.items.filter { curriculum.item(it) != null }, targetCount = 4)
        val built = mutableListOf<SubLesson>()
        val earlier = mutableListOf<String>()
        chunks.forEachIndexed { idx, chunk ->
            val prior = if (earlier.isEmpty()) listOf("open-strings-01", "q-string-names") else earlier.takeLast(2)
            val sub = buildFallbackSubLesson(
                unitId = unit.id,
                index = idx + 1,
                tier = DifficultyTier.tierForUnitId(unit.id),
                itemIds = chunk,
                priorReview = prior,
                curriculum = curriculum
            )
            built.add(sub)
            earlier.addAll(chunk)
        }
        return built
    }

    fun subLessonsForUnit(unit: CourseUnit, curriculum: Curriculum): List<SubLesson> =
        subLessons(unit, curriculum)

    fun allSubLessons(curriculum: Curriculum): List<SubLesson> {
        return curriculum.units.flatMap { subLessons(it, curriculum) }
    }

    fun subLesson(id: String, curriculum: Curriculum): SubLesson? {
        return allSubLessons(curriculum).firstOrNull { it.id == id }
    }

    fun nextSubLesson(
        curriculum: Curriculum,
        starStore: StarProgressStore,
        tier: DifficultyTier? = null
    ): SubLesson? {
        val all = allSubLessons(curriculum)
        val filtered = if (tier != null) all.filter { it.tier == tier } else all
        return filtered.firstOrNull { starStore.starsFor(it.id) == 0 }
            ?: filtered.firstOrNull { starStore.starsFor(it.id) < 3 }
            ?: filtered.firstOrNull()
    }

    private fun buildExercises(
        handTitle: String,
        chords: List<String>,
        handLessonId: String?,
        itemIds: List<String>,
        reviewIds: List<String>,
        curriculum: Curriculum
    ): List<SubExercise> {
        val list = mutableListOf<SubExercise>(
            SubExercise.Hand3D(title = handTitle, chordNames = chords, lessonId = handLessonId)
        )
        for (id in itemIds) {
            when (curriculum.item(id)) {
                is CurriculumItem.Theory -> list.add(SubExercise.Theory(cardId = id))
                is CurriculumItem.DrillItem -> list.add(SubExercise.Drill(drillId = id))
                is CurriculumItem.Lesson -> list.add(SubExercise.Practice(lessonId = id))
                null -> Unit
            }
        }
        while (list.size >= 5) {
            val extraTheoryIdx = (1 until list.size).lastOrNull { list[it] is SubExercise.Theory }
            if (extraTheoryIdx != null) {
                list.removeAt(extraTheoryIdx)
            } else {
                list.removeAt(list.lastIndex)
            }
        }
        val fallbackReviews = if (reviewIds.isEmpty()) {
            listOf("open-strings-01", "q-string-names").filter { curriculum.item(it) != null }
        } else {
            reviewIds
        }
        list.add(SubExercise.SpacedReview(reviewItemIds = fallbackReviews, currentItemIds = itemIds))
        return list
    }

    private fun buildFallbackSubLesson(
        unitId: String,
        index: Int,
        tier: DifficultyTier,
        itemIds: List<String>,
        priorReview: List<String>,
        curriculum: Curriculum
    ): SubLesson {
        val firstTitle = itemIds.firstOrNull()?.let { curriculum.item(it)?.title } ?: localized("Bài $index", "Lesson $index")
        val uniqueChords = linkedSetOf<String>()
        for (id in itemIds) {
            val lesson = curriculum.lesson(id) ?: continue
            for (ev in lesson.events) {
                ev.chord?.let { uniqueChords.add(it) }
            }
        }
        val handLesson = itemIds.firstOrNull { curriculum.lesson(it) != null }
        val exercises = buildExercises(
            handTitle = localized("Thế tay 3D: $firstTitle", "3D fingering · $firstTitle"),
            chords = uniqueChords.take(4),
            handLessonId = handLesson,
            itemIds = itemIds,
            reviewIds = priorReview.filter { curriculum.item(it) != null },
            curriculum = curriculum
        )
        val coverSpec = itemIds.firstOrNull()?.let { curriculum.item(it) }?.let { LessonArtwork.coverSpecForItem(it) }
            ?: LessonArtwork.coverSpecForUnit(unitId)
        return SubLesson(
            id = "sub-$unitId-$index",
            unitId = unitId,
            indexInUnit = index,
            tier = tier,
            title = firstTitle,
            subtitle = localized("${exercises.size} bước học & ôn tập", "${exercises.size} practice and review steps"),
            coverSpec = coverSpec,
            primaryItemIds = itemIds,
            exercises = exercises
        )
    }

    private fun chunkItems(items: List<String>, targetCount: Int): List<List<String>> {
        if (items.isEmpty()) return emptyList()
        val groups = targetCount.coerceIn(1, items.size)
        val base = items.size / groups
        val rem = items.size % groups
        val out = ArrayList<List<String>>(groups)
        var cursor = 0
        for (g in 0 until groups) {
            val size = base + if (g < rem) 1 else 0
            out.add(items.subList(cursor, cursor + size))
            cursor += size
        }
        return out
    }
}
