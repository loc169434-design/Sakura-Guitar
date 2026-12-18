package com.loctandev.sakuraguitar.gl3d

import android.Manifest
import android.app.Activity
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
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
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
import com.loctandev.sakuraguitar.MainActivity
import com.loctandev.sakuraguitar.core.audio.ChordRecognizer
import com.loctandev.sakuraguitar.core.audio.GuitarAudioEngine
import com.loctandev.sakuraguitar.core.audio.GuitarTuning
import com.loctandev.sakuraguitar.core.audio.LiveTutorEngine
import com.loctandev.sakuraguitar.core.audio.PracticeSoundEngine
import com.loctandev.sakuraguitar.core.audio.TutorDiagnosis
import com.loctandev.sakuraguitar.core.audio.TutorMistakeKind
import com.loctandev.sakuraguitar.core.model.ChordShape
import com.loctandev.sakuraguitar.core.model.FingerPlacementStep
import com.loctandev.sakuraguitar.core.model.GuitarInstrument
import com.loctandev.sakuraguitar.core.model.Hand3DCameraPreset
import com.loctandev.sakuraguitar.core.model.Hand3DPose
import com.loctandev.sakuraguitar.core.model.Hand3DPoseEngine
import com.loctandev.sakuraguitar.core.model.Pitch
import com.loctandev.sakuraguitar.core.model.StringPluckState
import com.loctandev.sakuraguitar.ui.localized
import com.loctandev.sakuraguitar.ui.GuitarTheme
import com.loctandev.sakuraguitar.ui.SakuraIcon
import com.loctandev.sakuraguitar.ui.SakuraIconName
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
private const val AUTO_ADVANCE_VERIFIED_POSE_DELAY_MS = 900L
private const val MIC_CHORD_MATCH_THRESHOLD = 0.48f
private const val MIC_NOTE_TOLERANCE_CENTS = 38.0
private const val MIN_CAPO_FRET = 0
private const val MAX_CAPO_FRET = 7
private const val MIN_REFERENCE_A4_HZ = 435
private const val MAX_REFERENCE_A4_HZ = 445
private const val STANDARD_REFERENCE_A4_HZ = 440

private val STAGE_CREAM_BG = Color(0xFFF1F4F8)
private val PHOTO_STAGE_DARK_BG = Color(0xFF1F1915)
private val CAPO_TEXT_AMBER = Color(0xFF78350F)
private val CAPO_PIP_TEXT_AMBER = Color(0xFF92400E)
private val ALL_PRESSED_FINGERS = setOf(1, 2, 3, 4)

private fun circledFingerSymbol(finger: Int): String {
    return when (finger) {
        1 -> "①"
        2 -> "②"
        3 -> "③"
        4 -> "④"
        else -> "$finger"
    }
}

private fun cameraPresetShortChipLabel(preset: Hand3DCameraPreset): String {
    return when (preset) {
        Hand3DCameraPreset.PLAYER_POV -> localized("Góc nhìn", "View")
        Hand3DCameraPreset.SIDE_3D -> localized("Nghiêng", "Side")
        Hand3DCameraPreset.TUNNEL_ARCH -> localized("Vòm", "Arch")
        Hand3DCameraPreset.FRONT -> localized("Thẳng", "Front")
    }
}

private fun cameraPresetSakuraIcon(preset: Hand3DCameraPreset): SakuraIconName {
    return when (preset) {
        Hand3DCameraPreset.PLAYER_POV -> SakuraIconName.EyePov
        Hand3DCameraPreset.SIDE_3D -> SakuraIconName.CubeAngle
        Hand3DCameraPreset.TUNNEL_ARCH -> SakuraIconName.ArchTunnel
        Hand3DCameraPreset.FRONT -> SakuraIconName.TargetFront
    }
}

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
    tuningPitches: List<Int> = GuitarTuning.STANDARD.pitches,
    compact: Boolean = false,
    minimalOverlay: Boolean = false,
    externalPoseIndex: Int? = null,
    allChords: List<ChordShape> = emptyList(),
    externalDiagnosis: TutorDiagnosis? = null,
    externalProblemString: Int? = null,
    verifiedPoseIndices: Set<Int> = emptySet(),
    onMicVerified: (() -> Unit)? = null,
    onPoseIndexChanged: ((Int) -> Unit)? = null,
    onDiagnosisChanged: ((TutorDiagnosis?) -> Unit)? = null,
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
            listOf(Hand3DPoseEngine.poseForNotes(emptyList(), title = localized("Thế bấm tay trái", "Left-hand fingering")))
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
    var strumGlowToken by remember { mutableIntStateOf(0) }
    var micVerifiedGlowToken by remember { mutableIntStateOf(0) }

    var isMicChecking by remember { mutableStateOf(false) }
    var didStartAudioFromCoach by remember { mutableStateOf(false) }
    var micMatchScore by remember { mutableDoubleStateOf(0.0) }
    var isMicVerified by remember { mutableStateOf(false) }
    var liveDiagnosis by remember { mutableStateOf<TutorDiagnosis?>(null) }
    var liveStringStatuses by remember { mutableStateOf<Map<Int, Boolean>>(emptyMap()) }
    var internalVerifiedIndices by remember { mutableStateOf<Set<Int>>(emptySet()) }
    var isCapoMenuExpanded by remember { mutableStateOf(false) }
    var previousStepFrets by remember { mutableStateOf<List<Int?>?>(null) }

    var sequenceJob by remember { mutableStateOf<Job?>(null) }
    var micPollJob by remember { mutableStateOf<Job?>(null) }
    var autoAdvanceJob by remember { mutableStateOf<Job?>(null) }
    var glSurfaceViewRef by remember { mutableStateOf<Hand3DGlSurfaceView?>(null) }

    val debugDemoKind = remember(context, minimalOverlay, audioEngine) {
        if (!minimalOverlay && audioEngine != null) {
            val raw = (context as? Activity)?.intent?.getStringExtra(MainActivity.EXTRA_DEBUG_TUTOR_DEMO)
            TutorMistakeKind.fromDebugDemoKey(raw)
        } else {
            null
        }
    }

    val isDemoAutoOrbit = remember(context, minimalOverlay) {
        !minimalOverlay &&
            ((context as? Activity)?.intent?.getBooleanExtra(MainActivity.EXTRA_DEMO_AUTOPLAY, false) == true)
    }

    LaunchedEffect(isDemoAutoOrbit, chordVisualMode) {
        if (!isDemoAutoOrbit || chordVisualMode == CHORD_VISUAL_MODE_PHOTO) return@LaunchedEffect
        val startNs = System.nanoTime()
        while (isActive) {
            val t = (System.nanoTime() - startNs) / 1_000_000_000.0
            val dx = (2.6 * kotlin.math.cos(t * 1.15)).toFloat()
            val dy = (0.65 * kotlin.math.sin(t * 0.85)).toFloat()
            glSurfaceViewRef?.sceneRenderer?.applyOrbitDelta(dx, dy)
            delay(16L)
        }
    }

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
    val safeTuningPitches = if (tuningPitches.size >= 6) tuningPitches.take(6) else GuitarTuning.STANDARD.pitches
    val latestTuning by rememberUpdatedState(safeTuningPitches)
    val latestCapo by rememberUpdatedState(clampedCapo)
    val latestAllChords by rememberUpdatedState(allChords)
    val latestResolvedPoseIndex by rememberUpdatedState(resolvedPoseIndex)
    val latestOnMicVerified by rememberUpdatedState(onMicVerified)
    val latestOnPoseIndexChanged by rememberUpdatedState(onPoseIndexChanged)
    val latestOnDiagnosisChanged by rememberUpdatedState(onDiagnosisChanged)

    val combinedVerifiedIndices = remember(internalVerifiedIndices, verifiedPoseIndices) {
        internalVerifiedIndices + verifiedPoseIndices
    }

    fun updateLiveDiagnosis(newDiagnosis: TutorDiagnosis?, newStatuses: Map<Int, Boolean> = newDiagnosis?.stringStatuses.orEmpty()) {
        liveDiagnosis = newDiagnosis
        liveStringStatuses = newStatuses
        latestOnDiagnosisChanged?.invoke(newDiagnosis)
    }

    fun currentReferenceA4Hz(): Int {
        return prefs.getInt(KEY_REFERENCE_A4_HZ, STANDARD_REFERENCE_A4_HZ)
            .coerceIn(MIN_REFERENCE_A4_HZ, MAX_REFERENCE_A4_HZ)
    }

    fun resetPoseState() {
        pressedFingers = ALL_PRESSED_FINGERS
        activeStepIndex = null
        highlightedFinger = null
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
        val verifiedStatuses = LinkedHashMap<Int, Boolean>()
        for (idx in 0 until minOf(6, latestCurrentPose.stringStates.size)) {
            if (latestCurrentPose.stringStates[idx] !is StringPluckState.Muted) {
                verifiedStatuses[6 - idx] = true
            }
        }
        updateLiveDiagnosis(newDiagnosis = null, newStatuses = verifiedStatuses)
        val verifiedIdx = latestResolvedPoseIndex
        val updatedVerified = internalVerifiedIndices + verifiedIdx + verifiedPoseIndices
        internalVerifiedIndices = internalVerifiedIndices + verifiedIdx
        stopMicCheck(shouldStopEngine = true)
        latestOnMicVerified?.invoke()

        if (safePoses.size > 1 && externalPoseIndex == null) {
            val nextUnverified = ((verifiedIdx + 1) until safePoses.size).firstOrNull { it !in updatedVerified }
            if (nextUnverified != null) {
                autoAdvanceJob?.cancel()
                autoAdvanceJob = coroutineScope.launch {
                    delay(AUTO_ADVANCE_VERIFIED_POSE_DELAY_MS)
                    if (isActive) {
                        selectedPoseIndex = nextUnverified
                        latestOnPoseIndexChanged?.invoke(nextUnverified)
                        isMicVerified = false
                        micMatchScore = 0.0
                        updateLiveDiagnosis(null, emptyMap())
                        resetPoseState()
                    }
                }
            }
        }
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
        val recentPcm = engine.recentSamples.value
        val recentRate = engine.recentSampleRate.value
        val overlapProb = engine.lastOverlapProbability.value

        if (activeFrets.size >= 2) {
            val fingers = List(6) { idx ->
                val state = pose.stringStates.getOrNull(idx)
                if (state is StringPluckState.Fretted) state.finger else 0
            }
            if (recentPcm.size >= 256) {
                val outcome = LiveTutorEngine.diagnoseChord(
                    chordName = pose.chordName,
                    frets = baseFrets,
                    fingers = fingers,
                    capoFret = shift,
                    samples = recentPcm,
                    sampleRate = recentRate,
                    reading = currentReading,
                    allChords = latestAllChords,
                    detectedStroke = currentChroma?.detectedStroke,
                    tuning = latestTuning,
                    referenceA4 = currentReferenceA4Hz()
                )
                micMatchScore = outcome.score.toDouble()
                if (outcome.matched && outcome.diagnosis == null) {
                    confirmMicVerified()
                } else if (outcome.diagnosis != null) {
                    updateLiveDiagnosis(outcome.diagnosis, outcome.stringStatuses)
                } else if (outcome.stringStatuses.isNotEmpty()) {
                    liveStringStatuses = outcome.stringStatuses
                }
            } else if (currentChroma != null) {
                val shiftedFrets = Hand3DPoseEngine.transposedFrets(baseFrets, shift)
                val targetPcs = ChordRecognizer.pitchClasses(shiftedFrets, latestTuning)
                val evaluation = ChordRecognizer.matches(
                    chroma = currentChroma.bins,
                    pitchClasses = targetPcs,
                    threshold = MIC_CHORD_MATCH_THRESHOLD
                )
                micMatchScore = evaluation.score.toDouble()
                if (evaluation.matched) {
                    confirmMicVerified()
                }
            }
        } else if (currentReading != null) {
            val (firstString, firstShiftedFret) = activeFrets.first()
            val relativeTargetFret = (firstShiftedFret - shift).coerceAtLeast(0)
            val expectedFinger = (pose.stringStates.getOrNull(6 - firstString) as? StringPluckState.Fretted)?.finger
            val tuningPitches = latestTuning
            val targetMidi = tuningPitches[(6 - firstString).coerceIn(0, 5)] + firstShiftedFret
            val targetHz = Pitch.frequency(targetMidi, reference = currentReferenceA4Hz())
            val centsOff = abs(Pitch.cents(currentReading.frequency, from = targetHz))
            micMatchScore = (1.0 - centsOff / 100.0).coerceAtLeast(0.0)

            val singleDiag = LiveTutorEngine.diagnoseSingleNote(
                expectedString = firstString,
                expectedFret = relativeTargetFret,
                expectedFinger = expectedFinger,
                capoFret = shift,
                reading = currentReading,
                overlapProbability = overlapProb,
                tuning = tuningPitches,
                referenceA4 = currentReferenceA4Hz()
            )
            if (singleDiag == null && centsOff <= MIC_NOTE_TOLERANCE_CENTS) {
                confirmMicVerified()
            } else if (singleDiag != null) {
                val faultStr = singleDiag.problemString ?: firstString
                updateLiveDiagnosis(singleDiag, mapOf(faultStr to false))
            }
        }
    }

    fun beginMicListeningLoop() {
        val engine = audioEngine ?: return
        autoAdvanceJob?.cancel()
        autoAdvanceJob = null
        sequenceJob?.cancel()
        sequenceJob = null
        isPlayingSequence = false
        isMicVerified = false
        micMatchScore = 0.0
        updateLiveDiagnosis(null, emptyMap())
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
        val tuningPitches = latestTuning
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
                tuning = latestTuning,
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
            tuning = latestTuning,
            stroke = "d",
            length = 1.5,
            instrument = instrument
        )
    }

    fun selectPoseAtIndex(index: Int) {
        autoAdvanceJob?.cancel()
        autoAdvanceJob = null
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
        isMicVerified = clampedIdx in combinedVerifiedIndices
        micMatchScore = if (isMicVerified) 1.0 else 0.0
        updateLiveDiagnosis(null, emptyMap())
        resetPoseState()
        val newFrets = Hand3DPoseEngine.transposedFrets(
            Hand3DPoseEngine.fretsForPose(safePoses[clampedIdx]),
            clampedCapo
        )
        strumGlowToken += 1
        soundEngine.playChordWithSlide(
            fromFrets = oldFrets,
            toFrets = newFrets,
            tuning = latestTuning,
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
        if (activeStepIndex == index && pressedFingers.size < steps.size) {
            resetPoseState()
            playFullPoseSound()
            return
        }
        val step = steps[index]
        val placed = LinkedHashSet<Int>()
        for (i in 0..index) {
            placed.add(steps[i].finger)
        }
        pressedFingers = placed
        activeStepIndex = index
        highlightedFinger = step.finger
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
            playFullPoseSound()
            sequenceJob = coroutineScope.launch {
                delay(EMPTY_SEQUENCE_HOLD_MS)
                isPlayingSequence = false
            }
            return
        }

        pressedFingers = emptySet()
        activeStepIndex = null
        highlightedFinger = null
        previousStepFrets = null

        sequenceJob = coroutineScope.launch {
            delay(STEP_PREP_DELAY_MS)
            val placed = LinkedHashSet<Int>()
            for ((idx, step) in steps.withIndex()) {
                if (!isActive) return@launch
                placed.add(step.finger)
                pressedFingers = placed.toSet()
                activeStepIndex = idx
                highlightedFinger = step.finger
                playSingleStepNote(step)
                delay(STEP_ADVANCE_DELAY_MS)
            }
            if (!isActive) return@launch
            highlightedFinger = null
            activeStepIndex = null
            playFullPoseSound()
            delay(STEP_FINISH_HOLD_MS)
            if (isActive) {
                isPlayingSequence = false
            }
        }
    }

    LaunchedEffect(poses) {
        autoAdvanceJob?.cancel()
        autoAdvanceJob = null
        stopMicCheck(shouldStopEngine = true)
        selectedPoseIndex = 0
        internalVerifiedIndices = emptySet()
        latestOnPoseIndexChanged?.invoke(0)
        isMicVerified = false
        micMatchScore = 0.0
        resetPoseState()
        val pose0 = safePoses.firstOrNull()
        if (debugDemoKind != null && pose0 != null) {
            val demoDiag = LiveTutorEngine.demoDiagnosis(kind = debugDemoKind, pose = pose0)
            updateLiveDiagnosis(demoDiag, demoDiag.stringStatuses)
        } else {
            updateLiveDiagnosis(null, emptyMap())
        }
    }

    LaunchedEffect(externalPoseIndex) {
        if (externalPoseIndex == null) return@LaunchedEffect
        stopMicCheck(shouldStopEngine = true)
        isMicVerified = externalPoseIndex in combinedVerifiedIndices
        micMatchScore = if (isMicVerified) 1.0 else 0.0
        resetPoseState()
        val activeP = safePoses.getOrNull(externalPoseIndex.coerceIn(0, safePoses.lastIndex))
        if (debugDemoKind != null && activeP != null && !isMicVerified) {
            val demoDiag = LiveTutorEngine.demoDiagnosis(kind = debugDemoKind, pose = activeP)
            updateLiveDiagnosis(demoDiag, demoDiag.stringStatuses)
        } else {
            updateLiveDiagnosis(null, emptyMap())
        }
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
            autoAdvanceJob?.cancel()
            autoAdvanceJob = null
            sequenceJob?.cancel()
            sequenceJob = null
            stopMicCheck(shouldStopEngine = true)
            glSurfaceViewRef?.onPause()
            glSurfaceViewRef = null
        }
    }

    val effectiveDiagnosis = externalDiagnosis ?: liveDiagnosis
    val effectiveProblemString = externalProblemString ?: effectiveDiagnosis?.problemString
    val effectiveHighlightedFinger = highlightedFinger ?: effectiveDiagnosis?.problemFinger
    val effectiveStringStatuses = if (liveStringStatuses.isNotEmpty()) {
        liveStringStatuses
    } else {
        effectiveDiagnosis?.stringStatuses.orEmpty()
    }

    val renderSnapshot = Hand3DRenderSnapshot(
        pose = currentPose,
        pressedFingers = pressedFingers,
        highlightedFinger = effectiveHighlightedFinger,
        problemString = effectiveProblemString,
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

        Column(
            modifier = Modifier.fillMaxSize(),
            verticalArrangement = Arrangement.spacedBy(if (isTight) 6.dp else 8.dp)
        ) {
            // Persisted 44dp US Segmented Capsule "[SakuraIcon(Hand3d) 3D | SakuraIcon(CameraPhoto) Ảnh]" (+ chord pills)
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
                            verifiedIndices = combinedVerifiedIndices,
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
                        width = when {
                            isMicVerified -> 2.2.dp
                            effectiveProblemString != null -> 2.0.dp
                            else -> 1.5.dp
                        },
                        color = when {
                            isMicVerified -> GuitarTheme.mint
                            effectiveProblemString != null -> GuitarTheme.pink
                            else -> GuitarTheme.border
                        },
                        shape = stageShape
                    )
            ) {
                if (!minimalOverlay && chordVisualMode == CHORD_VISUAL_MODE_PHOTO && activeChordPhotoBitmap != null) {
                    Image(
                        bitmap = activeChordPhotoBitmap,
                        contentDescription = localized("${currentPose.title} · Ảnh tay thật", "${currentPose.title} · Hand photo"),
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

                        if (isMicChecking || isMicVerified || effectiveDiagnosis != null) {
                            MicStatusBanner(
                                currentPose = currentPose,
                                capoFret = clampedCapo,
                                isMicVerified = isMicVerified,
                                micMatchScore = micMatchScore,
                                diagnosis = effectiveDiagnosis,
                                stringStatuses = effectiveStringStatuses,
                                problemString = effectiveProblemString,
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
                            Spacer(modifier = Modifier.weight(1f))

                            LiveMicVerifyActionPill(
                                isMicVerified = isMicVerified,
                                isMicChecking = isMicChecking,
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
                                    val presetFg = if (isActive) Color.White else GuitarTheme.slateInactiveFg
                                    Row(
                                        modifier = Modifier
                                            .clip(pillShape)
                                            .background(
                                                if (isActive) {
                                                    GuitarTheme.slateActive
                                                } else {
                                                    GuitarTheme.surface.copy(alpha = 0.94f)
                                                }
                                            )
                                            .border(
                                                width = 1.dp,
                                                color = if (isActive) GuitarTheme.slateActive else GuitarTheme.border,
                                                shape = pillShape
                                            )
                                            .clickable {
                                                cameraPreset = preset
                                                cameraResetToken += 1
                                            }
                                            .padding(
                                                horizontal = if (isNarrowControls) 7.dp else if (isTight) 8.5.dp else 10.dp,
                                                vertical = 5.5.dp
                                            ),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                                    ) {
                                        SakuraIcon(
                                            name = cameraPresetSakuraIcon(preset),
                                            size = 13.dp,
                                            tint = presetFg
                                        )
                                        Text(
                                            text = cameraPresetShortChipLabel(preset),
                                            fontSize = if (isNarrowControls) 10.sp else if (isTight) 10.5.sp else 11.sp,
                                            fontWeight = FontWeight.Bold,
                                            color = presetFg,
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
                                    verifiedIndices = combinedVerifiedIndices,
                                    isTight = isTight,
                                    onSelect = ::selectPoseAtIndex
                                )
                            }
                        }

                        if (!hasChordPhotoOption && shouldStackChordPills && externalPoseIndex == null) {
                            ChordSwitcherRow(
                                poses = safePoses,
                                selectedIndex = resolvedPoseIndex,
                                verifiedIndices = combinedVerifiedIndices,
                                isTight = true,
                                onSelect = ::selectPoseAtIndex,
                                modifier = Modifier.horizontalScroll(rememberScrollState())
                            )
                        }

                        if (isMicChecking || isMicVerified || effectiveDiagnosis != null) {
                            MicStatusBanner(
                                currentPose = currentPose,
                                capoFret = clampedCapo,
                                isMicVerified = isMicVerified,
                                micMatchScore = micMatchScore,
                                diagnosis = effectiveDiagnosis,
                                stringStatuses = effectiveStringStatuses,
                                problemString = effectiveProblemString,
                                isTight = isTight
                            )
                        }

                        Spacer(modifier = Modifier.weight(1f))

                        // Bottom Overlay Action Row: Live Mic Check + Step Sequence + Strum
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Spacer(modifier = Modifier.weight(1f))

                            LiveMicVerifyActionPill(
                                isMicVerified = isMicVerified,
                                isMicChecking = isMicChecking,
                                isTight = isTight,
                                onClick = ::toggleMicCheck
                            )

                            if (currentPose.steps.isNotEmpty()) {
                                val seqShape = RoundedCornerShape(50)
                                val seqLabel = if (isPlayingSequence) localized("Dừng", "Stop") else localized("Từng ngón", "Finger steps")
                                Row(
                                    modifier = Modifier
                                        .shadow(2.dp, seqShape)
                                        .clip(seqShape)
                                        .background(if (isPlayingSequence) GuitarTheme.slateActive else GuitarTheme.primary)
                                        .clickable { toggleStepSequence() }
                                        .padding(
                                            horizontal = if (isTight) 10.dp else 12.dp,
                                            vertical = if (isTight) 6.dp else 7.dp
                                        ),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                                ) {
                                    SakuraIcon(
                                        name = if (isPlayingSequence) SakuraIconName.Pause else SakuraIconName.Play,
                                        tint = Color.White,
                                        size = if (isTight) 13.dp else 15.dp
                                    )
                                    Text(
                                        text = seqLabel,
                                        fontSize = if (isTight) 11.sp else 12.sp,
                                        fontWeight = FontWeight.Bold,
                                        color = Color.White,
                                        maxLines = 1
                                    )
                                }
                            }

                            StrumPreviewActionPill(
                                isTight = isTight,
                                onClick = ::playFullPoseSound
                            )
                        }
                    }
                }
            }

            if (!minimalOverlay && currentPose.steps.isNotEmpty()) {
                StepInstructionBar(
                    currentPose = currentPose,
                    activeStepIndex = activeStepIndex,
                    pressedFingers = pressedFingers,
                    isPlayingSequence = isPlayingSequence,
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
            .background(GuitarTheme.surfaceMuted)
            .border(1.dp, GuitarTheme.border, containerShape)
            .padding(3.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        VisualModePillOption(
            label = "3D",
            sakuraIcon = SakuraIconName.Hand3d,
            isSelected = !isPhotoSelected,
            onClick = { onSelectMode(CHORD_VISUAL_MODE_3D) }
        )
        VisualModePillOption(
            label = localized("Ảnh", "Photo"),
            sakuraIcon = SakuraIconName.CameraPhoto,
            isSelected = isPhotoSelected,
            onClick = { onSelectMode(CHORD_VISUAL_MODE_PHOTO) }
        )
    }
}

@Composable
private fun VisualModePillOption(
    label: String,
    sakuraIcon: SakuraIconName,
    isSelected: Boolean,
    onClick: () -> Unit
) {
    val pillShape = RoundedCornerShape(50)
    val fgColor = if (isSelected) GuitarTheme.ink else GuitarTheme.inkSecondary
    Box(
        modifier = Modifier
            .defaultMinSize(minWidth = 76.dp, minHeight = 38.dp)
            .then(
                if (isSelected) {
                    Modifier
                        .shadow(
                            elevation = 2.dp,
                            shape = pillShape,
                            ambientColor = Color(0x160F172A),
                            spotColor = Color(0x220F172A)
                        )
                        .background(GuitarTheme.surface, pillShape)
                        .border(1.dp, GuitarTheme.borderSubtle, pillShape)
                } else {
                    Modifier
                }
            )
            .clip(pillShape)
            .clickable(role = Role.Tab, onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 7.dp),
        contentAlignment = Alignment.Center
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp)
        ) {
            SakuraIcon(
                name = sakuraIcon,
                size = 15.dp,
                tint = fgColor
            )
            Text(
                text = label,
                fontSize = 12.sp,
                fontWeight = if (isSelected) FontWeight.Bold else FontWeight.SemiBold,
                color = fgColor,
                maxLines = 1
            )
        }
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
            text = prefix,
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
    isTight: Boolean,
    onClick: () -> Unit
) {
    val micShape = RoundedCornerShape(50)
    val micBg = when {
        isMicVerified -> GuitarTheme.mint
        isMicChecking -> GuitarTheme.slateActive
        else -> GuitarTheme.surface.copy(alpha = 0.96f)
    }
    val micFg = if (isMicChecking || isMicVerified) Color.White else GuitarTheme.ink
    val micLabel = when {
        isMicVerified -> localized("Chuẩn", "Verified")
        isMicChecking -> localized("Đang nghe...", "Listening...")
        else -> localized("Thử đàn", "Check playing")
    }
    Row(
        modifier = Modifier
            .shadow(1.5.dp, micShape)
            .clip(micShape)
            .background(micBg)
            .then(
                if (!isMicChecking && !isMicVerified) {
                    Modifier.border(1.dp, GuitarTheme.border, micShape)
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
        horizontalArrangement = Arrangement.spacedBy(5.dp)
    ) {
        SakuraIcon(
            name = if (isMicVerified) SakuraIconName.Check else SakuraIconName.Mic,
            tint = micFg,
            size = if (isTight) 13.dp else 15.dp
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
            .shadow(1.5.dp, strumShape)
            .clip(strumShape)
            .background(GuitarTheme.surface.copy(alpha = 0.96f))
            .border(1.dp, GuitarTheme.border, strumShape)
            .clickable(onClick = onClick)
            .padding(
                horizontal = 11.dp,
                vertical = if (isTight) 6.dp else 7.dp
            ),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(5.dp)
    ) {
        SakuraIcon(
            name = SakuraIconName.Speaker,
            tint = GuitarTheme.ink,
            size = if (isTight) 14.dp else 15.dp
        )
        Text(
            text = localized("Nghe", "Listen"),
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
        val fgColor = if (isActive) CAPO_TEXT_AMBER else GuitarTheme.slateInactiveFg
        val chordName = currentPose.chordName

        Row(
            modifier = Modifier
                .clip(pillShape)
                .background(
                    if (isActive) {
                        Color(0xFFFFFBEB)
                    } else {
                        GuitarTheme.surface.copy(alpha = 0.94f)
                    }
                )
                .border(
                    width = 1.dp,
                    color = if (isActive) Color(0xFFFCD34D) else GuitarTheme.border,
                    shape = pillShape
                )
                .clickable { onExpandedChange(!isExpanded) }
                .padding(horizontal = if (isCompactLabels) 8.dp else 10.dp, vertical = 5.5.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            SakuraIcon(
                name = SakuraIconName.Capo,
                contentDescription = if (isActive) localized("Đang kẹp Capo phím $capoFret", "Capo at fret $capoFret") else localized("Chọn phím kẹp Capo", "Choose capo fret"),
                tint = fgColor,
                size = 13.dp
            )
            val labelText = if (isActive) {
                "Capo $capoFret"
            } else if (!isCompactLabels) {
                "Capo"
            } else {
                null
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
                        text = localized("Không kẹp Capo (Phím 0)", "No capo (fret 0)"),
                        fontSize = 13.sp,
                        fontWeight = if (capoFret == 0) FontWeight.Bold else FontWeight.Medium,
                        color = GuitarTheme.ink
                    )
                },
                leadingIcon = {
                    if (capoFret == 0) {
                        SakuraIcon(
                            name = SakuraIconName.Check,
                            tint = GuitarTheme.mint,
                            size = 15.dp
                        )
                    }
                },
                onClick = { onCapoSelect(0) }
            )
            for (fret in 1..MAX_CAPO_FRET) {
                val hint = if (chordName != null) {
                    " · $chordName → ${Hand3DPoseEngine.transposedChordName(chordName, fret)}"
                } else {
                    localized(" (+$fret bán âm)", " (+$fret semitones)")
                }
                DropdownMenuItem(
                    text = {
                        Text(
                            text = localized("Kẹp Capo Phím $fret$hint", "Capo fret $fret$hint"),
                            fontSize = 13.sp,
                            fontWeight = if (capoFret == fret) FontWeight.Bold else FontWeight.Medium,
                            color = GuitarTheme.ink
                        )
                    },
                    leadingIcon = {
                        SakuraIcon(
                            name = if (capoFret == fret) SakuraIconName.Check else SakuraIconName.Capo,
                            tint = if (capoFret == fret) GuitarTheme.mint else GuitarTheme.inkSecondary,
                            size = 15.dp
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
    val fg = if (shouldShowColorBands) Color.White else GuitarTheme.slateInactiveFg
    Box(
        modifier = Modifier
            .clip(pillShape)
            .background(
                if (shouldShowColorBands) {
                    GuitarTheme.slateActive
                } else {
                    GuitarTheme.surface.copy(alpha = 0.94f)
                }
            )
            .border(
                width = 1.dp,
                color = if (shouldShowColorBands) GuitarTheme.slateActive else GuitarTheme.border,
                shape = pillShape
            )
            .clickable(onClick = onToggle)
            .padding(horizontal = if (isCompactLabels) 8.dp else 9.5.dp, vertical = 5.5.dp),
        contentAlignment = Alignment.Center
    ) {
        SakuraIcon(
            name = SakuraIconName.PaletteBand,
            contentDescription = if (shouldShowColorBands) localized("Ẩn đai màu ngón tay", "Hide finger colors") else localized("Hiện đai màu ngón tay", "Show finger colors"),
            tint = fg,
            size = 14.dp
        )
    }
}

@Composable
private fun ChordSwitcherRow(
    poses: List<Hand3DPose>,
    selectedIndex: Int,
    verifiedIndices: Set<Int> = emptySet(),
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
            val isVerified = idx in verifiedIndices
            val pillShape = RoundedCornerShape(50)
            Row(
                modifier = Modifier
                    .defaultMinSize(minWidth = 40.dp, minHeight = if (isTight) 34.dp else 38.dp)
                    .clip(pillShape)
                    .background(
                        when {
                            isActive -> GuitarTheme.slateActive
                            isVerified -> GuitarTheme.mintSoft
                            else -> GuitarTheme.surface.copy(alpha = 0.94f)
                        }
                    )
                    .border(
                        width = 1.dp,
                        color = when {
                            isActive -> GuitarTheme.slateActive
                            isVerified -> GuitarTheme.mint
                            else -> GuitarTheme.border
                        },
                        shape = pillShape
                    )
                    .clickable { onSelect(idx) }
                    .padding(horizontal = if (isTight) 8.dp else 10.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                if (isVerified) {
                    SakuraIcon(
                        name = SakuraIconName.Check,
                        size = 11.dp,
                        tint = if (isActive) GuitarTheme.tactileGreen else GuitarTheme.mint
                    )
                }
                Text(
                    text = item.chordName ?: "${idx + 1}",
                    fontSize = if (isTight) 10.5.sp else 12.sp,
                    fontWeight = FontWeight.Bold,
                    color = when {
                        isActive -> Color.White
                        isVerified -> GuitarTheme.mint
                        else -> GuitarTheme.slateInactiveFg
                    },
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
    diagnosis: TutorDiagnosis?,
    stringStatuses: Map<Int, Boolean>,
    problemString: Int?,
    isTight: Boolean
) {
    val chordName = currentPose.chordName
    val targetTitle = if (chordName != null) {
        if (capoFret > 0) {
            "$chordName → ${Hand3DPoseEngine.transposedChordName(chordName, capoFret)}"
        } else {
            chordName
        }
    } else {
        currentPose.title
    }
    val pct = (micMatchScore.coerceIn(0.0, 1.0) * 100.0).roundToInt()
    val bannerShape = RoundedCornerShape(50)
    val hasFault = !isMicVerified && diagnosis != null

    Row(
        modifier = Modifier
            .clip(bannerShape)
            .background(GuitarTheme.surface.copy(alpha = 0.97f))
            .border(
                width = if (hasFault || isMicVerified) 1.4.dp else 1.dp,
                color = when {
                    isMicVerified -> GuitarTheme.mint
                    hasFault -> GuitarTheme.pink
                    else -> GuitarTheme.border
                },
                shape = bannerShape
            )
            .padding(horizontal = 10.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(7.dp)
    ) {
        SakuraIcon(
            name = when {
                isMicVerified -> SakuraIconName.Check
                hasFault -> SakuraIconName.TargetFront
                else -> SakuraIconName.Mic
            },
            tint = when {
                isMicVerified -> GuitarTheme.mint
                hasFault -> GuitarTheme.pink
                else -> GuitarTheme.ink
            },
            size = 14.dp
        )
        Text(
            text = when {
                isMicVerified -> localized("Chuẩn $targetTitle · Dây vang sạch", "Verified $targetTitle · Clean strings")
                diagnosis != null -> diagnosis.badgeText
                else -> localized("Đang nghe $targetTitle... ($pct%)", "Listening to $targetTitle... ($pct%)")
            },
            fontSize = if (isTight) 10.5.sp else 11.5.sp,
            fontWeight = FontWeight.Bold,
            color = if (hasFault) GuitarTheme.coralRose else GuitarTheme.ink,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f, fill = false)
        )

        LiveStringVerificationDots(
            currentPose = currentPose,
            isMicVerified = isMicVerified,
            stringStatuses = stringStatuses,
            problemString = problemString,
            isTight = isTight
        )
    }
}

@Composable
private fun LiveStringVerificationDots(
    currentPose: Hand3DPose,
    isMicVerified: Boolean,
    stringStatuses: Map<Int, Boolean>,
    problemString: Int?,
    isTight: Boolean
) {
    Row(
        horizontalArrangement = Arrangement.spacedBy(if (isTight) 2.5.dp else 3.5.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        for (stringNum in 6 downTo 1) {
            val state = currentPose.stringStates.getOrNull(6 - stringNum)
            val isMutedInShape = state is StringPluckState.Muted
            val isProblem = problemString == stringNum
            val ringStatus = stringStatuses[stringNum]
            val dotBg: Color
            val dotFg: Color
            val dotBorder: Color
            val labelText: String

            when {
                isProblem || ringStatus == false -> {
                    dotBg = GuitarTheme.pink
                    dotFg = Color.White
                    dotBorder = GuitarTheme.pink
                    labelText = if (isTight) "$stringNum" else localized("D$stringNum", "S$stringNum")
                }
                isMutedInShape -> {
                    dotBg = GuitarTheme.surfaceMuted
                    dotFg = GuitarTheme.muted
                    dotBorder = GuitarTheme.border
                    labelText = "×"
                }
                isMicVerified || ringStatus == true -> {
                    dotBg = GuitarTheme.mint
                    dotFg = Color.White
                    dotBorder = GuitarTheme.mint
                    labelText = if (isTight) "$stringNum" else localized("D$stringNum", "S$stringNum")
                }
                else -> {
                    dotBg = GuitarTheme.surfaceSubtle
                    dotFg = GuitarTheme.inkSecondary
                    dotBorder = GuitarTheme.border
                    labelText = if (isTight) "$stringNum" else localized("D$stringNum", "S$stringNum")
                }
            }

            Box(
                modifier = Modifier
                    .defaultMinSize(
                        minWidth = if (isTight) 17.dp else 23.dp,
                        minHeight = if (isTight) 17.dp else 19.dp
                    )
                    .clip(RoundedCornerShape(50))
                    .background(dotBg)
                    .border(1.dp, dotBorder, RoundedCornerShape(50))
                    .padding(horizontal = if (isTight) 3.dp else 4.dp, vertical = 1.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    text = labelText,
                    fontSize = if (isTight) 8.5.sp else 9.sp,
                    fontWeight = FontWeight.ExtraBold,
                    color = dotFg,
                    maxLines = 1
                )
            }
        }
    }
}

@Composable
private fun StepInstructionBar(
    currentPose: Hand3DPose,
    activeStepIndex: Int?,
    pressedFingers: Set<Int>,
    isPlayingSequence: Boolean,
    isTight: Boolean,
    onResetPose: () -> Unit,
    onFocusStep: (Int) -> Unit
) {
    val steps = currentPose.steps
    if (steps.isEmpty()) return

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState()),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        steps.forEachIndexed { idx, step ->
            val isCurrent = activeStepIndex == idx
            val isPlaced = pressedFingers.contains(step.finger)
            val chipColor = GuitarTheme.fingerColor(step.finger)
            val chipShape = RoundedCornerShape(50)
            val range = step.barreRange
            val symbol = circledFingerSymbol(step.finger)
            val stepLabel = if (step.isBarre && range != null) {
                localized("$symbol Chặn D${range.last}–D${range.first} · P${step.fret}", "$symbol Barre S${range.last}–S${range.first} · F${step.fret}")
            } else {
                localized("$symbol D${step.string}·P${step.fret}", "$symbol S${step.string}·F${step.fret}")
            }

            Row(
                modifier = Modifier
                    .defaultMinSize(minHeight = if (isTight) 34.dp else 38.dp)
                    .clip(chipShape)
                    .background(
                        when {
                            isCurrent -> GuitarTheme.primary
                            isPlaced -> chipColor.copy(alpha = 0.16f)
                            else -> GuitarTheme.surface
                        }
                    )
                    .border(
                        width = 1.2.dp,
                        color = if (isCurrent) GuitarTheme.primaryDeep else chipColor.copy(alpha = 0.65f),
                        shape = chipShape
                    )
                    .clickable { onFocusStep(idx) }
                    .padding(horizontal = 10.dp, vertical = if (isTight) 5.dp else 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(5.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(8.dp)
                        .background(
                            if (isCurrent) Color.White else chipColor,
                            CircleShape
                        )
                )
                Text(
                    text = stepLabel,
                    fontSize = if (isTight) 10.5.sp else 11.5.sp,
                    fontWeight = FontWeight.ExtraBold,
                    color = if (isCurrent) Color.White else GuitarTheme.ink,
                    maxLines = 1
                )
            }
        }

        if (!isPlayingSequence && activeStepIndex != null) {
            val resetShape = RoundedCornerShape(50)
            Box(
                modifier = Modifier
                    .defaultMinSize(minHeight = if (isTight) 34.dp else 38.dp)
                    .clip(resetShape)
                    .background(GuitarTheme.surface)
                    .border(1.dp, GuitarTheme.border, resetShape)
                    .clickable(onClick = onResetPose)
                    .padding(horizontal = 10.dp, vertical = 5.dp),
                contentAlignment = Alignment.Center
            ) {
                SakuraIcon(
                    name = SakuraIconName.RotateCcw,
                    tint = GuitarTheme.ink,
                    size = 14.dp
                )
            }
        }
    }
}
