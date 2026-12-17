package com.locnguyen.sakuraguitar.feature.navigation

import com.locnguyen.sakuraguitar.ui.localized
import android.content.Context
import android.app.Activity
import android.content.pm.ActivityInfo
import androidx.compose.foundation.selection.selectable
import androidx.compose.ui.semantics.Role
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawing
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlin.math.roundToInt
import com.locnguyen.sakuraguitar.core.model.DifficultyTier
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.GuitarLesson
import com.locnguyen.sakuraguitar.core.model.GuitarUIMode
import com.locnguyen.sakuraguitar.core.progression.CourseProgression
import com.locnguyen.sakuraguitar.core.progression.HeartsState
import com.locnguyen.sakuraguitar.core.progression.PlacementSnapshot
import com.locnguyen.sakuraguitar.core.progression.ProgramPlan
import com.locnguyen.sakuraguitar.core.progression.SkillTracker
import com.locnguyen.sakuraguitar.core.progression.StarProgressStore
import com.locnguyen.sakuraguitar.core.progression.StreakState
import com.locnguyen.sakuraguitar.core.progression.SubExercise
import com.locnguyen.sakuraguitar.core.progression.TabScanQuotaStore
import com.locnguyen.sakuraguitar.core.progression.WarmupEngine
import com.locnguyen.sakuraguitar.core.progression.WarmupItemStats
import com.locnguyen.sakuraguitar.di.SakuraGuitarContainer
import com.locnguyen.sakuraguitar.feature.learn.LearnScreen
import com.locnguyen.sakuraguitar.feature.learn.UnitDetailScreen
import com.locnguyen.sakuraguitar.feature.library.LibraryScreen
import com.locnguyen.sakuraguitar.feature.library.TabScannerDialog
import com.locnguyen.sakuraguitar.feature.paywall.SubscriptionPaywallDialog
import com.locnguyen.sakuraguitar.feature.placement.PlacementCompletionResult
import com.locnguyen.sakuraguitar.feature.placement.PlacementScreen
import com.locnguyen.sakuraguitar.feature.playalong.PlayAlongScreen
import com.locnguyen.sakuraguitar.feature.program.ProgramScreen
import com.locnguyen.sakuraguitar.feature.settings.SettingsDialog
import com.locnguyen.sakuraguitar.feature.studio.ChordLibrary3DScreen
import com.locnguyen.sakuraguitar.feature.studio.ChordTrainerScreen
import com.locnguyen.sakuraguitar.feature.studio.EarTrainerScreen
import com.locnguyen.sakuraguitar.feature.studio.MetronomeScreen
import com.locnguyen.sakuraguitar.feature.studio.ScaleJamScreen
import com.locnguyen.sakuraguitar.feature.studio.StudioHubScreen
import com.locnguyen.sakuraguitar.feature.studio.StudioToolDestination
import com.locnguyen.sakuraguitar.feature.sublesson.SubLessonRunnerScreen
import com.locnguyen.sakuraguitar.feature.tuner.QuickTuner
import com.locnguyen.sakuraguitar.feature.tuner.TunerViewModel
import com.locnguyen.sakuraguitar.feature.tuner.TunerScreen
import com.locnguyen.sakuraguitar.feature.warmup.WarmupCompletionPayload
import com.locnguyen.sakuraguitar.feature.warmup.WarmupScreen
import org.json.JSONObject
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTactileButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.SakuraIcon
import com.locnguyen.sakuraguitar.ui.SakuraIconName
import com.locnguyen.sakuraguitar.ui.StreakFlameComposable
import java.time.LocalDate
import java.util.Locale
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

private const val PREFS_FILE_NAME = "sakura_guitar_ui_prefs"
private const val KEY_UI_MODE = "guitar.uiMode"
private const val KEY_INSTRUMENT = "guitar.instrument"
private const val KEY_REFERENCE_A4 = "guitar.referenceA4"
private const val KEY_CAPO_FRET = "guitar.capoFret"
private const val KEY_VOICE_ENABLED = "tutor.voiceEnabled"
private const val KEY_VOICE_RATE = "tutor.rate"
private const val KEY_ALLOW_SKIP_WARMUP = "warmup.allowSkip"
private const val KEY_COMPLETED_ITEMS = "guitar.completed.v1"
private const val KEY_SUBLESSON_STARS = "guitar.sublessonStars.v1"
private const val KEY_HEARTS_STATE = "guitar.hearts.v1"
private const val KEY_STREAK_DAYS = "warmup.streakDays.v1"
private const val KEY_LONGEST_STREAK = "warmup.longestStreak.v1"
private const val KEY_LAST_ACTIVE_EPOCH_DAY = "warmup.lastActiveDay.v1"
private const val KEY_LAST_PASSED_EPOCH_DAY = "warmup.lastPassedDay.v1"
private const val KEY_WARMUP_POINTS = "warmup.points.v1"
private const val KEY_STREAK_OVERLAY_SHOWN_DAY = "warmup.overlayShownDay.v1"
private const val KEY_BEST_CHORD_CPM = "studio.bestChordCPM.v1"
private const val KEY_BEST_EAR_PERCENT = "studio.earBest.v1"
private const val KEY_PLACEMENT_LEVEL = "placement.level.v1"
private const val KEY_PROGRAM_DAYS = "program.lengthDays.v1"
private const val KEY_PROGRAM_MINUTES = "program.minutes.v1"
private const val KEY_PROGRAM_COMPLETED_DAYS = "program.completedDays.v1"
private const val KEY_STREAK_STATE_JSON = "warmup.streakState.v1"
private const val KEY_WARMUP_ITEM_STATS_JSON = "warmup.itemStats.v1"
private const val KEY_WARMUP_USER_BIAS = "warmup.userBias.v1"
private const val DEFAULT_REFERENCE_A4_HZ = 440
private const val MAX_CAPO_FRET = 7

enum class SakuraTopTab(
    val key: String,
    val sakuraIcon: SakuraIconName
) {
    LEARN("learn", SakuraIconName.Learn),
    LIBRARY("library", SakuraIconName.Songs),
    TUNER("tune", SakuraIconName.Tuner),
    STUDIO("studio", SakuraIconName.Studio);

    val title: String
        get() = when (this) {
            LEARN -> localized("Học", "Learn")
            LIBRARY -> localized("Bài hát", "Songs")
            TUNER -> localized("Lên dây", "Tune")
            STUDIO -> localized("Công cụ", "Studio")
        }
}

sealed interface SakuraRoute {
    data class UnitDetail(val unitId: String) : SakuraRoute
    data class SubLessonRunner(val subLessonId: String) : SakuraRoute
    data class PlayAlong(val lessonId: String) : SakuraRoute
    data object ChordLibrary3D : SakuraRoute
    data object ChordTrainer : SakuraRoute
    data object Metronome : SakuraRoute
    data object RhythmPractice : SakuraRoute
    data object ScaleJam : SakuraRoute
    data object EarTrainer : SakuraRoute
    data object Warmup : SakuraRoute
    data object Program : SakuraRoute
    data object Placement : SakuraRoute
}

sealed interface AppRootIntent {
    data class SelectTab(val tab: SakuraTopTab) : AppRootIntent
    data class NavigateTo(val route: SakuraRoute) : AppRootIntent
    data class ReplaceTopRoute(val route: SakuraRoute) : AppRootIntent
    data object NavigateBack : AppRootIntent
    data object PopToRoot : AppRootIntent
    data object ToggleUiMode : AppRootIntent
    data class SetUiMode(val mode: GuitarUIMode) : AppRootIntent
    data class SetInstrument(val instrument: GuitarInstrument) : AppRootIntent
    data class SetReferenceA4(val hz: Int) : AppRootIntent
    data class SetCapoFret(val fret: Int) : AppRootIntent
    data class SetVoiceEnabled(val isEnabled: Boolean) : AppRootIntent
    data class SetVoiceRate(val rate: Float) : AppRootIntent
    data class SetAllowSkipWarmup(val allowSkip: Boolean) : AppRootIntent
    data class SetShowPaywall(val shouldShow: Boolean) : AppRootIntent
    data class SetShowSettings(val shouldShow: Boolean) : AppRootIntent
    data class SetShowStreakOverlay(val shouldShow: Boolean) : AppRootIntent
    data class SetShowTabScanner(val shouldShow: Boolean) : AppRootIntent
    data class RecordSubLessonCompletion(
        val subLessonId: String,
        val accuracy: Double,
        val completedItemIds: List<String>
    ) : AppRootIntent
    data class RecordPlayAlongResult(
        val lessonId: String,
        val accuracy: Double
    ) : AppRootIntent
    data class RecordWarmupCompletion(
        val passed: Boolean,
        val pointsEarned: Int
    ) : AppRootIntent
    data class ApplyWarmupCompletion(val payload: WarmupCompletionPayload) : AppRootIntent
    data class UpdateBestChordCpm(val cpm: Int) : AppRootIntent
    data class UpdateBestEarPercent(
        val percent: Int,
        val skillKey: String = "openChords",
        val correct: Int = 0,
        val total: Int = 0
    ) : AppRootIntent
    data class SavePlacementLevel(val level: Int, val programDays: Int) : AppRootIntent
    data class ApplyPlacementCompletion(val result: PlacementCompletionResult) : AppRootIntent
    data class SaveProgramPlan(val plan: ProgramPlan) : AppRootIntent
    data class UpdateProgramConfig(val lengthDays: Int, val minutesPerDay: Int) : AppRootIntent
    data class MarkProgramDayDone(val dayIndex: Int) : AppRootIntent
    data object ConsumeHeartOnMistake : AppRootIntent
    data object EarnHeartFromPractice : AppRootIntent
    data object RefreshHeartsTimer : AppRootIntent
    data object RefillHeartsForTesting : AppRootIntent
    data class ActivateProSubscription(val planKey: String) : AppRootIntent
    data object RevokeExpiredProSubscription : AppRootIntent
    data object DeactivateProForTesting : AppRootIntent
    data class ObserveSkills(
        val skills: List<String>,
        val correct: Int,
        val total: Int,
        val guess: Double = 0.2
    ) : AppRootIntent
    data class AddScannedLesson(val lesson: GuitarLesson) : AppRootIntent
    data class DeleteScannedLesson(val lessonId: String) : AppRootIntent
}

data class DailyActivityPoint(
    val dayLabel: String,
    val isActive: Boolean,
    val isToday: Boolean
)

data class AppRootUiState(
    val selectedTab: SakuraTopTab = SakuraTopTab.LEARN,
    val backStack: List<SakuraRoute> = emptyList(),
    val uiMode: GuitarUIMode = GuitarUIMode.EASY,
    val instrument: GuitarInstrument = GuitarInstrument.ACOUSTIC,
    val referenceA4Hz: Int = DEFAULT_REFERENCE_A4_HZ,
    val capoFret: Int = 0,
    val isVoiceEnabled: Boolean = true,
    val voiceRate: Float = 1.0f,
    val canSkipWarmup: Boolean = true,
    val completedItemIds: Set<String> = emptySet(),
    val starStore: StarProgressStore = StarProgressStore(),
    val heartsState: HeartsState = HeartsState(),
    val skillTracker: SkillTracker = SkillTracker(),
    val streakState: StreakState = StreakState(),
    val warmupItemStats: Map<String, WarmupItemStats> = emptyMap(),
    val warmupUserBias: Double = 0.0,
    val programPlan: ProgramPlan = ProgramPlan(),
    val streakDays: Int = 0,
    val longestStreak: Int = 0,
    val isActiveToday: Boolean = false,
    val hasPassedWarmupToday: Boolean = false,
    val warmupPoints: Int = 0,
    val bestChordCpm: Int = 0,
    val bestEarPercent: Int = 0,
    val placementLevel: Int = 0,
    val programLengthDays: Int = 90,
    val programMinutesPerDay: Int = 20,
    val programCompletedDays: Set<Int> = emptySet(),
    val scannedLessons: List<GuitarLesson> = emptyList(),
    val shouldShowPaywall: Boolean = false,
    val shouldShowSettings: Boolean = false,
    val shouldShowStreakOverlay: Boolean = false,
    val shouldShowTabScanner: Boolean = false
)

class VietnameseVoiceTutor(context: Context) {
    private val appContext = context.applicationContext
    private val _hasVietnameseVoice = MutableStateFlow(false)
    val hasVietnameseVoice: StateFlow<Boolean> = _hasVietnameseVoice.asStateFlow()

    private val _isSpeaking = MutableStateFlow(false)
    val isSpeaking: StateFlow<Boolean> = _isSpeaking.asStateFlow()

    private var tts: TextToSpeech? = null
    private var isReady = false
    private var selectedLocale: Locale? = null

    var isEnabled: Boolean = true
    var speechRate: Float = 1.0f

    init {
        tts = TextToSpeech(appContext) { status ->
            if (status == TextToSpeech.SUCCESS) {
                isReady = true
                configureTutorVoice()
                tts?.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) {
                        _isSpeaking.value = true
                    }

                    override fun onDone(utteranceId: String?) {
                        _isSpeaking.value = false
                    }

                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) {
                        _isSpeaking.value = false
                    }
                })
            }
        }
    }

    fun say(text: String, isMicListening: Boolean = false, interrupt: Boolean = true) {
        if (!isEnabled || !isReady || isMicListening) return
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return
        configureTutorVoice()
        if (selectedLocale == null) return
        tts?.setSpeechRate(speechRate.coerceIn(0.75f, 1.35f))
        val queueMode = if (interrupt) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
        val result = tts?.speak(trimmed, queueMode, null, "sakura_tutor_${System.nanoTime()}")
        if (result == TextToSpeech.ERROR) _isSpeaking.value = false
    }

    private fun configureTutorVoice() {
        val systemLocale = appContext.resources.configuration.locales
            .get(0) ?: Locale.getDefault()
        val language = systemLocale.language.lowercase(Locale.ROOT)
        val locale = if (language == "vi") Locale.forLanguageTag("vi-VN") else Locale.US
        if (locale == selectedLocale) return
        tts?.stop()
        val offlineVoice = tts?.voices.orEmpty()
            .asSequence()
            .filter { it.locale.language == locale.language && !it.isNetworkConnectionRequired &&
                TextToSpeech.Engine.KEY_FEATURE_NOT_INSTALLED !in it.features.orEmpty() }
            .maxByOrNull { voice ->
                val exactRegion = if (language == "vi") "VN" else "US"
                (if (voice.locale.country == exactRegion) 1_000 else 0) + voice.quality
            }
        selectedLocale = if (offlineVoice != null && tts?.setVoice(offlineVoice) == TextToSpeech.SUCCESS) {
            locale
        } else {
            null
        }
        _hasVietnameseVoice.value = selectedLocale != null
        _isSpeaking.value = false
    }

    fun stop() {
        tts?.stop()
        _isSpeaking.value = false
    }

    fun shutdown() {
        tts?.stop()
        tts?.shutdown()
        tts = null
        isReady = false
        selectedLocale = null
        _isSpeaking.value = false
    }

    companion object {
        fun sampleLine(seed: Int): String {
            return when ((seed.coerceAtLeast(0)) % 3) {
                0 -> localized(
                    "Chào mừng bạn đến với Sakura Guitar! Hãy thả lỏng cổ tay và bấm sát phím sắt nhé.",
                    "Welcome to Sakura Guitar! Relax your wrist and press just behind the fret."
                )
                1 -> localized(
                    "Tuyệt vời! Giữ ngón trụ cố định giúp bạn chuyển hợp âm mượt mà hơn gấp đôi.",
                    "Nice work! Keep your anchor finger in place for a smoother change."
                )
                else -> localized(
                    "Chuẩn rồi! Tiếng đàn vang rất tròn, cùng chinh phục ba sao vàng hôm nay nhé!",
                    "That sounded clear. Aim for three stars today!"
                )
            }
        }
    }
}

class AppRootViewModel(
    private val context: Context,
    val container: SakuraGuitarContainer,
    initialTabHint: String? = null,
    initialRouteHint: String? = null,
    skipDailyStreakOverlay: Boolean = false,
    initialCapoOverride: Int? = null,
    forceDemoAutoPlay: Boolean = false
) : ViewModel() {

    private val prefs = context.applicationContext.getSharedPreferences(
        PREFS_FILE_NAME,
        Context.MODE_PRIVATE
    )

    private val _uiState = MutableStateFlow(
        loadInitialState(initialTabHint, initialRouteHint, skipDailyStreakOverlay, initialCapoOverride, forceDemoAutoPlay)
    )
    val uiState: StateFlow<AppRootUiState> = _uiState.asStateFlow()

    private fun loadInitialState(
        tabHint: String?,
        routeHint: String?,
        skipOverlay: Boolean,
        capoOverride: Int?,
        demoShowcase: Boolean = false
    ): AppRootUiState {
        val intentModeHint = (context as? Activity)?.intent?.getStringExtra("ui_mode")
        val modeName = intentModeHint?.takeIf { it.isNotBlank() }
            ?: prefs.getString(KEY_UI_MODE, GuitarUIMode.EASY.name)
        val uiMode = GuitarUIMode.entries.firstOrNull { it.name.equals(modeName, ignoreCase = true) }
            ?: GuitarUIMode.EASY

        val intentInstHint = (context as? Activity)?.intent?.getStringExtra("instrument")
        val instName = intentInstHint?.takeIf { it.isNotBlank() }
            ?: prefs.getString(KEY_INSTRUMENT, GuitarInstrument.ACOUSTIC.name)
        val instrument = GuitarInstrument.entries.firstOrNull { it.name.equals(instName, ignoreCase = true) }
            ?: GuitarInstrument.ACOUSTIC

        val refA4 = prefs.getInt(KEY_REFERENCE_A4, DEFAULT_REFERENCE_A4_HZ).coerceIn(435, 445)
        container.audioEngine.referenceA4 = refA4
        container.soundEngine.referenceA4 = refA4
        container.soundEngine.defaultInstrument = instrument
        val capo = (capoOverride ?: prefs.getInt(KEY_CAPO_FRET, 0)).coerceIn(0, MAX_CAPO_FRET)
        val voiceEnabled = prefs.getBoolean(KEY_VOICE_ENABLED, true)
        val voiceRate = prefs.getFloat(KEY_VOICE_RATE, 1.0f).coerceIn(0.75f, 1.35f)
        val allowSkip = prefs.getBoolean(KEY_ALLOW_SKIP_WARMUP, true)

        val completedRaw = prefs.getString(KEY_COMPLETED_ITEMS, "").orEmpty()
        val completed = completedRaw.split("|").map { it.trim() }.filter { it.isNotEmpty() }.toSet()

        val starStore = container.loadStarStore()
        val loadedHearts = container.loadHeartsState()
        val cachedProPlan = container.billingManager.cachedActivePlanKey()
        val heartsState = when {
            cachedProPlan != null && (!loadedHearts.isSubscriber || loadedHearts.subscriptionPlan != cachedProPlan) -> {
                loadedHearts.activatePro(cachedProPlan).also { container.saveHeartsState(it) }
            }
            cachedProPlan == null && container.billingManager.isCachedGraceExpired() && loadedHearts.isSubscriber -> {
                loadedHearts.copy(
                    isSubscriber = false,
                    subscriptionPlan = null,
                    hearts = loadedHearts.hearts.coerceIn(0, HeartsState.MAX_FREE_HEARTS)
                ).also { container.saveHeartsState(it) }
            }
            else -> loadedHearts
        }
        val skillTracker = container.loadSkillTracker()

        val streakStateRaw = prefs.getString(KEY_STREAK_STATE_JSON, "").orEmpty()
        val loadedStreakState = if (streakStateRaw.isBlank()) {
            StreakState()
        } else {
            runCatching { StreakState.fromJsonObject(JSONObject(streakStateRaw)) }.getOrDefault(StreakState())
        }

        val itemStatsRaw = prefs.getString(KEY_WARMUP_ITEM_STATS_JSON, "").orEmpty()
        val loadedItemStats = if (itemStatsRaw.isBlank()) {
            emptyMap()
        } else {
            runCatching {
                val root = JSONObject(itemStatsRaw)
                val map = linkedMapOf<String, WarmupItemStats>()
                val keys = root.keys()
                while (keys.hasNext()) {
                    val k = keys.next()
                    root.optJSONObject(k)?.let { map[k] = WarmupItemStats.fromJsonObject(it) }
                }
                map
            }.getOrDefault(emptyMap())
        }
        val userBias = prefs.getFloat(KEY_WARMUP_USER_BIAS, 0.0f).toDouble().coerceIn(-1.0, 1.0)

        val todayEpoch = LocalDate.now().toEpochDay()
        val lastActiveDay = prefs.getLong(KEY_LAST_ACTIVE_EPOCH_DAY, -1L)
        val lastPassedDay = prefs.getLong(KEY_LAST_PASSED_EPOCH_DAY, -1L)
        val storedStreak = prefs.getInt(KEY_STREAK_DAYS, 0)
        val streakDays = if (lastActiveDay == todayEpoch || lastActiveDay == todayEpoch - 1L) {
            storedStreak
        } else {
            0
        }
        val longestStreak = maxOf(prefs.getInt(KEY_LONGEST_STREAK, 0), streakDays)
        val activeToday = lastActiveDay == todayEpoch
        val passedToday = lastPassedDay == todayEpoch
        val warmupPoints = prefs.getInt(KEY_WARMUP_POINTS, 0)

        val bestCpm = prefs.getInt(KEY_BEST_CHORD_CPM, 0)
        val bestEar = prefs.getInt(KEY_BEST_EAR_PERCENT, 0)
        val placementLevel = prefs.getInt(KEY_PLACEMENT_LEVEL, 0).coerceIn(0, 3)
        val programDays = prefs.getInt(KEY_PROGRAM_DAYS, 90)
        val programMins = prefs.getInt(KEY_PROGRAM_MINUTES, 20)
        val programDone = prefs.getString(KEY_PROGRAM_COMPLETED_DAYS, "").orEmpty()
            .split(",")
            .mapNotNull { it.trim().toIntOrNull() }
            .toSet()
        val loadedProgramPlan = container.loadProgramPlan() ?: ProgramPlan(
            length = if (programDays == 60) 60 else 90,
            level = placementLevel,
            minutes = programMins,
            completedDays = programDone
        )

        val resolvedTab = SakuraTopTab.entries.firstOrNull {
            it.key.equals(tabHint, ignoreCase = true) || it.name.equals(tabHint, ignoreCase = true)
        } ?: SakuraTopTab.LEARN

        val resolvedRoute = parseRouteHint(routeHint)
        val openPaywallInitially = routeHint?.trim()?.equals("paywall", ignoreCase = true) == true
        val openTabScannerInitially = routeHint?.trim()?.equals("tabScanner", ignoreCase = true) == true
        val showcaseCompleted = if (demoShowcase && completed.isEmpty()) {
            container.curriculum.lessons.take(5).map { it.id }.toSet()
        } else {
            completed
        }
        val effectiveStreakDays = if (demoShowcase && streakDays == 0) 7 else streakDays
        val effectiveLongestStreak = maxOf(longestStreak, effectiveStreakDays)
        val effectiveWarmupPoints = if (demoShowcase && warmupPoints == 0) 320 else warmupPoints
        val effectiveActiveToday = activeToday || demoShowcase
        val lastOverlayDay = prefs.getLong(KEY_STREAK_OVERLAY_SHOWN_DAY, -1L)
        val shouldAutoShowStreak = !skipOverlay &&
            tabHint.isNullOrBlank() &&
            routeHint.isNullOrBlank() &&
            lastOverlayDay != todayEpoch &&
            completed.isNotEmpty()

        if (shouldAutoShowStreak) {
            prefs.edit().putLong(KEY_STREAK_OVERLAY_SHOWN_DAY, todayEpoch).apply()
        }

        return AppRootUiState(
            selectedTab = resolvedTab,
            backStack = listOfNotNull(resolvedRoute),
            uiMode = uiMode,
            instrument = instrument,
            referenceA4Hz = refA4,
            capoFret = capo,
            isVoiceEnabled = voiceEnabled,
            voiceRate = voiceRate,
            canSkipWarmup = allowSkip,
            completedItemIds = showcaseCompleted,
            starStore = starStore,
            heartsState = heartsState,
            skillTracker = skillTracker,
            streakState = loadedStreakState,
            warmupItemStats = loadedItemStats,
            warmupUserBias = userBias,
            programPlan = loadedProgramPlan,
            streakDays = effectiveStreakDays,
            longestStreak = effectiveLongestStreak,
            isActiveToday = effectiveActiveToday,
            hasPassedWarmupToday = passedToday,
            warmupPoints = effectiveWarmupPoints,
            bestChordCpm = bestCpm,
            bestEarPercent = bestEar,
            placementLevel = placementLevel,
            programLengthDays = programDays,
            programMinutesPerDay = programMins,
            programCompletedDays = programDone,
            shouldShowStreakOverlay = shouldAutoShowStreak,
            shouldShowPaywall = openPaywallInitially,
            shouldShowTabScanner = openTabScannerInitially
        )
    }

    private fun parseRouteHint(hint: String?): SakuraRoute? {
        val raw = hint?.trim()?.takeIf { it.isNotEmpty() } ?: return null
        return when {
            raw.equals("chordTrainer", ignoreCase = true) -> SakuraRoute.ChordTrainer
            raw.equals("chordLibrary", ignoreCase = true) -> SakuraRoute.ChordLibrary3D
            raw.equals("metronome", ignoreCase = true) -> SakuraRoute.Metronome
            raw.equals("rhythm", true) -> SakuraRoute.RhythmPractice
            raw.equals("scaleJam", ignoreCase = true) -> SakuraRoute.ScaleJam
            raw.equals("earTrainer", ignoreCase = true) -> SakuraRoute.EarTrainer
            raw.equals("warmup", ignoreCase = true) -> SakuraRoute.Warmup
            raw.equals("program", ignoreCase = true) -> SakuraRoute.Program
            raw.equals("placement", ignoreCase = true) -> SakuraRoute.Placement
            raw.startsWith("subLesson:", ignoreCase = true) ->
                SakuraRoute.SubLessonRunner(raw.substringAfter(":"))
            raw.startsWith("playAlong:", ignoreCase = true) ->
                SakuraRoute.PlayAlong(raw.substringAfter(":"))
            raw.startsWith("unit:", ignoreCase = true) ->
                SakuraRoute.UnitDetail(raw.substringAfter(":"))
            raw.equals("firstSubLesson", ignoreCase = true) -> {
                val firstSub = CourseProgression.allSubLessons(container.curriculum).firstOrNull()
                firstSub?.let { SakuraRoute.SubLessonRunner(it.id) }
            }
            raw.equals("firstPlayAlong", ignoreCase = true) -> {
                val firstSong = container.curriculum.lessons.firstOrNull { it.credit != null }
                    ?: container.curriculum.lessons.firstOrNull()
                firstSong?.let { SakuraRoute.PlayAlong(it.id) }
            }
            else -> null
        }
    }

    fun handleIntent(intent: AppRootIntent) {
        when (intent) {
            is AppRootIntent.SelectTab -> {
                container.audioEngine.stop()
                container.soundEngine.stop()
                _uiState.update { it.copy(selectedTab = intent.tab, backStack = emptyList()) }
            }
            is AppRootIntent.NavigateTo -> {
                container.audioEngine.stop()
                container.soundEngine.stop()
                _uiState.update { it.copy(backStack = it.backStack + intent.route) }
            }
            is AppRootIntent.ReplaceTopRoute -> {
                container.audioEngine.stop()
                container.soundEngine.stop()
                _uiState.update { state ->
                    val nextStack = if (state.backStack.isEmpty()) {
                        listOf(intent.route)
                    } else {
                        state.backStack.dropLast(1) + intent.route
                    }
                    state.copy(backStack = nextStack)
                }
            }
            AppRootIntent.NavigateBack -> {
                container.audioEngine.stop()
                container.soundEngine.stop()
                _uiState.update { state ->
                    if (state.backStack.isEmpty()) state else state.copy(backStack = state.backStack.dropLast(1))
                }
            }
            AppRootIntent.PopToRoot -> {
                container.audioEngine.stop()
                container.soundEngine.stop()
                _uiState.update { it.copy(backStack = emptyList()) }
            }
            AppRootIntent.ToggleUiMode -> {
                val next = if (_uiState.value.uiMode == GuitarUIMode.EASY) GuitarUIMode.PRO else GuitarUIMode.EASY
                handleIntent(AppRootIntent.SetUiMode(next))
            }
            is AppRootIntent.SetUiMode -> {
                prefs.edit().putString(KEY_UI_MODE, intent.mode.name).apply()
                _uiState.update { it.copy(uiMode = intent.mode) }
            }
            is AppRootIntent.SetInstrument -> {
                container.soundEngine.defaultInstrument = intent.instrument
                prefs.edit().putString(KEY_INSTRUMENT, intent.instrument.name).apply()
                _uiState.update { it.copy(instrument = intent.instrument) }
            }
            is AppRootIntent.SetReferenceA4 -> {
                val clamped = intent.hz.coerceIn(435, 445)
                container.audioEngine.referenceA4 = clamped
                container.soundEngine.referenceA4 = clamped
                prefs.edit().putInt(KEY_REFERENCE_A4, clamped).apply()
                _uiState.update { it.copy(referenceA4Hz = clamped) }
            }
            is AppRootIntent.SetCapoFret -> {
                val clamped = intent.fret.coerceIn(0, MAX_CAPO_FRET)
                prefs.edit().putInt(KEY_CAPO_FRET, clamped).apply()
                _uiState.update { it.copy(capoFret = clamped) }
            }
            is AppRootIntent.SetVoiceEnabled -> {
                prefs.edit().putBoolean(KEY_VOICE_ENABLED, intent.isEnabled).apply()
                _uiState.update { it.copy(isVoiceEnabled = intent.isEnabled) }
            }
            is AppRootIntent.SetVoiceRate -> {
                val clamped = intent.rate.coerceIn(0.75f, 1.35f)
                prefs.edit().putFloat(KEY_VOICE_RATE, clamped).apply()
                _uiState.update { it.copy(voiceRate = clamped) }
            }
            is AppRootIntent.SetAllowSkipWarmup -> {
                prefs.edit().putBoolean(KEY_ALLOW_SKIP_WARMUP, intent.allowSkip).apply()
                _uiState.update { it.copy(canSkipWarmup = intent.allowSkip) }
            }
            is AppRootIntent.SetShowPaywall -> {
                if (intent.shouldShow) {
                    container.audioEngine.stop()
                    container.soundEngine.stop()
                }
                _uiState.update { it.copy(shouldShowPaywall = intent.shouldShow) }
            }
            is AppRootIntent.SetShowSettings -> {
                if (intent.shouldShow) {
                    container.audioEngine.stop()
                    container.soundEngine.stop()
                }
                _uiState.update { it.copy(shouldShowSettings = intent.shouldShow) }
            }
            is AppRootIntent.SetShowStreakOverlay -> {
                if (intent.shouldShow) {
                    container.audioEngine.stop()
                    container.soundEngine.stop()
                }
                _uiState.update { it.copy(shouldShowStreakOverlay = intent.shouldShow) }
            }
            is AppRootIntent.SetShowTabScanner -> {
                if (intent.shouldShow) {
                    container.audioEngine.stop()
                    container.soundEngine.stop()
                }
                _uiState.update { it.copy(shouldShowTabScanner = intent.shouldShow) }
            }
            is AppRootIntent.RecordSubLessonCompletion -> {
                val updatedStars = _uiState.value.starStore.recordResult(
                    subLessonId = intent.subLessonId,
                    accuracy = intent.accuracy
                )
                val updatedCompleted = if (intent.accuracy >= 0.60) {
                    _uiState.value.completedItemIds + intent.completedItemIds
                } else {
                    _uiState.value.completedItemIds
                }
                persistActivityAndProgress(
                    starStore = updatedStars,
                    completedIds = updatedCompleted,
                    passedWarmup = _uiState.value.hasPassedWarmupToday,
                    extraPoints = 25
                )
                if (intent.accuracy >= 0.60) {
                    val sub = CourseProgression.subLesson(intent.subLessonId, container.curriculum)
                    if (sub != null && sub.exercises.any { it is SubExercise.Theory || it is SubExercise.Drill }) {
                        grantEarnedHeartIfEligible()
                    }
                }
            }
            is AppRootIntent.RecordPlayAlongResult -> {
                val lessonSkills = WarmupEngine.skillsForCurriculumItem(intent.lessonId, container.curriculum)
                if (lessonSkills.isNotEmpty()) {
                    val approxCorrect = (intent.accuracy.coerceIn(0.0, 1.0) * 10.0).roundToInt()
                    var updatedTracker = _uiState.value.skillTracker
                    for (sk in lessonSkills.distinct()) {
                        updatedTracker = updatedTracker.observe(
                            skill = sk,
                            correct = approxCorrect,
                            total = 10,
                            guess = 0.15
                        )
                    }
                    container.saveSkillTracker(updatedTracker)
                    _uiState.update { it.copy(skillTracker = updatedTracker) }
                }
                val updatedCompleted = if (intent.accuracy >= 0.70) {
                    _uiState.value.completedItemIds + intent.lessonId
                } else {
                    _uiState.value.completedItemIds
                }
                persistActivityAndProgress(
                    starStore = _uiState.value.starStore,
                    completedIds = updatedCompleted,
                    passedWarmup = _uiState.value.hasPassedWarmupToday,
                    extraPoints = 15
                )
            }
            is AppRootIntent.RecordWarmupCompletion -> {
                persistActivityAndProgress(
                    starStore = _uiState.value.starStore,
                    completedIds = _uiState.value.completedItemIds,
                    passedWarmup = _uiState.value.hasPassedWarmupToday || intent.passed,
                    extraPoints = intent.pointsEarned.coerceAtLeast(0)
                )
                if (intent.passed) {
                    grantEarnedHeartIfEligible()
                }
            }
            is AppRootIntent.ApplyWarmupCompletion -> {
                val payload = intent.payload
                container.saveSkillTracker(payload.updatedTracker)
                val statsJson = JSONObject()
                payload.updatedItemStats.forEach { (k, v) -> statsJson.put(k, v.toJsonObject()) }
                prefs.edit()
                    .putString(KEY_STREAK_STATE_JSON, payload.updatedStreakState.toJsonObject().toString())
                    .putString(KEY_WARMUP_ITEM_STATS_JSON, statsJson.toString())
                    .putFloat(KEY_WARMUP_USER_BIAS, payload.updatedUserBias.toFloat())
                    .apply()
                _uiState.update {
                    it.copy(
                        skillTracker = payload.updatedTracker,
                        warmupItemStats = payload.updatedItemStats,
                        warmupUserBias = payload.updatedUserBias,
                        streakState = payload.updatedStreakState
                    )
                }
                persistActivityAndProgress(
                    starStore = _uiState.value.starStore,
                    completedIds = _uiState.value.completedItemIds,
                    passedWarmup = _uiState.value.hasPassedWarmupToday || payload.dailyResult.passed,
                    extraPoints = payload.dailyResult.pointsEarned.coerceAtLeast(0)
                )
                if (payload.dailyResult.passed) {
                    grantEarnedHeartIfEligible()
                }
            }
            is AppRootIntent.UpdateBestChordCpm -> {
                val nextBest = maxOf(_uiState.value.bestChordCpm, intent.cpm)
                prefs.edit().putInt(KEY_BEST_CHORD_CPM, nextBest).apply()
                _uiState.update { it.copy(bestChordCpm = nextBest) }
                if (intent.cpm > 0) {
                    grantEarnedHeartIfEligible()
                }
            }
            is AppRootIntent.UpdateBestEarPercent -> {
                val nextBest = maxOf(_uiState.value.bestEarPercent, intent.percent)
                prefs.edit().putInt(KEY_BEST_EAR_PERCENT, nextBest).apply()
                val nextTracker = if (intent.total > 0) {
                    _uiState.value.skillTracker.observe(intent.skillKey, intent.correct, intent.total).also {
                        container.saveSkillTracker(it)
                    }
                } else {
                    _uiState.value.skillTracker
                }
                _uiState.update {
                    it.copy(
                        bestEarPercent = nextBest,
                        skillTracker = nextTracker
                    )
                }
                if (intent.percent >= 60) {
                    grantEarnedHeartIfEligible()
                }
            }
            is AppRootIntent.SavePlacementLevel -> {
                val level = intent.level.coerceIn(0, 3)
                val days = if (intent.programDays == 60) 60 else 90
                val updatedPlan = _uiState.value.programPlan.copy(
                    level = level,
                    length = days,
                    startStage = ProgramPlan.startStageForLevel(level)
                )
                container.saveProgramPlan(updatedPlan)
                prefs.edit()
                    .putInt(KEY_PLACEMENT_LEVEL, level)
                    .putInt(KEY_PROGRAM_DAYS, days)
                    .apply()
                _uiState.update {
                    it.copy(
                        placementLevel = level,
                        programLengthDays = days,
                        programPlan = updatedPlan
                    )
                }
            }
            is AppRootIntent.ApplyPlacementCompletion -> {
                val res = intent.result
                container.saveSkillTracker(res.initialTracker)
                container.saveProgramPlan(res.recommendedPlan)
                prefs.edit()
                    .putString(PlacementSnapshot.STORAGE_KEY, res.snapshot.encodeToJson())
                    .putInt(KEY_PLACEMENT_LEVEL, res.snapshot.level)
                    .putInt(KEY_PROGRAM_DAYS, res.recommendedPlan.length)
                    .apply()
                _uiState.update {
                    it.copy(
                        placementLevel = res.snapshot.level,
                        programLengthDays = res.recommendedPlan.length,
                        skillTracker = res.initialTracker,
                        programPlan = res.recommendedPlan
                    )
                }
            }
            is AppRootIntent.SaveProgramPlan -> {
                container.saveProgramPlan(intent.plan)
                prefs.edit()
                    .putInt(KEY_PROGRAM_DAYS, intent.plan.length)
                    .putInt(KEY_PROGRAM_MINUTES, intent.plan.minutes)
                    .putInt(KEY_PLACEMENT_LEVEL, intent.plan.level)
                    .apply()
                _uiState.update {
                    it.copy(
                        programPlan = intent.plan,
                        programLengthDays = intent.plan.length,
                        programMinutesPerDay = intent.plan.minutes,
                        placementLevel = intent.plan.level
                    )
                }
            }
            is AppRootIntent.UpdateProgramConfig -> {
                prefs.edit()
                    .putInt(KEY_PROGRAM_DAYS, intent.lengthDays)
                    .putInt(KEY_PROGRAM_MINUTES, intent.minutesPerDay)
                    .apply()
                _uiState.update {
                    it.copy(
                        programLengthDays = intent.lengthDays,
                        programMinutesPerDay = intent.minutesPerDay
                    )
                }
            }
            is AppRootIntent.MarkProgramDayDone -> {
                val updated = _uiState.value.programCompletedDays + intent.dayIndex
                prefs.edit()
                    .putString(KEY_PROGRAM_COMPLETED_DAYS, updated.joinToString(","))
                    .apply()
                _uiState.update { it.copy(programCompletedDays = updated) }
            }
            AppRootIntent.ConsumeHeartOnMistake -> {
                val nowSeconds = System.currentTimeMillis() / 1000.0
                val (updatedHearts, consumed) = _uiState.value.heartsState.withConsumedHeart(nowSeconds)
                prefs.edit().putString(KEY_HEARTS_STATE, updatedHearts.encoded()).apply()
                val outOfHearts = !consumed || (!updatedHearts.isSubscriber && updatedHearts.hearts <= 0)
                _uiState.update {
                    it.copy(
                        heartsState = updatedHearts,
                        shouldShowPaywall = it.shouldShowPaywall || outOfHearts
                    )
                }
            }
            AppRootIntent.EarnHeartFromPractice -> {
                grantEarnedHeartIfEligible()
            }
            AppRootIntent.RefreshHeartsTimer -> {
                val current = _uiState.value.heartsState
                if (!current.isSubscriber && current.hearts < HeartsState.MAX_FREE_HEARTS) {
                    val refreshed = current.refreshed()
                    if (refreshed != current) {
                        prefs.edit().putString(KEY_HEARTS_STATE, refreshed.encoded()).apply()
                        _uiState.update { it.copy(heartsState = refreshed) }
                    }
                }
            }
            AppRootIntent.RefillHeartsForTesting -> {
                val refilled = _uiState.value.heartsState.withRefillFull()
                prefs.edit().putString(KEY_HEARTS_STATE, refilled.encoded()).apply()
                _uiState.update { it.copy(heartsState = refilled) }
            }
            is AppRootIntent.ActivateProSubscription -> {
                val activated = _uiState.value.heartsState.withActivatedPro(intent.planKey)
                prefs.edit().putString(KEY_HEARTS_STATE, activated.encoded()).apply()
                _uiState.update { it.copy(heartsState = activated) }
            }
            AppRootIntent.RevokeExpiredProSubscription -> {
                val current = _uiState.value.heartsState
                if (current.isSubscriber) {
                    val revoked = current.copy(
                        isSubscriber = false,
                        subscriptionPlan = null,
                        hearts = current.hearts.coerceIn(0, HeartsState.MAX_FREE_HEARTS)
                    )
                    prefs.edit().putString(KEY_HEARTS_STATE, revoked.encoded()).apply()
                    _uiState.update { it.copy(heartsState = revoked) }
                }
            }
            AppRootIntent.DeactivateProForTesting -> {
                val freeState = _uiState.value.heartsState.withDeactivatedProForTesting()
                prefs.edit().putString(KEY_HEARTS_STATE, freeState.encoded()).apply()
                _uiState.update { it.copy(heartsState = freeState) }
            }
            is AppRootIntent.ObserveSkills -> {
                if (intent.total > 0 && intent.skills.isNotEmpty()) {
                    var nextTracker = _uiState.value.skillTracker
                    for (skill in intent.skills.distinct()) {
                        nextTracker = nextTracker.observe(
                            skill = skill,
                            correct = intent.correct,
                            total = intent.total,
                            guess = intent.guess
                        )
                    }
                    container.saveSkillTracker(nextTracker)
                    _uiState.update { it.copy(skillTracker = nextTracker) }
                    // Drills and SpacedReview steps pass guess >= 0.20; reward +1 heart when passed (>= 60%)
                    val stepAccuracy = intent.correct.toDouble() / intent.total.toDouble()
                    if (intent.guess >= 0.20 && stepAccuracy >= 0.60) {
                        grantEarnedHeartIfEligible()
                    }
                }
            }
            is AppRootIntent.AddScannedLesson -> {
                _uiState.update { state ->
                    val filtered = state.scannedLessons.filterNot { it.id == intent.lesson.id }
                    state.copy(
                        scannedLessons = listOf(intent.lesson) + filtered,
                        shouldShowTabScanner = false,
                        selectedTab = SakuraTopTab.LIBRARY
                    )
                }
            }
            is AppRootIntent.DeleteScannedLesson -> {
                _uiState.update { state ->
                    state.copy(scannedLessons = state.scannedLessons.filterNot { it.id == intent.lessonId })
                }
            }
        }
    }

    private fun grantEarnedHeartIfEligible() {
        val current = _uiState.value.heartsState
        if (current.isSubscriber) return
        val nowSeconds = System.currentTimeMillis() / 1000.0
        val (updated, earned) = current.earnHeart(nowSeconds)
        if (earned) {
            prefs.edit().putString(KEY_HEARTS_STATE, updated.encoded()).apply()
            _uiState.update { it.copy(heartsState = updated) }
        }
    }

    private fun persistActivityAndProgress(
        starStore: StarProgressStore,
        completedIds: Set<String>,
        passedWarmup: Boolean,
        extraPoints: Int
    ) {
        val todayEpoch = LocalDate.now().toEpochDay()
        val prevActiveDay = prefs.getLong(KEY_LAST_ACTIVE_EPOCH_DAY, -1L)
        val currentState = _uiState.value
        val nextStreak = when {
            prevActiveDay == todayEpoch -> maxOf(1, currentState.streakDays)
            prevActiveDay == todayEpoch - 1L -> currentState.streakDays + 1
            else -> 1
        }
        val nextLongest = maxOf(currentState.longestStreak, nextStreak)
        val nextPoints = currentState.warmupPoints + extraPoints

        val todayNumber = WarmupEngine.dayNumber()
        val updatedStreakObj = currentState.streakState.recordActivityOn(todayNumber).first

        val editor = prefs.edit()
            .putString(KEY_SUBLESSON_STARS, starStore.encoded())
            .putString(KEY_COMPLETED_ITEMS, completedIds.joinToString("|"))
            .putString(KEY_STREAK_STATE_JSON, updatedStreakObj.toJsonObject().toString())
            .putLong(KEY_LAST_ACTIVE_EPOCH_DAY, todayEpoch)
            .putInt(KEY_STREAK_DAYS, nextStreak)
            .putInt(KEY_LONGEST_STREAK, nextLongest)
            .putInt(KEY_WARMUP_POINTS, nextPoints)

        if (passedWarmup) {
            editor.putLong(KEY_LAST_PASSED_EPOCH_DAY, todayEpoch)
        }
        editor.apply()
        container.saveStarStore(starStore)

        _uiState.update {
            it.copy(
                starStore = starStore,
                completedItemIds = completedIds,
                streakState = updatedStreakObj,
                streakDays = nextStreak,
                longestStreak = nextLongest,
                isActiveToday = true,
                hasPassedWarmupToday = passedWarmup,
                warmupPoints = nextPoints
            )
        }
    }

    fun resolveLesson(lessonId: String): GuitarLesson? {
        return container.curriculum.lesson(lessonId)
            ?: _uiState.value.scannedLessons.firstOrNull { it.id == lessonId }
    }

    fun buildSevenDayHistory(): List<DailyActivityPoint> {
        val state = _uiState.value
        val today = LocalDate.now()
        val history = state.streakState.last7DaysOn(WarmupEngine.dayNumber())
        val labels = if (java.util.Locale.getDefault().language == "vi")
            listOf("T2", "T3", "T4", "T5", "T6", "T7", "CN")
        else listOf("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")
        return history.mapIndexed { index, trained ->
            val date = today.minusDays((6 - index).toLong())
            DailyActivityPoint(labels[date.dayOfWeek.value - 1], trained, index == 6)
        }
    }
}

@Composable
fun SakuraGuitarAppRoot(
    container: SakuraGuitarContainer,
    initialTabHint: String? = null,
    initialRouteHint: String? = null,
    initialLibraryFilterHint: String? = null,
    skipDailyStreakOverlay: Boolean = false,
    initialCapoOverride: Int? = null,
    forceDemoAutoPlay: Boolean = false
) {
    val context = LocalContext.current
    val viewModel = remember(container, forceDemoAutoPlay) {
        AppRootViewModel(
            context = context,
            container = container,
            initialTabHint = initialTabHint,
            initialRouteHint = initialRouteHint,
            skipDailyStreakOverlay = skipDailyStreakOverlay,
            initialCapoOverride = initialCapoOverride,
            forceDemoAutoPlay = forceDemoAutoPlay
        )
    }
    val uiState by viewModel.uiState.collectAsState()
    val voiceTutor = remember(context) { VietnameseVoiceTutor(context) }
    val tabScanQuotaStore = remember(context) { TabScanQuotaStore(context) }
    val appScope = rememberCoroutineScope()
    val lifecycleOwner = LocalLifecycleOwner.current

    LaunchedEffect(uiState.isVoiceEnabled, uiState.voiceRate) {
        voiceTutor.isEnabled = uiState.isVoiceEnabled
        voiceTutor.speechRate = uiState.voiceRate
        if (!uiState.isVoiceEnabled) {
            voiceTutor.stop()
        }
    }

    LaunchedEffect(uiState.referenceA4Hz, uiState.instrument) {
        container.audioEngine.referenceA4 = uiState.referenceA4Hz
        container.soundEngine.referenceA4 = uiState.referenceA4Hz
        container.soundEngine.defaultInstrument = uiState.instrument
        context.getSharedPreferences("sakura_guitar_prefs", Context.MODE_PRIVATE)
            .edit()
            .putInt(KEY_REFERENCE_A4, uiState.referenceA4Hz)
            .apply()
    }

    // Stop active Vietnamese TTS whenever tab, route, or modal dialog transitions occur
    LaunchedEffect(
        uiState.selectedTab,
        uiState.backStack.lastOrNull(),
        uiState.shouldShowPaywall,
        uiState.shouldShowSettings,
        uiState.shouldShowStreakOverlay,
        uiState.shouldShowTabScanner
    ) {
        voiceTutor.stop()
    }

    DisposableEffect(container) {
        container.billingManager.onEntitlementActivated = { planKey ->
            viewModel.handleIntent(AppRootIntent.ActivateProSubscription(planKey))
        }
        container.billingManager.onEntitlementRevoked = {
            viewModel.handleIntent(AppRootIntent.RevokeExpiredProSubscription)
        }
        onDispose {
            container.billingManager.onEntitlementActivated = null
            container.billingManager.onEntitlementRevoked = null
        }
    }

    LaunchedEffect(Unit) {
        container.billingManager.startConnection()
    }

    LaunchedEffect(uiState.heartsState.isSubscriber, uiState.heartsState.hearts) {
        if (!uiState.heartsState.isSubscriber && uiState.heartsState.hearts < HeartsState.MAX_FREE_HEARTS) {
            while (true) {
                delay(15_000L)
                viewModel.handleIntent(AppRootIntent.RefreshHeartsTimer)
            }
        }
    }

    DisposableEffect(voiceTutor, container, lifecycleOwner) {
        container.audioEngine.onListeningStarted = {
            voiceTutor.stop()
        }
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_RESUME -> {
                    viewModel.handleIntent(AppRootIntent.RefreshHeartsTimer)
                    appScope.launch {
                        container.billingManager.currentActivePlanKey()
                    }
                }
                Lifecycle.Event.ON_STOP -> {
                    voiceTutor.stop()
                    container.audioEngine.stop()
                    container.soundEngine.stop()
                }
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            container.audioEngine.onListeningStarted = null
            voiceTutor.shutdown()
        }
    }

    BackHandler(enabled = uiState.backStack.isNotEmpty()) {
        voiceTutor.stop()
        viewModel.handleIntent(AppRootIntent.NavigateBack)
    }

    val safePadding = WindowInsets.safeDrawing.asPaddingValues()

    BoxWithConstraints(
        modifier = Modifier
            .fillMaxSize()
            .background(GuitarTheme.background)
            .padding(safePadding)
    ) {
        val isCompactHeight = maxHeight < GuitarTheme.COMPACT_LANDSCAPE_HEIGHT_DP.dp
        val topRoute = uiState.backStack.lastOrNull()
        val portrait = maxWidth < 600.dp
        val needsLandscape = topRoute != null && topRoute != SakuraRoute.RhythmPractice
        LaunchedEffect(needsLandscape) {
            val activity = context as? Activity ?: return@LaunchedEffect
            val target = if (needsLandscape) ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                         else ActivityInfo.SCREEN_ORIENTATION_USER
            if (activity.requestedOrientation != target) activity.requestedOrientation = target
        }

        if (topRoute == null) {
            Column(modifier = Modifier.fillMaxSize()) {
                if (portrait) PhoneHeader(uiState, viewModel::handleIntent)
                else SakuraTopNavigationBar(
                    uiState = uiState,
                    container = container,
                    isCompactHeight = isCompactHeight,
                    onIntent = viewModel::handleIntent
                )

                Box(modifier = Modifier.weight(1f)) {
                    when (uiState.selectedTab) {
                        SakuraTopTab.LEARN -> LearnScreen(
                            curriculum = container.curriculum,
                            starStore = uiState.starStore,
                            dueCount = remember(uiState.completedItemIds, uiState.warmupItemStats, WarmupEngine.dayNumber()) {
                                WarmupEngine.dailyReviewOverview(container.curriculum, uiState.completedItemIds,
                                    uiState.warmupItemStats, uiState.skillTracker.mastery).dueCount
                            },
                            quickTuner = {
                                QuickTuner(container.audioEngine, container.soundEngine, uiState.instrument, uiState.referenceA4Hz)
                            },
                            uiMode = uiState.uiMode,
                            streakDays = uiState.streakDays,
                            isActiveToday = uiState.isActiveToday,
                            hasPassedWarmupToday = uiState.hasPassedWarmupToday,
                            onToggleUiMode = { viewModel.handleIntent(AppRootIntent.ToggleUiMode) },
                            onOpenStreak = { viewModel.handleIntent(AppRootIntent.SetShowStreakOverlay(true)) },
                            onNavigate = { route -> viewModel.handleIntent(AppRootIntent.NavigateTo(route)) }
                        )
                        SakuraTopTab.LIBRARY -> LibraryScreen(
                            curriculum = container.curriculum,
                            scannedLessons = uiState.scannedLessons,
                            soundEngine = container.soundEngine,
                            instrument = uiState.instrument,
                            initialFilterKey = initialLibraryFilterHint,
                            isSubscriber = uiState.heartsState.isSubscriber,
                            tabScanQuotaStore = tabScanQuotaStore,
                            onOpenPaywall = { viewModel.handleIntent(AppRootIntent.SetShowPaywall(true)) },
                            onOpenScanner = {
                                if (tabScanQuotaStore.canScan(isPro = uiState.heartsState.isSubscriber)) {
                                    viewModel.handleIntent(AppRootIntent.SetShowTabScanner(true))
                                } else {
                                    viewModel.handleIntent(AppRootIntent.SetShowPaywall(true))
                                }
                            },
                            onDeleteScanned = { id -> viewModel.handleIntent(AppRootIntent.DeleteScannedLesson(id)) },
                            onPlayLesson = { id ->
                                viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.PlayAlong(id)))
                            },
                            onPracticeLesson = { lesson ->
                                val sub = CourseProgression.allSubLessons(container.curriculum).firstOrNull {
                                    it.primaryItemIDs.contains(lesson.id)
                                }
                                if (sub != null) {
                                    viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.SubLessonRunner(sub.id)))
                                } else {
                                    viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.PlayAlong(lesson.id)))
                                }
                            }
                        )
                        SakuraTopTab.TUNER -> TunerScreen(
                            audioEngine = container.audioEngine,
                            soundEngine = container.soundEngine,
                            instrument = uiState.instrument,
                            referenceA4Hz = uiState.referenceA4Hz,
                            isModalOpen = uiState.shouldShowSettings ||
                                uiState.shouldShowPaywall ||
                                uiState.shouldShowStreakOverlay ||
                                uiState.shouldShowTabScanner,
                            forceDemoAutoPlay = forceDemoAutoPlay,
                            onOpenSettings = {
                                viewModel.handleIntent(AppRootIntent.SetShowSettings(true))
                            },
                            onInstrumentChange = { inst ->
                                viewModel.handleIntent(AppRootIntent.SetInstrument(inst))
                            }
                        )
                        SakuraTopTab.STUDIO -> StudioHubScreen(
                            curriculum = container.curriculum,
                            completedIds = uiState.completedItemIds,
                            streakState = uiState.streakState,
                            skillTracker = uiState.skillTracker,
                            itemStats = uiState.warmupItemStats,
                            bestChordCpm = uiState.bestChordCpm,
                            bestEarPercent = uiState.bestEarPercent,
                            onOpenTool = { dest ->
                                val route = when (dest) {
                                    StudioToolDestination.CHORD_TRAINER -> SakuraRoute.ChordTrainer
                                    StudioToolDestination.METRONOME -> SakuraRoute.Metronome
                                    StudioToolDestination.RHYTHM -> SakuraRoute.RhythmPractice
                                    StudioToolDestination.SCALE_JAM -> SakuraRoute.ScaleJam
                                    StudioToolDestination.EAR_TRAINER -> SakuraRoute.EarTrainer
                                }
                                viewModel.handleIntent(AppRootIntent.NavigateTo(route))
                            },
                            onOpenChordLibrary3D = {
                                viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.ChordLibrary3D))
                            },
                            onOpenWarmup = {
                                viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.Warmup))
                            },
                            onOpenWeakSpotLesson = { itemId ->
                                val sub = CourseProgression.allSubLessons(container.curriculum).firstOrNull {
                                    it.primaryItemIDs.contains(itemId)
                                }
                                when {
                                    container.curriculum.lesson(itemId) != null -> {
                                        viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.PlayAlong(itemId)))
                                    }
                                    sub != null -> {
                                        viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.SubLessonRunner(sub.id)))
                                    }
                                    else -> {
                                        viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.Warmup))
                                    }
                                }
                            }
                        )
                    }
                }
                if (portrait) PhoneTabs(uiState.selectedTab) { viewModel.handleIntent(AppRootIntent.SelectTab(it)) }
            }
        } else {
            FullScreenRouteHost(
                route = topRoute,
                uiState = uiState,
                viewModel = viewModel,
                voiceTutor = voiceTutor,
                forceDemoAutoPlay = forceDemoAutoPlay
            )
        }

        // Daily Streak Flame Overlay
        if (uiState.shouldShowStreakOverlay) {
            DailyStreakOverlayComposable(
                streakDays = uiState.streakDays,
                longestStreak = uiState.longestStreak,
                isActiveToday = uiState.isActiveToday,
                weeklyHistory = remember(uiState.streakState, WarmupEngine.dayNumber()) {
                    viewModel.buildSevenDayHistory()
                },
                isCompactHeight = isCompactHeight,
                onPracticeNow = {
                    viewModel.handleIntent(AppRootIntent.SetShowStreakOverlay(false))
                    viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.Warmup))
                },
                onDismiss = {
                    viewModel.handleIntent(AppRootIntent.SetShowStreakOverlay(false))
                }
            )
        }
    }

    // Subscription Paywall Dialog
    if (uiState.shouldShowPaywall) {
        SubscriptionPaywallDialog(
            heartsState = uiState.heartsState,
            billingManager = container.billingManager,
            remainingTabScansToday = tabScanQuotaStore.remaining(isPro = uiState.heartsState.isSubscriber),
            onActivatePro = { planKey ->
                viewModel.handleIntent(AppRootIntent.ActivateProSubscription(planKey))
            },
            onDebugRefillHearts = {
                viewModel.handleIntent(AppRootIntent.RefillHeartsForTesting)
            },
            onDebugResetFree = {
                container.billingManager.clearDebugOverride()
                viewModel.handleIntent(AppRootIntent.DeactivateProForTesting)
            },
            onDismiss = {
                viewModel.handleIntent(AppRootIntent.SetShowPaywall(false))
            }
        )
    }

    // Settings & AI Training Data Exporter Dialog
    if (uiState.shouldShowSettings) {
        SettingsDialog(
            container = container,
            curriculum = container.curriculum,
            uiMode = uiState.uiMode,
            onUiModeChange = { viewModel.handleIntent(AppRootIntent.SetUiMode(it)) },
            instrument = uiState.instrument,
            onInstrumentChange = { viewModel.handleIntent(AppRootIntent.SetInstrument(it)) },
            referenceA4Hz = uiState.referenceA4Hz,
            onReferenceA4Change = { viewModel.handleIntent(AppRootIntent.SetReferenceA4(it)) },
            isVoiceTutorEnabled = uiState.isVoiceEnabled,
            onVoiceTutorEnabledChange = { viewModel.handleIntent(AppRootIntent.SetVoiceEnabled(it)) },
            voiceTutorSpeechRate = uiState.voiceRate,
            onVoiceTutorSpeechRateChange = { viewModel.handleIntent(AppRootIntent.SetVoiceRate(it)) },
            onTestVoiceTutor = { line ->
                voiceTutor.say(
                    text = line,
                    isMicListening = container.audioEngine.isListening.value,
                    interrupt = true
                )
            },
            shouldAutoPromptWarmup = uiState.canSkipWarmup,
            onAutoPromptWarmupChange = { viewModel.handleIntent(AppRootIntent.SetAllowSkipWarmup(it)) },
            soundEngine = container.soundEngine,
            heartsState = uiState.heartsState,
            onOpenPaywall = {
                voiceTutor.stop()
                viewModel.handleIntent(AppRootIntent.SetShowSettings(false))
                viewModel.handleIntent(AppRootIntent.SetShowPaywall(true))
            },
            onStopVoiceTutor = { voiceTutor.stop() },
            onDismiss = {
                voiceTutor.stop()
                viewModel.handleIntent(AppRootIntent.SetShowSettings(false))
            }
        )
    }

    // Offline Photo / PDF Tab OMR Scanner Dialog
    if (uiState.shouldShowTabScanner) {
        TabScannerDialog(
            tabOmrScanner = container.tabOmrScanner,
            isSubscriber = uiState.heartsState.isSubscriber,
            tabScanQuotaStore = tabScanQuotaStore,
            onOpenPaywall = {
                viewModel.handleIntent(AppRootIntent.SetShowTabScanner(false))
                viewModel.handleIntent(AppRootIntent.SetShowPaywall(true))
            },
            onLessonScanned = { lesson ->
                viewModel.handleIntent(AppRootIntent.AddScannedLesson(lesson))
                viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.PlayAlong(lesson.id)))
            },
            onDismiss = {
                viewModel.handleIntent(AppRootIntent.SetShowTabScanner(false))
            }
        )
    }
}

@Composable
private fun PhoneHeader(state: AppRootUiState, send: (AppRootIntent) -> Unit) {
    Row(Modifier.fillMaxWidth().padding(start = 18.dp, end = 8.dp, top = 4.dp, bottom = 4.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Text(state.selectedTab.title, color = GuitarTheme.ink, fontSize = 24.sp,
            fontWeight = FontWeight.Bold, maxLines = 1, modifier = Modifier.weight(1f))
        Row(Modifier.height(48.dp).clip(CircleShape).clickable {
            send(AppRootIntent.SetShowStreakOverlay(true))
        }.padding(horizontal = 11.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            SakuraIcon(SakuraIconName.Flame, size = 17.dp, tint = GuitarTheme.gold,
                contentDescription = localized("Chuỗi ngày", "Streak"))
            Text("${state.streakDays}", fontWeight = FontWeight.Bold, color = GuitarTheme.ink)
        }
        Row(Modifier.height(48.dp).clip(CircleShape).clickable {
            send(AppRootIntent.SetShowPaywall(true))
        }.padding(horizontal = 10.dp), verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            SakuraIcon(SakuraIconName.HeartFilled, size = 17.dp, tint = GuitarTheme.pink,
                contentDescription = localized("Lượt tập", "Hearts"))
            Text(if (state.heartsState.isSubscriber) "∞" else "${state.heartsState.hearts}",
                fontWeight = FontWeight.Bold, color = GuitarTheme.ink)
        }
        Box(Modifier.size(48.dp).clip(CircleShape).clickable {
            send(AppRootIntent.SetShowSettings(true))
        }, contentAlignment = Alignment.Center) {
            SakuraIcon(SakuraIconName.Settings, size = 21.dp, tint = GuitarTheme.ink,
                contentDescription = localized("Cài đặt", "Settings"))
        }
    }
}

@Composable
private fun PhoneTabs(current: SakuraTopTab, select: (SakuraTopTab) -> Unit) {
    Column(Modifier.background(GuitarTheme.surface)) {
        Spacer(Modifier.fillMaxWidth().height(1.dp).background(GuitarTheme.border))
        Row(Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 4.dp)) {
            SakuraTopTab.entries.forEach { tab ->
                val active = current == tab
                val tint = if (active) GuitarTheme.primaryDeep else GuitarTheme.inkSecondary
                Column(Modifier.weight(1f).clip(RoundedCornerShape(14.dp))
                    .selectable(selected = active, role = Role.Tab) { select(tab) }.padding(vertical = 7.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    SakuraIcon(tab.sakuraIcon, size = 21.dp, tint = tint)
                    Text(tab.title, fontWeight = if (active) FontWeight.Bold else FontWeight.Medium,
                        color = tint, fontSize = 12.sp, maxLines = 1)
                }
            }
        }
    }
}

@Composable
private fun SakuraTopNavigationBar(
    uiState: AppRootUiState,
    container: SakuraGuitarContainer,
    isCompactHeight: Boolean,
    onIntent: (AppRootIntent) -> Unit
) {
    val totalStars = remember(uiState.starStore, container.curriculum) {
        uiState.starStore.totalStars(container.curriculum)
    }
    val pillHeight = 44.dp
    val hearts = uiState.heartsState

    val pillShape = RoundedCornerShape(50)

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(
                horizontal = if (isCompactHeight) 12.dp else 20.dp,
                vertical = if (isCompactHeight) 4.dp else 8.dp
            ),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        // Left: Clean US Hairline Streak + Stars capsule, and Hearts / Pro capsule
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(if (isCompactHeight) 6.dp else 8.dp)
        ) {
            val isFlameLit = uiState.isActiveToday || uiState.streakDays > 0
            Row(
                modifier = Modifier
                    .defaultMinSize(minHeight = pillHeight)
                    .shadow(
                        elevation = 1.dp,
                        shape = pillShape,
                        ambientColor = Color(0x100F172A),
                        spotColor = Color(0x160F172A)
                    )
                    .background(GuitarTheme.surface, pillShape)
                    .border(1.dp, GuitarTheme.border, pillShape)
                    .clip(pillShape)
                    .clickable { onIntent(AppRootIntent.SetShowStreakOverlay(true)) }
                    .padding(horizontal = if (isCompactHeight) 10.dp else 13.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                SakuraIcon(
                    name = SakuraIconName.Flame,
                    size = if (isCompactHeight) 15.dp else 17.dp,
                    tint = if (isFlameLit) GuitarTheme.gold else GuitarTheme.inkSecondary
                )
                Text(
                    text = "${uiState.streakDays}",
                    style = MaterialTheme.typography.labelMedium,
                    color = if (isFlameLit) GuitarTheme.amberDeep else GuitarTheme.inkSecondary
                )
                Box(
                    modifier = Modifier
                        .width(1.dp)
                        .height(13.dp)
                        .background(GuitarTheme.border)
                )
                SakuraIcon(
                    name = SakuraIconName.StarFilled,
                    size = if (isCompactHeight) 13.dp else 15.dp,
                    tint = GuitarTheme.gold
                )
                Text(
                    text = "${totalStars.earned}",
                    style = MaterialTheme.typography.labelMedium,
                    color = GuitarTheme.ink
                )
            }

            Row(
                modifier = Modifier
                    .defaultMinSize(minHeight = pillHeight)
                    .shadow(
                        elevation = 1.dp,
                        shape = pillShape,
                        ambientColor = Color(0x100F172A),
                        spotColor = Color(0x160F172A)
                    )
                    .background(
                        color = if (hearts.isSubscriber) GuitarTheme.mintSoft else GuitarTheme.surface,
                        shape = pillShape
                    )
                    .border(
                        width = 1.dp,
                        color = if (!hearts.isSubscriber && hearts.hearts == 0) GuitarTheme.pink else GuitarTheme.border,
                        shape = pillShape
                    )
                    .clip(pillShape)
                    .clickable {
                        container.audioEngine.stop()
                        onIntent(AppRootIntent.SetShowPaywall(true))
                    }
                    .padding(horizontal = if (isCompactHeight) 10.dp else 13.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                SakuraIcon(
                    name = when {
                        hearts.isSubscriber -> SakuraIconName.Crown
                        hearts.hearts > 0 -> SakuraIconName.HeartFilled
                        else -> SakuraIconName.Heart
                    },
                    size = if (isCompactHeight) 14.dp else 16.dp,
                    tint = if (hearts.isSubscriber) GuitarTheme.gold else GuitarTheme.pink
                )
                Text(
                    text = if (hearts.isSubscriber) "∞" else "${hearts.hearts}/${HeartsState.MAX_FREE_HEARTS}",
                    style = MaterialTheme.typography.labelMedium,
                    color = when {
                        hearts.isSubscriber -> GuitarTheme.mint
                        hearts.hearts == 0 -> GuitarTheme.pink
                        else -> GuitarTheme.ink
                    }
                )
            }
        }

        // Center: Clean US 4-tab capsule selector (Học, Bài hát, Lên dây, Công cụ)
        Row(
            modifier = Modifier
                .background(GuitarTheme.surfaceMuted, pillShape)
                .border(1.dp, GuitarTheme.border, pillShape)
                .padding(3.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(if (isCompactHeight) 3.dp else 4.dp)
        ) {
            SakuraTopTab.entries.forEach { tab ->
                val isSelected = uiState.selectedTab == tab
                val tabFg = if (isSelected) Color.White else GuitarTheme.slateInactiveFg
                Box(
                    modifier = Modifier
                        .defaultMinSize(minHeight = 38.dp)
                        .height(if (isCompactHeight) 38.dp else 40.dp)
                        .then(
                            if (isSelected) {
                                Modifier
                                    .shadow(
                                        elevation = 1.5.dp,
                                        shape = pillShape,
                                        ambientColor = Color(0x180F172A),
                                        spotColor = Color(0x220F172A)
                                    )
                                    .background(GuitarTheme.primary, pillShape)
                            } else {
                                Modifier
                            }
                        )
                        .clip(pillShape)
                        .clickable { onIntent(AppRootIntent.SelectTab(tab)) }
                        .padding(horizontal = if (isCompactHeight) 12.dp else 16.dp),
                    contentAlignment = Alignment.Center
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        SakuraIcon(
                            name = tab.sakuraIcon,
                            size = if (isCompactHeight) 15.dp else 17.dp,
                            tint = tabFg
                        )
                        Text(
                            text = tab.title,
                            style = if (isCompactHeight) {
                                MaterialTheme.typography.labelMedium
                            } else {
                                MaterialTheme.typography.labelLarge
                            },
                            color = tabFg,
                            maxLines = 1
                        )
                    }
                }
            }
        }

        // Right: Settings hairline pill
        GuitarPillButton(
            text = localized("Cài đặt", "Settings"),
            sakuraIcon = SakuraIconName.Settings,
            minHeight = pillHeight,
            contentPadding = PaddingValues(
                horizontal = if (isCompactHeight) 11.dp else 14.dp,
                vertical = 6.dp
            ),
            onClick = {
                container.audioEngine.stop()
                onIntent(AppRootIntent.SetShowSettings(true))
            }
        )
    }
}

@Composable
private fun FullScreenRouteHost(
    route: SakuraRoute,
    uiState: AppRootUiState,
    viewModel: AppRootViewModel,
    voiceTutor: VietnameseVoiceTutor,
    forceDemoAutoPlay: Boolean = false
) {
    val container = viewModel.container
    when (route) {
        is SakuraRoute.UnitDetail -> {
            val unit = container.curriculum.units.firstOrNull { it.id == route.unitId }
            if (unit != null) {
                UnitDetailScreen(
                    unit = unit,
                    curriculum = container.curriculum,
                    starStore = uiState.starStore,
                    heartsState = uiState.heartsState,
                    uiMode = uiState.uiMode,
                    onToggleUiMode = { viewModel.handleIntent(AppRootIntent.ToggleUiMode) },
                    onOpenPaywall = { viewModel.handleIntent(AppRootIntent.SetShowPaywall(true)) },
                    onOpenSubLesson = { subId ->
                        if (uiState.heartsState.canStartLesson()) {
                            viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.SubLessonRunner(subId)))
                        } else {
                            viewModel.handleIntent(AppRootIntent.SetShowPaywall(true))
                        }
                    },
                    onBack = { viewModel.handleIntent(AppRootIntent.NavigateBack) }
                )
            } else {
                LaunchedEffect(route) { viewModel.handleIntent(AppRootIntent.NavigateBack) }
            }
        }
        is SakuraRoute.SubLessonRunner -> {
            val subLesson = remember(route.subLessonId, container.curriculum) {
                CourseProgression.subLesson(route.subLessonId, container.curriculum)
            }
            if (subLesson != null) {
                SubLessonRunnerScreen(
                    subLesson = subLesson,
                    curriculum = container.curriculum,
                    soundEngine = container.soundEngine,
                    audioEngine = container.audioEngine,
                    instrument = uiState.instrument,
                    referenceA4Hz = uiState.referenceA4Hz,
                    capoFret = uiState.capoFret,
                    onCapoChange = { viewModel.handleIntent(AppRootIntent.SetCapoFret(it)) },
                    heartsState = uiState.heartsState,
                    starStore = uiState.starStore,
                    uiMode = uiState.uiMode,
                    onToggleUiMode = { viewModel.handleIntent(AppRootIntent.ToggleUiMode) },
                    voiceTutor = voiceTutor,
                    onConsumeHeart = { viewModel.handleIntent(AppRootIntent.ConsumeHeartOnMistake) },
                    onOpenPaywall = { viewModel.handleIntent(AppRootIntent.SetShowPaywall(true)) },
                    onObserveSkills = { skills, correct, total, guess ->
                        viewModel.handleIntent(
                            AppRootIntent.ObserveSkills(
                                skills = skills,
                                correct = correct,
                                total = total,
                                guess = guess
                            )
                        )
                    },
                    onRecordCompletion = { accuracy, itemIds ->
                        viewModel.handleIntent(
                            AppRootIntent.RecordSubLessonCompletion(
                                subLessonId = subLesson.id,
                                accuracy = accuracy,
                                completedItemIds = itemIds
                            )
                        )
                    },
                    onOpenNextSubLesson = {
                        val allSubs = CourseProgression.allSubLessons(container.curriculum)
                        val idx = allSubs.indexOfFirst { it.id == subLesson.id }
                        if (idx >= 0 && idx + 1 < allSubs.size) {
                            viewModel.handleIntent(
                                AppRootIntent.ReplaceTopRoute(SakuraRoute.SubLessonRunner(allSubs[idx + 1].id))
                            )
                        } else {
                            viewModel.handleIntent(AppRootIntent.NavigateBack)
                        }
                    },
                    onClose = {
                        voiceTutor.stop()
                        viewModel.handleIntent(AppRootIntent.NavigateBack)
                    }
                )
            } else {
                LaunchedEffect(route) { viewModel.handleIntent(AppRootIntent.NavigateBack) }
            }
        }
        is SakuraRoute.PlayAlong -> {
            val lesson = remember(route.lessonId, uiState.scannedLessons) {
                viewModel.resolveLesson(route.lessonId)
            }
            if (lesson != null) {
                PlayAlongScreen(
                    lesson = lesson,
                    chords = container.curriculum.chords,
                    soundEngine = container.soundEngine,
                    audioEngine = container.audioEngine,
                    instrument = uiState.instrument,
                    referenceA4Hz = uiState.referenceA4Hz,
                    uiMode = uiState.uiMode,
                    capoFret = uiState.capoFret,
                    onCapoChange = { viewModel.handleIntent(AppRootIntent.SetCapoFret(it)) },
                    onToggleUiMode = { viewModel.handleIntent(AppRootIntent.ToggleUiMode) },
                    voiceTutor = voiceTutor,
                    onFinishResult = { result ->
                        viewModel.handleIntent(
                            AppRootIntent.RecordPlayAlongResult(
                                lessonId = lesson.id,
                                accuracy = result.accuracy
                            )
                        )
                    },
                    onClose = {
                        voiceTutor.stop()
                        viewModel.handleIntent(AppRootIntent.NavigateBack)
                    },
                    forceDemoAutoPlay = forceDemoAutoPlay
                )
            } else {
                LaunchedEffect(route) { viewModel.handleIntent(AppRootIntent.NavigateBack) }
            }
        }
        SakuraRoute.ChordLibrary3D -> ChordLibrary3DScreen(
            capoFret = uiState.capoFret,
            onCapoChange = { viewModel.handleIntent(AppRootIntent.SetCapoFret(it)) },
            tuning = androidx.lifecycle.viewmodel.compose.viewModel<TunerViewModel>().uiState.collectAsState().value.selectedTuning,
            curriculum = container.curriculum,
            instrument = uiState.instrument,
            soundEngine = container.soundEngine,
            audioEngine = container.audioEngine,
            onBack = { viewModel.handleIntent(AppRootIntent.NavigateBack) },
            forceDemoAutoPlay = forceDemoAutoPlay
        )
        SakuraRoute.ChordTrainer -> ChordTrainerScreen(
            capoFret = uiState.capoFret,
            onCapoChange = { viewModel.handleIntent(AppRootIntent.SetCapoFret(it)) },
            tuning = androidx.lifecycle.viewmodel.compose.viewModel<TunerViewModel>().uiState.collectAsState().value.selectedTuning,
            curriculum = container.curriculum,
            instrument = uiState.instrument,
            bestChordCpm = uiState.bestChordCpm,
            onRecordBestCpm = { viewModel.handleIntent(AppRootIntent.UpdateBestChordCpm(it)) },
            soundEngine = container.soundEngine,
            audioEngine = container.audioEngine,
            onBack = { viewModel.handleIntent(AppRootIntent.NavigateBack) }
        )
        SakuraRoute.Metronome -> MetronomeScreen(
            soundEngine = container.soundEngine,
            onBack = { viewModel.handleIntent(AppRootIntent.NavigateBack) }
        )
        SakuraRoute.RhythmPractice -> com.locnguyen.sakuraguitar.feature.studio.RhythmPracticeScreen(
            sound = container.soundEngine,
            tuning = androidx.lifecycle.viewmodel.compose.viewModel<TunerViewModel>().uiState.collectAsState().value.selectedTuning,
            capo = uiState.capoFret,
            instrument = uiState.instrument,
            onBack = { viewModel.handleIntent(AppRootIntent.NavigateBack) },
            forceDemoAutoPlay = forceDemoAutoPlay
        )
        SakuraRoute.ScaleJam -> ScaleJamScreen(
            curriculum = container.curriculum,
            instrument = uiState.instrument,
            soundEngine = container.soundEngine,
            onBack = { viewModel.handleIntent(AppRootIntent.NavigateBack) }
        )
        SakuraRoute.EarTrainer -> EarTrainerScreen(
            curriculum = container.curriculum,
            instrument = uiState.instrument,
            bestEarPercent = uiState.bestEarPercent,
            onRecordBestEarPercent = { percent, skillKey, correct, total ->
                viewModel.handleIntent(
                    AppRootIntent.UpdateBestEarPercent(
                        percent = percent,
                        skillKey = skillKey,
                        correct = correct,
                        total = total
                    )
                )
            },
            onSpeakTutor = { line ->
                voiceTutor.say(
                    text = line,
                    isMicListening = container.audioEngine.isListening.value
                )
            },
            soundEngine = container.soundEngine,
            onBack = { viewModel.handleIntent(AppRootIntent.NavigateBack) }
        )
        SakuraRoute.Warmup -> WarmupScreen(
            curriculum = container.curriculum,
            completedIds = uiState.completedItemIds,
            skillTracker = uiState.skillTracker,
            itemStats = uiState.warmupItemStats,
            userBias = uiState.warmupUserBias,
            streakState = uiState.streakState,
            reviewModel = container.reviewModel,
            instrument = uiState.instrument,
            soundEngine = container.soundEngine,
            onSpeakTutor = { line ->
                voiceTutor.say(
                    text = line,
                    isMicListening = container.audioEngine.isListening.value
                )
            },
            onLogReviewEvent = { entry ->
                container.appendReviewEvent(
                    item = entry.itemId,
                    skill = entry.skill,
                    kind = entry.kind,
                    correct = entry.correct,
                    responseMs = entry.responseTimeMs
                )
            },
            onSessionFinished = { payload ->
                viewModel.handleIntent(AppRootIntent.ApplyWarmupCompletion(payload))
            },
            onBack = {
                voiceTutor.stop()
                viewModel.handleIntent(AppRootIntent.NavigateBack)
            }
        )
        SakuraRoute.Program -> ProgramScreen(
            curriculum = container.curriculum,
            programPlan = uiState.programPlan,
            skillTracker = uiState.skillTracker,
            completedIds = uiState.completedItemIds,
            streakState = uiState.streakState,
            bestChordCpm = uiState.bestChordCpm,
            bestEarPercent = uiState.bestEarPercent,
            onSavePlan = { plan ->
                viewModel.handleIntent(AppRootIntent.SaveProgramPlan(plan))
            },
            onOpenCurriculumItem = { itemId ->
                val sub = CourseProgression.allSubLessons(container.curriculum).firstOrNull {
                    it.primaryItemIDs.contains(itemId)
                }
                if (sub != null) {
                    viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.SubLessonRunner(sub.id)))
                } else if (container.curriculum.lesson(itemId) != null) {
                    viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.PlayAlong(itemId)))
                }
            },
            onOpenPlacementTest = {
                viewModel.handleIntent(AppRootIntent.NavigateTo(SakuraRoute.Placement))
            },
            onBack = { viewModel.handleIntent(AppRootIntent.NavigateBack) }
        )
        SakuraRoute.Placement -> PlacementScreen(
            curriculum = container.curriculum,
            placementModel = container.placementModel,
            existingPlan = uiState.programPlan,
            instrument = uiState.instrument,
            referenceA4Hz = uiState.referenceA4Hz,
            soundEngine = container.soundEngine,
            audioEngine = container.audioEngine,
            onApplyPlacement = { result ->
                viewModel.handleIntent(AppRootIntent.ApplyPlacementCompletion(result))
                viewModel.handleIntent(AppRootIntent.ReplaceTopRoute(SakuraRoute.Program))
            },
            onBack = { viewModel.handleIntent(AppRootIntent.NavigateBack) }
        )
    }
}

@Composable
private fun DailyStreakOverlayComposable(
    streakDays: Int,
    longestStreak: Int,
    isActiveToday: Boolean,
    weeklyHistory: List<DailyActivityPoint>,
    isCompactHeight: Boolean,
    onPracticeNow: () -> Unit,
    onDismiss: () -> Unit
) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.36f))
            .clickable(onClick = onDismiss),
        contentAlignment = Alignment.Center
    ) {
        GuitarCard(
            modifier = Modifier
                .widthIn(max = if (isCompactHeight) 660.dp else 740.dp)
                .padding(horizontal = 20.dp)
                .clickable(enabled = false, onClick = {}),
            padding = if (isCompactHeight) 18.dp else 26.dp,
            radius = 26.dp
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(if (isCompactHeight) 18.dp else 28.dp)
            ) {
                Column(
                    modifier = Modifier.weight(1f),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 6.dp else 10.dp)
                ) {
                    StreakFlameComposable(
                        size = if (isCompactHeight) 86.dp else 120.dp,
                        isLit = isActiveToday
                    )
                    if (streakDays >= 3 && isActiveToday) {
                        Row(
                            modifier = Modifier
                                .background(
                                    brush = Brush.horizontalGradient(
                                        colors = listOf(GuitarTheme.tangerine, GuitarTheme.primary)
                                    ),
                                    shape = RoundedCornerShape(50)
                                )
                                .padding(horizontal = 12.dp, vertical = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            SakuraIcon(
                                name = SakuraIconName.Sparkles,
                                tint = Color.White,
                                size = 14.dp
                            )
                            Text(
                                text = localized("Cột mốc $streakDays ngày", "$streakDays-day milestone"),
                                style = MaterialTheme.typography.labelMedium,
                                color = Color.White
                            )
                        }
                    }
                    Text(
                        text = "$streakDays",
                        fontSize = if (isCompactHeight) 40.sp else 52.sp,
                        fontWeight = FontWeight.ExtraBold,
                        color = if (isActiveToday) GuitarTheme.tangerine else GuitarTheme.muted
                    )
                    Text(
                        text = if (isActiveToday) localized("Giữ lửa thành công!", "Streak saved!") else localized("Ôn bài để giữ lửa", "Review to keep your streak"),
                        style = MaterialTheme.typography.titleMedium,
                        color = GuitarTheme.ink,
                        textAlign = TextAlign.Center
                    )
                }

                Column(
                    modifier = Modifier.weight(1.2f),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 10.dp else 14.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        weeklyHistory.forEach { day ->
                            Column(
                                modifier = Modifier
                                    .weight(1f)
                                    .background(
                                        color = if (day.isToday) GuitarTheme.mintSoft else GuitarTheme.raised.copy(alpha = 0.65f),
                                        shape = RoundedCornerShape(12.dp)
                                    )
                                    .border(
                                        width = if (day.isToday) 1.5.dp else 1.dp,
                                        color = if (day.isToday) {
                                            if (day.isActive) GuitarTheme.tangerine else GuitarTheme.primary
                                        } else {
                                            GuitarTheme.border
                                        },
                                        shape = RoundedCornerShape(12.dp)
                                    )
                                    .padding(vertical = 7.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(4.dp)
                            ) {
                                StreakFlameComposable(size = 22.dp, isLit = day.isActive)
                                Text(
                                    text = day.dayLabel,
                                    style = MaterialTheme.typography.labelSmall,
                                    color = if (day.isToday) GuitarTheme.ink else GuitarTheme.muted
                                )
                            }
                        }
                    }

                    if (longestStreak > 0) {
                        Text(
                            text = localized("Kỷ lục: $longestStreak ngày", "Best streak · $longestStreak days"),
                            style = MaterialTheme.typography.labelMedium,
                            color = GuitarTheme.muted
                        )
                    }

                    if (isActiveToday) {
                        GuitarTactileButton(
                            text = localized("Bắt đầu tập!", "Start practicing"),
                            onClick = onDismiss,
                            modifier = Modifier.fillMaxWidth(),
                            minHeight = if (isCompactHeight) 44.dp else 52.dp
                        )
                    } else {
                        Column(
                            modifier = Modifier.fillMaxWidth(),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            GuitarTactileButton(
                                text = localized("Ôn ngay", "Review now"),
                                onClick = onPracticeNow,
                                modifier = Modifier.fillMaxWidth(),
                                minHeight = if (isCompactHeight) 44.dp else 52.dp
                            )
                            GuitarTactileButton(
                                text = localized("Để sau", "Later"),
                                isPrimary = false,
                                onClick = onDismiss,
                                modifier = Modifier.fillMaxWidth(),
                                minHeight = if (isCompactHeight) 40.dp else 46.dp
                            )
                        }
                    }
                }
            }
        }
    }
}
