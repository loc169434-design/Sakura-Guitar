package com.locnguyen.sakuraguitar.feature.tuner

import com.locnguyen.sakuraguitar.ui.localized
import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.graphics.Paint as AndroidPaint
import android.graphics.Typeface
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.core.app.ActivityCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.ViewModel
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.viewmodel.compose.viewModel
import com.locnguyen.sakuraguitar.core.audio.GuitarAudioEngine
import com.locnguyen.sakuraguitar.core.audio.GuitarTuning
import com.locnguyen.sakuraguitar.core.audio.PitchReading
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.Pitch
import com.locnguyen.sakuraguitar.ui.GuitarCard
import com.locnguyen.sakuraguitar.ui.GuitarPillButton
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import com.locnguyen.sakuraguitar.ui.SakuraIcon
import com.locnguyen.sakuraguitar.ui.SakuraIconName
import com.locnguyen.sakuraguitar.ui.SimpleSegmentedToggle
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

private const val MAX_METER_CENTS = 50.0
private const val MAX_TRACKED_DEVIATION_CENTS = 600.0
private const val IN_TUNE_THRESHOLD_CENTS = 5.0
private const val IN_TUNE_LOCK_FRAMES = 5
private const val MAX_TRACE_SAMPLES = 72
private const val MIN_VALID_CONFIDENCE = 0.55
private const val SMOOTHING_ALPHA = 0.28

private val HEADSTOCK_ACOUSTIC_TOP = Color(0xFF5C3320)
private val HEADSTOCK_ACOUSTIC_MID = Color(0xFF422315)
private val HEADSTOCK_ACOUSTIC_DEEP = Color(0xFF28140B)
private val HEADSTOCK_CLASSICAL_TOP = Color(0xFF7D4B2B)
private val HEADSTOCK_CLASSICAL_MID = Color(0xFF5E361D)
private val HEADSTOCK_CLASSICAL_DEEP = Color(0xFF3C2010)
private val HEADSTOCK_OUTER_RIM = Color(0xFF1C0E08)
private val HEADSTOCK_PURFLING_MAPLE = Color(0xFFE5CB9F)
private val HEADSTOCK_SLOT_RECESS = Color(0xFF190E09)
private val HEADSTOCK_SLOT_INNER = Color(0xFF2B1911)
private val FRETBOARD_EBONY_TOP = Color(0xFF2D1B13)
private val FRETBOARD_EBONY_DEEP = Color(0xFF190F0A)
private val NICKEL_FRET_HIGHLIGHT = Color(0xFFF1F5F9)
private val NICKEL_FRET_BASE = Color(0xFF94A3B8)
private val BONE_NUT_TOP = Color(0xFFFAF6EC)
private val BONE_NUT_MID = Color(0xFFEBE1CC)
private val BONE_NUT_SHADE = Color(0xFFCBBAA0)
private val CHROME_SPECULAR = Color(0xFFF8FAFC)
private val CHROME_MID = Color(0xFFCBD5E1)
private val CHROME_SHADOW = Color(0xFF64748B)
private val CHROME_OUTLINE = Color(0xFF475569)
private val BRASS_HIGHLIGHT = Color(0xFFFDE68A)
private val BRASS_GOLD = Color(0xFFD99B26)
private val BRASS_DEEP = Color(0xFF9A6412)
private val PEARLOID_LIGHT = Color(0xFFFDFBF7)
private val PEARLOID_CREAM = Color(0xFFEFE5D4)
private val PEARLOID_SHADE = Color(0xFFD1C0A3)
private val PEARLOID_BORDER = Color(0xFF8C7A5B)
private val WOUND_STRING_BRONZE = Color(0xFFD8A158)
private val WOUND_STRING_SILVER = Color(0xFFCBD5E1)
private val PLAIN_STRING_STEEL = Color(0xFFE2E8F0)
private val NYLON_STRING_PEARL = Color(0xFFF3ECE0)
private val INLAY_SAKURA_PETAL = Color(0xFFFCE7F3)
private val INLAY_SAKURA_ACCENT = Color(0xFFF9A8D4)

sealed interface TunerIntent {
    data class SyncExternalConfig(
        val instrument: GuitarInstrument,
        val referenceA4Hz: Int
    ) : TunerIntent

    data class SelectTuning(val tuning: GuitarTuning) : TunerIntent
    data class SetAutoDetect(val isAuto: Boolean) : TunerIntent
    data class SelectString(val stringNumber: Int) : TunerIntent
    data class ToggleBeginnerGuide(val shouldShow: Boolean) : TunerIntent
    data class SetShowPermissionRationale(val shouldShow: Boolean) : TunerIntent
    data object ResetTunedMarks : TunerIntent
    data class OnPitchReading(val reading: PitchReading?) : TunerIntent
}

data class TunerUiState(
    val instrument: GuitarInstrument = GuitarInstrument.ACOUSTIC,
    val referenceA4Hz: Int = 440,
    val selectedTuning: GuitarTuning = GuitarTuning.STANDARD,
    val isAutoDetect: Boolean = true,
    val selectedString: Int = 6,
    val activeString: Int = 6,
    val currentFrequencyHz: Double = 0.0,
    val smoothedCents: Double = 0.0,
    val rawDeviationCents: Double = 0.0,
    val isSignalPresent: Boolean = false,
    val isInTune: Boolean = false,
    val inTuneHoldFrames: Int = 0,
    val tunedStrings: Set<Int> = emptySet(),
    val shouldShowBeginnerGuide: Boolean = false,
    val shouldShowPermissionRationale: Boolean = false,
    val pitchTraceCents: List<Float> = emptyList()
)

class TunerViewModel : ViewModel() {
    private val _uiState = MutableStateFlow(TunerUiState())
    val uiState: StateFlow<TunerUiState> = _uiState.asStateFlow()

    fun handleIntent(intent: TunerIntent) {
        when (intent) {
            is TunerIntent.SyncExternalConfig -> {
                _uiState.update { current ->
                    val validTunings = GuitarTuning.forInstrument(intent.instrument)
                    val resolvedTuning = if (validTunings.contains(current.selectedTuning)) {
                        current.selectedTuning
                    } else {
                        GuitarTuning.STANDARD
                    }
                    if (current.instrument == intent.instrument && current.referenceA4Hz == intent.referenceA4Hz) return@update current
                    current.copy(
                        tunedStrings = emptySet(), inTuneHoldFrames = 0, isSignalPresent = false,
                        isInTune = false, pitchTraceCents = emptyList(),
                        instrument = intent.instrument,
                        referenceA4Hz = intent.referenceA4Hz,
                        selectedTuning = resolvedTuning
                    )
                }
            }

            is TunerIntent.SelectTuning -> {
                _uiState.update {
                    it.copy(
                        selectedTuning = intent.tuning,
                        isSignalPresent = false, pitchTraceCents = emptyList(),
                        tunedStrings = emptySet(),
                        inTuneHoldFrames = 0,
                        isInTune = false
                    )
                }
            }

            is TunerIntent.SetAutoDetect -> {
                _uiState.update { it.copy(isAutoDetect = intent.isAuto) }
            }

            is TunerIntent.SelectString -> {
                val clamped = intent.stringNumber.coerceIn(1, 6)
                _uiState.update {
                    it.copy(
                        selectedString = clamped,
                        activeString = clamped,
                        inTuneHoldFrames = 0,
                        isInTune = false
                    )
                }
            }

            is TunerIntent.ToggleBeginnerGuide -> {
                _uiState.update { it.copy(shouldShowBeginnerGuide = intent.shouldShow) }
            }

            is TunerIntent.SetShowPermissionRationale -> {
                _uiState.update { it.copy(shouldShowPermissionRationale = intent.shouldShow) }
            }

            TunerIntent.ResetTunedMarks -> {
                _uiState.update { it.copy(tunedStrings = emptySet()) }
            }

            is TunerIntent.OnPitchReading -> {
                updateFromReading(intent.reading)
            }
        }
    }

    private fun updateFromReading(reading: PitchReading?) {
        _uiState.update { state ->
            if (reading == null || reading.frequency <= 0.0 || reading.confidence < MIN_VALID_CONFIDENCE) {
                return@update state.copy(
                    isSignalPresent = false,
                    isInTune = false,
                    inTuneHoldFrames = 0
                )
            }

            val detectedStr = if (state.isAutoDetect) {
                state.selectedTuning.nearestString(
                    frequency = reading.frequency,
                    reference = state.referenceA4Hz
                ) ?: state.activeString
            } else {
                state.selectedString
            }

            val targetMidi = state.selectedTuning.midiForString(detectedStr)
            val targetFreq = Pitch.frequency(targetMidi, reference = state.referenceA4Hz)
            val unclampedCents = Pitch.cents(reading.frequency, from = targetFreq)
                .coerceIn(-MAX_TRACKED_DEVIATION_CENTS, MAX_TRACKED_DEVIATION_CENTS)

            val prevRawCents = if (state.isSignalPresent && state.activeString == detectedStr) {
                state.rawDeviationCents
            } else {
                unclampedCents
            }
            val smoothedRaw = prevRawCents + SMOOTHING_ALPHA * (unclampedCents - prevRawCents)
            val smoothed = smoothedRaw.coerceIn(-MAX_METER_CENTS, MAX_METER_CENTS)
            val withinSweetSpot = abs(smoothedRaw) <= IN_TUNE_THRESHOLD_CENTS
            val nextHold = when {
                !withinSweetSpot -> 0
                state.activeString != detectedStr -> 1
                else -> state.inTuneHoldFrames + 1
            }
            val nextTuned = if (nextHold >= IN_TUNE_LOCK_FRAMES) {
                state.tunedStrings + detectedStr
            } else {
                state.tunedStrings
            }
            val nextTrace = (state.pitchTraceCents + smoothed.toFloat()).takeLast(MAX_TRACE_SAMPLES)

            state.copy(
                activeString = detectedStr,
                selectedString = if (state.isAutoDetect) detectedStr else state.selectedString,
                currentFrequencyHz = reading.frequency,
                smoothedCents = smoothed,
                rawDeviationCents = smoothedRaw,
                isSignalPresent = true,
                isInTune = withinSweetSpot,
                inTuneHoldFrames = nextHold,
                tunedStrings = nextTuned,
                pitchTraceCents = nextTrace
            )
        }
    }
}

@Composable
fun TunerScreen(
    instrument: GuitarInstrument,
    referenceA4Hz: Int,
    onInstrumentChange: (GuitarInstrument) -> Unit,
    soundEngine: PracticeSoundEngine,
    audioEngine: GuitarAudioEngine,
    isModalOpen: Boolean = false,
    forceDemoAutoPlay: Boolean = false,
    onOpenSettings: () -> Unit = {},
    modifier: Modifier = Modifier,
    viewModel: TunerViewModel = viewModel()
) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val uiState by viewModel.uiState.collectAsState()
    val isListening by audioEngine.isListening.collectAsState()
    val liveReading by audioEngine.reading.collectAsState()
    val micLevel by audioEngine.level.collectAsState()
    val orientation = LocalConfiguration.current.orientation

    var didStartListeningHere by remember { mutableStateOf(false) }
    var isManuallyPaused by remember { mutableStateOf(false) }
    var resumeTrigger by remember { mutableStateOf(0) }

    LaunchedEffect(instrument, referenceA4Hz) {
        viewModel.handleIntent(
            TunerIntent.SyncExternalConfig(
                instrument = instrument,
                referenceA4Hz = referenceA4Hz
            )
        )
    }

    LaunchedEffect(liveReading, isListening, forceDemoAutoPlay) {
        if (forceDemoAutoPlay) return@LaunchedEffect
        if (isListening) {
            viewModel.handleIntent(TunerIntent.OnPitchReading(liveReading))
        } else {
            viewModel.handleIntent(TunerIntent.OnPitchReading(null))
        }
    }

    LaunchedEffect(isListening, forceDemoAutoPlay) {
        if (forceDemoAutoPlay) return@LaunchedEffect
        while (isListening) {
            delay(120L)
            if (audioEngine.reading.value == null) {
                viewModel.handleIntent(TunerIntent.OnPitchReading(null))
            }
        }
    }

    LaunchedEffect(forceDemoAutoPlay) {
        if (!forceDemoAutoPlay) return@LaunchedEffect
        data class DemoPluck(
            val stringNum: Int,
            val targetHz: Double,
            val startCents: Double,
            val inst: GuitarInstrument,
            val durationMs: Long
        )
        val script = listOf(
            DemoPluck(6, 82.4069, -23.0, GuitarInstrument.ACOUSTIC, 2600L),
            DemoPluck(5, 110.0000, 17.5, GuitarInstrument.ACOUSTIC, 2000L),
            DemoPluck(4, 146.8324, -15.0, GuitarInstrument.CLASSICAL, 2400L)
        )
        var stepIdx = 0
        while (true) {
            val step = script[stepIdx % script.size]
            onInstrumentChange(step.inst)
            viewModel.handleIntent(TunerIntent.SelectString(step.stringNum))
            val startNs = System.nanoTime()
            while (true) {
                val elapsedMs = (System.nanoTime() - startNs) / 1_000_000L
                if (elapsedMs >= step.durationMs) break
                val t = elapsedMs.toDouble() / 1000.0
                val decay = kotlin.math.exp(-2.8 * t)
                val wobble = kotlin.math.cos(7.2 * t)
                val cents = if (t > 0.95) {
                    0.35 * kotlin.math.sin(3.4 * t)
                } else {
                    step.startCents * decay * (0.72 + 0.28 * wobble)
                }
                val hz = step.targetHz * Math.pow(2.0, cents / 1200.0)
                viewModel.handleIntent(
                    TunerIntent.OnPitchReading(
                        com.locnguyen.sakuraguitar.core.audio.PitchReading(
                            frequency = hz,
                            confidence = 0.97
                        )
                    )
                )
                delay(16L)
            }
            stepIdx += 1
        }
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) { isGranted ->
        if (isModalOpen || isManuallyPaused || !lifecycleOwner.lifecycle.currentState.isAtLeast(Lifecycle.State.STARTED)) return@rememberLauncherForActivityResult
        audioEngine.onPermissionResult(isGranted)
        if (isGranted) {
            isManuallyPaused = false
            didStartListeningHere = true
        } else {
            viewModel.handleIntent(TunerIntent.SetShowPermissionRationale(true))
        }
    }

    fun requestOrToggleMicrophone(forceStart: Boolean = false) {
        if (isListening && !forceStart) {
            isManuallyPaused = true
            audioEngine.stop()
            didStartListeningHere = false
            viewModel.handleIntent(TunerIntent.OnPitchReading(null))
            return
        }
        isManuallyPaused = false
        val hasPermission = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
        if (hasPermission) {
            didStartListeningHere = true
            audioEngine.startListening()
        } else {
            val activity = context.findHostActivity()
            val shouldShowRationale = activity != null &&
                ActivityCompat.shouldShowRequestPermissionRationale(
                    activity,
                    Manifest.permission.RECORD_AUDIO
                )
            if (shouldShowRationale) {
                viewModel.handleIntent(TunerIntent.SetShowPermissionRationale(true))
            } else {
                permissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
            }
        }
    }

    // Auto-start and auto-resume microphone after modals, instrument switches, or foreground resume
    // whenever the user has not explicitly paused listening.
    LaunchedEffect(isModalOpen, isManuallyPaused, isListening, instrument, referenceA4Hz, resumeTrigger) {
        if (isModalOpen || isManuallyPaused || isListening) return@LaunchedEffect
        if (!lifecycleOwner.lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED) || audioEngine.errorMessage.value != null) return@LaunchedEffect
        val hasPermission = audioEngine.hasRecordPermission()
        if (hasPermission && !audioEngine.isListening.value) {
            didStartListeningHere = true
            audioEngine.startListening()
        }
    }

    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_RESUME -> {
                    resumeTrigger += 1
                }
                Lifecycle.Event.ON_STOP -> {
                    if (didStartListeningHere || audioEngine.isListening.value) {
                        audioEngine.stop()
                    }
                    soundEngine.stop()
                    viewModel.handleIntent(TunerIntent.OnPitchReading(null))
                }
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            if (didStartListeningHere) {
                audioEngine.stop()
            }
        }
    }

    fun pluckReferenceString(stringNumber: Int, switchToManual: Boolean = false) {
        viewModel.handleIntent(TunerIntent.SelectString(stringNumber))
        if (switchToManual) {
            viewModel.handleIntent(TunerIntent.SetAutoDetect(false))
        }
        val midi = uiState.selectedTuning.midiForString(stringNumber)
        soundEngine.playNote(
            midi = midi,
            reference = uiState.referenceA4Hz,
            length = 1.65,
            instrument = uiState.instrument
        )
    }

    if (uiState.shouldShowPermissionRationale) {
        AlertDialog(
            onDismissRequest = {
                viewModel.handleIntent(TunerIntent.SetShowPermissionRationale(false))
            },
            containerColor = GuitarTheme.surface,
            title = {
                Text(
                    text = localized("Cấp quyền Micro để lên dây đàn", "Microphone access"),
                    color = GuitarTheme.ink,
                    fontWeight = FontWeight.Bold
                )
            },
            text = {
                Text(
                    text = localized("Sakura Guitar cần quyền Micro để nghe tần số dây đàn theo thời gian thực. Bạn vẫn có thể chạm vào từng khóa đàn để nghe âm mẫu chuẩn.", "Allow microphone access for live tuning. You can still tap a tuning peg to hear a reference note."),
                    color = GuitarTheme.inkSecondary,
                    fontSize = 14.sp
                )
            },
            confirmButton = {
                TextButton(
                    onClick = {
                        viewModel.handleIntent(TunerIntent.SetShowPermissionRationale(false))
                        val settingsIntent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                            data = Uri.fromParts("package", context.packageName, null)
                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        runCatching { context.startActivity(settingsIntent) }
                    }
                ) {
                    Text(localized("Mở Cài đặt", "Open settings"), color = GuitarTheme.teal, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(
                    onClick = {
                        viewModel.handleIntent(TunerIntent.SetShowPermissionRationale(false))
                        permissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                    }
                ) {
                    Text(localized("Thử cấp lại", "Try again"), color = GuitarTheme.inkSecondary)
                }
            }
        )
    }

    BoxWithConstraints(
        modifier = modifier
            .fillMaxSize()
            .background(GuitarTheme.background)
            .padding(horizontal = 16.dp, vertical = 8.dp)
    ) {
        val isCompactHeight = maxHeight < 480.dp
        val isPhonePortrait = maxWidth < 600.dp && orientation == Configuration.ORIENTATION_PORTRAIT
        val compactPanelHeight = (maxHeight - 58.dp).coerceAtLeast(240.dp)
        val tunings = remember(uiState.instrument) {
            GuitarTuning.forInstrument(uiState.instrument)
        }

        if (isPhonePortrait) {
            PhoneTunerPanel(
                state = uiState,
                isListening = isListening || forceDemoAutoPlay,
                micLevel = micLevel,
                tunings = tunings,
                onInstrumentChange = onInstrumentChange,
                onIntent = viewModel::handleIntent,
                onToggleMic = { requestOrToggleMicrophone() },
                onSelectString = { string -> pluckReferenceString(string, switchToManual = true) },
                onSelectPeg = { string -> pluckReferenceString(string) },
                onReference = { pluckReferenceString(uiState.activeString) },
                onOpenSettings = onOpenSettings
            )
        } else {
        Column(
            modifier = if (isCompactHeight) {
                Modifier.fillMaxWidth().verticalScroll(rememberScrollState())
            } else Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 6.dp else 10.dp)
        ) {
            // Top bar: Pinned Instrument toggle (left), scrollable Tuning presets (center), pinned Auto & Mic CTA (right)
            val effectiveListening = isListening || forceDemoAutoPlay
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                SimpleSegmentedToggle(
                    options = listOf(GuitarInstrument.ACOUSTIC, GuitarInstrument.CLASSICAL),
                    selected = uiState.instrument,
                    labelFor = { it.title },
                    iconFor = { SakuraIconName.Guitar },
                    onSelect = onInstrumentChange
                )

                Row(
                    modifier = Modifier
                        .weight(1f)
                        .horizontalScroll(rememberScrollState()),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    tunings.forEach { tuning ->
                        val isSelected = uiState.selectedTuning == tuning
                        GuitarPillButton(
                            text = tuning.title,
                            isSelected = isSelected,
                            activeTint = GuitarTheme.slateActive,
                            minHeight = 44.dp,
                            onClick = { viewModel.handleIntent(TunerIntent.SelectTuning(tuning)) }
                        )
                    }

                    GuitarPillButton(
                        text = localized("Khóa đàn", "Tuning pegs"),
                        sakuraIcon = SakuraIconName.Theory,
                        isSelected = uiState.shouldShowBeginnerGuide,
                        activeTint = GuitarTheme.slateActive,
                        minHeight = 44.dp,
                        onClick = {
                            viewModel.handleIntent(
                                TunerIntent.ToggleBeginnerGuide(!uiState.shouldShowBeginnerGuide)
                            )
                        }
                    )
                }

                GuitarPillButton(
                    text = if (uiState.isAutoDetect) localized("Tự động", "Auto") else localized("Thủ công", "Manual"),
                    isSelected = uiState.isAutoDetect,
                    activeTint = GuitarTheme.slateActive,
                    minHeight = 44.dp,
                    onClick = {
                        viewModel.handleIntent(TunerIntent.SetAutoDetect(!uiState.isAutoDetect))
                    }
                )

                GuitarPillButton(
                    text = if (effectiveListening) localized("Đang nghe", "Listening") else localized("Bật Micro", "Start mic"),
                    sakuraIcon = if (effectiveListening) SakuraIconName.Mic else SakuraIconName.MicOff,
                    isSelected = effectiveListening,
                    activeTint = if (effectiveListening) GuitarTheme.primary else GuitarTheme.coralRose,
                    minHeight = 44.dp,
                    onClick = { requestOrToggleMicrophone() }
                )
            }

            // Main 2-column landscape content
            Row(
                modifier = if (isCompactHeight) {
                    Modifier.fillMaxWidth().height(compactPanelHeight)
                } else Modifier.fillMaxWidth().weight(1f),
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                // Left column: Interactive Acoustic / Classical Headstock + 6-string pluck strip
                GuitarCard(
                    modifier = Modifier
                        .weight(0.46f)
                        .fillMaxHeight(),
                    padding = if (isCompactHeight) 8.dp else 12.dp
                ) {
                    Column(
                        modifier = Modifier.fillMaxSize(),
                        verticalArrangement = Arrangement.SpaceBetween
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Text(
                                    text = if (uiState.instrument == GuitarInstrument.CLASSICAL) {
                                        "Classical"
                                    } else {
                                        "Acoustic"
                                    },
                                    color = GuitarTheme.ink,
                                    fontSize = if (isCompactHeight) 14.sp else 16.sp,
                                    fontWeight = FontWeight.ExtraBold
                                )
                                Text(
                                    text = uiState.selectedTuning.noteLetters,
                                    color = GuitarTheme.inkMuted,
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.Bold,
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .background(GuitarTheme.surfaceRaised)
                                        .padding(horizontal = 8.dp, vertical = 3.dp)
                                )
                            }

                            if (uiState.tunedStrings.isNotEmpty()) {
                                Row(
                                    modifier = Modifier
                                        .defaultMinSize(minHeight = 40.dp)
                                        .clip(CircleShape)
                                        .background(GuitarTheme.mintSoft)
                                        .border(1.dp, GuitarTheme.mint.copy(alpha = 0.35f), CircleShape)
                                        .clickable {
                                            viewModel.handleIntent(TunerIntent.ResetTunedMarks)
                                        }
                                        .padding(horizontal = 10.dp, vertical = 4.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                                ) {
                                    SakuraIcon(
                                        name = SakuraIconName.Check,
                                        tint = GuitarTheme.mint,
                                        size = 12.dp
                                    )
                                    Text(
                                        text = "${uiState.tunedStrings.size}/6",
                                        color = GuitarTheme.mint,
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                    SakuraIcon(
                                        name = SakuraIconName.Refresh,
                                        contentDescription = localized("Đặt lại dây đã chuẩn", "Reset tuned strings"),
                                        tint = GuitarTheme.mint,
                                        size = 12.dp
                                    )
                                }
                            }
                        }

                        InteractiveHeadstockComposable(
                            instrument = uiState.instrument,
                            tuning = uiState.selectedTuning,
                            activeString = uiState.activeString,
                            tunedStrings = uiState.tunedStrings,
                            isSignalPresent = uiState.isSignalPresent,
                            smoothedCents = uiState.rawDeviationCents,
                            onSelectPeg = { stringNum ->
                                pluckReferenceString(stringNum, switchToManual = false)
                            },
                            modifier = Modifier
                                .fillMaxWidth()
                                .weight(1f)
                                .padding(vertical = 4.dp)
                        )

                        // 6-String quick reference pluck strip (6 -> 1)
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            for (stringNum in listOf(6, 5, 4, 3, 2, 1)) {
                                val midi = uiState.selectedTuning.midiForString(stringNum)
                                val noteName = Pitch.name(midi)
                                val isActive = uiState.activeString == stringNum
                                val isTuned = uiState.tunedStrings.contains(stringNum)
                                val pillBg = when {
                                    isActive -> GuitarTheme.slateActive
                                    isTuned -> GuitarTheme.mintSoft
                                    else -> GuitarTheme.surfaceSubtle
                                }
                                val borderCol = when {
                                    isActive -> GuitarTheme.slateActive
                                    isTuned -> GuitarTheme.mint
                                    else -> GuitarTheme.border
                                }
                                Column(
                                    modifier = Modifier
                                        .weight(1f)
                                        .defaultMinSize(minHeight = 44.dp)
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(pillBg)
                                        .border(1.dp, borderCol, RoundedCornerShape(10.dp))
                                        .clickable {
                                            pluckReferenceString(stringNum, switchToManual = true)
                                        }
                                        .padding(vertical = if (isCompactHeight) 5.dp else 6.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally,
                                    verticalArrangement = Arrangement.Center
                                ) {
                                    Text(
                                        text = "D$stringNum",
                                        color = if (isActive) Color.White.copy(alpha = 0.78f) else GuitarTheme.inkMuted,
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.Bold
                                    )
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(2.dp)
                                    ) {
                                        Text(
                                            text = noteName,
                                            color = if (isActive) Color.White else GuitarTheme.ink,
                                            fontSize = if (isCompactHeight) 12.sp else 13.sp,
                                            fontWeight = FontWeight.ExtraBold
                                        )
                                        if (isTuned) {
                                            SakuraIcon(
                                                name = SakuraIconName.Check,
                                                tint = if (isActive) Color.White else GuitarTheme.mint,
                                                size = 11.dp
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Right column: Semicircular Cent Meter + Peg Turn Coaching + Pitch Trace / Beginner Guide
                GuitarCard(
                    modifier = Modifier
                        .weight(0.54f)
                        .fillMaxHeight(),
                    padding = if (isCompactHeight) 8.dp else 14.dp
                ) {
                    val targetMidi = uiState.selectedTuning.midiForString(uiState.activeString)
                    val targetHz = Pitch.frequency(targetMidi, reference = uiState.referenceA4Hz)
                    val targetNoteLabel = Pitch.name(targetMidi)

                    Column(
                        modifier = Modifier
                            .fillMaxSize()
                            .verticalScroll(rememberScrollState()),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.SpaceBetween
                    ) {
                        // Active String & Play Reference Tone button
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(10.dp))
                                        .background(GuitarTheme.surfaceMuted)
                                        .border(1.dp, GuitarTheme.border, RoundedCornerShape(10.dp))
                                        .padding(horizontal = 10.dp, vertical = 5.dp)
                                ) {
                                    Text(
                                        text = "D${uiState.activeString} · $targetNoteLabel",
                                        color = GuitarTheme.ink,
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.ExtraBold
                                    )
                                }
                                Row(
                                    modifier = Modifier
                                        .defaultMinSize(minHeight = 44.dp)
                                        .clip(CircleShape)
                                        .background(GuitarTheme.surfaceSubtle)
                                        .border(1.dp, GuitarTheme.border, CircleShape)
                                        .clickable(onClick = onOpenSettings)
                                        .padding(horizontal = 11.dp, vertical = 5.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                                ) {
                                    SakuraIcon(
                                        name = SakuraIconName.Tuner,
                                        contentDescription = localized("Chỉnh A4 chuẩn", "Set concert pitch"),
                                        tint = GuitarTheme.inkMuted,
                                        size = 13.dp
                                    )
                                    Text(
                                        text = String.format("%.1f Hz", targetHz),
                                        color = GuitarTheme.inkMuted,
                                        fontSize = 11.5.sp,
                                        fontWeight = FontWeight.SemiBold
                                    )
                                }
                            }

                            Row(
                                modifier = Modifier
                                    .defaultMinSize(minHeight = 44.dp)
                                    .clip(CircleShape)
                                    .background(GuitarTheme.surface)
                                    .border(1.dp, GuitarTheme.border, CircleShape)
                                    .clickable { pluckReferenceString(uiState.activeString) }
                                    .padding(horizontal = 12.dp, vertical = 5.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(5.dp)
                            ) {
                                SakuraIcon(
                                    name = SakuraIconName.Speaker,
                                    contentDescription = localized("Nghe âm mẫu", "Play reference"),
                                    tint = GuitarTheme.ink,
                                    size = 15.dp
                                )
                                Text(
                                    text = localized("Âm mẫu", "Reference"),
                                    color = GuitarTheme.ink,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Bold
                                )
                            }
                        }

                        // Cent Meter Arc
                        CentMeterGaugeComposable(
                            noteLabel = targetNoteLabel,
                            currentHz = uiState.currentFrequencyHz,
                            smoothedCents = uiState.smoothedCents,
                            displayCents = uiState.rawDeviationCents,
                            isSignalPresent = uiState.isSignalPresent && isListening,
                            isInTune = uiState.isInTune,
                            isListening = isListening,
                            micLevel = micLevel,
                            compact = isCompactHeight,
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(if (isCompactHeight) 132.dp else 184.dp)
                        )

                        // Crisp US vector turn-direction badge (RotateCcw / RotateCw / Check)
                        val coachingIcon: SakuraIconName
                        val turnDirectionLabel: String
                        val centsChipText: String?
                        val coachingTint: Color
                        when {
                            !isListening -> {
                                coachingIcon = SakuraIconName.MicOff
                                turnDirectionLabel = localized("Bật Micro", "Start mic")
                                centsChipText = null
                                coachingTint = GuitarTheme.inkMuted
                            }
                            !uiState.isSignalPresent -> {
                                coachingIcon = SakuraIconName.Guitar
                                turnDirectionLabel = "D${uiState.activeString} · $targetNoteLabel"
                                centsChipText = null
                                coachingTint = GuitarTheme.ink
                            }
                            uiState.isInTune -> {
                                coachingIcon = SakuraIconName.Check
                                turnDirectionLabel = localized("Chuẩn", "In tune")
                                centsChipText = null
                                coachingTint = GuitarTheme.mint
                            }
                            uiState.rawDeviationCents < -IN_TUNE_THRESHOLD_CENTS -> {
                                val centsInt = abs(uiState.rawDeviationCents).toInt()
                                coachingIcon = SakuraIconName.RotateCcw
                                turnDirectionLabel = localized("Vặn căng", "Tighten")
                                centsChipText = "-$centsInt¢"
                                coachingTint = GuitarTheme.gold
                            }
                            else -> {
                                val centsInt = abs(uiState.rawDeviationCents).toInt()
                                coachingIcon = SakuraIconName.RotateCw
                                turnDirectionLabel = localized("Nới dây", "Loosen")
                                centsChipText = "+$centsInt¢"
                                coachingTint = GuitarTheme.coralRose
                            }
                        }
                        val effectiveCoachingFg = if (coachingTint == GuitarTheme.gold) GuitarTheme.amberDeep else coachingTint

                        Row(
                            modifier = Modifier
                                .clip(RoundedCornerShape(50))
                                .background(
                                    if (coachingTint == GuitarTheme.ink || coachingTint == GuitarTheme.inkMuted) {
                                        GuitarTheme.surfaceMuted
                                    } else {
                                        coachingTint.copy(alpha = 0.12f)
                                    }
                                )
                                .border(
                                    1.dp,
                                    if (coachingTint == GuitarTheme.ink || coachingTint == GuitarTheme.inkMuted) {
                                        GuitarTheme.border
                                    } else {
                                        coachingTint.copy(alpha = 0.38f)
                                    },
                                    RoundedCornerShape(50)
                                )
                                .padding(
                                    horizontal = if (isCompactHeight) 16.dp else 22.dp,
                                    vertical = if (isCompactHeight) 6.dp else 9.dp
                                ),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            SakuraIcon(
                                name = coachingIcon,
                                tint = effectiveCoachingFg,
                                size = if (isCompactHeight) 16.dp else 18.dp
                            )
                            Text(
                                text = turnDirectionLabel,
                                color = effectiveCoachingFg,
                                fontSize = if (isCompactHeight) 15.sp else 18.sp,
                                fontWeight = FontWeight.Black,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            if (centsChipText != null) {
                                Text(
                                    text = centsChipText,
                                    color = Color.White,
                                    fontSize = 11.5.sp,
                                    fontWeight = FontWeight.ExtraBold,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(50))
                                        .background(effectiveCoachingFg)
                                        .padding(horizontal = 8.dp, vertical = 2.5.dp)
                                )
                            }
                        }

                        // Expandable Beginner Guide OR 6s Pitch Trace Sparkline
                        AnimatedVisibility(visible = uiState.shouldShowBeginnerGuide) {
                            BeginnerPegGuideCard(activeString = uiState.activeString)
                        }

                        if (!uiState.shouldShowBeginnerGuide) {
                            PitchTraceSparklineComposable(
                                traceCents = uiState.pitchTraceCents,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .height(if (isCompactHeight) 40.dp else 54.dp)
                            )
                        }
                    }
                }
            }
        }
        }
    }
}

@Composable
private fun PhoneTunerPanel(
    state: TunerUiState,
    isListening: Boolean,
    micLevel: Float,
    tunings: List<GuitarTuning>,
    onInstrumentChange: (GuitarInstrument) -> Unit,
    onIntent: (TunerIntent) -> Unit,
    onToggleMic: () -> Unit,
    onSelectString: (Int) -> Unit,
    onSelectPeg: (Int) -> Unit,
    onReference: () -> Unit,
    onOpenSettings: () -> Unit
) {
    var showOptions by remember { mutableStateOf(false) }
    val targetMidi = state.selectedTuning.midiForString(state.activeString)
    val direction = when {
        !isListening -> localized("Mic tắt", "Mic off")
        !state.isSignalPresent -> localized("Gảy dây", "Pluck a string")
        state.isInTune -> localized("Chuẩn", "In tune")
        state.rawDeviationCents < 0 -> localized("Vặn căng", "Tighten")
        else -> localized("Nới dây", "Loosen")
    }
    Column(
        modifier = Modifier.fillMaxWidth().verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            SimpleSegmentedToggle(
                options = listOf(GuitarInstrument.ACOUSTIC, GuitarInstrument.CLASSICAL),
                selected = state.instrument,
                labelFor = { it.title },
                iconFor = { SakuraIconName.Guitar },
                onSelect = onInstrumentChange
            )
            Spacer(modifier = Modifier.weight(1f))
            GuitarPillButton(
                text = if (isListening) localized("Đang nghe", "Listening") else localized("Bật mic", "Start mic"),
                sakuraIcon = if (isListening) SakuraIconName.Mic else SakuraIconName.MicOff,
                isSelected = isListening,
                activeTint = GuitarTheme.primary,
                onClick = onToggleMic
            )
            Box {
                Box(
                    modifier = Modifier.size(44.dp).clip(CircleShape)
                        .background(GuitarTheme.surface).border(1.dp, GuitarTheme.border, CircleShape)
                        .clickable { showOptions = true },
                    contentAlignment = Alignment.Center
                ) {
                    SakuraIcon(SakuraIconName.Settings, size = 20.dp, tint = GuitarTheme.ink,
                        contentDescription = localized("Tùy chọn lên dây", "Tuner options"))
                }
                DropdownMenu(expanded = showOptions, onDismissRequest = { showOptions = false }) {
                    GuitarInstrument.entries.forEach { instrument ->
                        DropdownMenuItem(
                            text = { Text(instrument.title) },
                            onClick = { onInstrumentChange(instrument); showOptions = false }
                        )
                    }
                    tunings.forEach { tuning ->
                        DropdownMenuItem(
                            leadingIcon = if (tuning == state.selectedTuning) {
                                {
                                    SakuraIcon(
                                        name = SakuraIconName.Check,
                                        size = 15.dp,
                                        tint = GuitarTheme.primary
                                    )
                                }
                            } else {
                                null
                            },
                            text = { Text(tuning.title) },
                            onClick = { onIntent(TunerIntent.SelectTuning(tuning)); showOptions = false }
                        )
                    }
                    DropdownMenuItem(
                        text = { Text(if (state.isAutoDetect) localized("Chuyển thủ công", "Switch to manual")
                            else localized("Chuyển tự động", "Switch to auto")) },
                        onClick = { onIntent(TunerIntent.SetAutoDetect(!state.isAutoDetect)); showOptions = false }
                    )
                    DropdownMenuItem(
                        text = { Text(if (state.shouldShowBeginnerGuide) localized("Ẩn hướng dẫn", "Hide guide")
                            else localized("Hiện hướng dẫn", "Show guide")) },
                        onClick = {
                            onIntent(TunerIntent.ToggleBeginnerGuide(!state.shouldShowBeginnerGuide))
                            showOptions = false
                        }
                    )
                    DropdownMenuItem(
                        text = { Text("A4 · ${state.referenceA4Hz} Hz") },
                        onClick = { showOptions = false; onOpenSettings() }
                    )
                }
            }
        }

        GuitarCard(modifier = Modifier.fillMaxWidth(), padding = 10.dp, radius = 18.dp) {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text(
                        text = "${state.selectedTuning.title} · ${state.selectedTuning.noteLetters}",
                        color = GuitarTheme.inkSecondary, fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f),
                        maxLines = 1, overflow = TextOverflow.Ellipsis
                    )
                    if (state.tunedStrings.isNotEmpty()) {
                        Row(
                            modifier = Modifier
                                .defaultMinSize(minHeight = 34.dp)
                                .clip(CircleShape)
                                .background(GuitarTheme.mintSoft)
                                .border(1.dp, GuitarTheme.mint.copy(alpha = 0.35f), CircleShape)
                                .clickable { onIntent(TunerIntent.ResetTunedMarks) }
                                .padding(horizontal = 8.dp, vertical = 3.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            SakuraIcon(name = SakuraIconName.Check, tint = GuitarTheme.mint, size = 11.dp)
                            Text(
                                text = "${state.tunedStrings.size}/6",
                                color = GuitarTheme.mint,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold
                            )
                            SakuraIcon(
                                name = SakuraIconName.Refresh,
                                contentDescription = localized("Đặt lại dây đã chuẩn", "Reset tuned strings"),
                                tint = GuitarTheme.mint,
                                size = 11.dp
                            )
                        }
                    }
                    GuitarPillButton(
                        text = if (state.isAutoDetect) localized("Tự động", "Auto") else localized("Thủ công", "Manual"),
                        isSelected = state.isAutoDetect, activeTint = GuitarTheme.slateActive,
                        onClick = { onIntent(TunerIntent.SetAutoDetect(!state.isAutoDetect)) }
                    )
                }
                CentMeterGaugeComposable(
                    noteLabel = Pitch.name(targetMidi),
                    currentHz = state.currentFrequencyHz,
                    smoothedCents = state.smoothedCents,
                    displayCents = state.rawDeviationCents,
                    isSignalPresent = state.isSignalPresent && isListening,
                    isInTune = state.isInTune,
                    isListening = isListening,
                    micLevel = micLevel,
                    compact = true,
                    modifier = Modifier.fillMaxWidth().height(166.dp)
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.Center,
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        direction, color = if (state.isInTune && isListening) GuitarTheme.mint else GuitarTheme.ink,
                        fontWeight = FontWeight.Bold, fontSize = 15.sp
                    )
                    Spacer(modifier = Modifier.width(8.dp))
                    Box(
                        modifier = Modifier.size(40.dp).clip(CircleShape)
                            .background(GuitarTheme.surfaceSubtle).border(1.dp, GuitarTheme.border, CircleShape)
                            .clickable(onClick = onReference),
                        contentAlignment = Alignment.Center
                    ) {
                        SakuraIcon(SakuraIconName.Speaker, size = 17.dp, tint = GuitarTheme.ink,
                            contentDescription = localized("Nghe âm mẫu", "Play reference"))
                    }
                }
            }
        }

        GuitarCard(modifier = Modifier.fillMaxWidth(), padding = 10.dp, radius = 18.dp) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                InteractiveHeadstockComposable(
                    instrument = state.instrument,
                    tuning = state.selectedTuning,
                    activeString = state.activeString,
                    tunedStrings = state.tunedStrings,
                    isSignalPresent = state.isSignalPresent && isListening,
                    smoothedCents = state.rawDeviationCents,
                    onSelectPeg = onSelectPeg,
                    modifier = Modifier.fillMaxWidth().height(236.dp)
                )
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                ) {
                    for (stringNum in listOf(6, 5, 4, 3, 2, 1)) {
                        val midi = state.selectedTuning.midiForString(stringNum)
                        val noteName = Pitch.name(midi)
                        val isActive = state.activeString == stringNum
                        val isTuned = state.tunedStrings.contains(stringNum)
                        val pillBg = when {
                            isActive -> GuitarTheme.slateActive
                            isTuned -> GuitarTheme.mintSoft
                            else -> GuitarTheme.surfaceSubtle
                        }
                        val borderCol = when {
                            isActive -> GuitarTheme.slateActive
                            isTuned -> GuitarTheme.mint
                            else -> GuitarTheme.border
                        }
                        Column(
                            modifier = Modifier
                                .weight(1f)
                                .defaultMinSize(minHeight = 44.dp)
                                .clip(RoundedCornerShape(10.dp))
                                .background(pillBg)
                                .border(1.dp, borderCol, RoundedCornerShape(10.dp))
                                .clickable { onSelectString(stringNum) }
                                .padding(vertical = 5.dp),
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.Center
                        ) {
                            Text(
                                text = "D$stringNum",
                                color = if (isActive) Color.White.copy(alpha = 0.78f) else GuitarTheme.inkMuted,
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold
                            )
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(2.dp)
                            ) {
                                Text(
                                    text = noteName,
                                    color = if (isActive) Color.White else GuitarTheme.ink,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.ExtraBold
                                )
                                if (isTuned) {
                                    SakuraIcon(
                                        name = SakuraIconName.Check,
                                        tint = if (isActive) Color.White else GuitarTheme.mint,
                                        size = 10.dp
                                    )
                                }
                            }
                        }
                    }
                }
                if (state.shouldShowBeginnerGuide) {
                    BeginnerPegGuideCard(activeString = state.activeString)
                }
            }
        }
        Spacer(modifier = Modifier.height(4.dp))
    }
}

private tailrec fun Context.findHostActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.findHostActivity()
    else -> null
}

private class HeadstockHitTargets {
    var badges: Map<Int, Offset> = emptyMap()
    var keys: Map<Int, Offset> = emptyMap()
    var radiusPx: Float = 48f
}

@Composable
private fun InteractiveHeadstockComposable(
    instrument: GuitarInstrument,
    tuning: GuitarTuning,
    activeString: Int,
    tunedStrings: Set<Int>,
    isSignalPresent: Boolean,
    smoothedCents: Double,
    onSelectPeg: (Int) -> Unit,
    modifier: Modifier = Modifier
) {
    val hitTargets = remember { HeadstockHitTargets() }

    val notePaint = remember {
        AndroidPaint(AndroidPaint.ANTI_ALIAS_FLAG).apply {
            textAlign = AndroidPaint.Align.CENTER
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            isSubpixelText = true
        }
    }
    val tagPaint = remember {
        AndroidPaint(AndroidPaint.ANTI_ALIAS_FLAG).apply {
            textAlign = AndroidPaint.Align.CENTER
            typeface = Typeface.create(Typeface.DEFAULT, Typeface.BOLD)
            isSubpixelText = true
        }
    }
    val brandPaint = remember {
        AndroidPaint(AndroidPaint.ANTI_ALIAS_FLAG).apply {
            textAlign = AndroidPaint.Align.CENTER
            typeface = Typeface.create(Typeface.SERIF, Typeface.BOLD)
            letterSpacing = 0.26f
            isSubpixelText = true
        }
    }

    Canvas(
        modifier = modifier.pointerInput(tuning, instrument) {
            detectTapGestures { tapOffset ->
                var bestString: Int? = null
                var bestDistance = Float.MAX_VALUE
                for ((stringNum, badgeCenter) in hitTargets.badges) {
                    val dBadge = hypot(tapOffset.x - badgeCenter.x, tapOffset.y - badgeCenter.y)
                    val keyCenter = hitTargets.keys[stringNum]
                    val dKey = if (keyCenter != null) {
                        hypot(tapOffset.x - keyCenter.x, tapOffset.y - keyCenter.y)
                    } else {
                        Float.MAX_VALUE
                    }
                    val dist = min(dBadge, dKey)
                    if (dist < bestDistance) {
                        bestDistance = dist
                        bestString = stringNum
                    }
                }
                if (bestString != null && bestDistance <= hitTargets.radiusPx) {
                    onSelectPeg(bestString)
                }
            }
        }
    ) {
        val w = size.width
        val h = size.height
        if (w <= 1f || h <= 1f) return@Canvas
        val cx = w * 0.5f
        val isClassical = instrument == GuitarInstrument.CLASSICAL

        // Aspect-locked centered viewport so the headstock never stretches into a squat polygon
        val headW = min(w * 0.44f, h * 0.72f)
        val headH = min(h * 0.96f, headW * 1.56f)
        val viewTop = (h - headH) * 0.5f
        val viewBottom = viewTop + headH

        val crownTopY = viewTop + headH * 0.035f
        val nutY = viewTop + headH * 0.835f
        val crownToNut = nutY - crownTopY
        val shoulderY = crownTopY + crownToNut * 0.13f
        val lowerBoutY = nutY - crownToNut * 0.20f

        val boutHalfW = headW * (if (isClassical) 0.375f else 0.355f)
        val upperBoutHalfW = boutHalfW * (if (isClassical) 0.97f else 0.94f)
        val waistHalfW = boutHalfW * (if (isClassical) 0.66f else 0.58f)
        val nutHalfW = boutHalfW * (if (isClassical) 0.69f else 0.62f)
        val neckHalfW = nutHalfW * 1.09f

        fun edgeHalfWidthAt(y: Float): Float {
            val t = ((y - shoulderY) / (lowerBoutY - shoulderY).coerceAtLeast(1f)).coerceIn(0f, 1f)
            return upperBoutHalfW + (boutHalfW - upperBoutHalfW) * t
        }

        // Physical tuning post / roller rows along headstock flanks: Left (4, 5, 6), Right (3, 2, 1)
        val postRowYs = floatArrayOf(
            crownTopY + crownToNut * 0.28f,
            crownTopY + crownToNut * 0.51f,
            crownTopY + crownToNut * 0.74f
        )

        // Spacious callout badge Y centers guaranteeing >= 20.dp radius with crisp breathing room
        val badgeRowYs = floatArrayOf(
            viewTop + headH * 0.20f,
            viewTop + headH * 0.49f,
            viewTop + headH * 0.78f
        )
        val minRadiusPx = 20.dp.toPx()
        val maxRadiusByRowGap = ((badgeRowYs[1] - badgeRowYs[0]) * 0.45f).coerceAtLeast(minRadiusPx)
        val btnRadius = (headH * 0.104f).coerceIn(minRadiusPx, min(26.dp.toPx(), maxRadiusByRowGap))

        val collar1W = (headW * 0.030f).coerceIn(3.2.dp.toPx(), 6.dp.toPx())
        val collar2W = (headW * 0.022f).coerceIn(2.2.dp.toPx(), 4.5.dp.toPx())
        val shaftLen = (headW * 0.068f).coerceIn(6.5.dp.toPx(), 13.5.dp.toPx())
        val keyHalfW = (headW * 0.056f).coerceIn(6.dp.toPx(), 11.5.dp.toPx())
        val keyHalfH = (headH * 0.053f).coerceIn(9.dp.toPx(), 16.5.dp.toPx())

        val midEdgeHalfW = edgeHalfWidthAt(postRowYs[1])
        val keyOuterHalfW = if (isClassical) {
            midEdgeHalfW + collar1W + shaftLen + keyHalfW * 1.85f
        } else {
            midEdgeHalfW + collar1W + collar2W + shaftLen + keyHalfW * 1.85f
        }

        val maxSafeBadgeHalfX = (w * 0.5f - btnRadius - 7.dp.toPx()).coerceAtLeast(btnRadius + 8.dp.toPx())
        val preferredBadgeHalfX = keyOuterHalfW + 10.dp.toPx() + btnRadius
        val badgeHalfX = min(preferredBadgeHalfX, maxSafeBadgeHalfX)

        val leftStrings = intArrayOf(4, 5, 6)
        val rightStrings = intArrayOf(3, 2, 1)

        val computedBadges = LinkedHashMap<Int, Offset>(6)
        val computedKeys = LinkedHashMap<Int, Offset>(6)
        for (row in 0..2) {
            val rowY = postRowYs[row]
            val badgeY = badgeRowYs[row]
            val edgeHW = edgeHalfWidthAt(rowY)
            val keyCenterOffset = if (isClassical) {
                edgeHW + collar1W + shaftLen + keyHalfW * 0.85f
            } else {
                edgeHW + collar1W + collar2W + shaftLen + keyHalfW * 0.85f
            }
            computedBadges[leftStrings[row]] = Offset(cx - badgeHalfX, badgeY)
            computedBadges[rightStrings[row]] = Offset(cx + badgeHalfX, badgeY)
            computedKeys[leftStrings[row]] = Offset(cx - keyCenterOffset, rowY)
            computedKeys[rightStrings[row]] = Offset(cx + keyCenterOffset, rowY)
        }
        hitTargets.badges = computedBadges
        hitTargets.keys = computedKeys
        hitTargets.radiusPx = max(24.dp.toPx(), btnRadius * 1.32f)

        // 1. Subtle leader ticks linking each tuning machine key to its interactive callout badge
        for (row in 0..2) {
            for (side in -1..1 step 2) {
                val stringNum = if (side < 0) leftStrings[row] else rightStrings[row]
                val isSelected = stringNum == activeString
                val isTuned = tunedStrings.contains(stringNum)
                val keyCenter = computedKeys[stringNum] ?: continue
                val badgeCenter = computedBadges[stringNum] ?: continue
                val leaderStart = Offset(keyCenter.x + side * (keyHalfW + 2.dp.toPx()), keyCenter.y)
                val leaderEnd = Offset(badgeCenter.x - side * (btnRadius + 2.dp.toPx()), badgeCenter.y)
                if ((side < 0 && leaderStart.x > leaderEnd.x) || (side > 0 && leaderStart.x < leaderEnd.x)) {
                    val leaderColor = when {
                        isSelected -> GuitarTheme.teal.copy(alpha = 0.65f)
                        isTuned -> GuitarTheme.mint.copy(alpha = 0.45f)
                        else -> GuitarTheme.borderStrong.copy(alpha = 0.7f)
                    }
                    drawLine(
                        color = leaderColor,
                        start = leaderStart,
                        end = leaderEnd,
                        strokeWidth = if (isSelected) 1.8.dp.toPx() else 1.1.dp.toPx(),
                        cap = StrokeCap.Round
                    )
                }
            }
        }

        // 2. Outer Tuning Machine Hardware (behind headstock edges)
        if (isClassical) {
            drawClassicalSideHardware(
                cx = cx,
                postRowYs = postRowYs,
                edgeHalfWidthAt = ::edgeHalfWidthAt,
                plateW = collar1W * 1.15f,
                shaftLen = shaftLen,
                btnHalfW = keyHalfW,
                btnHalfH = keyHalfH,
                headH = headH
            )
        } else {
            drawAcousticSideHardware(
                cx = cx,
                postRowYs = postRowYs,
                edgeHalfWidthAt = ::edgeHalfWidthAt,
                collar1W = collar1W,
                collar2W = collar2W,
                shaftLen = shaftLen,
                keyHalfW = keyHalfW,
                keyHalfH = keyHalfH
            )
        }

        // 3. Soft Drop Shadow behind Headstock & Neck
        val woodPath = buildLuthierHeadstockPath(
            isClassical = isClassical,
            cx = cx,
            crownTopY = crownTopY,
            shoulderY = shoulderY,
            lowerBoutY = lowerBoutY,
            nutY = nutY,
            crownToNut = crownToNut,
            upperBoutHalfW = upperBoutHalfW,
            boutHalfW = boutHalfW,
            waistHalfW = waistHalfW,
            nutHalfW = nutHalfW
        )
        val neckPath = Path().apply {
            moveTo(cx - nutHalfW, nutY)
            lineTo(cx + nutHalfW, nutY)
            lineTo(cx + neckHalfW, viewBottom)
            lineTo(cx - neckHalfW, viewBottom)
            close()
        }
        val shadowShiftY = 3.5.dp.toPx()
        val shadowWoodPath = buildLuthierHeadstockPath(
            isClassical = isClassical,
            cx = cx,
            crownTopY = crownTopY + shadowShiftY,
            shoulderY = shoulderY + shadowShiftY,
            lowerBoutY = lowerBoutY + shadowShiftY,
            nutY = nutY + shadowShiftY,
            crownToNut = crownToNut,
            upperBoutHalfW = upperBoutHalfW + 1.5.dp.toPx(),
            boutHalfW = boutHalfW + 1.5.dp.toPx(),
            waistHalfW = waistHalfW + 1.5.dp.toPx(),
            nutHalfW = nutHalfW + 1.5.dp.toPx()
        )
        drawPath(path = shadowWoodPath, color = Color.Black.copy(alpha = 0.11f))

        // 4. Ebony / Rosewood Fretboard Neck Base + 1st Nickel Fret Wire + Mother-of-Pearl Inlay Dot
        drawPath(
            path = neckPath,
            brush = Brush.horizontalGradient(
                colors = listOf(FRETBOARD_EBONY_DEEP, FRETBOARD_EBONY_TOP, FRETBOARD_EBONY_DEEP),
                startX = cx - neckHalfW,
                endX = cx + neckHalfW
            )
        )
        // Warm maple neck binding along left & right fretboard edges
        drawLine(
            color = HEADSTOCK_PURFLING_MAPLE.copy(alpha = 0.55f),
            start = Offset(cx - nutHalfW, nutY),
            end = Offset(cx - neckHalfW, viewBottom),
            strokeWidth = 1.3.dp.toPx()
        )
        drawLine(
            color = HEADSTOCK_PURFLING_MAPLE.copy(alpha = 0.55f),
            start = Offset(cx + nutHalfW, nutY),
            end = Offset(cx + neckHalfW, viewBottom),
            strokeWidth = 1.3.dp.toPx()
        )
        val neckSpanH = (viewBottom - nutY).coerceAtLeast(8f)
        val fret1Y = nutY + neckSpanH * 0.68f
        val fret1HalfW = nutHalfW + (neckHalfW - nutHalfW) * 0.68f
        // Mother-of-pearl fretboard dot inlay
        val inlayDotY = nutY + neckSpanH * 0.36f
        val inlayDotR = (headW * 0.017f).coerceIn(2.dp.toPx(), 3.6.dp.toPx())
        drawCircle(
            brush = Brush.radialGradient(
                colors = listOf(PEARLOID_LIGHT.copy(alpha = 0.72f), CHROME_MID.copy(alpha = 0.35f)),
                center = Offset(cx - inlayDotR * 0.25f, inlayDotY - inlayDotR * 0.25f),
                radius = inlayDotR * 1.3f
            ),
            radius = inlayDotR,
            center = Offset(cx, inlayDotY)
        )
        // 1st Nickel Fret Wire with shadow & specular crown
        drawLine(
            color = Color.Black.copy(alpha = 0.42f),
            start = Offset(cx - fret1HalfW + 1.dp.toPx(), fret1Y + 1.2.dp.toPx()),
            end = Offset(cx + fret1HalfW - 1.dp.toPx(), fret1Y + 1.2.dp.toPx()),
            strokeWidth = 1.6.dp.toPx()
        )
        drawLine(
            color = NICKEL_FRET_BASE,
            start = Offset(cx - fret1HalfW + 0.8.dp.toPx(), fret1Y),
            end = Offset(cx + fret1HalfW - 0.8.dp.toPx(), fret1Y),
            strokeWidth = 2.2.dp.toPx(),
            cap = StrokeCap.Round
        )
        drawLine(
            color = NICKEL_FRET_HIGHLIGHT,
            start = Offset(cx - fret1HalfW + 1.5.dp.toPx(), fret1Y - 0.4.dp.toPx()),
            end = Offset(cx + fret1HalfW - 1.5.dp.toPx(), fret1Y - 0.4.dp.toPx()),
            strokeWidth = 0.9.dp.toPx(),
            cap = StrokeCap.Round
        )

        // 5. Headstock Rich 3-Stop Wood Fill + Clipped Vertical Wood Grain + Maple Purfling Bevel
        drawPath(
            path = woodPath,
            brush = Brush.verticalGradient(
                colors = if (isClassical) {
                    listOf(HEADSTOCK_CLASSICAL_TOP, HEADSTOCK_CLASSICAL_MID, HEADSTOCK_CLASSICAL_DEEP)
                } else {
                    listOf(HEADSTOCK_ACOUSTIC_TOP, HEADSTOCK_ACOUSTIC_MID, HEADSTOCK_ACOUSTIC_DEEP)
                },
                startY = crownTopY,
                endY = nutY
            )
        )

        clipPath(woodPath) {
            // Subtle bookmatch center sheen + organic vertical wood-grain fibers
            drawRect(
                brush = Brush.horizontalGradient(
                    colors = listOf(
                        Color.Black.copy(alpha = 0.16f),
                        Color.White.copy(alpha = 0.06f),
                        Color.Black.copy(alpha = 0.04f),
                        Color.White.copy(alpha = 0.05f),
                        Color.Black.copy(alpha = 0.18f)
                    ),
                    startX = cx - boutHalfW,
                    endX = cx + boutHalfW
                ),
                topLeft = Offset(cx - boutHalfW, crownTopY),
                size = Size(boutHalfW * 2f, crownToNut)
            )
            val grainOffsets = floatArrayOf(-0.78f, -0.58f, -0.39f, -0.21f, -0.06f, 0.08f, 0.23f, 0.41f, 0.60f, 0.79f)
            for ((idx, frac) in grainOffsets.withIndex()) {
                val gx = cx + boutHalfW * frac
                val sway = boutHalfW * 0.045f * (if (idx % 2 == 0) 1f else -1f)
                val grainPath = Path().apply {
                    moveTo(gx, crownTopY)
                    cubicTo(
                        gx + sway, crownTopY + crownToNut * 0.33f,
                        gx - sway * 0.8f, crownTopY + crownToNut * 0.68f,
                        gx + sway * 0.3f, nutY
                    )
                }
                drawPath(
                    path = grainPath,
                    color = if (idx % 3 == 0) {
                        HEADSTOCK_PURFLING_MAPLE.copy(alpha = 0.07f)
                    } else {
                        Color.Black.copy(alpha = 0.14f)
                    },
                    style = Stroke(width = 1.dp.toPx())
                )
            }
            // Inner warm maple/ivory purfling bevel stroke inset along the wood rim
            drawPath(
                path = woodPath,
                color = HEADSTOCK_PURFLING_MAPLE.copy(alpha = 0.62f),
                style = Stroke(width = 3.dp.toPx(), join = StrokeJoin.Round)
            )
        }
        // Crisp dark outer luthier edge stroke + warm 1.5dp maple purfling highlight
        val purflingInsetPath = buildLuthierHeadstockPath(
            isClassical = isClassical,
            cx = cx,
            crownTopY = crownTopY + 2.dp.toPx(),
            shoulderY = shoulderY + 1.5.dp.toPx(),
            lowerBoutY = lowerBoutY - 1.dp.toPx(),
            nutY = nutY - 1.5.dp.toPx(),
            crownToNut = (crownToNut - 3.5.dp.toPx()).coerceAtLeast(10f),
            upperBoutHalfW = (upperBoutHalfW - 2.2.dp.toPx()).coerceAtLeast(4f),
            boutHalfW = (boutHalfW - 2.2.dp.toPx()).coerceAtLeast(4f),
            waistHalfW = (waistHalfW - 2.2.dp.toPx()).coerceAtLeast(4f),
            nutHalfW = (nutHalfW - 2.0.dp.toPx()).coerceAtLeast(4f)
        )
        drawPath(
            path = purflingInsetPath,
            color = HEADSTOCK_PURFLING_MAPLE.copy(alpha = 0.55f),
            style = Stroke(width = 1.5.dp.toPx(), join = StrokeJoin.Round)
        )
        drawPath(
            path = woodPath,
            color = HEADSTOCK_OUTER_RIM,
            style = Stroke(width = 1.8.dp.toPx(), join = StrokeJoin.Round)
        )

        // 6. Delicate 5-Petal Sakura Mother-of-Pearl Inlay + "SAKURA" Crown Crest
        val sakuraCenterY = crownTopY + crownToNut * 0.105f
        val petalLen = (headW * 0.036f).coerceIn(3.5.dp.toPx(), 6.5.dp.toPx())
        drawSakuraCrownInlay(center = Offset(cx, sakuraCenterY), petalLength = petalLen)
        val brandTextSize = (headW * 0.045f).coerceIn(6.5.dp.toPx(), 10.5.dp.toPx())
        brandPaint.textSize = brandTextSize
        brandPaint.color = PEARLOID_CREAM.copy(alpha = 0.80f).toArgb()
        drawContext.canvas.nativeCanvas.drawText(
            "SAKURA",
            cx,
            sakuraCenterY + petalLen + brandTextSize * 1.12f,
            brandPaint
        )

        // 7. Headstock Face Hardware: Classical Recessed Twin Slots + Rollers vs Acoustic Hex Bushings + Coiled Posts
        val postCenters = LinkedHashMap<Int, Offset>(6)
        val postWrapRadius = (headW * 0.031f).coerceIn(3.6.dp.toPx(), 6.4.dp.toPx())

        if (isClassical) {
            val slotW = boutHalfW * 0.30f
            val slotTop = postRowYs[0] - crownToNut * 0.10f
            val slotBottom = postRowYs[2] + crownToNut * 0.10f
            val slotH = slotBottom - slotTop
            val slotCenterOffset = boutHalfW * 0.44f
            val slotCorner = CornerRadius(slotW * 0.48f, slotW * 0.48f)

            for (side in -1..1 step 2) {
                val slotCenterX = cx + side * slotCenterOffset
                val slotLeft = slotCenterX - slotW * 0.5f
                // Deep recessed wood bevel wall
                drawRoundRect(
                    color = HEADSTOCK_SLOT_RECESS,
                    topLeft = Offset(slotLeft - 1.5.dp.toPx(), slotTop - 1.5.dp.toPx()),
                    size = Size(slotW + 3.dp.toPx(), slotH + 3.dp.toPx()),
                    cornerRadius = CornerRadius(slotCorner.x + 1.5.dp.toPx(), slotCorner.y + 1.5.dp.toPx())
                )
                // Cut-through slot aperture showing light card surface with inner shadow
                drawRoundRect(
                    brush = Brush.horizontalGradient(
                        colors = listOf(
                            HEADSTOCK_SLOT_INNER,
                            Color(0xFFDAD5CE),
                            Color(0xFFECE8E1),
                            HEADSTOCK_SLOT_INNER
                        ),
                        startX = slotLeft,
                        endX = slotLeft + slotW
                    ),
                    topLeft = Offset(slotLeft, slotTop),
                    size = Size(slotW, slotH),
                    cornerRadius = slotCorner
                )
                drawRoundRect(
                    color = Color.Black.copy(alpha = 0.55f),
                    topLeft = Offset(slotLeft, slotTop),
                    size = Size(slotW, slotH),
                    cornerRadius = slotCorner,
                    style = Stroke(width = 1.4.dp.toPx())
                )

                // 3 Horizontal Ivory Pearloid Rollers per slot with wound string coils
                val rollerH = (headH * 0.036f).coerceIn(6.dp.toPx(), 10.dp.toPx())
                for (row in 0..2) {
                    val ry = postRowYs[row]
                    val strNum = if (side < 0) leftStrings[row] else rightStrings[row]
                    drawRoundRect(
                        brush = Brush.verticalGradient(
                            colors = listOf(PEARLOID_SHADE, PEARLOID_LIGHT, PEARLOID_CREAM, PEARLOID_SHADE),
                            startY = ry - rollerH * 0.5f,
                            endY = ry + rollerH * 0.5f
                        ),
                        topLeft = Offset(slotLeft + 1.dp.toPx(), ry - rollerH * 0.5f),
                        size = Size((slotW - 2.dp.toPx()).coerceAtLeast(2f), rollerH),
                        cornerRadius = CornerRadius(2.dp.toPx(), 2.dp.toPx())
                    )
                    drawRoundRect(
                        color = PEARLOID_BORDER.copy(alpha = 0.65f),
                        topLeft = Offset(slotLeft + 1.dp.toPx(), ry - rollerH * 0.5f),
                        size = Size((slotW - 2.dp.toPx()).coerceAtLeast(2f), rollerH),
                        cornerRadius = CornerRadius(2.dp.toPx(), 2.dp.toPx()),
                        style = Stroke(width = 0.8.dp.toPx())
                    )
                    // Realistic wound string coils wrapped around the roller barrel
                    val coilColor = when {
                        strNum == activeString -> GuitarTheme.teal
                        tunedStrings.contains(strNum) -> GuitarTheme.mint
                        strNum >= 4 -> WOUND_STRING_SILVER
                        else -> NYLON_STRING_PEARL
                    }
                    val wrapCenterX = slotCenterX - side * (slotW * 0.08f)
                    for (coilIdx in -1..1) {
                        val cxCoil = wrapCenterX + coilIdx * 2.1.dp.toPx()
                        drawLine(
                            color = coilColor,
                            start = Offset(cxCoil, ry - rollerH * 0.52f),
                            end = Offset(cxCoil, ry + rollerH * 0.52f),
                            strokeWidth = 1.6.dp.toPx(),
                            cap = StrokeCap.Round
                        )
                    }
                    postCenters[strNum] = Offset(wrapCenterX, ry)
                }
            }
        } else {
            val hexRadius = postWrapRadius * 1.48f
            val capstanRadius = postWrapRadius * 0.64f
            for (row in 0..2) {
                val ry = postRowYs[row]
                val postHalfX = edgeHalfWidthAt(ry) * 0.50f
                for (side in -1..1 step 2) {
                    val strNum = if (side < 0) leftStrings[row] else rightStrings[row]
                    val pCenter = Offset(cx + side * postHalfX, ry)
                    postCenters[strNum] = pCenter

                    // Subtle shadow on mahogany face
                    drawCircle(
                        color = Color.Black.copy(alpha = 0.30f),
                        radius = hexRadius + 1.2.dp.toPx(),
                        center = Offset(pCenter.x, pCenter.y + 1.2.dp.toPx())
                    )
                    // Hexagonal chrome washer bushing
                    val hexPath = buildHexagonPath(center = pCenter, radius = hexRadius)
                    drawPath(
                        path = hexPath,
                        brush = Brush.linearGradient(
                            colors = listOf(CHROME_SPECULAR, CHROME_MID, CHROME_SHADOW),
                            start = Offset(pCenter.x - hexRadius, pCenter.y - hexRadius),
                            end = Offset(pCenter.x + hexRadius, pCenter.y + hexRadius)
                        )
                    )
                    drawPath(
                        path = hexPath,
                        color = CHROME_OUTLINE,
                        style = Stroke(width = 1.dp.toPx(), join = StrokeJoin.Round)
                    )
                    // Coiled bronze/silver string winding ring around the capstan post
                    val coilColor = when {
                        strNum == activeString -> GuitarTheme.teal
                        tunedStrings.contains(strNum) -> GuitarTheme.mint
                        strNum >= 3 -> WOUND_STRING_BRONZE
                        else -> PLAIN_STRING_STEEL
                    }
                    drawCircle(
                        color = coilColor,
                        radius = postWrapRadius,
                        center = pCenter,
                        style = Stroke(width = (postWrapRadius - capstanRadius + 1.2.dp.toPx()).coerceAtLeast(1.6.dp.toPx()))
                    )
                    // Split chrome capstan post top
                    drawCircle(
                        brush = Brush.radialGradient(
                            colors = listOf(CHROME_SPECULAR, CHROME_MID, CHROME_SHADOW),
                            center = Offset(pCenter.x - capstanRadius * 0.3f, pCenter.y - capstanRadius * 0.3f),
                            radius = capstanRadius * 1.35f
                        ),
                        radius = capstanRadius,
                        center = pCenter
                    )
                    drawCircle(
                        color = CHROME_OUTLINE,
                        radius = capstanRadius,
                        center = pCenter,
                        style = Stroke(width = 0.8.dp.toPx())
                    )
                    // Center split string slot across capstan post
                    drawLine(
                        color = HEADSTOCK_OUTER_RIM.copy(alpha = 0.78f),
                        start = Offset(pCenter.x - capstanRadius * 0.65f, pCenter.y - capstanRadius * 0.35f),
                        end = Offset(pCenter.x + capstanRadius * 0.65f, pCenter.y + capstanRadius * 0.35f),
                        strokeWidth = 1.1.dp.toPx(),
                        cap = StrokeCap.Round
                    )
                }
            }
        }

        // 8. Grooved Ivory Bone Nut (drawn before strings so strings seat cleanly into the 6 notches)
        val nutH = (headH * 0.032f).coerceIn(5.5.dp.toPx(), 8.dp.toPx())
        val nutTop = nutY - nutH * 0.5f
        drawRoundRect(
            color = Color.Black.copy(alpha = 0.28f),
            topLeft = Offset(cx - nutHalfW, nutTop + 1.4.dp.toPx()),
            size = Size(nutHalfW * 2f, nutH),
            cornerRadius = CornerRadius(2.2.dp.toPx(), 2.2.dp.toPx())
        )
        drawRoundRect(
            brush = Brush.verticalGradient(
                colors = listOf(BONE_NUT_TOP, BONE_NUT_MID, BONE_NUT_SHADE),
                startY = nutTop,
                endY = nutTop + nutH
            ),
            topLeft = Offset(cx - nutHalfW, nutTop),
            size = Size(nutHalfW * 2f, nutH),
            cornerRadius = CornerRadius(2.2.dp.toPx(), 2.2.dp.toPx())
        )
        drawRoundRect(
            color = PEARLOID_BORDER.copy(alpha = 0.7f),
            topLeft = Offset(cx - nutHalfW, nutTop),
            size = Size(nutHalfW * 2f, nutH),
            cornerRadius = CornerRadius(2.2.dp.toPx(), 2.2.dp.toPx()),
            style = Stroke(width = 1.dp.toPx())
        )

        // 9. Six Strings with Euclidean Tangential Post Alignment, Nut Slots & Active Glow
        val gaugeDp = floatArrayOf(2.4f, 2.05f, 1.75f, 1.48f, 1.18f, 0.98f)
        for (stringNum in 6 downTo 1) {
            val laneIdx = 6 - stringNum // 0 (String 6 left) .. 5 (String 1 right)
            val laneFrac = laneIdx / 5f
            val nutSpan = nutHalfW * 0.80f
            val neckSpan = neckHalfW * 0.80f
            val nutX = (cx - nutSpan) + (nutSpan * 2f) * laneFrac
            val bottomX = (cx - neckSpan) + (neckSpan * 2f) * laneFrac

            // Precision nut groove notch under each string
            drawLine(
                color = Color(0xFF6B5B45).copy(alpha = 0.75f),
                start = Offset(nutX, nutTop + 0.6.dp.toPx()),
                end = Offset(nutX, nutTop + nutH - 0.6.dp.toPx()),
                strokeWidth = (gaugeDp[laneIdx] + 0.8f).dp.toPx(),
                cap = StrokeCap.Round
            )

            val pCenter = postCenters[stringNum] ?: Offset(nutX, postRowYs[0])
            val postArrival = if (isClassical) {
                Offset(pCenter.x, pCenter.y + 1.5.dp.toPx())
            } else {
                // Exact Euclidean tangent point on the inner (center-facing) side of the capstan winding ring
                val dx = nutX - pCenter.x
                val dy = nutY - pCenter.y
                val dist = hypot(dx, dy)
                if (dist > postWrapRadius * 1.05f) {
                    val baseAngle = atan2(dy.toDouble(), dx.toDouble())
                    val offsetAngle = acos((postWrapRadius / dist).coerceIn(0f, 0.95f).toDouble())
                    val tangentAngle = if (stringNum >= 4) baseAngle - offsetAngle else baseAngle + offsetAngle
                    Offset(
                        x = pCenter.x + (cos(tangentAngle) * postWrapRadius).toFloat(),
                        y = pCenter.y + (sin(tangentAngle) * postWrapRadius).toFloat()
                    )
                } else {
                    val sign = if (stringNum >= 4) 1f else -1f
                    Offset(pCenter.x + sign * postWrapRadius, pCenter.y)
                }
            }

            val isSelected = stringNum == activeString
            val isTuned = tunedStrings.contains(stringNum)
            val baseStringColor = when {
                isSelected && isTuned -> GuitarTheme.mint
                isSelected -> Color(0xFF2DD4BF)
                isTuned -> GuitarTheme.mint.copy(alpha = 0.92f)
                isClassical -> if (stringNum >= 4) WOUND_STRING_SILVER else NYLON_STRING_PEARL
                else -> if (stringNum >= 3) WOUND_STRING_BRONZE else PLAIN_STRING_STEEL
            }
            val thicknessPx = gaugeDp[laneIdx].dp.toPx()

            // Glowing halo underneath active string
            if (isSelected) {
                val glowColor = if (isTuned) GuitarTheme.mint else GuitarTheme.teal
                drawLine(
                    color = glowColor.copy(alpha = 0.36f),
                    start = Offset(bottomX, viewBottom),
                    end = Offset(nutX, nutY),
                    strokeWidth = thicknessPx + 5.dp.toPx(),
                    cap = StrokeCap.Round
                )
                drawLine(
                    color = glowColor.copy(alpha = 0.34f),
                    start = Offset(nutX, nutY),
                    end = postArrival,
                    strokeWidth = thicknessPx + 4.5.dp.toPx(),
                    cap = StrokeCap.Round
                )
            }

            // Subtle string shadow onto fretboard & headstock
            drawLine(
                color = Color.Black.copy(alpha = 0.25f),
                start = Offset(bottomX + 0.8.dp.toPx(), viewBottom),
                end = Offset(nutX + 0.8.dp.toPx(), nutY),
                strokeWidth = thicknessPx
            )
            drawLine(
                color = Color.Black.copy(alpha = 0.22f),
                start = Offset(nutX + 0.8.dp.toPx(), nutY),
                end = Offset(postArrival.x + 0.8.dp.toPx(), postArrival.y),
                strokeWidth = thicknessPx * 0.92f
            )

            // Crisp metallic/nylon string core
            drawLine(
                color = baseStringColor,
                start = Offset(bottomX, viewBottom),
                end = Offset(nutX, nutY),
                strokeWidth = thicknessPx,
                cap = StrokeCap.Butt
            )
            drawLine(
                color = baseStringColor,
                start = Offset(nutX, nutY),
                end = postArrival,
                strokeWidth = thicknessPx * 0.94f,
                cap = StrokeCap.Round
            )
        }

        // 10. Crystal-Clear Interactive String Callout Badges (Left: D4, D5, D6 | Right: D3, D2, D1)
        for ((stringNum, center) in computedBadges) {
            val isSelected = stringNum == activeString
            val isTuned = tunedStrings.contains(stringNum)
            val isLiveInTune = isSelected && isSignalPresent && abs(smoothedCents) <= IN_TUNE_THRESHOLD_CENTS
            val effectiveTuned = isTuned || isLiveInTune

            val fill = when {
                isSelected && effectiveTuned -> GuitarTheme.mint
                isSelected -> GuitarTheme.teal
                isTuned -> GuitarTheme.mintSoft
                else -> Color.White
            }
            val lipColor = when {
                isSelected && effectiveTuned -> GuitarTheme.primaryDeep
                isSelected -> Color(0xFF0F766E)
                isTuned -> GuitarTheme.mint.copy(alpha = 0.45f)
                else -> GuitarTheme.lip
            }
            val borderColor = when {
                isSelected && effectiveTuned -> GuitarTheme.primaryDeep
                isSelected -> Color(0xFF0F766E)
                isTuned -> GuitarTheme.mint
                else -> GuitarTheme.borderStrong
            }
            val noteTextColor = when {
                isSelected -> Color.White
                isTuned -> GuitarTheme.primaryDeep
                else -> GuitarTheme.ink
            }
            val tagTextColor = when {
                isSelected -> Color.White.copy(alpha = 0.86f)
                isTuned -> GuitarTheme.mint
                else -> GuitarTheme.inkSecondary
            }

            // Active glow halo & directional peg-rotation coaching arc + arrowhead
            if (isSelected) {
                val haloColor = when {
                    effectiveTuned -> GuitarTheme.mint
                    isSignalPresent && smoothedCents < -IN_TUNE_THRESHOLD_CENTS -> GuitarTheme.gold
                    isSignalPresent && smoothedCents > IN_TUNE_THRESHOLD_CENTS -> GuitarTheme.coralRose
                    else -> GuitarTheme.teal
                }
                drawCircle(
                    color = haloColor.copy(alpha = 0.16f),
                    radius = btnRadius + 4.5.dp.toPx(),
                    center = center
                )

                if (isSignalPresent && abs(smoothedCents) > IN_TUNE_THRESHOLD_CENTS) {
                    val needTighten = smoothedCents < 0.0
                    // Left bank (D4..D6): CCW tightens, CW loosens. Right bank (D3..D1): CW tightens, CCW loosens.
                    val isLeftBank = stringNum >= 4
                    val counterClockwise = if (needTighten) isLeftBank else !isLeftBank
                    val arcColor = if (needTighten) GuitarTheme.gold else GuitarTheme.coralRose
                    drawPegRotationArrowArc(
                        center = center,
                        radius = btnRadius + 5.2.dp.toPx(),
                        counterClockwise = counterClockwise,
                        color = arcColor
                    )
                }
            }

            // Tactile 3D bottom lip + crisp badge face + border ring
            drawCircle(
                color = lipColor,
                radius = btnRadius,
                center = Offset(center.x, center.y + 1.8.dp.toPx())
            )
            drawCircle(
                color = fill,
                radius = btnRadius,
                center = center
            )
            drawCircle(
                color = borderColor,
                radius = btnRadius,
                center = center,
                style = Stroke(width = if (isSelected || isTuned) 2.dp.toPx() else 1.4.dp.toPx())
            )

            // Bold Note Letter (E, A, D, G, B, E / F♯) + subtle string tag (D6..D1)
            val noteLetter = Pitch.letter(tuning.midiForString(stringNum))
            val noteSizePx = btnRadius * (if (noteLetter.length > 1) 0.72f else 0.82f)
            notePaint.textSize = noteSizePx
            notePaint.color = noteTextColor.toArgb()
            val noteFm = notePaint.fontMetrics
            val noteCenterY = center.y - btnRadius * 0.16f
            val noteBaselineY = noteCenterY - (noteFm.ascent + noteFm.descent) * 0.5f
            drawContext.canvas.nativeCanvas.drawText(
                noteLetter,
                center.x,
                noteBaselineY,
                notePaint
            )

            val tagSizePx = (btnRadius * 0.40f).coerceAtLeast(8.dp.toPx())
            tagPaint.textSize = tagSizePx
            tagPaint.color = tagTextColor.toArgb()
            val tagFm = tagPaint.fontMetrics
            val tagCenterY = center.y + btnRadius * 0.50f
            val tagBaselineY = tagCenterY - (tagFm.ascent + tagFm.descent) * 0.5f
            drawContext.canvas.nativeCanvas.drawText(
                "D$stringNum",
                center.x,
                tagBaselineY,
                tagPaint
            )

            // Emerald tuned badge with crisp vector checkmark at top-right corner
            if (effectiveTuned) {
                val checkRadius = (btnRadius * 0.34f).coerceIn(6.5.dp.toPx(), 9.dp.toPx())
                val checkCenter = Offset(
                    x = center.x + btnRadius * 0.70f,
                    y = center.y - btnRadius * 0.70f
                )
                drawCircle(
                    color = Color.White,
                    radius = checkRadius + 1.3.dp.toPx(),
                    center = checkCenter
                )
                drawCircle(
                    color = GuitarTheme.mint,
                    radius = checkRadius,
                    center = checkCenter
                )
                val checkPath = Path().apply {
                    moveTo(checkCenter.x - checkRadius * 0.42f, checkCenter.y + checkRadius * 0.02f)
                    lineTo(checkCenter.x - checkRadius * 0.10f, checkCenter.y + checkRadius * 0.34f)
                    lineTo(checkCenter.x + checkRadius * 0.46f, checkCenter.y - checkRadius * 0.30f)
                }
                drawPath(
                    path = checkPath,
                    color = Color.White,
                    style = Stroke(
                        width = (checkRadius * 0.26f).coerceAtLeast(1.4.dp.toPx()),
                        cap = StrokeCap.Round,
                        join = StrokeJoin.Round
                    )
                )
            }
        }
    }
}

private fun buildLuthierHeadstockPath(
    isClassical: Boolean,
    cx: Float,
    crownTopY: Float,
    shoulderY: Float,
    lowerBoutY: Float,
    nutY: Float,
    crownToNut: Float,
    upperBoutHalfW: Float,
    boutHalfW: Float,
    waistHalfW: Float,
    nutHalfW: Float
): Path {
    return Path().apply {
        moveTo(cx - nutHalfW, nutY)
        // Left graceful S-curve waist flaring from bone nut into lower headstock bout
        cubicTo(
            cx - waistHalfW * 0.94f, nutY - crownToNut * 0.06f,
            cx - boutHalfW * 1.01f, lowerBoutY + crownToNut * 0.07f,
            cx - boutHalfW, lowerBoutY
        )
        lineTo(cx - upperBoutHalfW, shoulderY)

        if (isClassical) {
            // Spanish double-arch classical crown crest
            quadraticTo(
                cx - upperBoutHalfW * 0.96f, crownTopY + crownToNut * 0.024f,
                cx - upperBoutHalfW * 0.54f, crownTopY + crownToNut * 0.036f
            )
            cubicTo(
                cx - upperBoutHalfW * 0.30f, crownTopY + crownToNut * 0.040f,
                cx - upperBoutHalfW * 0.16f, crownTopY,
                cx, crownTopY
            )
            cubicTo(
                cx + upperBoutHalfW * 0.16f, crownTopY,
                cx + upperBoutHalfW * 0.30f, crownTopY + crownToNut * 0.040f,
                cx + upperBoutHalfW * 0.54f, crownTopY + crownToNut * 0.036f
            )
            quadraticTo(
                cx + upperBoutHalfW * 0.96f, crownTopY + crownToNut * 0.024f,
                cx + upperBoutHalfW, shoulderY
            )
        } else {
            // Dreadnought / Taylor sculpted open-book acoustic crown crest
            quadraticTo(
                cx - upperBoutHalfW * 0.98f, crownTopY + crownToNut * 0.005f,
                cx - upperBoutHalfW * 0.52f, crownTopY
            )
            cubicTo(
                cx - upperBoutHalfW * 0.24f, crownTopY - crownToNut * 0.004f,
                cx - upperBoutHalfW * 0.14f, crownTopY + crownToNut * 0.042f,
                cx, crownTopY + crownToNut * 0.042f
            )
            cubicTo(
                cx + upperBoutHalfW * 0.14f, crownTopY + crownToNut * 0.042f,
                cx + upperBoutHalfW * 0.24f, crownTopY - crownToNut * 0.004f,
                cx + upperBoutHalfW * 0.52f, crownTopY
            )
            quadraticTo(
                cx + upperBoutHalfW * 0.98f, crownTopY + crownToNut * 0.005f,
                cx + upperBoutHalfW, shoulderY
            )
        }

        lineTo(cx + boutHalfW, lowerBoutY)
        // Right graceful S-curve waist tapering back into bone nut
        cubicTo(
            cx + boutHalfW * 1.01f, lowerBoutY + crownToNut * 0.07f,
            cx + waistHalfW * 0.94f, nutY - crownToNut * 0.06f,
            cx + nutHalfW, nutY
        )
        close()
    }
}

private fun DrawScope.drawAcousticSideHardware(
    cx: Float,
    postRowYs: FloatArray,
    edgeHalfWidthAt: (Float) -> Float,
    collar1W: Float,
    collar2W: Float,
    shaftLen: Float,
    keyHalfW: Float,
    keyHalfH: Float
) {
    val collar1H = (keyHalfH * 0.80f).coerceAtLeast(8.dp.toPx())
    val collar2H = (keyHalfH * 0.54f).coerceAtLeast(5.5.dp.toPx())
    val shaftHalfH = (keyHalfH * 0.20f).coerceAtLeast(2.1.dp.toPx())

    for (ry in postRowYs) {
        val edgeHW = edgeHalfWidthAt(ry)
        for (side in -1..1 step 2) {
            val baseInnerX = cx + side * (edgeHW - 1.5.dp.toPx())
            val c1Left = if (side < 0) baseInnerX - collar1W else baseInnerX
            val c2Base = baseInnerX + side * collar1W
            val c2Left = if (side < 0) c2Base - collar2W else c2Base
            val shaftStart = c2Base + side * collar2W
            val shaftEnd = shaftStart + side * shaftLen

            // Tapered chrome spindle shaft
            val shaftPath = Path().apply {
                moveTo(shaftStart, ry - shaftHalfH)
                lineTo(shaftEnd, ry - shaftHalfH * 0.76f)
                lineTo(shaftEnd, ry + shaftHalfH * 0.76f)
                lineTo(shaftStart, ry + shaftHalfH)
                close()
            }
            drawPath(
                path = shaftPath,
                brush = Brush.verticalGradient(
                    colors = listOf(CHROME_SHADOW, CHROME_SPECULAR, CHROME_MID, CHROME_SHADOW),
                    startY = ry - shaftHalfH,
                    endY = ry + shaftHalfH
                )
            )
            drawPath(
                path = shaftPath,
                color = CHROME_OUTLINE,
                style = Stroke(width = 0.8.dp.toPx())
            )

            // Stepped brushed-metal gear collars
            drawRoundRect(
                brush = Brush.verticalGradient(
                    colors = listOf(CHROME_SHADOW, CHROME_SPECULAR, CHROME_MID, CHROME_SHADOW),
                    startY = ry - collar1H * 0.5f,
                    endY = ry + collar1H * 0.5f
                ),
                topLeft = Offset(c1Left, ry - collar1H * 0.5f),
                size = Size(collar1W, collar1H),
                cornerRadius = CornerRadius(1.5.dp.toPx(), 1.5.dp.toPx())
            )
            drawRoundRect(
                color = CHROME_OUTLINE,
                topLeft = Offset(c1Left, ry - collar1H * 0.5f),
                size = Size(collar1W, collar1H),
                cornerRadius = CornerRadius(1.5.dp.toPx(), 1.5.dp.toPx()),
                style = Stroke(width = 0.8.dp.toPx())
            )
            drawRoundRect(
                brush = Brush.verticalGradient(
                    colors = listOf(CHROME_MID, CHROME_SPECULAR, CHROME_SHADOW),
                    startY = ry - collar2H * 0.5f,
                    endY = ry + collar2H * 0.5f
                ),
                topLeft = Offset(c2Left, ry - collar2H * 0.5f),
                size = Size(collar2W, collar2H),
                cornerRadius = CornerRadius(1.2.dp.toPx(), 1.2.dp.toPx())
            )

            // Sculpted Grover/Taylor Tulip Chrome Tuning Key
            val keyCenterX = shaftEnd + side * (keyHalfW * 0.82f)
            val tulipPath = buildTulipKeyPath(
                centerX = keyCenterX,
                centerY = ry,
                halfW = keyHalfW,
                halfH = keyHalfH,
                side = side
            )
            drawPath(
                path = tulipPath,
                brush = Brush.verticalGradient(
                    colors = listOf(CHROME_SPECULAR, CHROME_MID, CHROME_SHADOW, CHROME_MID),
                    startY = ry - keyHalfH,
                    endY = ry + keyHalfH
                )
            )
            drawPath(
                path = tulipPath,
                color = CHROME_OUTLINE,
                style = Stroke(width = 1.dp.toPx(), join = StrokeJoin.Round)
            )
            // Specular highlight curve inside the tulip wing
            drawLine(
                color = Color.White.copy(alpha = 0.72f),
                start = Offset(keyCenterX + side * (keyHalfW * 0.16f), ry - keyHalfH * 0.58f),
                end = Offset(keyCenterX + side * (keyHalfW * 0.16f), ry + keyHalfH * 0.58f),
                strokeWidth = 1.2.dp.toPx(),
                cap = StrokeCap.Round
            )
        }
    }
}

private fun buildTulipKeyPath(
    centerX: Float,
    centerY: Float,
    halfW: Float,
    halfH: Float,
    side: Int
): Path {
    val s = side.toFloat()
    val innerX = centerX - s * halfW * 0.88f
    val waistX = centerX - s * halfW * 0.42f
    val lobePeakX = centerX + s * halfW * 0.78f
    val outerMidX = centerX + s * halfW
    val outerDipX = centerX + s * halfW * 0.84f

    return Path().apply {
        // Start at inner neck top where shaft meets button collar
        moveTo(innerX, centerY - halfH * 0.24f)
        // Flare smoothly upward into upper tulip petal
        cubicTo(
            waistX, centerY - halfH * 0.34f,
            centerX - s * halfW * 0.15f, centerY - halfH * 1.02f,
            lobePeakX, centerY - halfH * 0.94f
        )
        // Sculpted outer tulip crown with gentle center kidney contour
        cubicTo(
            outerMidX, centerY - halfH * 0.72f,
            outerDipX, centerY - halfH * 0.24f,
            outerDipX, centerY
        )
        cubicTo(
            outerDipX, centerY + halfH * 0.24f,
            outerMidX, centerY + halfH * 0.72f,
            lobePeakX, centerY + halfH * 0.94f
        )
        // Taper back from lower tulip petal into inner neck bottom
        cubicTo(
            centerX - s * halfW * 0.15f, centerY + halfH * 1.02f,
            waistX, centerY + halfH * 0.34f,
            innerX, centerY + halfH * 0.24f
        )
        close()
    }
}

private fun DrawScope.drawClassicalSideHardware(
    cx: Float,
    postRowYs: FloatArray,
    edgeHalfWidthAt: (Float) -> Float,
    plateW: Float,
    shaftLen: Float,
    btnHalfW: Float,
    btnHalfH: Float,
    headH: Float
) {
    val platePadY = headH * 0.048f
    val topY = postRowYs[0] - platePadY
    val botY = postRowYs[2] + platePadY

    // Engraved gold/brass side plates along outer edges
    for (side in -1..1 step 2) {
        val s = side.toFloat()
        val topInnerX = cx + s * (edgeHalfWidthAt(topY) - 1.2.dp.toPx())
        val botInnerX = cx + s * (edgeHalfWidthAt(botY) - 1.2.dp.toPx())
        val topOuterX = topInnerX + s * plateW
        val botOuterX = botInnerX + s * plateW

        val platePath = Path().apply {
            moveTo(topInnerX, topY + plateW * 0.5f)
            quadraticTo((topInnerX + topOuterX) * 0.5f, topY - plateW * 0.25f, topOuterX, topY + plateW * 0.5f)
            lineTo(botOuterX, botY - plateW * 0.5f)
            quadraticTo((botInnerX + botOuterX) * 0.5f, botY + plateW * 0.25f, botInnerX, botY - plateW * 0.5f)
            close()
        }
        drawPath(
            path = platePath,
            brush = Brush.verticalGradient(
                colors = listOf(BRASS_HIGHLIGHT, BRASS_GOLD, BRASS_DEEP, BRASS_GOLD, BRASS_HIGHLIGHT),
                startY = topY,
                endY = botY
            )
        )
        drawPath(
            path = platePath,
            color = BRASS_DEEP,
            style = Stroke(width = 0.9.dp.toPx(), join = StrokeJoin.Round)
        )

        // Engraved scrollwork mounting screw dots along the brass side plate
        val midY01 = (postRowYs[0] + postRowYs[1]) * 0.5f
        val midY12 = (postRowYs[1] + postRowYs[2]) * 0.5f
        for (dotY in floatArrayOf(topY + plateW * 0.7f, midY01, midY12, botY - plateW * 0.7f)) {
            val dotX = cx + s * (edgeHalfWidthAt(dotY) - 1.2.dp.toPx() + plateW * 0.5f)
            drawCircle(
                color = BRASS_DEEP,
                radius = 1.1.dp.toPx(),
                center = Offset(dotX, dotY)
            )
        }
    }

    // Brass shafts + Sculpted Ivory Pearloid Oval Tuning Buttons
    val shaftHalfH = (btnHalfH * 0.19f).coerceAtLeast(2.dp.toPx())
    for (ry in postRowYs) {
        val edgeHW = edgeHalfWidthAt(ry)
        for (side in -1..1 step 2) {
            val s = side.toFloat()
            val shaftStart = cx + s * (edgeHW - 1.2.dp.toPx() + plateW)
            val shaftEnd = shaftStart + s * shaftLen

            drawLine(
                color = BRASS_DEEP,
                start = Offset(shaftStart, ry),
                end = Offset(shaftEnd, ry),
                strokeWidth = shaftHalfH * 2.1f,
                cap = StrokeCap.Butt
            )
            drawLine(
                color = BRASS_HIGHLIGHT,
                start = Offset(shaftStart, ry - shaftHalfH * 0.35f),
                end = Offset(shaftEnd, ry - shaftHalfH * 0.35f),
                strokeWidth = shaftHalfH * 0.85f,
                cap = StrokeCap.Butt
            )

            // Brass collar ring at button base
            val collarW = (plateW * 0.55f).coerceAtLeast(2.dp.toPx())
            val collarLeft = if (side < 0) shaftEnd - collarW else shaftEnd
            drawRoundRect(
                color = BRASS_GOLD,
                topLeft = Offset(collarLeft, ry - shaftHalfH * 1.45f),
                size = Size(collarW, shaftHalfH * 2.9f),
                cornerRadius = CornerRadius(1.dp.toPx(), 1.dp.toPx())
            )

            // Ivory pearloid oval tuning button
            val btnCenterX = shaftEnd + s * (btnHalfW * 0.88f)
            val ovalTopLeft = Offset(btnCenterX - btnHalfW, ry - btnHalfH)
            val ovalSize = Size(btnHalfW * 2f, btnHalfH * 2f)
            drawOval(
                color = Color.Black.copy(alpha = 0.14f),
                topLeft = Offset(ovalTopLeft.x, ovalTopLeft.y + 1.5.dp.toPx()),
                size = ovalSize
            )
            drawOval(
                brush = Brush.verticalGradient(
                    colors = listOf(PEARLOID_LIGHT, PEARLOID_CREAM, PEARLOID_SHADE, PEARLOID_CREAM),
                    startY = ry - btnHalfH,
                    endY = ry + btnHalfH
                ),
                topLeft = ovalTopLeft,
                size = ovalSize
            )
            drawOval(
                color = PEARLOID_BORDER,
                topLeft = ovalTopLeft,
                size = ovalSize,
                style = Stroke(width = 1.dp.toPx())
            )
            // Pearlescent inner luster highlight + brass end screw
            drawOval(
                color = Color.White.copy(alpha = 0.65f),
                topLeft = Offset(btnCenterX - btnHalfW * 0.52f, ry - btnHalfH * 0.68f),
                size = Size(btnHalfW * 0.65f, btnHalfH * 0.85f)
            )
            drawCircle(
                color = BRASS_GOLD,
                radius = 1.3.dp.toPx(),
                center = Offset(btnCenterX + s * (btnHalfW * 0.15f), ry)
            )
        }
    }
}

private fun buildHexagonPath(center: Offset, radius: Float): Path {
    return Path().apply {
        for (i in 0..5) {
            val angle = (PI / 6.0) + i * (PI / 3.0)
            val px = center.x + (cos(angle) * radius).toFloat()
            val py = center.y + (sin(angle) * radius).toFloat()
            if (i == 0) moveTo(px, py) else lineTo(px, py)
        }
        close()
    }
}

private fun DrawScope.drawSakuraCrownInlay(center: Offset, petalLength: Float) {
    for (i in 0 until 5) {
        val baseAngle = -PI / 2.0 + i * (2.0 * PI / 5.0)
        val cosA = cos(baseAngle).toFloat()
        val sinA = sin(baseAngle).toFloat()
        val perpX = -sinA
        val perpY = cosA

        val tipDist = petalLength
        val baseDist = petalLength * 0.18f
        val sideSpan = petalLength * 0.42f
        val notchDist = petalLength * 0.84f

        val pBase = Offset(center.x + cosA * baseDist, center.y + sinA * baseDist)
        val pLeftCtrl = Offset(
            center.x + cosA * (tipDist * 0.62f) - perpX * sideSpan,
            center.y + sinA * (tipDist * 0.62f) - perpY * sideSpan
        )
        val pLeftTip = Offset(
            center.x + cosA * tipDist - perpX * (sideSpan * 0.28f),
            center.y + sinA * tipDist - perpY * (sideSpan * 0.28f)
        )
        val pNotch = Offset(center.x + cosA * notchDist, center.y + sinA * notchDist)
        val pRightTip = Offset(
            center.x + cosA * tipDist + perpX * (sideSpan * 0.28f),
            center.y + sinA * tipDist + perpY * (sideSpan * 0.28f)
        )
        val pRightCtrl = Offset(
            center.x + cosA * (tipDist * 0.62f) + perpX * sideSpan,
            center.y + sinA * (tipDist * 0.62f) + perpY * sideSpan
        )

        val petalPath = Path().apply {
            moveTo(pBase.x, pBase.y)
            quadraticTo(pLeftCtrl.x, pLeftCtrl.y, pLeftTip.x, pLeftTip.y)
            lineTo(pNotch.x, pNotch.y)
            lineTo(pRightTip.x, pRightTip.y)
            quadraticTo(pRightCtrl.x, pRightCtrl.y, pBase.x, pBase.y)
            close()
        }
        drawPath(path = petalPath, color = INLAY_SAKURA_PETAL.copy(alpha = 0.85f))
        drawPath(
            path = petalPath,
            color = INLAY_SAKURA_ACCENT.copy(alpha = 0.55f),
            style = Stroke(width = 0.6.dp.toPx())
        )
    }
    drawCircle(
        color = BRASS_HIGHLIGHT.copy(alpha = 0.9f),
        radius = (petalLength * 0.20f).coerceAtLeast(1.1.dp.toPx()),
        center = center
    )
}

private fun DrawScope.drawPegRotationArrowArc(
    center: Offset,
    radius: Float,
    counterClockwise: Boolean,
    color: Color
) {
    val startDeg = if (counterClockwise) -32f else -148f
    val sweepDeg = if (counterClockwise) -116f else 116f
    val endDeg = startDeg + sweepDeg
    val arcRect = Rect(center = center, radius = radius)

    drawArc(
        color = color,
        startAngle = startDeg,
        sweepAngle = sweepDeg,
        useCenter = false,
        topLeft = arcRect.topLeft,
        size = arcRect.size,
        style = Stroke(width = 2.8.dp.toPx(), cap = StrokeCap.Round)
    )

    val endRad = endDeg * (PI / 180.0)
    val tip = Offset(
        x = center.x + (cos(endRad) * radius).toFloat(),
        y = center.y + (sin(endRad) * radius).toFloat()
    )
    val dir = if (counterClockwise) -1.0 else 1.0
    val tangent = atan2(dir * cos(endRad), -dir * sin(endRad))
    val wingLen = 5.8.dp.toPx()
    val wingSpread = 0.56
    val headPath = Path().apply {
        moveTo(
            tip.x - (wingLen * cos(tangent - wingSpread)).toFloat(),
            tip.y - (wingLen * sin(tangent - wingSpread)).toFloat()
        )
        lineTo(tip.x, tip.y)
        lineTo(
            tip.x - (wingLen * cos(tangent + wingSpread)).toFloat(),
            tip.y - (wingLen * sin(tangent + wingSpread)).toFloat()
        )
    }
    drawPath(
        path = headPath,
        color = color,
        style = Stroke(width = 2.6.dp.toPx(), cap = StrokeCap.Round, join = StrokeJoin.Round)
    )
}

@Composable
private fun CentMeterGaugeComposable(
    noteLabel: String,
    currentHz: Double,
    smoothedCents: Double,
    displayCents: Double,
    isSignalPresent: Boolean,
    isInTune: Boolean,
    isListening: Boolean,
    micLevel: Float,
    compact: Boolean,
    modifier: Modifier = Modifier
) {
    val targetAngleDeg = if (isSignalPresent) {
        ((smoothedCents / MAX_METER_CENTS) * 72.0).toFloat().coerceIn(-75f, 75f)
    } else {
        0f
    }
    val animatedNeedleDeg by animateFloatAsState(
        targetValue = targetAngleDeg,
        animationSpec = tween(durationMillis = 90),
        label = "tunerNeedleAngle"
    )

    Box(modifier = modifier, contentAlignment = Alignment.BottomCenter) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val w = size.width
            val h = size.height
            // Keep the needle and arc above the pitch readout at every height.
            val pivot = Offset(w * 0.5f, h * (if (compact) 0.58f else 0.62f))
            val radius = minOf(w * 0.42f, h * (if (compact) 0.49f else 0.53f))

            // Background meter arc (-165° to -15°, centered at -90° top)
            val arcTopLeft = Offset(pivot.x - radius, pivot.y - radius)
            val arcSize = Size(radius * 2f, radius * 2f)

            drawArc(
                color = GuitarTheme.border,
                startAngle = 195f,
                sweepAngle = 150f,
                useCenter = false,
                topLeft = arcTopLeft,
                size = arcSize,
                style = Stroke(width = 10.dp.toPx(), cap = StrokeCap.Round)
            )

            // Green ±5 cents sweet-spot band around top (-90° / 270°)
            drawArc(
                color = GuitarTheme.mint.copy(alpha = 0.42f),
                startAngle = 261f,
                sweepAngle = 18f,
                useCenter = false,
                topLeft = arcTopLeft,
                size = arcSize,
                style = Stroke(width = 12.dp.toPx(), cap = StrokeCap.Round)
            )

            // Tick marks every 10 cents
            for (cent in -50..50 step 10) {
                val deg = 270f + (cent / 50f) * 75f
                val rad = deg * (PI / 180.0)
                val innerR = radius - if (cent == 0) 16.dp.toPx() else 10.dp.toPx()
                val outerR = radius + 4.dp.toPx()
                val p1 = Offset(
                    pivot.x + (cos(rad) * innerR).toFloat(),
                    pivot.y + (sin(rad) * innerR).toFloat()
                )
                val p2 = Offset(
                    pivot.x + (cos(rad) * outerR).toFloat(),
                    pivot.y + (sin(rad) * outerR).toFloat()
                )
                drawLine(
                    color = if (cent == 0) GuitarTheme.mint else GuitarTheme.inkMuted.copy(alpha = 0.45f),
                    start = p1,
                    end = p2,
                    strokeWidth = if (cent == 0) 3.dp.toPx() else 1.5.dp.toPx(),
                    cap = StrokeCap.Round
                )
            }

            // Needle
            val needleColor = when {
                !isSignalPresent -> GuitarTheme.inkMuted.copy(alpha = 0.55f)
                isInTune -> GuitarTheme.mint
                abs(displayCents) <= 18.0 -> GuitarTheme.gold
                else -> GuitarTheme.coralRose
            }
            val needleRad = (270f + animatedNeedleDeg) * (PI / 180.0)
            val tip = Offset(
                pivot.x + (cos(needleRad) * (radius - 6.dp.toPx())).toFloat(),
                pivot.y + (sin(needleRad) * (radius - 6.dp.toPx())).toFloat()
            )
            drawLine(
                color = needleColor,
                start = pivot,
                end = tip,
                strokeWidth = 4.dp.toPx(),
                cap = StrokeCap.Round
            )
            drawCircle(color = needleColor, radius = 7.dp.toPx(), center = pivot)
            drawCircle(color = Color.White, radius = 3.dp.toPx(), center = pivot)
        }

        Column(
            horizontalAlignment = Alignment.CenterHorizontally,
            modifier = Modifier.padding(bottom = if (compact) 2.dp else 6.dp)
        ) {
            Text(
                text = noteLabel,
                color = if (isSignalPresent && isInTune) GuitarTheme.mint else GuitarTheme.ink,
                fontSize = if (compact) 24.sp else 30.sp,
                fontWeight = FontWeight.Black
            )
            Text(
                text = when {
                    !isListening -> localized("Mic đang tắt", "Mic off")
                    isSignalPresent -> {
                        val sign = if (displayCents >= 0) "+" else ""
                        String.format("%.1f Hz (%s%.0f¢)", currentHz, sign, displayCents)
                    }
                    else -> {
                        val vuPct = (micLevel * 100f).toInt().coerceIn(0, 100)
                        if (vuPct > 0) "Mic $vuPct%" else "— Hz"
                    }
                },
                color = GuitarTheme.inkSecondary,
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold
            )
        }
    }
}

@Composable
private fun PitchTraceSparklineComposable(
    traceCents: List<Float>,
    modifier: Modifier = Modifier
) {
    Box(
        modifier = modifier
            .clip(RoundedCornerShape(10.dp))
            .background(GuitarTheme.surfaceRaised)
            .border(1.dp, GuitarTheme.border, RoundedCornerShape(10.dp))
            .padding(horizontal = 8.dp, vertical = 4.dp)
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val midY = size.height * 0.5f
            drawLine(
                color = GuitarTheme.mint.copy(alpha = 0.45f),
                start = Offset(0f, midY),
                end = Offset(size.width, midY),
                strokeWidth = 1.5.dp.toPx()
            )
            if (traceCents.size >= 2) {
                val path = Path()
                traceCents.forEachIndexed { idx, cents ->
                    val x = (idx.toFloat() / (MAX_TRACE_SAMPLES - 1).coerceAtLeast(1)) * size.width
                    val norm = (cents / MAX_METER_CENTS.toFloat()).coerceIn(-1f, 1f)
                    val y = midY - norm * (size.height * 0.42f)
                    if (idx == 0) path.moveTo(x, y) else path.lineTo(x, y)
                }
                drawPath(
                    path = path,
                    color = GuitarTheme.teal,
                    style = Stroke(width = 2.dp.toPx(), cap = StrokeCap.Round)
                )
            }
        }
    }
}

@Composable
private fun BeginnerPegGuideCard(
    activeString: Int,
    modifier: Modifier = Modifier
) {
    val isLeftBank = activeString >= 4
    val bankTitle = if (isLeftBank) localized("Khóa trái (D6–D4)", "Left pegs (6–4)") else localized("Khóa phải (D3–D1)", "Right pegs (3–1)")
    val tightenIcon = if (isLeftBank) SakuraIconName.RotateCcw else SakuraIconName.RotateCw
    val loosenIcon = if (isLeftBank) SakuraIconName.RotateCw else SakuraIconName.RotateCcw

    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(GuitarTheme.surfaceSubtle)
            .border(1.dp, GuitarTheme.border, RoundedCornerShape(12.dp))
            .padding(horizontal = 12.dp, vertical = 8.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = "D$activeString · $bankTitle · ",
            color = GuitarTheme.ink,
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        SakuraIcon(name = tightenIcon, size = 13.dp, tint = GuitarTheme.amberDeep)
        Text(
            text = localized(" Căng · ", " Tighten · "),
            color = GuitarTheme.amberDeep,
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold
        )
        SakuraIcon(name = loosenIcon, size = 13.dp, tint = GuitarTheme.coralRose)
        Text(
            text = localized(" Nới", " Loosen"),
            color = GuitarTheme.coralRose,
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold
        )
    }
}
