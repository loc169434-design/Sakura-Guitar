package com.locnguyen.sakuraguitar.feature.tuner

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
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
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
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
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin

private const val MAX_METER_CENTS = 50.0
private const val MAX_TRACKED_DEVIATION_CENTS = 600.0
private const val IN_TUNE_THRESHOLD_CENTS = 5.0
private const val IN_TUNE_LOCK_FRAMES = 5
private const val MAX_TRACE_SAMPLES = 72
private const val MIN_VALID_CONFIDENCE = 0.55
private const val SMOOTHING_ALPHA = 0.28

private val HEADSTOCK_MAHOGANY_DARK = Color(0xFF341E14)
private val HEADSTOCK_MAHOGANY_MID = Color(0xFF4D2D1E)
private val HEADSTOCK_CLASSICAL_LIGHT = Color(0xFF5D3622)
private val HEADSTOCK_SLOT_SHADOW = Color(0xFF1E120C)
private val BONE_NUT_CREAM = Color(0xFFF3EAD7)
private val PEG_CHROME_LIGHT = Color(0xFFE5E7EB)
private val PEG_CHROME_BORDER = Color(0xFF9CA3AF)
private val PEG_GOLD_BRASS = Color(0xFFD9A441)
private val WOUND_STRING_BRONZE = Color(0xFFD29B52)
private val PLAIN_STRING_SILVER = Color(0xFFD6DAE0)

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
                    current.copy(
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
            val nextHold = if (withinSweetSpot) state.inTuneHoldFrames + 1 else 0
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

    LaunchedEffect(liveReading, isListening) {
        if (isListening) {
            viewModel.handleIntent(TunerIntent.OnPitchReading(liveReading))
        } else {
            viewModel.handleIntent(TunerIntent.OnPitchReading(null))
        }
    }

    LaunchedEffect(isListening) {
        while (isListening) {
            delay(120L)
            if (audioEngine.reading.value == null) {
                viewModel.handleIntent(TunerIntent.OnPitchReading(null))
            }
        }
    }

    val permissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) { isGranted ->
        audioEngine.onPermissionResult(isGranted)
        if (isGranted) {
            isManuallyPaused = false
            didStartListeningHere = true
            audioEngine.startListening()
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
            val activity = context as? android.app.Activity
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
        val hasPermission = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
        if (hasPermission && !audioEngine.isListening.value) {
            didStartListeningHere = true
            audioEngine.startListening()
        }
    }

    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) {
                resumeTrigger += 1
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
                    text = "Cấp quyền Micro để lên dây đàn",
                    color = GuitarTheme.ink,
                    fontWeight = FontWeight.Bold
                )
            },
            text = {
                Text(
                    text = "Sakura Guitar cần quyền Micro để nghe tần số dây đàn theo thời gian thực. Bạn vẫn có thể chạm vào từng khóa đàn để nghe âm mẫu chuẩn.",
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
                        }
                        context.startActivity(settingsIntent)
                    }
                ) {
                    Text("Mở Cài đặt", color = GuitarTheme.teal, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(
                    onClick = {
                        viewModel.handleIntent(TunerIntent.SetShowPermissionRationale(false))
                        permissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
                    }
                ) {
                    Text("Thử cấp lại", color = GuitarTheme.inkSecondary)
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
        val tunings = remember(uiState.instrument) {
            GuitarTuning.forInstrument(uiState.instrument)
        }

        Column(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(if (isCompactHeight) 6.dp else 10.dp)
        ) {
            // Top bar: Instrument toggle, Tuning chips, Auto/Manual, Beginner Guide, Mic CTA
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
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

                Spacer(modifier = Modifier.width(4.dp))

                GuitarPillButton(
                    text = if (uiState.isAutoDetect) "Tự động" else "Thủ công",
                    isSelected = uiState.isAutoDetect,
                    activeTint = GuitarTheme.slateActive,
                    minHeight = 44.dp,
                    onClick = {
                        viewModel.handleIntent(TunerIntent.SetAutoDetect(!uiState.isAutoDetect))
                    }
                )

                GuitarPillButton(
                    text = "Khóa đàn",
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

                GuitarPillButton(
                    text = if (isListening) "Đang nghe" else "Bật Micro",
                    sakuraIcon = if (isListening) SakuraIconName.Mic else SakuraIconName.MicOff,
                    isSelected = isListening,
                    activeTint = if (isListening) GuitarTheme.primary else GuitarTheme.coralRose,
                    minHeight = 44.dp,
                    onClick = { requestOrToggleMicrophone() }
                )
            }

            // Main 2-column landscape content
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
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
                                        contentDescription = "Đặt lại dây đã chuẩn",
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
                                        contentDescription = "Chỉnh A4 chuẩn",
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
                                    contentDescription = "Nghe âm mẫu",
                                    tint = GuitarTheme.ink,
                                    size = 15.dp
                                )
                                Text(
                                    text = "Âm mẫu",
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
                                turnDirectionLabel = "Bật Micro"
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
                                turnDirectionLabel = "Chuẩn"
                                centsChipText = null
                                coachingTint = GuitarTheme.mint
                            }
                            uiState.rawDeviationCents < -IN_TUNE_THRESHOLD_CENTS -> {
                                val centsInt = abs(uiState.rawDeviationCents).toInt()
                                coachingIcon = SakuraIconName.RotateCcw
                                turnDirectionLabel = "Vặn căng"
                                centsChipText = "-$centsInt¢"
                                coachingTint = GuitarTheme.gold
                            }
                            else -> {
                                val centsInt = abs(uiState.rawDeviationCents).toInt()
                                coachingIcon = SakuraIconName.RotateCw
                                turnDirectionLabel = "Nới dây"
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
    var pegHitCenters by remember { mutableStateOf<Map<Int, Offset>>(emptyMap()) }
    var pegHitRadiusPx by remember { mutableStateOf(36f) }

    Canvas(
        modifier = modifier.pointerInput(tuning, instrument) {
            detectTapGestures { tapOffset ->
                val hit = pegHitCenters.entries.minByOrNull { (_, center) ->
                    hypot(tapOffset.x - center.x, tapOffset.y - center.y)
                }
                if (hit != null) {
                    val dist = hypot(tapOffset.x - hit.value.x, tapOffset.y - hit.value.y)
                    if (dist <= pegHitRadiusPx * 1.55f) {
                        onSelectPeg(hit.key)
                    }
                }
            }
        }
    ) {
        val w = size.width
        val h = size.height
        val cx = w * 0.5f

        val headTop = h * 0.06f
        val nutY = h * 0.86f
        val headHalfTop = w * 0.21f
        val headHalfBottom = w * 0.16f
        val neckHalfBottom = w * 0.145f

        // Compute 6 peg button centers: Left (4 top, 5 mid, 6 bottom), Right (3 top, 2 mid, 1 bottom)
        val rowYs = listOf(
            headTop + (nutY - headTop) * 0.22f,
            headTop + (nutY - headTop) * 0.48f,
            headTop + (nutY - headTop) * 0.74f
        )
        val leftPegX = cx - headHalfTop - w * 0.15f
        val rightPegX = cx + headHalfTop + w * 0.15f
        val btnRadius = (minOf(w, h) * 0.088f).coerceIn(16f, 34f)

        val centers = mapOf(
            4 to Offset(leftPegX, rowYs[0]),
            5 to Offset(leftPegX, rowYs[1]),
            6 to Offset(leftPegX, rowYs[2]),
            3 to Offset(rightPegX, rowYs[0]),
            2 to Offset(rightPegX, rowYs[1]),
            1 to Offset(rightPegX, rowYs[2])
        )
        pegHitCenters = centers
        pegHitRadiusPx = btnRadius

        // Tuning machine shafts connecting pegs to headstock sides
        for ((str, pegPos) in centers) {
            val sideX = if (str >= 4) cx - headHalfTop * 0.92f else cx + headHalfTop * 0.92f
            drawLine(
                color = if (instrument == GuitarInstrument.CLASSICAL) PEG_GOLD_BRASS else PEG_CHROME_BORDER,
                start = Offset(pegPos.x, pegPos.y),
                end = Offset(sideX, pegPos.y),
                strokeWidth = 5.dp.toPx(),
                cap = StrokeCap.Round
            )
        }

        // Wood Headstock Silhouette
        val woodPath = Path().apply {
            moveTo(cx - headHalfTop * 0.78f, headTop)
            quadraticTo(cx, headTop - h * 0.03f, cx + headHalfTop * 0.78f, headTop)
            lineTo(cx + headHalfTop, headTop + h * 0.08f)
            lineTo(cx + headHalfBottom, nutY)
            lineTo(cx + neckHalfBottom, h)
            lineTo(cx - neckHalfBottom, h)
            lineTo(cx - headHalfBottom, nutY)
            lineTo(cx - headHalfTop, headTop + h * 0.08f)
            close()
        }
        drawPath(
            path = woodPath,
            brush = Brush.verticalGradient(
                colors = if (instrument == GuitarInstrument.CLASSICAL) {
                    listOf(HEADSTOCK_CLASSICAL_LIGHT, HEADSTOCK_MAHOGANY_DARK)
                } else {
                    listOf(HEADSTOCK_MAHOGANY_MID, HEADSTOCK_MAHOGANY_DARK)
                }
            )
        )
        drawPath(
            path = woodPath,
            color = Color(0xFF1F120C),
            style = Stroke(width = 2.dp.toPx())
        )

        // Classical twin slots + white rollers vs Acoustic chrome posts
        val postPositions = mutableMapOf<Int, Offset>()
        if (instrument == GuitarInstrument.CLASSICAL) {
            val slotW = headHalfTop * 0.34f
            val slotTop = rowYs[0] - h * 0.08f
            val slotH = (rowYs[2] - rowYs[0]) + h * 0.16f
            val leftSlotX = cx - headHalfTop * 0.68f
            val rightSlotX = cx + headHalfTop * 0.34f

            drawRoundRect(
                color = HEADSTOCK_SLOT_SHADOW,
                topLeft = Offset(leftSlotX, slotTop),
                size = Size(slotW, slotH),
                cornerRadius = CornerRadius(8.dp.toPx())
            )
            drawRoundRect(
                color = HEADSTOCK_SLOT_SHADOW,
                topLeft = Offset(rightSlotX, slotTop),
                size = Size(slotW, slotH),
                cornerRadius = CornerRadius(8.dp.toPx())
            )

            for ((idx, y) in rowYs.withIndex()) {
                // White pearloid rollers inside slots
                drawRoundRect(
                    color = BONE_NUT_CREAM,
                    topLeft = Offset(leftSlotX + 2f, y - 4.dp.toPx()),
                    size = Size(slotW - 4f, 8.dp.toPx()),
                    cornerRadius = CornerRadius(3.dp.toPx())
                )
                drawRoundRect(
                    color = BONE_NUT_CREAM,
                    topLeft = Offset(rightSlotX + 2f, y - 4.dp.toPx()),
                    size = Size(slotW - 4f, 8.dp.toPx()),
                    cornerRadius = CornerRadius(3.dp.toPx())
                )
                postPositions[4 + idx] = Offset(leftSlotX + slotW * 0.5f, y)
                postPositions[3 - idx] = Offset(rightSlotX + slotW * 0.5f, y)
            }
        } else {
            val leftPostX = cx - headHalfTop * 0.52f
            val rightPostX = cx + headHalfTop * 0.52f
            for ((idx, y) in rowYs.withIndex()) {
                val lPos = Offset(leftPostX, y)
                val rPos = Offset(rightPostX, y)
                drawCircle(color = PEG_CHROME_BORDER, radius = 6.dp.toPx(), center = lPos)
                drawCircle(color = PEG_CHROME_LIGHT, radius = 3.5.dp.toPx(), center = lPos)
                drawCircle(color = PEG_CHROME_BORDER, radius = 6.dp.toPx(), center = rPos)
                drawCircle(color = PEG_CHROME_LIGHT, radius = 3.5.dp.toPx(), center = rPos)
                postPositions[4 + idx] = lPos
                postPositions[3 - idx] = rPos
            }
        }

        // Bone Nut
        drawRoundRect(
            color = BONE_NUT_CREAM,
            topLeft = Offset(cx - headHalfBottom, nutY - 3.dp.toPx()),
            size = Size(headHalfBottom * 2f, 6.dp.toPx()),
            cornerRadius = CornerRadius(2.dp.toPx())
        )

        // 6 Strings fanning from nut slots to tuning posts
        for (stringNum in 6 downTo 1) {
            val laneIdx = 6 - stringNum // 0 (str 6 left) .. 5 (str 1 right)
            val nutX = (cx - headHalfBottom * 0.78f) +
                (headHalfBottom * 1.56f) * (laneIdx / 5f)
            val bottomX = (cx - neckHalfBottom * 0.78f) +
                (neckHalfBottom * 1.56f) * (laneIdx / 5f)
            val postPos = postPositions[stringNum] ?: Offset(nutX, rowYs[0])
            val isSelected = stringNum == activeString
            val isTuned = tunedStrings.contains(stringNum)
            val strColor = when {
                isSelected -> GuitarTheme.teal
                isTuned -> GuitarTheme.mint
                stringNum >= 4 -> WOUND_STRING_BRONZE
                else -> PLAIN_STRING_SILVER
            }
            val thickness = ((1.2f + (stringNum - 1) * 0.34f)).dp.toPx()
            drawLine(
                color = strColor,
                start = Offset(bottomX, h),
                end = Offset(nutX, nutY),
                strokeWidth = thickness
            )
            drawLine(
                color = strColor.copy(alpha = 0.9f),
                start = Offset(nutX, nutY),
                end = postPos,
                strokeWidth = thickness * 0.9f
            )
        }

        // Draw 6 Interactive Peg Badges + Peg Rotation Coaching Arc on active peg
        for ((stringNum, center) in centers) {
            val isSelected = stringNum == activeString
            val isTuned = tunedStrings.contains(stringNum)
            val fill = when {
                isSelected && isTuned -> GuitarTheme.mint
                isSelected -> GuitarTheme.teal
                isTuned -> GuitarTheme.mint.copy(alpha = 0.22f)
                else -> Color.White
            }
            val strokeCol = when {
                isSelected -> GuitarTheme.ink
                isTuned -> GuitarTheme.mint
                else -> GuitarTheme.borderStrong
            }

            // Peg Rotation Arc if active & signal present & out of tune
            if (isSelected && isSignalPresent && abs(smoothedCents) > IN_TUNE_THRESHOLD_CENTS) {
                val needTighten = smoothedCents < 0.0
                val arcColor = if (needTighten) GuitarTheme.gold else GuitarTheme.coralRose
                val arcRect = Rect(center = center, radius = btnRadius + 6.dp.toPx())
                drawArc(
                    color = arcColor,
                    startAngle = if (needTighten) -140f else -40f,
                    sweepAngle = if (needTighten) 100f else -100f,
                    useCenter = false,
                    topLeft = arcRect.topLeft,
                    size = arcRect.size,
                    style = Stroke(width = 3.dp.toPx(), cap = StrokeCap.Round)
                )
            }

            drawCircle(color = fill, radius = btnRadius, center = center)
            drawCircle(
                color = strokeCol,
                radius = btnRadius,
                center = center,
                style = Stroke(width = if (isSelected) 2.5.dp.toPx() else 1.5.dp.toPx())
            )
        }
    }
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
            val pivot = Offset(w * 0.5f, h * 0.90f)
            val radius = minOf(w * 0.42f, h * 0.80f)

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
                    !isListening -> "Tắt mic"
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
    val bankTitle = if (isLeftBank) "Khóa trái (D6–D4)" else "Khóa phải (D3–D1)"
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
            text = " Căng · ",
            color = GuitarTheme.amberDeep,
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold
        )
        SakuraIcon(name = loosenIcon, size = 13.dp, tint = GuitarTheme.coralRose)
        Text(
            text = " Nới",
            color = GuitarTheme.coralRose,
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold
        )
    }
}
