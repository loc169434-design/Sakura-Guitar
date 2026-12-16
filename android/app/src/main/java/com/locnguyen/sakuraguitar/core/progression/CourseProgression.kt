package com.locnguyen.sakuraguitar.core.progression

import com.locnguyen.sakuraguitar.core.model.CourseUnit
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.CurriculumItem
import com.locnguyen.sakuraguitar.core.model.DifficultyTier
import org.json.JSONObject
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
            get() = "Ghi nhớ"
    }

    data class Drill(
        val drillId: String
    ) : SubExercise {
        val drillID: String
            get() = drillId
        override val shortLabel: String
            get() = "Kiểm tra"
    }

    data class Practice(
        val lessonId: String
    ) : SubExercise {
        val lessonID: String
            get() = lessonId
        override val shortLabel: String
            get() = "Chơi đàn"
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
            get() = "Ôn bài cũ"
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
        if (isSubscriber || hearts >= MAX_FREE_HEARTS) return null
        val current = refreshed(nowEpochSec)
        if (current.hearts >= MAX_FREE_HEARTS) return null
        val anchor = current.lastRegenAnchorEpochSec ?: nowEpochSec
        val elapsed = maxOf(0.0, nowEpochSec - anchor)
        val remaining = maxOf(1, ceil(REGEN_INTERVAL_SECONDS - elapsed).toInt())
        val h = remaining / 3600
        val m = (remaining % 3600) / 60
        val s = remaining % 60
        return String.format("%02d:%02d:%02d", h, m, s)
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
        const val REGEN_INTERVAL_SECONDS = 3.0 * 3600.0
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

    private val BLUEPRINTS_BY_UNIT: Map<String, List<Blueprint>> = mapOf(
        "notes" to listOf(
            Blueprint(
                tier = DifficultyTier.BEGINNER,
                title = "Làm quen 6 dây buông",
                subtitle = "Tên dây E–A–D–G–B–e & gảy đều tay phải",
                handTitle = "Tư thế ôm đàn & 6 dây buông",
                chords = emptyList(),
                handLessonId = "open-strings-01",
                itemIds = listOf("th-strings", "q-string-names", "open-strings-01"),
                reviewIds = listOf("q-string-names", "open-strings-01")
            ),
            Blueprint(
                tier = DifficultyTier.BEGINNER,
                title = "Chuyển 6 dây nhịp đều",
                subtitle = "Giữ phách ổn định khi đổi dây liên tiếp",
                handTitle = "Giữ tay trái thả lỏng & đổi dây",
                chords = emptyList(),
                handLessonId = "open-strings-02",
                itemIds = listOf("th-thumb-neck", "open-strings-02"),
                reviewIds = listOf("open-strings-01", "q-string-names")
            ),
            Blueprint(
                tier = DifficultyTier.BEGINNER,
                title = "Luyện 4 ngón 1–2–3–4",
                subtitle = "Đặt đầu ngón vuông góc sát thanh phím",
                handTitle = "Mô phỏng 4 ngón phím 1–2–3–4",
                chords = emptyList(),
                handLessonId = "fret-1234",
                itemIds = listOf("th-arch-no-mute", "th-frets", "fret-1234"),
                reviewIds = listOf("open-strings-01", "open-strings-02")
            ),
            Blueprint(
                tier = DifficultyTier.BEGINNER,
                title = "Nốt trên dây 1 & 2",
                subtitle = "Đọc & bấm các nốt tự nhiên phím 0–3",
                handTitle = "Đặt ngón trên dây 1 & dây 2",
                chords = emptyList(),
                handLessonId = "notes-s1",
                itemIds = listOf("q-notes-s12", "notes-s1", "notes-s2"),
                reviewIds = listOf("fret-1234", "q-string-names")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Bản đồ nốt phím 1–3",
                subtitle = "Phản xạ nhanh nốt dây 3–4 & cần đàn",
                handTitle = "Ôn vị trí nốt trên 4 dây đầu",
                chords = listOf("Am", "C"),
                handLessonId = "notes-s2",
                itemIds = listOf("q-notes-s34", "q-find-notes"),
                reviewIds = listOf("q-notes-s12", "notes-s1", "fret-1234")
            )
        ),
        "chords" to listOf(
            Blueprint(
                tier = DifficultyTier.BEGINNER,
                title = "Hợp âm 2 ngón Em & Am",
                subtitle = "Đọc sơ đồ & đặt ngón tay 3D chính xác",
                handTitle = "Mô phỏng 3D hợp âm Em & Am",
                chords = listOf("Em", "Am"),
                handLessonId = "chords-em-am",
                itemIds = listOf("th-chord-diagram", "q-chords-1", "chords-em-am"),
                reviewIds = listOf("open-strings-01", "q-string-names")
            ),
            Blueprint(
                tier = DifficultyTier.BEGINNER,
                title = "Quạt nhịp 4/4 với Em – Am",
                subtitle = "Chuyển tay đúng phách 1 không bị trễ",
                handTitle = "Chuyển nhanh Em ↔ Am",
                chords = listOf("Em", "Am"),
                handLessonId = "strum-em-am-quarters",
                itemIds = listOf("th-strum-wrist", "strum-em-am-quarters"),
                reviewIds = listOf("chords-em-am", "q-chords-1")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Bộ hợp âm mở C – G – D",
                subtitle = "3 hợp âm phổ biến nhất cho đệm hát",
                handTitle = "Mô phỏng 3D hợp âm C, G & D",
                chords = listOf("C", "G", "D"),
                handLessonId = "strum-g-d-em-c",
                itemIds = listOf("q-chords-2", "strum-c-g", "strum-g-d-em-c"),
                reviewIds = listOf("chords-em-am", "strum-em-am-quarters")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Bí quyết Ngón trụ C–Am–Dm–G7",
                subtitle = "Giữ ngón trỏ làm trụ đổi hợp âm nhanh gấp đôi",
                handTitle = "Ngón trụ giữ nguyên khi đổi C ↔ Am ↔ G7",
                chords = listOf("C", "Am", "Dm", "G7"),
                handLessonId = "chords-anchor-c-am-dm-g7",
                itemIds = listOf("th-anchor-fingers", "chords-anchor-c-am-dm-g7", "q-capo-anchor"),
                reviewIds = listOf("strum-c-g", "q-chords-2")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Vòng hợp âm Am – Dm – E",
                subtitle = "Mở rộng sang thế tay Am, Dm, E & A",
                handTitle = "Thế tay hợp âm Am, Dm & E",
                chords = listOf("Am", "Dm", "E"),
                handLessonId = "strum-am-dm-e",
                itemIds = listOf("q-chords-3", "q-chords-4", "strum-am-dm-e"),
                reviewIds = listOf("q-chords-2", "strum-g-d-em-c")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = "Bước đầu Hợp âm chặn F",
                subtitle = "Xoay nhẹ ngón trỏ chặn đều 6 dây",
                handTitle = "Kỹ thuật chặn ngón trỏ hợp âm F",
                chords = listOf("F·chặn", "F"),
                handLessonId = "strum-f-barre",
                itemIds = listOf("th-barre", "strum-f-barre"),
                reviewIds = listOf("q-chords-3", "strum-am-dm-e")
            )
        ),
        "strum-styles" to listOf(
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Điệu Pop & Ballad 4/4",
                subtitle = "Quạt D–DU–UDU đều tay cho bài hát hiện đại",
                handTitle = "Thế tay vòng G – D – Em – C",
                chords = listOf("G", "D", "Em", "C"),
                handLessonId = "strum-style-pop",
                itemIds = listOf("th-strum-pop-ballad", "strum-style-pop", "strum-style-ballad"),
                reviewIds = listOf("strum-g-d-em-c", "q-chords-2")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Điệu Quạt Countdown Tết Tây",
                subtitle = "Quạt Pop G–D–Em–C sôi động đêm đếm ngược Năm Mới",
                handTitle = "Vòng hợp âm Countdown G – D – Em – C",
                chords = listOf("G", "D", "Em", "C"),
                handLessonId = "strum-newyear-countdown",
                itemIds = listOf("strum-newyear-countdown"),
                reviewIds = listOf("strum-style-pop", "strum-g-d-em-c")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Kẹp Capo & Quạt Nhạc Tết",
                subtitle = "Nâng tông theo giọng hát & quạt hội xuân rộn ràng",
                handTitle = "Kẹp Capo & vòng C – G – Am – F đón Xuân",
                chords = listOf("C", "G", "Am", "F"),
                handLessonId = "strum-tet-festival",
                itemIds = listOf("th-capo-transpose", "strum-tet-festival"),
                reviewIds = listOf("strum-newyear-countdown", "chords-anchor-c-am-dm-g7")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Slow Rock 6/8 & Valse 3/4",
                subtitle = "Nhấn phách bass đầu ô nhịp 3/4 và 6/8",
                handTitle = "Chuyển hợp âm C – Am – F – G",
                chords = listOf("C", "Am", "F", "G"),
                handLessonId = "strum-style-valse",
                itemIds = listOf("strum-style-slow-rock", "th-strum-valse-bolero", "strum-style-valse"),
                reviewIds = listOf("strum-style-pop", "strum-style-ballad")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Điệu Bolero Trữ Tình",
                subtitle = "Bass dẫn kết hợp luyến xuống-lên đặc trưng",
                handTitle = "Thế tay vòng Am – Dm – E7",
                chords = listOf("Am", "Dm", "E7"),
                handLessonId = "strum-style-bolero",
                itemIds = listOf("strum-style-bolero"),
                reviewIds = listOf("strum-style-valse", "strum-am-dm-e")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Reggae & Bossa Nova",
                subtitle = "Quạt phách nghịch & móc dây p+ima",
                handTitle = "Hợp âm ngắt tiếng Reggae & Bossa",
                chords = listOf("Am", "Dm", "G", "C"),
                handLessonId = "strum-style-reggae",
                itemIds = listOf("th-strum-reggae-bossa", "strum-style-reggae", "strum-style-bossa-nova"),
                reviewIds = listOf("strum-style-bolero", "strum-style-pop")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Rumba & Flamenco Rasgueado",
                subtitle = "Tiết tấu 16 Tây Ban Nha & bung ngón nhanh",
                handTitle = "Vòng hợp âm Tây Ban Nha Am–G–F–E",
                chords = listOf("Am", "G", "F", "E"),
                handLessonId = "strum-style-rumba",
                itemIds = listOf("th-strum-latin-flamenco", "strum-style-rumba", "strum-style-flamenco"),
                reviewIds = listOf("strum-style-bossa-nova", "strum-style-bolero")
            )
        ),
        "fingerstyle" to listOf(
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Rải dây p–i–m–a căn bản",
                subtitle = "Kỹ thuật móc dây tirando & ép dây apoyando",
                handTitle = "Thế tay rải dây p–i–m–a",
                chords = listOf("Em", "C", "G"),
                handLessonId = "fingerstyle-pima",
                itemIds = listOf("th-pima", "fingerstyle-pima", "th-classical-stroke"),
                reviewIds = listOf("chords-em-am", "open-strings-02")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Arpeggio C–Am–G–Em & Canon",
                subtitle = "Chuyển hợp âm mượt trong tiếng đàn rải",
                handTitle = "Đặt ngón rải C, Am, G, Em",
                chords = listOf("C", "Am", "G", "Em"),
                handLessonId = "fs-arpeggio-c-am-g-em",
                itemIds = listOf("fs-arpeggio-c-am-g-em", "song-pachelbel-canon"),
                reviewIds = listOf("fingerstyle-pima", "strum-c-g")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Ngũ cung & Dân ca Quan họ",
                subtitle = "Gảy mềm mại Bèo Dạt Mây Trôi & Cây Trúc Xinh",
                handTitle = "Thế tay ngũ cung C–Am–F–G dân ca Việt",
                chords = listOf("C", "Am", "F", "G"),
                handLessonId = "song-beo-dat-may-troi",
                itemIds = listOf("fs-vn-pentatonic", "song-beo-dat-may-troi", "song-cay-truc-xinh"),
                reviewIds = listOf("fs-arpeggio-c-am-g-em", "fingerstyle-pima")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Bass giai điệu & Travis Picking",
                subtitle = "Ngón cái p giữ bass luân phiên đều đặn",
                handTitle = "Hợp âm Travis Picking C & G",
                chords = listOf("C", "G"),
                handLessonId = "fs-travis-c-g",
                itemIds = listOf("fingerstyle-bass-melody", "th-travis", "fs-travis-c-g"),
                reviewIds = listOf("fs-arpeggio-c-am-g-em", "song-pachelbel-canon")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Folk & Ballad cổ điển",
                subtitle = "House of the Rising Sun, Greensleeves & Scarborough Fair",
                handTitle = "Thế tay rải Am–C–D–F",
                chords = listOf("Am", "C", "D", "F"),
                handLessonId = "song-rising-sun",
                itemIds = listOf("song-rising-sun", "song-greensleeves", "song-scarborough-fair"),
                reviewIds = listOf("fs-travis-c-g", "q-chords-3")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = "Bach & Beethoven kinh điển",
                subtitle = "Londonderry Air, Minuet in G & Für Elise",
                handTitle = "Thế tay giai điệu cổ điển",
                chords = listOf("Am", "G", "C", "E7"),
                handLessonId = "song-fur-elise",
                itemIds = listOf("song-londonderry-air", "song-minuet-in-g", "song-fur-elise"),
                reviewIds = listOf("song-greensleeves", "song-scarborough-fair")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = "Tárrega & Romance Tây Ban Nha",
                subtitle = "Lágrima, Adelita & khúc Romance bất hủ",
                handTitle = "Thế tay Lágrima & Adelita",
                chords = listOf("G", "Em", "B7"),
                handLessonId = "song-lagrima",
                itemIds = listOf("song-lagrima", "song-adelita", "song-romance-intro"),
                reviewIds = listOf("song-minuet-in-g", "song-fur-elise")
            )
        ),
        "reading" to listOf(
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Đọc Tab 6 dây Guitar",
                subtitle = "Hiểu 6 dòng dây & vị trí phím trên cần đàn",
                handTitle = "Đối chiếu Tab trên bàn tay 3D",
                chords = emptyList(),
                handLessonId = "fret-1234",
                itemIds = listOf("th-tab", "q-tab-1"),
                reviewIds = listOf("q-string-names", "q-notes-s12")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Trường độ & Đếm nhịp",
                subtitle = "Nốt tròn, trắng, đen, đơn & giữ nhịp đều",
                handTitle = "Giữ nhịp quạt 4 phách",
                chords = listOf("Em", "Am"),
                handLessonId = "strum-em-am-quarters",
                itemIds = listOf("th-rhythm", "q-rhythm-1"),
                reviewIds = listOf("q-tab-1", "strum-em-am-quarters")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = "Khuông nhạc & Khóa Sol",
                subtitle = "Đọc nốt trên 5 dòng kẻ & chuyển sang Tab",
                handTitle = "Vị trí nốt khuông nhạc phím 0–3",
                chords = emptyList(),
                handLessonId = "notes-s1",
                itemIds = listOf("th-staff", "q-staff-1", "q-staff-tab"),
                reviewIds = listOf("q-notes-s34", "q-rhythm-1")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = "Tổng hợp Đọc nhạc nâng cao",
                subtitle = "Phối hợp Tab, cao độ, nhịp & hợp âm",
                handTitle = "Ôn lại nốt & hợp âm tổng hợp",
                chords = listOf("C", "G", "D", "Am"),
                handLessonId = "song-ode-to-joy",
                itemIds = listOf("q-final-mix"),
                reviewIds = listOf("q-staff-1", "q-staff-tab", "q-rhythm-1")
            )
        ),
        "songs" to listOf(
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Đêm Giao Thừa Tết Tây & Năm Mới",
                subtitle = "Auld Lang Syne, Hành Khúc Năm Mới Radetzky & Pháo Hoa Giao Thừa",
                handTitle = "Thế tay giai điệu Giao Thừa Tết Tây",
                chords = listOf("C", "G", "D", "Am"),
                handLessonId = "song-radetzky-new-year",
                itemIds = listOf("song-auld-lang-syne", "song-radetzky-new-year", "song-handel-fireworks"),
                reviewIds = listOf("strum-newyear-countdown", "notes-s1")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Dân ca Quan họ & Bắc Bộ",
                subtitle = "Bèo Dạt Mây Trôi, Trống Cơm & Cây Trúc Xinh",
                handTitle = "Thế tay ngũ cung Dân ca Bắc Bộ",
                chords = listOf("C", "Am", "Dm", "G"),
                handLessonId = "song-beo-dat-may-troi",
                itemIds = listOf("song-beo-dat-may-troi", "song-trong-com", "song-cay-truc-xinh"),
                reviewIds = listOf("fs-vn-pentatonic", "chords-anchor-c-am-dm-g7")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Dân ca Nam Bộ & Hội Xuân",
                subtitle = "Lý Cây Bông, Lý Ngựa Ô & Khúc Hội Xuân",
                handTitle = "Thế tay rộn ràng Dân ca & Khúc Hội Xuân",
                chords = listOf("C", "G", "Am", "F"),
                handLessonId = "song-tet-hoi-xuan",
                itemIds = listOf("song-ly-cay-bong", "song-ly-ngua-o", "song-tet-hoi-xuan"),
                reviewIds = listOf("strum-tet-festival", "song-beo-dat-may-troi")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Giai điệu nhập môn",
                subtitle = "Ode to Joy, Twinkle & Jingle Bells",
                handTitle = "Đặt tay giai điệu đơn giản phím 0–3",
                chords = listOf("C", "G"),
                handLessonId = "song-ode-to-joy",
                itemIds = listOf("song-ode-to-joy", "song-twinkle", "song-jingle-bells"),
                reviewIds = listOf("notes-s1", "notes-s2")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Ca khúc lễ hội & Vũ khúc Xuân",
                subtitle = "The First Noel, Happy Birthday & Valse Strauss",
                handTitle = "Vị trí ngón tay thế bấm đầu & nhịp 3/4",
                chords = listOf("G", "C", "D"),
                handLessonId = "song-first-noel",
                itemIds = listOf("song-first-noel", "song-happy-birthday", "song-strauss-spring-waltz"),
                reviewIds = listOf("song-auld-lang-syne", "song-ode-to-joy")
            ),
            Blueprint(
                tier = DifficultyTier.ELEMENTARY,
                title = "Ballad dịu êm & Thánh ca",
                subtitle = "Brahms' Lullaby, Amazing Grace & Silent Night",
                handTitle = "Đệm & rải hợp âm G – C – D – A7",
                chords = listOf("G", "C", "D", "A7"),
                handLessonId = "song-amazing-grace",
                itemIds = listOf("song-brahms-lullaby", "song-amazing-grace", "song-silent-night"),
                reviewIds = listOf("song-first-noel", "q-chords-2")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Canon & Dân ca Folk Mỹ",
                subtitle = "Canon in D & House of the Rising Sun",
                handTitle = "Arpeggio Canon & Am–C–D–F",
                chords = listOf("Am", "C", "D", "F"),
                handLessonId = "song-rising-sun",
                itemIds = listOf("song-pachelbel-canon", "song-rising-sun"),
                reviewIds = listOf("song-silent-night", "fs-arpeggio-c-am-g-em")
            ),
            Blueprint(
                tier = DifficultyTier.INTERMEDIATE,
                title = "Dân ca Anh & Ireland",
                subtitle = "Greensleeves, Scarborough Fair & Londonderry Air",
                handTitle = "Thế tay dân ca cổ điển",
                chords = listOf("Am", "G", "C", "Em"),
                handLessonId = "song-greensleeves",
                itemIds = listOf("song-greensleeves", "song-scarborough-fair", "song-londonderry-air"),
                reviewIds = listOf("song-pachelbel-canon", "song-rising-sun")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = "Kiệt tác Vivaldi, Bach & Beethoven",
                subtitle = "Mùa Xuân Vivaldi, Minuet in G & Für Elise",
                handTitle = "Thế bấm Vivaldi, Minuet in G & Für Elise",
                chords = listOf("G", "D", "Am", "E7"),
                handLessonId = "song-fur-elise",
                itemIds = listOf("song-vivaldi-spring", "song-minuet-in-g", "song-fur-elise"),
                reviewIds = listOf("song-greensleeves", "song-londonderry-air")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = "Guitar cổ điển Tây Ban Nha",
                subtitle = "Lágrima, Adelita & Romance",
                handTitle = "Thế tay cổ điển Tây Ban Nha",
                chords = listOf("Em", "B7", "G"),
                handLessonId = "song-lagrima",
                itemIds = listOf("song-lagrima", "song-adelita", "song-romance-intro"),
                reviewIds = listOf("song-minuet-in-g", "song-fur-elise")
            )
        ),
        "lead-barre" to listOf(
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = "Chinh phục F chặn",
                subtitle = "Vòng Pop F·chặn – C – Am – G chắc tiếng",
                handTitle = "Đặt ngón chặn phím 1 với F·chặn",
                chords = listOf("F·chặn", "C", "Am", "G"),
                handLessonId = "barre-f-c-am-g",
                itemIds = listOf("th-barre-power", "barre-f-c-am-g"),
                reviewIds = listOf("strum-f-barre", "q-chords-3")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = "Bm phím 2 & Hợp âm mở rộng",
                subtitle = "Làm chủ Bm, F#m, B7 & Cadd9",
                handTitle = "Thế bấm Bm, F#m, B7 & Cadd9",
                chords = listOf("Bm", "F#m", "B7", "Cadd9"),
                handLessonId = "barre-bm-g-d-a",
                itemIds = listOf("barre-bm-g-d-a", "q-barre-lead"),
                reviewIds = listOf("barre-f-c-am-g", "strum-f-barre")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = "Âm giai C Trưởng & Am Pentatonic",
                subtitle = "Di chuyển ngón linh hoạt ở hộp phím 5",
                handTitle = "Đặt tay hộp phím 5 Am Pentatonic",
                chords = listOf("Am", "C"),
                handLessonId = "scale-am-pentatonic",
                itemIds = listOf("th-pentatonic-box", "scale-am-pentatonic", "scale-c-major-open"),
                reviewIds = listOf("fret-1234", "q-barre-lead")
            ),
            Blueprint(
                tier = DifficultyTier.ADVANCED,
                title = "Riff Blues & Solo Pentatonic",
                subtitle = "Câu solo kết hợp nốt blue & bass A",
                handTitle = "Thế tay Solo Blues phím 5–8",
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
        val firstTitle = itemIds.firstOrNull()?.let { curriculum.item(it)?.title } ?: "Bài $index"
        val uniqueChords = linkedSetOf<String>()
        for (id in itemIds) {
            val lesson = curriculum.lesson(id) ?: continue
            for (ev in lesson.events) {
                ev.chord?.let { uniqueChords.add(it) }
            }
        }
        val handLesson = itemIds.firstOrNull { curriculum.lesson(it) != null }
        val exercises = buildExercises(
            handTitle = "Thế tay 3D: $firstTitle",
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
            subtitle = "${exercises.size} bước học & ôn tập",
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
