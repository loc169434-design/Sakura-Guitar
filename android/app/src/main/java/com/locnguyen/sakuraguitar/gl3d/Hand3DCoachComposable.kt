package com.locnguyen.sakuraguitar.gl3d

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.defaultMinSize
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.VolumeUp
import androidx.compose.material.icons.rounded.AttachFile
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.GraphicEq
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.Palette
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.locnguyen.sakuraguitar.core.audio.ChordRecognizer
import com.locnguyen.sakuraguitar.core.audio.GuitarAudioEngine
import com.locnguyen.sakuraguitar.core.audio.GuitarTuning
import com.locnguyen.sakuraguitar.core.audio.PracticeSoundEngine
import com.locnguyen.sakuraguitar.core.model.FingerPlacementStep
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.Hand3DCameraPreset
import com.locnguyen.sakuraguitar.core.model.Hand3DPose
import com.locnguyen.sakuraguitar.core.model.Hand3DPoseEngine
import com.locnguyen.sakuraguitar.core.model.Pitch
import com.locnguyen.sakuraguitar.core.model.StringPluckState
import com.locnguyen.sakuraguitar.ui.GuitarTheme
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

private const val PREFS_NAME = "sakura_guitar_prefs"
private const val KEY_SHOW_COLOR_BANDS = "guitar.hand3d.colorBands"
private const val KEY_CHORD_VISUAL_MODE = "guitar.chordVisualMode"
private const val KEY_REFERENCE_A4_HZ = "guitar.referenceA4"
private const val CHORD_VISUAL_MODE_3D = "3d"
private const val CHORD_VISUAL_MODE_PHOTO = "photo"
private const val MIC_POLL_INTERVAL_MS = 85L
private const val STEP_PREP_DELAY_MS = 280L
private const val STEP_ADVANCE_DELAY_MS = 820L
private const val STEP_FINISH_HOLD_MS = 1200L
private const val EMPTY_SEQUENCE_HOLD_MS = 900L
private const val MIC_CHORD_MATCH_THRESHOLD = 0.48f
private const val MIC_NOTE_TOLERANCE_CENTS = 38.0
private const val MIN_CAPO_FRET = 0
private const val MAX_CAPO_FRET = 7
private const val MIN_REFERENCE_A4_HZ = 435
private const val MAX_REFERENCE_A4_HZ = 445
private const val STANDARD_REFERENCE_A4_HZ = 440

private val STAGE_CREAM_BG = Color(0xFFF1ECE1)
private val PHOTO_STAGE_DARK_BG = Color(0xFF1F1915)
private val HUMAN_SKIN_DOT_COLOR = Color(0xFFDC9C77)
private val CAPO_TEXT_AMBER = Color(0xFF78350F)
private val CAPO_PIP_TEXT_AMBER = Color(0xFF92400E)
private val ALL_PRESSED_FINGERS = setOf(1, 2, 3, 4)

private val FINGER_LEGEND_ITEMS: List<Pair<Int, String>> = listOf(
    1 to "1 Trỏ",
    2 to "2 Giữa",
    3 to "3 Áp",
    4 to "4 Út"
)

private object ChordPhotoBitmapCache {
    private val cache = ConcurrentHashMap<String, ImageBitmap>()

    fun load(context: Context, slug: String?): ImageBitmap? {
        val normalized = slug?.trim().orEmpty()
        if (normalized.isEmpty()) return null
        cache[normalized]?.let { return it }
        return try {
            context.assets.open("chord_photos/$normalized.jpg").use { stream ->
                BitmapFactory.decodeStream(stream)?.asImageBitmap()?.also { bitmap ->
                    cache[normalized] = bitmap
                }
            }
        } catch (_: Exception) {
            null
        }
    }
}

@Composable
fun Hand3DCoachComposable(
    poses: List<Hand3DPose>,
    soundEngine: PracticeSoundEngine,
    audioEngine: GuitarAudioEngine?,
    instrument: GuitarInstrument,
    capoFret: Int,
    onCapoChange: (Int) -> Unit,
    compact: Boolean = false,
    minimalOverlay: Boolean = false,
    externalPoseIndex: Int? = null,
    onMicVerified: (() -> Unit)? = null,
    onPoseIndexChanged: ((Int) -> Unit)? = null,
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val coroutineScope = rememberCoroutineScope()
    val prefs = remember(context) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    val safePoses = remember(poses) {
        poses.ifEmpty {
            listOf(Hand3DPoseEngine.poseForNotes(emptyList(), title = "Thế bấm tay trái"))
        }
    }

    var selectedPoseIndex by remember { mutableIntStateOf(0) }
    var cameraPreset by remember { mutableStateOf(Hand3DCameraPreset.PLAYER_POV) }
    var cameraResetToken by remember { mutableIntStateOf(0) }
    var shouldShowColorBands by remember {
        mutableStateOf(prefs.getBoolean(KEY_SHOW_COLOR_BANDS, true))
    }
    var chordVisualMode by remember {
        mutableStateOf(
            prefs.getString(KEY_CHORD_VISUAL_MODE, CHORD_VISUAL_MODE_3D) ?: CHORD_VISUAL_MODE_3D
        )
    }

    var pressedFingers by remember { mutableStateOf(ALL_PRESSED_FINGERS) }
    var activeStepIndex by remember { mutableStateOf<Int?>(null) }
    var highlightedFinger by remember { mutableStateOf<Int?>(null) }
    var isPlayingSequence by remember { mutableStateOf(false) }
    var stepBannerText by remember { mutableStateOf<String?>(null) }
    var strumGlowToken by remember { mutableIntStateOf(0) }
    var micVerifiedGlowToken by remember { mutableIntStateOf(0) }

    var isMicChecking by remember { mutableStateOf(false) }
    var didStartAudioFromCoach by remember { mutableStateOf(false) }
    var micMatchScore by remember { mutableDoubleStateOf(0.0) }
    var isMicVerified by remember { mutableStateOf(false) }
    var isCapoMenuExpanded by remember { mutableStateOf(false) }
    var previousStepFrets by remember { mutableStateOf<List<Int?>?>(null) }

    var sequenceJob by remember { mutableStateOf<Job?>(null) }
    var micPollJob by remember { mutableStateOf<Job?>(null) }
    var glSurfaceViewRef by remember { mutableStateOf<Hand3DGlSurfaceView?>(null) }

    val clampedCapo = capoFret.coerceIn(MIN_CAPO_FRET, MAX_CAPO_FRET)
    val resolvedPoseIndex = (externalPoseIndex ?: selectedPoseIndex)
        .coerceIn(0, safePoses.lastIndex)
    val currentPose = safePoses[resolvedPoseIndex]

    val activeChordPhotoSlug = remember(currentPose.chordName) {
        Hand3DPoseEngine.chordPhotoSlug(currentPose.chordName)
    }
    val activeChordPhotoBitmap = remember(context, activeChordPhotoSlug) {
        ChordPhotoBitmapCache.load(context, activeChordPhotoSlug)
    }
    val hasChordPhotoOption = !minimalOverlay && activeChordPhotoSlug != null && activeChordPhotoBitmap != null
    val isShowingRealPhoto = hasChordPhotoOption && chordVisualMode == CHORD_VISUAL_MODE_PHOTO

    val latestCurrentPose by rememberUpdatedState(currentPose)
    val latestCapo by rememberUpdatedState(clampedCapo)
    val latestOnMicVerified by rememberUpdatedState(onMicVerified)
    val latestOnPoseIndexChanged by rememberUpdatedState(onPoseIndexChanged)

    fun currentReferenceA4Hz(): Int {
        return prefs.getInt(KEY_REFERENCE_A4_HZ, STANDARD_REFERENCE_A4_HZ)
            .coerceIn(MIN_REFERENCE_A4_HZ, MAX_REFERENCE_A4_HZ)
    }

    fun resetPoseState() {
        pressedFingers = ALL_PRESSED_FINGERS
        activeStepIndex = null
        highlightedFinger = null
        stepBannerText = null
        previousStepFrets = null
    }

    fun stopMicCheck(shouldStopEngine: Boolean) {
        val wasChecking = isMicChecking
        isMicChecking = false
        micPollJob?.cancel()
        micPollJob = null
        if (shouldStopEngine && (didStartAudioFromCoach || wasChecking)) {
            if (didStartAudioFromCoach) {
                audioEngine?.stopListening()
                didStartAudioFromCoach = false
            }
        }
    }

    fun confirmMicVerified() {
        if (isMicVerified) return
        isMicVerified = true
        micMatchScore = 1.0
        micVerifiedGlowToken += 1
        stepBannerText = "Micro xác nhận: bạn đã bấm đúng thế tay trên đàn thật!"
        stopMicCheck(shouldStopEngine = true)
        latestOnMicVerified?.invoke()
    }

    fun evaluateLiveMicFrame() {
        val engine = audioEngine ?: return
        val pose = latestCurrentPose
        val shift = latestCapo
        val baseFrets = Hand3DPoseEngine.fretsForPose(pose)
        val activeFrets = ArrayList<Pair<Int, Int>>(6)
        for (idx in baseFrets.indices) {
            val fret = baseFrets[idx] ?: continue
            activeFrets.add((6 - idx) to (fret + shift))
        }
        if (activeFrets.isEmpty()) return

        val currentChroma = engine.chroma.value
        val currentReading = engine.reading.value

        if (activeFrets.size >= 2 && currentChroma != null) {
            val shiftedFrets = Hand3DPoseEngine.transposedFrets(baseFrets, shift)
            val targetPcs = ChordRecognizer.pitchClasses(shiftedFrets)
            val evaluation = ChordRecognizer.matches(
                chroma = currentChroma.bins,
                pitchClasses = targetPcs,
                threshold = MIC_CHORD_MATCH_THRESHOLD
            )
            micMatchScore = evaluation.score.toDouble()
            if (evaluation.matched) {
                confirmMicVerified()
            }
        } else if (currentReading != null) {
            val (firstString, firstFret) = activeFrets.first()
            val tuningPitches = GuitarTuning.STANDARD.pitches
            val targetMidi = tuningPitches[(6 - firstString).coerceIn(0, 5)] + firstFret
            val targetHz = Pitch.frequency(targetMidi, reference = currentReferenceA4Hz())
            val centsOff = abs(Pitch.cents(currentReading.frequency, from = targetHz))
            micMatchScore = (1.0 - centsOff / 100.0).coerceAtLeast(0.0)
            if (centsOff <= MIC_NOTE_TOLERANCE_CENTS) {
                confirmMicVerified()
            }
        }
    }

    fun beginMicListeningLoop() {
        val engine = audioEngine
        if (engine == null) {
            stepBannerText = "Thiết bị hiện không có kết nối Micro kiểm tra tiếng đàn"
            return
        }
        sequenceJob?.cancel()
        sequenceJob = null
        isPlayingSequence = false
        isMicVerified = false
        micMatchScore = 0.0
        isMicChecking = true

        if (!engine.isListening.value) {
            didStartAudioFromCoach = true
            engine.startListening()
        } else {
            didStartAudioFromCoach = false
        }

        micPollJob?.cancel()
        micPollJob = coroutineScope.launch {
            while (isActive && isMicChecking) {
                evaluateLiveMicFrame()
                delay(MIC_POLL_INTERVAL_MS)
            }
        }
    }

    val micPermissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) { isGranted ->
        if (isGranted) {
            beginMicListeningLoop()
        } else {
            isMicChecking = false
            stepBannerText = "Cần cấp quyền Micro để kiểm tra tiếng bấm đàn thật"
        }
    }

    fun toggleMicCheck() {
        if (isMicChecking) {
            stopMicCheck(shouldStopEngine = true)
            return
        }
        val hasPermission = ContextCompat.checkSelfPermission(
            context,
            Manifest.permission.RECORD_AUDIO
        ) == PackageManager.PERMISSION_GRANTED
        if (hasPermission) {
            beginMicListeningLoop()
        } else {
            micPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
        }
    }

    fun updateVisualMode(newMode: String) {
        if (chordVisualMode == newMode) return
        if (newMode == CHORD_VISUAL_MODE_PHOTO && isPlayingSequence) {
            sequenceJob?.cancel()
            sequenceJob = null
            isPlayingSequence = false
            resetPoseState()
        }
        chordVisualMode = newMode
        prefs.edit().putString(KEY_CHORD_VISUAL_MODE, newMode).apply()
    }

    fun playSingleStepNote(step: FingerPlacementStep) {
        val tuningPitches = GuitarTuning.STANDARD.pitches
        val idx = 6 - step.string
        if (idx !in tuningPitches.indices) return
        val effectiveFret = step.fret + clampedCapo
        val midi = tuningPitches[idx] + effectiveFret
        val toFrets = MutableList<Int?>(6) { null }
        toFrets[idx] = effectiveFret

        val prevFrets = previousStepFrets
        val prevMax = prevFrets?.filterNotNull()?.maxOrNull() ?: 0
        if (prevFrets != null && step.string >= 3 && abs(effectiveFret - prevMax) >= 2) {
            soundEngine.playChordWithSlide(
                fromFrets = prevFrets,
                toFrets = toFrets,
                stroke = "d",
                length = 1.0,
                instrument = instrument,
                seed = step.id
            )
        } else {
            soundEngine.playNote(
                midi = midi,
                reference = currentReferenceA4Hz(),
                length = 1.0,
                instrument = instrument
            )
        }
        previousStepFrets = toFrets
    }

    fun playFullPoseSound() {
        stopMicCheck(shouldStopEngine = true)
        strumGlowToken += 1
        val shifted = Hand3DPoseEngine.transposedFrets(
            Hand3DPoseEngine.fretsForPose(currentPose),
            clampedCapo
        )
        soundEngine.playChord(
            frets = shifted,
            stroke = "d",
            length = 1.5,
            instrument = instrument
        )
    }

    fun selectPoseAtIndex(index: Int) {
        sequenceJob?.cancel()
        sequenceJob = null
        isPlayingSequence = false
        stopMicCheck(shouldStopEngine = true)
        val oldFrets = Hand3DPoseEngine.transposedFrets(
            Hand3DPoseEngine.fretsForPose(currentPose),
            clampedCapo
        )
        val clampedIdx = index.coerceIn(0, safePoses.lastIndex)
        selectedPoseIndex = clampedIdx
        latestOnPoseIndexChanged?.invoke(clampedIdx)
        isMicVerified = false
        micMatchScore = 0.0
        resetPoseState()
        val newFrets = Hand3DPoseEngine.transposedFrets(
            Hand3DPoseEngine.fretsForPose(safePoses[clampedIdx]),
            clampedCapo
        )
        strumGlowToken += 1
        soundEngine.playChordWithSlide(
            fromFrets = oldFrets,
            toFrets = newFrets,
            stroke = "d",
            length = 1.5,
            instrument = instrument,
            seed = clampedIdx
        )
    }

    fun focusStepAtIndex(index: Int) {
        sequenceJob?.cancel()
        sequenceJob = null
        isPlayingSequence = false
        val steps = currentPose.steps
        if (index !in steps.indices) return
        val step = steps[index]
        val placed = LinkedHashSet<Int>()
        for (i in 0..index) {
            placed.add(steps[i].finger)
        }
        pressedFingers = placed
        activeStepIndex = index
        highlightedFinger = step.finger
        stepBannerText = "Bước ${index + 1}/${steps.size}: ${step.instruction}"
        playSingleStepNote(step)
    }

    fun toggleStepSequence() {
        if (isPlayingSequence) {
            sequenceJob?.cancel()
            sequenceJob = null
            isPlayingSequence = false
            resetPoseState()
            return
        }

        sequenceJob?.cancel()
        val pose = currentPose
        val steps = pose.steps
        isPlayingSequence = true

        if (steps.isEmpty()) {
            stepBannerText = pose.subtitle
            playFullPoseSound()
            sequenceJob = coroutineScope.launch {
                delay(EMPTY_SEQUENCE_HOLD_MS)
                isPlayingSequence = false
                stepBannerText = null
            }
            return
        }

        pressedFingers = emptySet()
        activeStepIndex = null
        highlightedFinger = null
        previousStepFrets = null
        stepBannerText = "Chuẩn bị đặt từng ngón lên cần đàn..."

        sequenceJob = coroutineScope.launch {
            delay(STEP_PREP_DELAY_MS)
            val placed = LinkedHashSet<Int>()
            for ((idx, step) in steps.withIndex()) {
                if (!isActive) return@launch
                placed.add(step.finger)
                pressedFingers = placed.toSet()
                activeStepIndex = idx
                highlightedFinger = step.finger
                stepBannerText = "Bước ${idx + 1}/${steps.size}: ${step.instruction}"
                playSingleStepNote(step)
                delay(STEP_ADVANCE_DELAY_MS)
            }
            if (!isActive) return@launch
            highlightedFinger = null
            activeStepIndex = null
            val activeRange = buildActivePluckInstruction(pose)
            stepBannerText = "Hoàn tất ${steps.size}/${steps.size}! $activeRange"
            playFullPoseSound()
            delay(STEP_FINISH_HOLD_MS)
            if (isActive) {
                isPlayingSequence = false
            }
        }
    }

    LaunchedEffect(poses) {
        stopMicCheck(shouldStopEngine = true)
        selectedPoseIndex = 0
        latestOnPoseIndexChanged?.invoke(0)
        isMicVerified = false
        micMatchScore = 0.0
        resetPoseState()
    }

    LaunchedEffect(externalPoseIndex) {
        stopMicCheck(shouldStopEngine = true)
        isMicVerified = false
        micMatchScore = 0.0
        resetPoseState()
    }

    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_RESUME -> glSurfaceViewRef?.onResume()
                Lifecycle.Event.ON_PAUSE -> glSurfaceViewRef?.onPause()
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
            sequenceJob?.cancel()
            sequenceJob = null
            stopMicCheck(shouldStopEngine = true)
            glSurfaceViewRef?.onPause()
            glSurfaceViewRef = null
        }
    }

    val renderSnapshot = Hand3DRenderSnapshot(
        pose = currentPose,
        pressedFingers = pressedFingers,
        highlightedFinger = highlightedFinger,
        shouldShowColorBands = shouldShowColorBands,
        instrument = instrument,
        capoFret = clampedCapo,
        cameraPreset = cameraPreset,
        cameraResetToken = cameraResetToken,
        strumGlowToken = strumGlowToken,
        micVerifiedGlowToken = micVerifiedGlowToken,
        isFretboardOnlyFraming = minimalOverlay
    )

    BoxWithConstraints(modifier = modifier) {
        val isTight = compact || maxHeight < 250.dp || maxWidth < 360.dp
        val shouldStackChordPills = safePoses.size > 1 && maxWidth < 660.dp
        val isNarrowControls = maxWidth < 430.dp
        val shouldUseShortCameraLabels = isTight || isNarrowControls || maxWidth < 680.dp

        Column(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(if (isTight) 6.dp else 8.dp)
        ) {
            // Persisted 44dp "🖐 Tay 3D | 📷 Ảnh thật" switcher bar (+ chord pills) outside PlayAlong
            if (hasChordPhotoOption) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    ChordVisualModeSwitcher(
                        visualMode = chordVisualMode,
                        onSelectMode = ::updateVisualMode
                    )

                    if (safePoses.size > 1 && externalPoseIndex == null) {
                        Spacer(modifier = Modifier.weight(1f, fill = false))
                        ChordSwitcherRow(
                            poses = safePoses,
                            selectedIndex = resolvedPoseIndex,
                            isTight = isTight,
                            onSelect = ::selectPoseAtIndex,
                            modifier = Modifier.horizontalScroll(rememberScrollState())
                        )
                    }
                }
            }

            val stageShape = RoundedCornerShape(16.dp)
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f)
                    .clip(stageShape)
                    .background(if (isShowingRealPhoto) PHOTO_STAGE_DARK_BG else STAGE_CREAM_BG)
                    .border(
                        width = if (isMicVerified) 2.2.dp else 1.5.dp,
                        color = if (isMicVerified) GuitarTheme.mint else GuitarTheme.border,
                        shape = stageShape
                    )
            ) {
                if (isShowingRealPhoto && activeChordPhotoBitmap != null) {
                    Image(
                        bitmap = activeChordPhotoBitmap,
                        contentDescription = "${currentPose.title} · Ảnh tay thật",
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize()
                    )

                    // Subtle top & bottom contrast scrims so badges & live mic/strum buttons stay legible
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(54.dp)
                            .align(Alignment.TopCenter)
                            .background(
                                Brush.verticalGradient(
                                    colors = listOf(
                                        Color.Black.copy(alpha = 0.42f),
                                        Color.Transparent
                                    )
                                )
                            )
                    )
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(62.dp)
                            .align(Alignment.BottomCenter)
                            .background(
                                Brush.verticalGradient(
                                    colors = listOf(
                                        Color.Transparent,
                                        Color.Black.copy(alpha = 0.48f)
                                    )
                                )
                            )
                    )
                } else {
                    AndroidView(
                        factory = { ctx ->
                            Hand3DGlSurfaceView(ctx).also { view ->
                                glSurfaceViewRef = view
                                view.isTouchOrbitEnabled = !minimalOverlay
                                view.sceneRenderer.submitSnapshot(renderSnapshot)
                            }
                        },
                        update = { view ->
                            glSurfaceViewRef = view
                            view.isTouchOrbitEnabled = !minimalOverlay
                            view.sceneRenderer.submitSnapshot(renderSnapshot)
                        },
                        onRelease = { view ->
                            view.onPause()
                            if (glSurfaceViewRef === view) {
                                glSurfaceViewRef = null
                            }
                        },
                        modifier = Modifier.fillMaxSize()
                    )
                }

                if (minimalOverlay) {
                    MinimalPipOverlayBadge(
                        currentPose = currentPose,
                        capoFret = clampedCapo,
                        modifier = Modifier
                            .align(Alignment.TopStart)
                            .padding(8.dp)
                    )
                } else if (isShowingRealPhoto) {
                    Column(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(if (isTight) 8.dp else 10.dp),
                        verticalArrangement = Arrangement.spacedBy(5.dp)
                    ) {
                        // Photo Mode Top Overlay: "C · Ảnh tay thật" badge + Capo Dropdown
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            RealPhotoChordBadge(
                                currentPose = currentPose,
                                capoFret = clampedCapo
                            )

                            Spacer(modifier = Modifier.weight(1f))

                            CapoDropdownPill(
                                currentPose = currentPose,
                                capoFret = clampedCapo,
                                isCompactLabels = isTight || isNarrowControls,
                                isExpanded = isCapoMenuExpanded,
                                onExpandedChange = { isCapoMenuExpanded = it },
                                onCapoSelect = { newFret ->
                                    isCapoMenuExpanded = false
                                    onCapoChange(newFret.coerceIn(MIN_CAPO_FRET, MAX_CAPO_FRET))
                                }
                            )
                        }

                        if (isMicChecking || isMicVerified) {
                            MicStatusBanner(
                                currentPose = currentPose,
                                capoFret = clampedCapo,
                                isMicVerified = isMicVerified,
                                micMatchScore = micMatchScore,
                                isTight = isTight
                            )
                        }

                        Spacer(modifier = Modifier.weight(1f))

                        // Photo Mode Bottom Overlay: Live Mic Verification + Strum Preview
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            if (!isNarrowControls && !isMicChecking) {
                                val creditShape = RoundedCornerShape(50)
                                Box(
                                    modifier = Modifier
                                        .clip(creditShape)
                                        .background(GuitarTheme.surface.copy(alpha = 0.88f))
                                        .border(0.8.dp, GuitarTheme.border, creditShape)
                                        .padding(horizontal = 8.dp, vertical = 4.dp)
                                ) {
                                    Text(
                                        text = "Ảnh tay thật · CC BY-SA 3.0",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = GuitarTheme.muted,
                                        maxLines = 1
                                    )
                                }
                            }

                            Spacer(modifier = Modifier.weight(1f))

                            LiveMicVerifyActionPill(
                                isMicVerified = isMicVerified,
                                isMicChecking = isMicChecking,
                                isNarrowControls = isNarrowControls,
                                isTight = isTight,
                                onClick = ::toggleMicCheck
                            )

                            StrumPreviewActionPill(
                                isTight = isTight,
                                onClick = ::playFullPoseSound
                            )
                        }
                    }
                } else {
                    Column(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(if (isTight) 8.dp else 10.dp),
                        verticalArrangement = Arrangement.spacedBy(5.dp)
                    ) {
                        // 3D Mode Top Overlay: 4 Camera Presets + Capo 0..7 + Color-Band Toggle (+ Chord Switcher if no photo bar)
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Row(
                                modifier = Modifier
                                    .weight(1f, fill = false)
                                    .horizontalScroll(rememberScrollState()),
                                horizontalArrangement = Arrangement.spacedBy(5.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Hand3DCameraPreset.entries.forEach { preset ->
                                    val isActive = cameraPreset == preset
                                    val pillShape = RoundedCornerShape(50)
                                    Box(
                                        modifier = Modifier
                                            .clip(pillShape)
                                            .background(
                                                if (isActive) {
                                                    GuitarTheme.primary
                                                } else {
                                                    GuitarTheme.surface.copy(alpha = 0.92f)
                                                }
                                            )
                                            .border(
                                                width = 1.dp,
                                                color = if (isActive) GuitarTheme.primaryDeep else GuitarTheme.border,
                                                shape = pillShape
                                            )
                                            .clickable {
                                                cameraPreset = preset
                                                cameraResetToken += 1
                                            }
                                            .padding(
                                                horizontal = if (isNarrowControls) 6.5.dp else if (isTight) 8.dp else 9.dp,
                                                vertical = 5.dp
                                            ),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Text(
                                            text = if (shouldUseShortCameraLabels) preset.shortLabel else preset.label,
                                            fontSize = if (isNarrowControls) 9.5.sp else if (isTight) 10.sp else 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = if (isActive) Color.White else GuitarTheme.ink,
                                            maxLines = 1
                                        )
                                    }
                                }
                            }

                            CapoDropdownPill(
                                currentPose = currentPose,
                                capoFret = clampedCapo,
                                isCompactLabels = isTight || isNarrowControls,
                                isExpanded = isCapoMenuExpanded,
                                onExpandedChange = { isCapoMenuExpanded = it },
                                onCapoSelect = { newFret ->
                                    isCapoMenuExpanded = false
                                    onCapoChange(newFret.coerceIn(MIN_CAPO_FRET, MAX_CAPO_FRET))
                                }
                            )

                            ColorBandTogglePill(
                                shouldShowColorBands = shouldShowColorBands,
                                isCompactLabels = isTight || isNarrowControls,
                                onToggle = {
                                    val updated = !shouldShowColorBands
                                    shouldShowColorBands = updated
                                    prefs.edit().putBoolean(KEY_SHOW_COLOR_BANDS, updated).apply()
                                }
                            )

                            if (!hasChordPhotoOption && !shouldStackChordPills && safePoses.size > 1 && externalPoseIndex == null) {
                                ChordSwitcherRow(
                                    poses = safePoses,
                                    selectedIndex = resolvedPoseIndex,
                                    isTight = isTight,
                                    onSelect = ::selectPoseAtIndex
                                )
                            }
                        }

                        if (!hasChordPhotoOption && shouldStackChordPills && externalPoseIndex == null) {
                            ChordSwitcherRow(
                                poses = safePoses,
                                selectedIndex = resolvedPoseIndex,
                                isTight = true,
                                onSelect = ::selectPoseAtIndex,
                                modifier = Modifier.horizontalScroll(rememberScrollState())
                            )
                        }

                        if (isMicChecking || isMicVerified) {
                            MicStatusBanner(
                                currentPose = currentPose,
                                capoFret = clampedCapo,
                                isMicVerified = isMicVerified,
                                micMatchScore = micMatchScore,
                                isTight = isTight
                            )
                        }

                        Spacer(modifier = Modifier.weight(1f))

                        // Bottom Overlay Action Row: 360° Hint + Live Mic Check + Step Sequence + Strum
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            if (!isNarrowControls && !isMicChecking) {
                                val hintShape = RoundedCornerShape(50)
                                Box(
                                    modifier = Modifier
                                        .clip(hintShape)
                                        .background(GuitarTheme.surface.copy(alpha = 0.88f))
                                        .border(0.8.dp, GuitarTheme.border, hintShape)
                                        .padding(horizontal = 8.dp, vertical = 4.dp)
                                ) {
                                    Text(
                                        text = "Kéo xoay 360°",
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        color = GuitarTheme.muted,
                                        maxLines = 1
                                    )
                                }
                            }

                            Spacer(modifier = Modifier.weight(1f))

                            LiveMicVerifyActionPill(
                                isMicVerified = isMicVerified,
                                isMicChecking = isMicChecking,
                                isNarrowControls = isNarrowControls,
                                isTight = isTight,
                                onClick = ::toggleMicCheck
                            )

                            // ▶ Xem đặt từng ngón
                            val seqShape = RoundedCornerShape(50)
                            val seqLabel = when {
                                isPlayingSequence -> "Đang phát..."
                                currentPose.steps.isEmpty() -> "Gảy dây mẫu"
                                isNarrowControls -> "Đặt từng ngón"
                                else -> "Xem đặt từng ngón"
                            }
                            Row(
                                modifier = Modifier
                                    .shadow(3.dp, seqShape)
                                    .clip(seqShape)
                                    .background(if (isPlayingSequence) GuitarTheme.tangerine else GuitarTheme.primary)
                                    .clickable { toggleStepSequence() }
                                    .padding(
                                        horizontal = if (isTight) 10.dp else 12.dp,
                                        vertical = if (isTight) 6.dp else 7.dp
                                    ),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp)
                            ) {
                                Icon(
                                    imageVector = if (isPlayingSequence) Icons.Rounded.Stop else Icons.Rounded.PlayArrow,
                                    contentDescription = null,
                                    tint = Color.White,
                                    modifier = Modifier.size(if (isTight) 14.dp else 16.dp)
                                )
                                Text(
                                    text = seqLabel,
                                    fontSize = if (isTight) 11.sp else 12.sp,
                                    fontWeight = FontWeight.Bold,
                                    color = Color.White,
                                    maxLines = 1
                                )
                            }

                            StrumPreviewActionPill(
                                isTight = isTight,
                                onClick = ::playFullPoseSound
                            )
                        }
                    }
                }
            }

            if (!minimalOverlay) {
                StepInstructionBar(
                    currentPose = currentPose,
                    stepBannerText = stepBannerText,
                    highlightedFinger = highlightedFinger,
                    activeStepIndex = activeStepIndex,
                    pressedFingers = pressedFingers,
                    isPlayingSequence = isPlayingSequence,
                    shouldShowColorBands = shouldShowColorBands || isShowingRealPhoto,
                    isTight = isTight,
                    onResetPose = ::resetPoseState,
                    onFocusStep = ::focusStepAtIndex
                )
            }
        }
    }
}

@Composable
private fun ChordVisualModeSwitcher(
    visualMode: String,
    onSelectMode: (String) -> Unit,
    modifier: Modifier = Modifier
) {
    val containerShape = RoundedCornerShape(50)
    val isPhotoSelected = visualMode == CHORD_VISUAL_MODE_PHOTO

    Row(
        modifier = modifier
            .clip(containerShape)
            .background(GuitarTheme.raised)
            .border(1.2.dp, GuitarTheme.border, containerShape)
            .padding(2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(2.dp)
    ) {
        VisualModePillOption(
            label = "🖐 Tay 3D",
            isSelected = !isPhotoSelected,
            onClick = { onSelectMode(CHORD_VISUAL_MODE_3D) }
        )
        VisualModePillOption(
            label = "📷 Ảnh thật",
            isSelected = isPhotoSelected,
            onClick = { onSelectMode(CHORD_VISUAL_MODE_PHOTO) }
        )
    }
}

@Composable
private fun VisualModePillOption(
    label: String,
    isSelected: Boolean,
    onClick: () -> Unit
) {
    val pillShape = RoundedCornerShape(50)
    Box(
        modifier = Modifier
            .defaultMinSize(minWidth = 94.dp, minHeight = 44.dp)
            .clip(pillShape)
            .background(if (isSelected) GuitarTheme.primary else Color.Transparent)
            .then(
                if (isSelected) {
                    Modifier.border(1.dp, GuitarTheme.primaryDeep, pillShape)
                } else {
                    Modifier
                }
            )
            .clickable(role = Role.Tab, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 8.dp),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = label,
            fontSize = 12.sp,
            fontWeight = FontWeight.ExtraBold,
            color = if (isSelected) Color.White else GuitarTheme.ink,
            maxLines = 1
        )
    }
}

@Composable
private fun RealPhotoChordBadge(
    currentPose: Hand3DPose,
    capoFret: Int,
    modifier: Modifier = Modifier
) {
    val chordName = currentPose.chordName ?: currentPose.title
    val sounding = if (currentPose.chordName != null) {
        Hand3DPoseEngine.transposedChordName(chordName, capoFret)
    } else {
        chordName
    }
    val prefix = if (capoFret > 0 && sounding != chordName) {
        "$chordName → $sounding"
    } else {
        chordName
    }
    val pillShape = RoundedCornerShape(50)
    Row(
        modifier = modifier
            .clip(pillShape)
            .background(GuitarTheme.surface.copy(alpha = 0.94f))
            .border(1.2.dp, GuitarTheme.border, pillShape)
            .padding(horizontal = 10.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp)
    ) {
        Box(
            modifier = Modifier
                .size(7.dp)
                .background(GuitarTheme.primary, CircleShape)
        )
        Text(
            text = "$prefix · Ảnh tay thật",
            fontSize = 11.5.sp,
            fontWeight = FontWeight.ExtraBold,
            color = GuitarTheme.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun LiveMicVerifyActionPill(
    isMicVerified: Boolean,
    isMicChecking: Boolean,
    isNarrowControls: Boolean,
    isTight: Boolean,
    onClick: () -> Unit
) {
    val micShape = RoundedCornerShape(50)
    val micBg = when {
        isMicVerified -> GuitarTheme.mint
        isMicChecking -> GuitarTheme.oceanBlue
        else -> GuitarTheme.surface.copy(alpha = 0.95f)
    }
    val micFg = if (isMicChecking || isMicVerified) Color.White else GuitarTheme.ink
    val micLabel = when {
        isMicVerified -> "Đã chuẩn ✓"
        isMicChecking -> "Đang nghe..."
        isNarrowControls -> "🎙 Bấm thử"
        else -> "🎙 Bấm thử đàn thật"
    }
    Row(
        modifier = Modifier
            .clip(micShape)
            .background(micBg)
            .then(
                if (!isMicChecking && !isMicVerified) {
                    Modifier.border(1.2.dp, GuitarTheme.border, micShape)
                } else {
                    Modifier
                }
            )
            .clickable(onClick = onClick)
            .padding(
                horizontal = if (isTight) 9.dp else 11.dp,
                vertical = if (isTight) 6.dp else 7.dp
            ),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Icon(
            imageVector = when {
                isMicVerified -> Icons.Rounded.CheckCircle
                isMicChecking -> Icons.Rounded.GraphicEq
                else -> Icons.Rounded.Mic
            },
            contentDescription = null,
            tint = micFg,
            modifier = Modifier.size(if (isTight) 13.dp else 15.dp)
        )
        Text(
            text = micLabel,
            fontSize = if (isTight) 11.sp else 12.sp,
            fontWeight = FontWeight.Bold,
            color = micFg,
            maxLines = 1
        )
    }
}

@Composable
private fun StrumPreviewActionPill(
    isTight: Boolean,
    onClick: () -> Unit
) {
    val strumShape = RoundedCornerShape(50)
    Row(
        modifier = Modifier
            .clip(strumShape)
            .background(GuitarTheme.surface.copy(alpha = 0.95f))
            .border(1.2.dp, GuitarTheme.border, strumShape)
            .clickable(onClick = onClick)
            .padding(
                horizontal = 10.dp,
                vertical = if (isTight) 6.dp else 7.dp
            ),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Icon(
            imageVector = Icons.AutoMirrored.Rounded.VolumeUp,
            contentDescription = null,
            tint = GuitarTheme.ink,
            modifier = Modifier.size(if (isTight) 14.dp else 16.dp)
        )
        Text(
            text = "Gảy thử",
            fontSize = if (isTight) 11.sp else 12.sp,
            fontWeight = FontWeight.Bold,
            color = GuitarTheme.ink,
            maxLines = 1
        )
    }
}

@Composable
private fun MinimalPipOverlayBadge(
    currentPose: Hand3DPose,
    capoFret: Int,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier,
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        val chordName = currentPose.chordName
        val pillShape = RoundedCornerShape(50)
        if (chordName != null) {
            val sounding = Hand3DPoseEngine.transposedChordName(chordName, capoFret)
            val label = if (capoFret > 0 && sounding != chordName) "$chordName → $sounding" else chordName
            Box(
                modifier = Modifier
                    .clip(pillShape)
                    .background(GuitarTheme.primary)
                    .padding(horizontal = 9.dp, vertical = 4.dp)
            ) {
                Text(
                    text = label,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.ExtraBold,
                    color = Color.White,
                    maxLines = 1
                )
            }
        } else {
            Box(
                modifier = Modifier
                    .clip(pillShape)
                    .background(GuitarTheme.surface.copy(alpha = 0.92f))
                    .border(1.dp, GuitarTheme.border, pillShape)
                    .padding(horizontal = 8.dp, vertical = 4.dp)
            ) {
                Text(
                    text = currentPose.title,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Bold,
                    color = GuitarTheme.ink,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }

        if (capoFret > 0) {
            Box(
                modifier = Modifier
                    .clip(pillShape)
                    .background(GuitarTheme.starGold.copy(alpha = 0.35f))
                    .border(1.dp, GuitarTheme.gold.copy(alpha = 0.7f), pillShape)
                    .padding(horizontal = 7.dp, vertical = 3.5.dp)
            ) {
                Text(
                    text = "Capo $capoFret",
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = CAPO_PIP_TEXT_AMBER,
                    maxLines = 1
                )
            }
        }
    }
}

@Composable
private fun CapoDropdownPill(
    currentPose: Hand3DPose,
    capoFret: Int,
    isCompactLabels: Boolean,
    isExpanded: Boolean,
    onExpandedChange: (Boolean) -> Unit,
    onCapoSelect: (Int) -> Unit
) {
    Box {
        val pillShape = RoundedCornerShape(50)
        val isActive = capoFret > 0
        val fgColor = if (isActive) CAPO_TEXT_AMBER else GuitarTheme.ink
        val chordName = currentPose.chordName

        Row(
            modifier = Modifier
                .clip(pillShape)
                .background(
                    if (isActive) {
                        GuitarTheme.starGold.copy(alpha = 0.42f)
                    } else {
                        GuitarTheme.surface.copy(alpha = 0.92f)
                    }
                )
                .border(
                    width = 1.dp,
                    color = if (isActive) GuitarTheme.gold else GuitarTheme.border,
                    shape = pillShape
                )
                .clickable { onExpandedChange(!isExpanded) }
                .padding(horizontal = if (isCompactLabels) 7.5.dp else 9.dp, vertical = 5.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Icon(
                imageVector = Icons.Rounded.AttachFile,
                contentDescription = if (isActive) "Đang kẹp Capo phím $capoFret" else "Chọn phím kẹp Capo",
                tint = fgColor,
                modifier = Modifier.size(13.dp)
            )
            val labelText = when {
                isActive && chordName != null && !isCompactLabels -> {
                    "Capo $capoFret → ${Hand3DPoseEngine.transposedChordName(chordName, capoFret)}"
                }
                isActive -> "Capo $capoFret"
                !isCompactLabels -> "Capo"
                else -> null
            }
            if (labelText != null) {
                Text(
                    text = labelText,
                    fontSize = 10.5.sp,
                    fontWeight = FontWeight.Bold,
                    color = fgColor,
                    maxLines = 1
                )
            }
        }

        DropdownMenu(
            expanded = isExpanded,
            onDismissRequest = { onExpandedChange(false) },
            modifier = Modifier.background(GuitarTheme.surface)
        ) {
            DropdownMenuItem(
                text = {
                    Text(
                        text = "Không kẹp Capo (Phím 0)",
                        fontSize = 13.sp,
                        fontWeight = if (capoFret == 0) FontWeight.Bold else FontWeight.Medium,
                        color = GuitarTheme.ink
                    )
                },
                leadingIcon = {
                    if (capoFret == 0) {
                        Icon(
                            imageVector = Icons.Rounded.Check,
                            contentDescription = null,
                            tint = GuitarTheme.mint,
                            modifier = Modifier.size(16.dp)
                        )
                    }
                },
                onClick = { onCapoSelect(0) }
            )
            for (fret in 1..MAX_CAPO_FRET) {
                val hint = if (chordName != null) {
                    " · $chordName → ${Hand3DPoseEngine.transposedChordName(chordName, fret)}"
                } else {
                    " (+$fret bán âm)"
                }
                DropdownMenuItem(
                    text = {
                        Text(
                            text = "Kẹp Capo Phím $fret$hint",
                            fontSize = 13.sp,
                            fontWeight = if (capoFret == fret) FontWeight.Bold else FontWeight.Medium,
                            color = GuitarTheme.ink
                        )
                    },
                    leadingIcon = {
                        Icon(
                            imageVector = if (capoFret == fret) Icons.Rounded.Check else Icons.Rounded.AttachFile,
                            contentDescription = null,
                            tint = if (capoFret == fret) GuitarTheme.mint else GuitarTheme.gold,
                            modifier = Modifier.size(16.dp)
                        )
                    },
                    onClick = { onCapoSelect(fret) }
                )
            }
        }
    }
}

@Composable
private fun ColorBandTogglePill(
    shouldShowColorBands: Boolean,
    isCompactLabels: Boolean,
    onToggle: () -> Unit
) {
    val pillShape = RoundedCornerShape(50)
    val fg = if (shouldShowColorBands) Color.White else GuitarTheme.ink
    Row(
        modifier = Modifier
            .clip(pillShape)
            .background(
                if (shouldShowColorBands) {
                    GuitarTheme.oceanBlue
                } else {
                    GuitarTheme.surface.copy(alpha = 0.92f)
                }
            )
            .border(
                width = 1.dp,
                color = if (shouldShowColorBands) GuitarTheme.oceanBlue else GuitarTheme.border,
                shape = pillShape
            )
            .clickable(onClick = onToggle)
            .padding(horizontal = if (isCompactLabels) 8.dp else 9.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Icon(
            imageVector = Icons.Rounded.Palette,
            contentDescription = if (shouldShowColorBands) "Ẩn đai màu ngón tay" else "Hiện đai màu ngón tay",
            tint = fg,
            modifier = Modifier.size(13.dp)
        )
        if (!isCompactLabels) {
            Text(
                text = "Đai màu",
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold,
                color = fg,
                maxLines = 1
            )
        }
    }
}

@Composable
private fun ChordSwitcherRow(
    poses: List<Hand3DPose>,
    selectedIndex: Int,
    isTight: Boolean,
    onSelect: (Int) -> Unit,
    modifier: Modifier = Modifier
) {
    Row(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        poses.forEachIndexed { idx, item ->
            val isActive = idx == selectedIndex
            val pillShape = RoundedCornerShape(50)
            Box(
                modifier = Modifier
                    .defaultMinSize(minWidth = 40.dp, minHeight = if (isTight) 34.dp else 40.dp)
                    .clip(pillShape)
                    .background(
                        if (isActive) {
                            GuitarTheme.oceanBlue
                        } else {
                            GuitarTheme.surface.copy(alpha = 0.92f)
                        }
                    )
                    .border(
                        width = 1.dp,
                        color = if (isActive) GuitarTheme.oceanBlue else GuitarTheme.border,
                        shape = pillShape
                    )
                    .clickable { onSelect(idx) }
                    .padding(horizontal = if (isTight) 8.dp else 10.dp, vertical = 4.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = item.chordName ?: "${idx + 1}",
                    fontSize = if (isTight) 10.5.sp else 12.sp,
                    fontWeight = FontWeight.Bold,
                    color = if (isActive) Color.White else GuitarTheme.ink,
                    maxLines = 1
                )
            }
        }
    }
}

@Composable
private fun MicStatusBanner(
    currentPose: Hand3DPose,
    capoFret: Int,
    isMicVerified: Boolean,
    micMatchScore: Double,
    isTight: Boolean
) {
    val chordName = currentPose.chordName
    val targetTitle = if (chordName != null) {
        if (capoFret > 0) {
            "$chordName (Capo $capoFret · âm ${Hand3DPoseEngine.transposedChordName(chordName, capoFret)})"
        } else {
            chordName
        }
    } else {
        currentPose.title
    }
    val pct = (micMatchScore.coerceIn(0.0, 1.0) * 100.0).roundToInt()
    val bannerShape = RoundedCornerShape(50)

    Row(
        modifier = Modifier
            .clip(bannerShape)
            .background(GuitarTheme.surface.copy(alpha = 0.95f))
            .border(
                width = 1.3.dp,
                color = if (isMicVerified) GuitarTheme.mint else GuitarTheme.oceanBlue,
                shape = bannerShape
            )
            .padding(horizontal = 10.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(7.dp)
    ) {
        Icon(
            imageVector = if (isMicVerified) Icons.Rounded.CheckCircle else Icons.Rounded.GraphicEq,
            contentDescription = null,
            tint = if (isMicVerified) GuitarTheme.mint else GuitarTheme.oceanBlue,
            modifier = Modifier.size(14.dp)
        )
        Text(
            text = if (isMicVerified) {
                "Bấm chuẩn $targetTitle! Tiếng dây vang sạch ✓"
            } else {
                "Gảy $targetTitle trên đàn thật... ($pct%)"
            },
            fontSize = if (isTight) 10.5.sp else 11.5.sp,
            fontWeight = FontWeight.Bold,
            color = GuitarTheme.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun StepInstructionBar(
    currentPose: Hand3DPose,
    stepBannerText: String?,
    highlightedFinger: Int?,
    activeStepIndex: Int?,
    pressedFingers: Set<Int>,
    isPlayingSequence: Boolean,
    shouldShowColorBands: Boolean,
    isTight: Boolean,
    onResetPose: () -> Unit,
    onFocusStep: (Int) -> Unit
) {
    val banner = stepBannerText ?: currentPose.subtitle
    val dotColor = if (highlightedFinger != null) {
        GuitarTheme.fingerColor(highlightedFinger)
    } else {
        GuitarTheme.primary
    }
    val cardShape = RoundedCornerShape(12.dp)

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(cardShape)
            .background(GuitarTheme.surface)
            .border(1.2.dp, GuitarTheme.border, cardShape)
            .padding(horizontal = 10.dp, vertical = if (isTight) 6.dp else 8.dp),
        verticalArrangement = Arrangement.spacedBy(if (isTight) 4.dp else 6.dp)
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            Box(
                modifier = Modifier
                    .size(8.dp)
                    .background(dotColor, CircleShape)
            )
            Text(
                text = banner,
                fontSize = if (isTight) 11.sp else 12.sp,
                fontWeight = FontWeight.Bold,
                color = GuitarTheme.ink,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f)
            )
            if (currentPose.steps.isNotEmpty() && !isPlayingSequence && pressedFingers.size < 4) {
                Text(
                    text = "Hiện đủ ngón",
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    color = GuitarTheme.oceanBlue,
                    modifier = Modifier
                        .clickable(onClick = onResetPose)
                        .padding(horizontal = 4.dp, vertical = 2.dp)
                )
            }
        }

        if (currentPose.steps.isNotEmpty()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(5.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                currentPose.steps.forEachIndexed { idx, step ->
                    val isCurrent = activeStepIndex == idx
                    val isPlaced = pressedFingers.contains(step.finger)
                    val chipColor = GuitarTheme.fingerColor(step.finger)
                    val chipShape = RoundedCornerShape(50)
                    val range = step.barreRange
                    val stepLabel = if (step.isBarre && range != null) {
                        "B${idx + 1}: Ngón ${step.finger} · Chặn D${range.last}–D${range.first} P${step.fret}"
                    } else {
                        "B${idx + 1}: Ngón ${step.finger} · D${step.string} P${step.fret}"
                    }

                    Row(
                        modifier = Modifier
                            .clip(chipShape)
                            .background(
                                when {
                                    isCurrent -> GuitarTheme.primary
                                    isPlaced -> chipColor.copy(alpha = 0.16f)
                                    else -> GuitarTheme.raised
                                }
                            )
                            .border(
                                width = 1.dp,
                                color = if (isCurrent) GuitarTheme.primaryDeep else chipColor.copy(alpha = 0.55f),
                                shape = chipShape
                            )
                            .clickable { onFocusStep(idx) }
                            .padding(horizontal = 8.dp, vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(7.dp)
                                .background(
                                    if (isCurrent) Color.White else chipColor,
                                    CircleShape
                                )
                        )
                        Text(
                            text = stepLabel,
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Bold,
                            color = if (isCurrent) Color.White else GuitarTheme.ink,
                            maxLines = 1
                        )
                    }
                }
            }
        }

        if (shouldShowColorBands && currentPose.steps.isNotEmpty()) {
            val activeFingers = currentPose.steps.mapTo(HashSet(4)) { it.finger }
            val barreRange = currentPose.steps.firstOrNull { it.isBarre && it.finger == 1 }?.barreRange

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                FINGER_LEGEND_ITEMS
                    .filter { activeFingers.contains(it.first) }
                    .forEach { (finger, label) ->
                        val fingerColor = GuitarTheme.fingerColor(finger)
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(3.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(6.dp)
                                    .background(fingerColor, CircleShape)
                            )
                            Text(
                                text = label,
                                fontSize = 9.5.sp,
                                fontWeight = FontWeight.Bold,
                                color = GuitarTheme.ink,
                                maxLines = 1
                            )
                            if (finger == 1 && barreRange != null) {
                                val badgeShape = RoundedCornerShape(50)
                                Spacer(modifier = Modifier.width(1.dp))
                                Box(
                                    modifier = Modifier
                                        .clip(badgeShape)
                                        .background(fingerColor.copy(alpha = 0.16f))
                                        .border(0.8.dp, fingerColor.copy(alpha = 0.55f), badgeShape)
                                        .padding(horizontal = 5.dp, vertical = 1.5.dp)
                                ) {
                                    Text(
                                        text = "CHẶN HẾT D${barreRange.last}–D${barreRange.first}",
                                        fontSize = 9.5.sp,
                                        fontWeight = FontWeight.ExtraBold,
                                        color = GuitarTheme.oceanBlue,
                                        maxLines = 1
                                    )
                                }
                            }
                        }
                    }

                if (activeFingers.size < 4) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(3.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(6.dp)
                                .background(HUMAN_SKIN_DOT_COLOR, CircleShape)
                        )
                        Text(
                            text = "Màu da = Ngón nghỉ",
                            fontSize = 9.5.sp,
                            fontWeight = FontWeight.Medium,
                            color = GuitarTheme.muted,
                            maxLines = 1
                        )
                    }
                }
            }
        }
    }
}

private fun buildActivePluckInstruction(pose: Hand3DPose): String {
    val activeStrings = (0 until minOf(6, pose.stringStates.size)).mapNotNull { idx ->
        if (pose.stringStates[idx] == StringPluckState.Muted) null else (6 - idx)
    }
    val highest = activeStrings.firstOrNull() ?: return "Gảy thử âm thanh"
    val lowest = activeStrings.lastOrNull() ?: return "Gảy thử âm thanh"
    val muted = (0 until minOf(6, pose.stringStates.size)).mapNotNull { idx ->
        if (pose.stringStates[idx] == StringPluckState.Muted) (6 - idx) else null
    }
    return if (muted.isEmpty()) {
        "Quạt từ Dây $highest xuống Dây $lowest"
    } else {
        "Quạt từ Dây $highest xuống Dây $lowest (Không gảy Dây ${muted.joinToString(",")})"
    }
}
