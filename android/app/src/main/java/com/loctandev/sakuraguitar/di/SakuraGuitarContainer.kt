package com.loctandev.sakuraguitar.di

import android.content.Context
import android.content.SharedPreferences
import com.loctandev.sakuraguitar.core.audio.AcousticSampleBank
import com.loctandev.sakuraguitar.core.audio.GuitarAudioEngine
import com.loctandev.sakuraguitar.core.audio.PracticeSoundEngine
import com.loctandev.sakuraguitar.core.model.Curriculum
import com.loctandev.sakuraguitar.core.progression.BillingManager
import com.loctandev.sakuraguitar.core.progression.HeartsState
import com.loctandev.sakuraguitar.core.progression.PlacementModel
import com.loctandev.sakuraguitar.core.progression.ProgramPlan
import com.loctandev.sakuraguitar.core.progression.ReviewModel
import com.loctandev.sakuraguitar.core.progression.SkillTracker
import com.loctandev.sakuraguitar.core.progression.StarProgressStore
import com.loctandev.sakuraguitar.core.progression.TabOmrScanner
import com.loctandev.sakuraguitar.core.progression.WarmupEngine
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.Instant

class SakuraGuitarContainer(context: Context) {
    val appContext: Context = context.applicationContext

    val prefs: SharedPreferences by lazy {
        appContext.getSharedPreferences(PREFS_FILE_NAME, Context.MODE_PRIVATE)
    }

    val sharedPreferences: SharedPreferences
        get() = prefs

    @Volatile
    private var cachedCurriculum: Pair<String, Curriculum>? = null

    val curriculum: Curriculum
        get() {
            val language = appContext.resources.configuration.locales[0]?.toLanguageTag()
                ?: java.util.Locale.getDefault().toLanguageTag()
            cachedCurriculum?.takeIf { it.first == language }?.let { return it.second }
            return synchronized(this) {
                cachedCurriculum?.takeIf { it.first == language }?.second
                    ?: Curriculum.loadFromAssets(appContext).also { cachedCurriculum = language to it }
            }
        }

    val sampleBank: AcousticSampleBank? by lazy {
        AcousticSampleBank.loadFromAssets(appContext)
    }

    val soundEngine: PracticeSoundEngine by lazy {
        PracticeSoundEngine(appContext)
    }

    val audioEngine: GuitarAudioEngine by lazy {
        GuitarAudioEngine(appContext)
    }

    val billingManager: BillingManager by lazy {
        BillingManager(appContext)
    }

    val tabOmrScanner: TabOmrScanner by lazy {
        TabOmrScanner(appContext)
    }

    val placementModel: PlacementModel by lazy {
        PlacementModel.loadFromAssets(appContext)
    }

    val reviewModel: ReviewModel by lazy {
        ReviewModel.loadFromAssets(appContext)
    }

    val reviewEventsFile: File
        get() = File(appContext.filesDir, REVIEW_EVENTS_FILENAME)

    val placementEventsFile: File
        get() = File(appContext.filesDir, PLACEMENT_EVENTS_FILENAME)

    fun loadStarStore(): StarProgressStore {
        val raw = prefs.getString(StarProgressStore.STORAGE_KEY, "").orEmpty()
        return StarProgressStore.load(raw)
    }

    fun saveStarStore(store: StarProgressStore) {
        prefs.edit().putString(StarProgressStore.STORAGE_KEY, store.encoded()).apply()
    }

    fun loadHeartsState(): HeartsState {
        val raw = prefs.getString(HeartsState.STORAGE_KEY, "").orEmpty()
        return HeartsState.load(raw).refreshed()
    }

    fun saveHeartsState(state: HeartsState) {
        prefs.edit().putString(HeartsState.STORAGE_KEY, state.encoded()).apply()
    }

    fun loadSkillTracker(): SkillTracker {
        val raw = prefs.getString(SkillTracker.STORAGE_KEY, "").orEmpty()
        return SkillTracker.decodeFromJson(raw)
    }

    fun saveSkillTracker(tracker: SkillTracker) {
        prefs.edit().putString(SkillTracker.STORAGE_KEY, tracker.encodeToJson()).apply()
    }

    fun loadProgramPlan(): ProgramPlan? {
        val raw = prefs.getString(ProgramPlan.STORAGE_KEY, "").orEmpty()
        return ProgramPlan.decodeFromJson(raw)
    }

    fun saveProgramPlan(plan: ProgramPlan?) {
        if (plan == null) {
            prefs.edit().remove(ProgramPlan.STORAGE_KEY).apply()
        } else {
            prefs.edit().putString(ProgramPlan.STORAGE_KEY, plan.encodeToJson()).apply()
        }
    }

    fun appendReviewEvent(
        item: String,
        skill: String,
        kind: String,
        correct: Boolean,
        responseMs: Int,
        attemptIndex: Int = 1,
        skipped: Boolean = false
    ) {
        runCatching {
            reviewEventsFile.parentFile?.mkdirs()
            val record = JSONObject()
                .put("v", 1)
                .put("ts", Instant.now().toString())
                .put("day", WarmupEngine.dayNumber())
                .put("item", item)
                .put("skill", skill)
                .put("kind", kind)
                .put("correct", correct)
                .put("responseMs", responseMs.coerceAtLeast(0))
                .put("attemptIndex", attemptIndex.coerceAtLeast(1))
                .put("skipped", skipped)
            reviewEventsFile.appendText(record.toString() + "\n", Charsets.UTF_8)
        }
    }

    fun reviewEventsCount(): Int {
        if (!reviewEventsFile.exists()) return 0
        return runCatching {
            reviewEventsFile.useLines(Charsets.UTF_8) { lines ->
                lines.count { it.isNotBlank() }
            }
        }.getOrDefault(0)
    }

    fun exportReviewEventsFile(): File {
        val sharedOut = File(appContext.cacheDir, REVIEW_EVENTS_FILENAME)
        if (reviewEventsFile.exists() && reviewEventsFile.length() > 0L) {
            reviewEventsFile.copyTo(sharedOut, overwrite = true)
        } else {
            val seedRecord = JSONObject()
                .put("v", 1)
                .put("ts", Instant.now().toString())
                .put("day", WarmupEngine.dayNumber())
                .put("item", "chords-em-am")
                .put("skill", "openChords")
                .put("kind", "chordName")
                .put("correct", true)
                .put("responseMs", 1420)
                .put("attemptIndex", 1)
                .put("skipped", false)
            sharedOut.writeText(seedRecord.toString() + "\n", Charsets.UTF_8)
        }
        return sharedOut
    }

    fun exportTrainingBundleJson(): String {
        val starStore = loadStarStore()
        val skillTracker = loadSkillTracker()
        val reviewLines = if (reviewEventsFile.exists()) {
            reviewEventsFile.readLines(Charsets.UTF_8).filter { it.isNotBlank() }.takeLast(500)
        } else {
            emptyList()
        }
        val placementLines = if (placementEventsFile.exists()) {
            placementEventsFile.readLines(Charsets.UTF_8).filter { it.isNotBlank() }.takeLast(200)
        } else {
            emptyList()
        }

        val starsJson = JSONObject()
        for ((subId, rec) in starStore.records) {
            starsJson.put(
                subId,
                JSONObject()
                    .put("stars", rec.stars)
                    .put("bestPercent", rec.bestPercent)
                    .put("completedCount", rec.completedCount)
            )
        }

        val masteryJson = JSONObject()
        for ((skill, level) in skillTracker.mastery) {
            masteryJson.put(skill, level)
        }

        return JSONObject()
            .put("exportedAt", Instant.now().toString())
            .put("platform", "android")
            .put("schemaVersion", 1)
            .put("reviewEventsCount", reviewLines.size)
            .put("placementEventsCount", placementLines.size)
            .put("skillMastery", masteryJson)
            .put("subLessonStars", starsJson)
            .put("recentReviewEventsJSONL", JSONArray(reviewLines))
            .put("placementResultsJSONL", JSONArray(placementLines))
            .toString(2)
    }

    fun exportTrainingBundleFile(): File {
        val outFile = File(appContext.cacheDir, AI_BUNDLE_FILENAME)
        outFile.writeText(exportTrainingBundleJson(), Charsets.UTF_8)
        return outFile
    }

    fun release() {
        soundEngine.release()
        audioEngine.release()
        billingManager.release()
    }

    companion object {
        const val PREFS_FILE_NAME = "sakura_guitar_ui_prefs"
        const val REVIEW_EVENTS_FILENAME = "review-events.jsonl"
        const val PLACEMENT_EVENTS_FILENAME = "placement-results.jsonl"
        const val AI_BUNDLE_FILENAME = "sakura-guitar-ai-training-bundle.json"
    }
}
