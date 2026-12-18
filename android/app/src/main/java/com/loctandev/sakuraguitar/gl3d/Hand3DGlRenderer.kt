package com.loctandev.sakuraguitar.gl3d

import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.content.Context
import android.opengl.GLES30
import android.opengl.GLSurfaceView
import android.opengl.Matrix
import android.os.SystemClock
import android.view.MotionEvent
import android.view.ScaleGestureDetector
import com.loctandev.sakuraguitar.core.model.FingerPlacementStep
import com.loctandev.sakuraguitar.core.model.GuitarInstrument
import com.loctandev.sakuraguitar.core.model.Hand3DCameraPreset
import com.loctandev.sakuraguitar.core.model.Hand3DPose
import com.loctandev.sakuraguitar.core.model.StringPluckState
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.IntBuffer
import javax.microedition.khronos.egl.EGL10
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.egl.EGLDisplay
import javax.microedition.khronos.opengles.GL10
import kotlin.math.PI
import kotlin.math.acos
import kotlin.math.atan
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt
import kotlin.math.tan

private const val HORIZONTAL_FOV_DEGREES = 58.0
private const val FRETBOARD_ONLY_HORIZONTAL_FOV_DEGREES = 45.0
private const val FRETBOARD_ONLY_MIN_BIND_Z = 0.78f
private const val FRETBOARD_ONLY_BIND_Z_EPSILON = 0.0015f
private const val Z_NEAR = 0.1f
private const val Z_FAR = 60.0f
private const val CAMERA_MORPH_DURATION_SEC = 0.45f
private const val MICRO_SETTLE_DURATION_SEC = 1.60f
private const val MICRO_SETTLE_RAMP_IN_SEC = 0.12f
private const val MICRO_SETTLE_MAX_ANGLE_DEG = 0.22f
private const val MICRO_SETTLE_FREQUENCY_HZ = 1.15f
private const val IDLE_FINGER_SETTLE_RATIO = 0.65f
private const val WRIST_BONE_INDEX = 2
private const val FINGER_SLOT_COUNT = 5
private const val STRING_SLOT_COUNT = 7
private const val MIN_STRING_DEPRESSION_WEIGHT = 0.005f
private const val BARRE_FADE_OUT_END_U = 0.28f
private const val BARRE_FADE_IN_START_U = 0.28f
private const val PICK_PREP_DURATION_SEC = 0.08f
private const val PICK_SWEEP_DURATION_SEC = 0.22f
private const val PICK_RETURN_DURATION_SEC = 0.26f
private const val STRUM_STRING_STAGGER_SEC = 0.045f
private const val STRUM_RAMP_UP_SEC = 0.08f
private const val STRUM_DECAY_SEC = 0.45f
private const val STRING_DEPRESSION_Z = 0.024f
private const val NUT_BADGE_RADIUS = 0.068f
private const val TARGET_RING_RADIUS = 0.145f
private const val TARGET_PIPE_RADIUS = 0.024f
private const val TARGET_DISC_RADIUS = 0.070f
private const val BARRE_RING_RADIUS = 0.118f
private const val BARRE_PIPE_RADIUS = 0.020f
private const val BARRE_DISC_RADIUS = 0.058f
private const val MIN_ORBIT_ZOOM = 0.52f
private const val MAX_ORBIT_ZOOM = 1.85f
private const val MAX_ORBIT_PITCH_RAD = 1.32f
private const val ORBIT_SENSITIVITY_RAD_PER_PX = 0.0065f
private const val SKINNED_VERTEX_FLOAT_STRIDE = 14
private const val STATIC_VERTEX_FLOAT_STRIDE = 6
private const val BYTES_PER_FLOAT = 4
private const val BYTES_PER_INT = 4
private const val PROBLEM_CORAL_R = 0xF4 / 255.0f
private const val PROBLEM_CORAL_G = 0x3F / 255.0f
private const val PROBLEM_CORAL_B = 0x5E / 255.0f

data class Hand3DRenderSnapshot(
    val pose: Hand3DPose,
    val pressedFingers: Set<Int>,
    val highlightedFinger: Int?,
    val problemString: Int? = null,
    val shouldShowColorBands: Boolean,
    val instrument: GuitarInstrument,
    val capoFret: Int,
    val cameraPreset: Hand3DCameraPreset,
    val cameraResetToken: Int,
    val strumGlowToken: Int,
    val micVerifiedGlowToken: Int,
    val isFretboardOnlyFraming: Boolean = false,
    val isReduceMotionEnabled: Boolean = false
)

/**
 * Custom OpenGL ES 3.0 GLSurfaceView supporting 4x MSAA (with automatic software-emulator fallback),
 * 360° single-finger orbit drag, and two-finger pinch zoom.
 */
class Hand3DGlSurfaceView(context: Context) : GLSurfaceView(context) {
    val sceneRenderer: Hand3DGlRenderer

    @Volatile
    var isTouchOrbitEnabled: Boolean = true

    private var lastTouchX = 0f
    private var lastTouchY = 0f
    private var isDragging = false

    private val scaleDetector = ScaleGestureDetector(
        context,
        object : ScaleGestureDetector.SimpleOnScaleGestureListener() {
            override fun onScale(detector: ScaleGestureDetector): Boolean {
                val factor = detector.scaleFactor
                if (factor.isFinite() && factor > 0.01f) {
                    sceneRenderer.applyZoomFactor(1.0f / factor)
                }
                return true
            }
        }
    )

    init {
        setEGLContextClientVersion(3)
        setEGLConfigChooser(MultisampleFallbackConfigChooser())
        preserveEGLContextOnPause = true
        sceneRenderer = Hand3DGlRenderer(context.applicationContext)
        setRenderer(sceneRenderer)
        renderMode = RENDERMODE_CONTINUOUSLY
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (!isTouchOrbitEnabled) {
            return false
        }
        scaleDetector.onTouchEvent(event)
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                parent?.requestDisallowInterceptTouchEvent(true)
                lastTouchX = event.x
                lastTouchY = event.y
                isDragging = true
            }
            MotionEvent.ACTION_POINTER_DOWN -> {
                isDragging = false
            }
            MotionEvent.ACTION_MOVE -> {
                if (!scaleDetector.isInProgress && event.pointerCount == 1 && isDragging) {
                    val dx = event.x - lastTouchX
                    val dy = event.y - lastTouchY
                    lastTouchX = event.x
                    lastTouchY = event.y
                    sceneRenderer.applyOrbitDelta(dx, dy)
                } else if (event.pointerCount == 1) {
                    lastTouchX = event.x
                    lastTouchY = event.y
                    isDragging = true
                }
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                isDragging = false
                parent?.requestDisallowInterceptTouchEvent(false)
            }
        }
        return true
    }
}

/**
 * Chooses 4x MSAA 24-bit depth on real mobile GPUs while falling back cleanly to 0x MSAA
 * on Android Emulator SwiftShader/Goldfish so eglChooseConfig never fails.
 */
private class MultisampleFallbackConfigChooser : GLSurfaceView.EGLConfigChooser {
    override fun chooseConfig(egl: EGL10, display: EGLDisplay): EGLConfig {
        val candidates = arrayOf(
            intArrayOf(
                EGL10.EGL_RED_SIZE, 8,
                EGL10.EGL_GREEN_SIZE, 8,
                EGL10.EGL_BLUE_SIZE, 8,
                EGL10.EGL_ALPHA_SIZE, 8,
                EGL10.EGL_DEPTH_SIZE, 24,
                EGL10.EGL_RENDERABLE_TYPE, 0x0040, // EGL_OPENGL_ES3_BIT_KHR
                EGL10.EGL_SAMPLE_BUFFERS, 1,
                EGL10.EGL_SAMPLES, 4,
                EGL10.EGL_NONE
            ),
            intArrayOf(
                EGL10.EGL_RED_SIZE, 8,
                EGL10.EGL_GREEN_SIZE, 8,
                EGL10.EGL_BLUE_SIZE, 8,
                EGL10.EGL_ALPHA_SIZE, 8,
                EGL10.EGL_DEPTH_SIZE, 16,
                EGL10.EGL_RENDERABLE_TYPE, 0x0040,
                EGL10.EGL_SAMPLE_BUFFERS, 1,
                EGL10.EGL_SAMPLES, 4,
                EGL10.EGL_NONE
            ),
            intArrayOf(
                EGL10.EGL_RED_SIZE, 8,
                EGL10.EGL_GREEN_SIZE, 8,
                EGL10.EGL_BLUE_SIZE, 8,
                EGL10.EGL_ALPHA_SIZE, 8,
                EGL10.EGL_DEPTH_SIZE, 24,
                EGL10.EGL_RENDERABLE_TYPE, 0x0004, // EGL_OPENGL_ES2_BIT compatible
                EGL10.EGL_NONE
            ),
            intArrayOf(
                EGL10.EGL_RED_SIZE, 8,
                EGL10.EGL_GREEN_SIZE, 8,
                EGL10.EGL_BLUE_SIZE, 8,
                EGL10.EGL_ALPHA_SIZE, 8,
                EGL10.EGL_DEPTH_SIZE, 16,
                EGL10.EGL_RENDERABLE_TYPE, 0x0004,
                EGL10.EGL_NONE
            )
        )

        val numConfigs = IntArray(1)
        val configs = arrayOfNulls<EGLConfig>(1)
        for (spec in candidates) {
            if (egl.eglChooseConfig(display, spec, configs, 1, numConfigs) &&
                numConfigs[0] > 0 &&
                configs[0] != null
            ) {
                return configs[0]!!
            }
        }
        error("Unable to find suitable OpenGL ES 3.0 EGLConfig")
    }
}

class Hand3DGlRenderer(private val appContext: Context) : GLSurfaceView.Renderer {

    private class GpuStaticMesh(
        val name: String,
        val vboId: Int,
        val iboId: Int,
        val indexCount: Int,
        val defaultMaterial: StudioMaterialSpec
    )

    private class GpuSkinnedSubmesh(
        val materialName: String,
        val iboId: Int,
        val indexCount: Int
    )

    private val stateLock = Any()
    private var pendingSnapshot: Hand3DRenderSnapshot? = null

    @Volatile
    private var orbitYawRad = 0f

    @Volatile
    private var orbitPitchRad = 0f

    @Volatile
    private var orbitDistanceScale = 1.0f

    // Asset & GPU handles (accessed exclusively on GL thread)
    private var rig: GuitarHandRigAsset? = null
    private var skinnedProgram: StudioProgramHandles? = null
    private var skinnedFretboardClippedProgram: StudioProgramHandles? = null
    private var staticProgram: StudioProgramHandles? = null

    private val stageGpuMeshes = ArrayList<GpuStaticMesh>()
    private var pickGpuMesh: GpuStaticMesh? = null
    private var handVboId = 0
    private val handSubmeshes = ArrayList<GpuSkinnedSubmesh>()
    private val fretboardOnlyHandSubmeshes = ArrayList<GpuSkinnedSubmesh>()

    private var unitCylinderMesh: GpuStaticMesh? = null
    private var unitSphereMesh: GpuStaticMesh? = null
    private var targetTorusMesh: GpuStaticMesh? = null
    private var targetDiscMesh: GpuStaticMesh? = null
    private var barreTorusMesh: GpuStaticMesh? = null
    private var barreDiscMesh: GpuStaticMesh? = null
    private var barreRailMesh: GpuStaticMesh? = null
    private var capoTopBarMesh: GpuStaticMesh? = null
    private var capoPadMesh: GpuStaticMesh? = null
    private var capoNeckCradleMesh: GpuStaticMesh? = null
    private var capoBackGripMesh: GpuStaticMesh? = null

    // Viewport & pre-allocated matrices (zero per-frame allocations on GL thread)
    private var viewportWidth = 1
    private var viewportHeight = 1
    private val projMatrix = FloatArray(16)
    private val viewMatrix = FloatArray(16)
    private val viewProjMatrix = FloatArray(16)
    private val identityMatrix = FloatArray(16).also { Matrix.setIdentityM(it, 0) }
    private val tempModelMatrix = FloatArray(16)
    private val tempRotMatrix = FloatArray(16)
    private val tempScaleMatrix = FloatArray(16)

    // 22-bone armature matrices
    private val armRootMatrix = FloatArray(16)
    private val boneLocalMatrix = FloatArray(16)
    private val boneWorldMatrices = FloatArray(GlslShaders.MAX_RIG_BONES * 16)
    private val skinMatrices = FloatArray(GlslShaders.MAX_RIG_BONES * 16)

    // Pre-allocated 3-phase biomechanical transition state (zero per-frame heap allocations at 60 FPS)
    private var hasInitializedPose = false
    private val poseTransition = Hand3DBiomechanicalTransition(GlslShaders.MAX_RIG_BONES)
    private val curArmPos = FloatArray(3)
    private val curArmQuat = floatArrayOf(0f, 0f, 0f, 1f)

    private val fromPressedQuats: Array<FloatArray> = poseTransition.fromPressedQuats
    private val fromHoverQuats: Array<FloatArray> = poseTransition.fromHoverQuats
    private val toHoverQuats: Array<FloatArray> = poseTransition.toHoverQuats
    private val toPressedQuats: Array<FloatArray> = poseTransition.toPressedQuats
    private val curBoneQuats = Array(GlslShaders.MAX_RIG_BONES) { floatArrayOf(0f, 0f, 0f, 1f) }
    private val settledBoneQuat = floatArrayOf(0f, 0f, 0f, 1f)
    private val fingerContactWeights = FloatArray(FINGER_SLOT_COUNT)
    private var curTransitionU = 1.0f
    private var poseMorphStartSec = 0.0
    private var poseMorphDurationSec = 0f
    private var isEffectiveReduceMotion = false

    // Pre-allocated active/pressed finger bitmasks & departing string/barre state for progressive release
    private val activeFingersMask = BooleanArray(FINGER_SLOT_COUNT)
    private val pressedFingersMask = BooleanArray(FINGER_SLOT_COUNT)
    private val prevStringHasPress = BooleanArray(STRING_SLOT_COUNT)
    private val prevStringPressFinger = IntArray(STRING_SLOT_COUNT)
    private val prevStringPressPoints = Array(STRING_SLOT_COUNT) { FloatArray(3) }
    private var prevBarreStep: FingerPlacementStep? = null
    private var prevBarreCapoOffsetX = 0f
    private var prevResolvedPose: ResolvedRigBonePose? = null

    // Pre-allocated geometry & material scratch buffers (0 bytes allocated in onDrawFrame)
    private val scratchPressPoint = FloatArray(3)
    private val scratchStringPoint = FloatArray(3)
    private val scratchBarreLowPoint = FloatArray(3)
    private val scratchBarreHighPoint = FloatArray(3)
    private val scratchSegmentQuat = floatArrayOf(0f, 0f, 0f, 1f)

    // Camera morphing state
    private var hasInitializedCamera = false
    private val fromCamPos = floatArrayOf(1.8f, 1.85f, 5.25f)
    private val toCamPos = floatArrayOf(1.8f, 1.85f, 5.25f)
    private val baseCamPos = floatArrayOf(1.8f, 1.85f, 5.25f)
    private val finalCamPos = floatArrayOf(1.8f, 1.85f, 5.25f)

    private val fromCamTarget = floatArrayOf(2.2f, -0.34f, 0.05f)
    private val toCamTarget = floatArrayOf(2.2f, -0.34f, 0.05f)
    private val curCamTarget = floatArrayOf(2.2f, -0.34f, 0.05f)
    private var camMorphStartSec = 0.0
    private var camMorphDurationSec = 0f

    // Applied snapshot tracking
    private var activeSnapshot: Hand3DRenderSnapshot? = null
    private var activeResolvedPose: ResolvedRigBonePose? = null
    private var activeCapoOffsetX = 0f
    private var lastPoseRef: Hand3DPose? = null
    private var lastPressedFingers: Set<Int> = emptySet()
    private var lastCapoFret = -1
    private var lastCameraPreset: Hand3DCameraPreset? = null
    private var lastCameraResetToken = -1
    private var lastFretboardOnlyFraming = false
    private var lastStrumToken = 0
    private var lastMicVerifiedToken = 0

    // Strum / mic-verified string glow & pick sweep timers
    private var glowTriggerSec = -10.0
    private var isGlowMicVerified = false
    private var glowActiveStrings: List<Int> = emptyList()
    private var pickAnimStartSec = -10.0

    fun submitSnapshot(snapshot: Hand3DRenderSnapshot) {
        synchronized(stateLock) {
            pendingSnapshot = snapshot
        }
    }

    fun applyOrbitDelta(dxPx: Float, dyPx: Float) {
        orbitYawRad -= dxPx * ORBIT_SENSITIVITY_RAD_PER_PX
        orbitPitchRad = (orbitPitchRad + dyPx * ORBIT_SENSITIVITY_RAD_PER_PX)
            .coerceIn(-MAX_ORBIT_PITCH_RAD, MAX_ORBIT_PITCH_RAD)
    }

    fun applyZoomFactor(multiplier: Float) {
        orbitDistanceScale = (orbitDistanceScale * multiplier)
            .coerceIn(MIN_ORBIT_ZOOM, MAX_ORBIT_ZOOM)
    }

    fun resetOrbit() {
        orbitYawRad = 0f
        orbitPitchRad = 0f
        orbitDistanceScale = 1.0f
    }

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        GLES30.glClearColor(
            GlslShaders.STAGE_BG_R,
            GlslShaders.STAGE_BG_G,
            GlslShaders.STAGE_BG_B,
            1.0f
        )
        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
        GLES30.glDepthFunc(GLES30.GL_LEQUAL)
        GLES30.glDisable(GLES30.GL_CULL_FACE)

        skinnedProgram = GlslShaders.buildProgram(
            GlslShaders.SKINNED_HAND_VERTEX_SHADER,
            GlslShaders.STUDIO_PBR_FRAGMENT_SHADER
        )
        skinnedFretboardClippedProgram = GlslShaders.buildProgram(
            GlslShaders.SKINNED_HAND_VERTEX_SHADER,
            buildFretboardClippedFragmentShader()
        )
        staticProgram = GlslShaders.buildProgram(
            GlslShaders.STATIC_STAGE_VERTEX_SHADER,
            GlslShaders.STUDIO_PBR_FRAGMENT_SHADER
        )

        val loadedRig = GuitarHandRigAsset.loadBundled(appContext)
        rig = loadedRig

        stageGpuMeshes.clear()
        handSubmeshes.clear()
        fretboardOnlyHandSubmeshes.clear()
        hasInitializedPose = false
        hasInitializedCamera = false
        lastPoseRef = null
        lastCapoFret = -1
        lastCameraPreset = null
        lastCameraResetToken = -1
        lastFretboardOnlyFraming = false

        buildProceduralPrimitives()
        if (loadedRig != null) {
            uploadRigMeshes(loadedRig)
        }
    }

    override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
        viewportWidth = max(1, width)
        viewportHeight = max(1, height)
        GLES30.glViewport(0, 0, viewportWidth, viewportHeight)
        updateProjectionMatrix()
    }

    private fun updateProjectionMatrix() {
        val aspect = viewportWidth.toFloat() / max(1, viewportHeight).toFloat()
        val isFretboardOnly = activeSnapshot?.isFretboardOnlyFraming == true || lastFretboardOnlyFraming
        val horizFovDeg = if (isFretboardOnly) {
            FRETBOARD_ONLY_HORIZONTAL_FOV_DEGREES
        } else {
            HORIZONTAL_FOV_DEGREES
        }
        val halfHorizRad = Math.toRadians(horizFovDeg * 0.5)
        val safeAspect = aspect.coerceAtLeast(0.45f).toDouble()
        val fovYDeg = Math.toDegrees(2.0 * atan(tan(halfHorizRad) / safeAspect)).toFloat()
            .coerceIn(16.0f, 95.0f)
        Matrix.perspectiveM(projMatrix, 0, fovYDeg, aspect, Z_NEAR, Z_FAR)
    }

    override fun onDrawFrame(gl: GL10?) {
        GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT or GLES30.GL_DEPTH_BUFFER_BIT)
        val currentRig = rig ?: return
        val sProg = staticProgram ?: return
        val hProg = skinnedProgram ?: return

        val nowSec = SystemClock.elapsedRealtimeNanos() * 1e-9
        consumePendingSnapshot(currentRig, nowSec)

        val snapshot = activeSnapshot ?: return
        val resolved = activeResolvedPose ?: return
        val activeHandProgram = if (snapshot.isFretboardOnlyFraming) {
            skinnedFretboardClippedProgram ?: hProg
        } else {
            hProg
        }

        // 1. Evaluate smooth 60 FPS camera interpolation + 360° user orbit/zoom
        evaluateCamera(nowSec)
        Matrix.multiplyMM(viewProjMatrix, 0, projMatrix, 0, viewMatrix, 0)

        // 2. Evaluate smooth 60 FPS 22-bone quaternion SLERP & compute skinMatrices[22]
        evaluateSkinnedBoneMatrices(currentRig, nowSec)

        // 3. Draw opaque stage, pick, 3D Capo, 6 depressed strings, nut beads & halo rings
        GLES30.glDisable(GLES30.GL_BLEND)
        GLES30.glDepthMask(true)
        GLES30.glUseProgram(sProg.programId)
        GLES30.glUniformMatrix4fv(sProg.uViewProjLoc, 1, false, viewProjMatrix, 0)
        GLES30.glUniform3f(sProg.uCameraPosLoc, finalCamPos[0], finalCamPos[1], finalCamPos[2])

        val isClassical = snapshot.instrument == GuitarInstrument.CLASSICAL
        val isFretboardOnly = snapshot.isFretboardOnlyFraming

        // 3a. Guitar stage meshes (suppress acoustic body/bridge/pickguard in fretboard-only PiP mode)
        for (stageMesh in stageGpuMeshes) {
            if (isClassical && stageMesh.name == "Guitar_Pickguard") continue
            if (isFretboardOnly && isBodyOnlyStageMesh(stageMesh.name)) continue
            drawStaticMesh(sProg, stageMesh, identityMatrix, stageMesh.defaultMaterial)
        }

        // 3b. Right-hand Coral Pick (animated sweep across soundhole strings on strum; hidden in fretboard-only PiP)
        if (!isClassical && !isFretboardOnly) {
            pickGpuMesh?.let { pick ->
                buildPickModelMatrix(currentRig.pickMesh.pivot, nowSec, tempModelMatrix)
                drawStaticMesh(sProg, pick, tempModelMatrix, pick.defaultMaterial)
            }
        }

        // 3c. Physical 3D Brushed-Gold & Silicone Virtual Capo Clamp (capoFret 1..7)
        val clampedCapo = snapshot.capoFret.coerceIn(0, 7)
        if (clampedCapo > 0 && clampedCapo < currentRig.fretXs.size) {
            drawPhysicalCapoClamp(sProg, currentRig, clampedCapo)
        }

        // 3d. 6 Guitar Strings with real finger/barre string depression & emissive strum/mic glow
        drawGuitarStrings(sProg, currentRig, snapshot, resolved, isClassical, nowSec)

        // 3e. Open / Muted indicator spheres left of the Bone Nut (+ coral fault pinpointing)
        drawNutIndicators(sProg, currentRig, snapshot.pose, snapshot.problemString)

        // 3f. Opaque outer torus rings for Target Halos & All-String Barre Clamps
        drawTargetAndBarreRings(sProg, currentRig, snapshot, resolved, drawTranslucentParts = false)

        // 4. Draw 22-Bone 7,720-Vertex Skinned Anatomical Left Hand (10 submeshes)
        drawSkinnedHand(activeHandProgram, snapshot)

        // 5. Draw translucent bullseye inner discs & All-String Sky Barre Clamp rail
        GLES30.glEnable(GLES30.GL_BLEND)
        GLES30.glBlendFunc(GLES30.GL_SRC_ALPHA, GLES30.GL_ONE_MINUS_SRC_ALPHA)
        GLES30.glDepthMask(false)
        GLES30.glUseProgram(sProg.programId)
        GLES30.glUniformMatrix4fv(sProg.uViewProjLoc, 1, false, viewProjMatrix, 0)
        GLES30.glUniform3f(sProg.uCameraPosLoc, finalCamPos[0], finalCamPos[1], finalCamPos[2])

        drawTargetAndBarreRings(sProg, currentRig, snapshot, resolved, drawTranslucentParts = true)

        GLES30.glDepthMask(true)
        GLES30.glDisable(GLES30.GL_BLEND)
    }

    private fun consumePendingSnapshot(currentRig: GuitarHandRigAsset, nowSec: Double) {
        val incoming = synchronized(stateLock) {
            val s = pendingSnapshot
            pendingSnapshot = null
            s
        } ?: return

        val clampedCapo = incoming.capoFret.coerceIn(0, 7)
        val isFirstApply = !hasInitializedPose
        val isPoseChanged = lastPoseRef != incoming.pose
        val isPressedChanged = lastPressedFingers != incoming.pressedFingers
        val isCapoChanged = lastCapoFret != clampedCapo
        val isResetTriggered = lastCameraResetToken != incoming.cameraResetToken
        val isPresetChanged = lastCameraPreset != incoming.cameraPreset
        val isFramingModeChanged = lastFretboardOnlyFraming != incoming.isFretboardOnlyFraming
        val isCameraChanged = isFirstApply ||
            isPresetChanged ||
            isResetTriggered ||
            isFramingModeChanged ||
            isPoseChanged ||
            isCapoChanged

        isEffectiveReduceMotion = incoming.isReduceMotionEnabled || !areSystemAnimatorsEnabled()

        if (isPresetChanged || isResetTriggered || isFramingModeChanged) {
            resetOrbit()
        }
        if (isFirstApply || isFramingModeChanged) {
            lastFretboardOnlyFraming = incoming.isFretboardOnlyFraming
            updateProjectionMatrix()
        }

        val prevSnapshot = activeSnapshot
        val prevResolved = activeResolvedPose
        val prevCapoFret = if (lastCapoFret >= 0) lastCapoFret else clampedCapo
        val prevCapoOffset = activeCapoOffsetX

        val capoOffsetX = worldXOffset(clampedCapo, currentRig)
        activeCapoOffsetX = capoOffsetX
        refreshFingerMasks(incoming.pose, incoming.pressedFingers)

        if (isFirstApply || isPoseChanged || isPressedChanged || isCapoChanged) {
            val resolved = incoming.pose.resolveRigBonePose(currentRig, incoming.pressedFingers)

            if (isFirstApply || prevSnapshot == null || prevResolved == null) {
                clearDepartingStringPressState()
                activeResolvedPose = resolved
                poseTransition.configure(
                    rig = currentRig,
                    fromPose = incoming.pose,
                    fromPressedFingers = incoming.pressedFingers,
                    fromCapoFret = clampedCapo,
                    fromResolved = resolved,
                    toPose = incoming.pose,
                    toPressedFingers = incoming.pressedFingers,
                    toCapoFret = clampedCapo,
                    toResolved = resolved
                )
                poseTransition.evaluateInPlace(
                    u = 1.0f,
                    outArmPos = curArmPos,
                    outArmQuat = curArmQuat,
                    outBoneQuats = curBoneQuats,
                    outContactWeights = fingerContactWeights
                )
                curTransitionU = 1.0f
                poseMorphStartSec = nowSec
                poseMorphDurationSec = 0f
                hasInitializedPose = true
            } else {
                captureDepartingStringPressState(
                    currentRig = currentRig,
                    departingSnapshot = prevSnapshot,
                    departingResolved = prevResolved,
                    departingCapoOffsetX = prevCapoOffset
                )
                activeResolvedPose = resolved
                poseTransition.configure(
                    rig = currentRig,
                    fromPose = prevSnapshot.pose,
                    fromPressedFingers = prevSnapshot.pressedFingers,
                    fromCapoFret = prevCapoFret,
                    fromResolved = prevResolved,
                    toPose = incoming.pose,
                    toPressedFingers = incoming.pressedFingers,
                    toCapoFret = clampedCapo,
                    toResolved = resolved,
                    overrideStartArmPos = curArmPos,
                    overrideStartArmQuat = curArmQuat,
                    overrideStartBoneQuats = curBoneQuats,
                    overrideStartContactWeights = fingerContactWeights
                )
                poseMorphStartSec = nowSec
                poseMorphDurationSec = if (isEffectiveReduceMotion || poseTransition.isIdentityTransition) {
                    0f
                } else {
                    poseTransition.durationSec
                }
                if (poseMorphDurationSec <= 0f) {
                    poseTransition.evaluateInPlace(
                        u = 1.0f,
                        outArmPos = curArmPos,
                        outArmQuat = curArmQuat,
                        outBoneQuats = curBoneQuats,
                        outContactWeights = fingerContactWeights
                    )
                    curTransitionU = 1.0f
                } else {
                    curTransitionU = 0f
                }
            }
        }

        if (isCameraChanged) {
            val (goalPos, goalLook) = if (incoming.isFretboardOnlyFraming) {
                computeFretboardOnlyCamera(
                    pose = incoming.pose,
                    rig = currentRig,
                    capoFret = clampedCapo,
                    capoOffsetX = capoOffsetX
                )
            } else {
                computePresetCamera(
                    pose = incoming.pose,
                    rig = currentRig,
                    preset = incoming.cameraPreset,
                    capoOffsetX = capoOffsetX
                )
            }
            if (!hasInitializedCamera || isFramingModeChanged || isEffectiveReduceMotion) {
                copyVec3(goalPos, baseCamPos)
                copyVec3(goalPos, fromCamPos)
                copyVec3(goalPos, toCamPos)
                copyVec3(goalLook, curCamTarget)
                copyVec3(goalLook, fromCamTarget)
                copyVec3(goalLook, toCamTarget)
                camMorphDurationSec = 0f
                hasInitializedCamera = true
            } else {
                copyVec3(baseCamPos, fromCamPos)
                copyVec3(goalPos, toCamPos)
                copyVec3(curCamTarget, fromCamTarget)
                copyVec3(goalLook, toCamTarget)
                camMorphStartSec = nowSec
                camMorphDurationSec = CAMERA_MORPH_DURATION_SEC
            }
        }

        if (!isFirstApply && incoming.strumGlowToken != lastStrumToken && incoming.strumGlowToken > 0) {
            triggerStrumAnimation(incoming.pose, isMicVerified = false, nowSec = nowSec)
        }
        if (incoming.micVerifiedGlowToken != lastMicVerifiedToken && incoming.micVerifiedGlowToken > 0) {
            triggerStrumAnimation(incoming.pose, isMicVerified = true, nowSec = nowSec)
        }

        activeSnapshot = incoming
        lastPoseRef = incoming.pose
        lastPressedFingers = incoming.pressedFingers
        lastCapoFret = clampedCapo
        lastCameraPreset = incoming.cameraPreset
        lastCameraResetToken = incoming.cameraResetToken
        lastFretboardOnlyFraming = incoming.isFretboardOnlyFraming
        lastStrumToken = incoming.strumGlowToken
        lastMicVerifiedToken = incoming.micVerifiedGlowToken
    }

    private fun areSystemAnimatorsEnabled(): Boolean {
        return try {
            ValueAnimator.areAnimatorsEnabled()
        } catch (_: Throwable) {
            true
        }
    }

    private fun refreshFingerMasks(pose: Hand3DPose, pressedFingers: Set<Int>) {
        for (finger in 0 until FINGER_SLOT_COUNT) {
            activeFingersMask[finger] = false
            pressedFingersMask[finger] = finger in 1..4 && pressedFingers.contains(finger)
        }
        val steps = pose.steps
        for (i in steps.indices) {
            val finger = steps[i].finger
            if (finger in 1..4 && steps[i].fret > 0) {
                activeFingersMask[finger] = true
            }
        }
    }

    private fun clearDepartingStringPressState() {
        for (s in 0 until STRING_SLOT_COUNT) {
            prevStringHasPress[s] = false
            prevStringPressFinger[s] = 0
        }
        prevBarreStep = null
        prevBarreCapoOffsetX = 0f
        prevResolvedPose = null
    }

    private fun captureDepartingStringPressState(
        currentRig: GuitarHandRigAsset,
        departingSnapshot: Hand3DRenderSnapshot,
        departingResolved: ResolvedRigBonePose,
        departingCapoOffsetX: Float
    ) {
        clearDepartingStringPressState()
        val depPose = departingSnapshot.pose
        val depPressed = departingSnapshot.pressedFingers
        val depBarre = depPose.steps.firstOrNull { it.isBarre && it.finger == 1 }
        val depBarreRange = depBarre?.barreRange
        val wasBarreActive = depBarre != null && depPressed.contains(1) && fingerContactWeights[1] > 0.1f

        if (wasBarreActive) {
            prevBarreStep = depBarre
            prevBarreCapoOffsetX = departingCapoOffsetX
            prevResolvedPose = departingResolved
        }

        val strings = currentRig.strings
        for (i in strings.indices) {
            val strDef = strings[i]
            val stringNum = strDef.string
            if (stringNum !in 1..6) continue
            val stateIdx = 6 - stringNum
            val state = depPose.stringStates.getOrNull(stateIdx)

            var finger = 0
            var fret = 0
            if (state is StringPluckState.Fretted && depPressed.contains(state.finger)) {
                finger = state.finger
                fret = state.fret
            } else if (wasBarreActive && depBarreRange != null && stringNum in depBarreRange) {
                finger = 1
                fret = depBarre!!.fret
            }

            if (finger in 1..4 && fingerContactWeights[finger] > MIN_STRING_DEPRESSION_WEIGHT) {
                val found = findStringPressPoint(
                    string = stringNum,
                    fret = fret,
                    finger = finger,
                    resolved = departingResolved,
                    rig = currentRig,
                    pNut = strDef.nutPoint,
                    pBridge = strDef.bridgePoint,
                    capoOffsetX = departingCapoOffsetX,
                    outPoint = prevStringPressPoints[stringNum]
                )
                if (found) {
                    prevStringHasPress[stringNum] = true
                    prevStringPressFinger[stringNum] = finger
                }
            }
        }
    }

    private fun triggerStrumAnimation(pose: Hand3DPose, isMicVerified: Boolean, nowSec: Double) {
        val active = ArrayList<Int>(6)
        for (idx in 0 until min(6, pose.stringStates.size)) {
            if (pose.stringStates[idx] != StringPluckState.Muted) {
                active.add(6 - idx)
            }
        }
        glowActiveStrings = active
        isGlowMicVerified = isMicVerified
        glowTriggerSec = nowSec
        pickAnimStartSec = nowSec
    }

    private fun computePresetCamera(
        pose: Hand3DPose,
        rig: GuitarHandRigAsset,
        preset: Hand3DCameraPreset,
        capoOffsetX: Float
    ): Pair<FloatArray, FloatArray> {
        val pressedFrets = pose.steps.map { it.fret }
        val minFret = pressedFrets.minOrNull() ?: pose.focusFretRange.first
        val maxFret = pressedFrets.maxOrNull() ?: pose.focusFretRange.last

        val startIdx = if (minFret <= 3) 0 else max(0, minFret - 1)
        val endIdx = min(rig.fretXs.size - 1, max(startIdx + 3, maxFret + 1))
        val startX = (if (startIdx in rig.fretXs.indices) rig.fretXs[startIdx] else 0f) + capoOffsetX * 0.55f
        val endX = (if (endIdx in rig.fretXs.indices) rig.fretXs[endIdx] else 5.0f) + capoOffsetX
        val centerX = (startX + endX) * 0.5f

        val camPos: FloatArray
        val lookTarget: FloatArray
        when (preset) {
            Hand3DCameraPreset.PLAYER_POV -> {
                camPos = floatArrayOf(centerX - 0.25f, 1.85f, 5.25f)
                lookTarget = floatArrayOf(centerX + 0.15f, -0.34f, 0.05f)
            }
            Hand3DCameraPreset.SIDE_3D -> {
                camPos = floatArrayOf(startX - 2.35f, 0.48f, 4.75f)
                lookTarget = floatArrayOf(centerX + 0.55f, -0.34f, 0.05f)
            }
            Hand3DCameraPreset.TUNNEL_ARCH -> {
                camPos = floatArrayOf(startX - 2.15f, 0.10f, 1.48f)
                lookTarget = floatArrayOf(centerX + 0.85f, -0.24f, 0.06f)
            }
            Hand3DCameraPreset.FRONT -> {
                camPos = floatArrayOf(centerX + 0.20f, -0.36f, 5.85f)
                lookTarget = floatArrayOf(centerX + 0.20f, -0.36f, 0.0f)
            }
        }
        return camPos to lookTarget
    }

    /**
     * Tight fretboard-only framing for PlayAlong PiP (`minimalOverlay == true`):
     * centers the look-at target squarely on the 6-string fingerboard (`frets 0..5`) and computes
     * the exact telephoto camera distance so the guitar neck + pressing fingers fill the PiP frame
     * without empty space or dangling forearm below the neck.
     */
    private fun computeFretboardOnlyCamera(
        pose: Hand3DPose,
        rig: GuitarHandRigAsset,
        capoFret: Int,
        capoOffsetX: Float
    ): Pair<FloatArray, FloatArray> {
        val pressedFrets = pose.steps.map { it.fret }.filter { it > 0 }
        val minFret = pressedFrets.minOrNull() ?: 1
        val maxFret = pressedFrets.maxOrNull() ?: 3

        val leftWorldX: Float
        val rightWorldX: Float
        if (capoFret == 0 && minFret <= 3) {
            leftWorldX = -0.40f
            val endFretIdx = min(rig.fretXs.size - 1, max(4, min(5, maxFret + 1)))
            val rawEndX = if (endFretIdx in rig.fretXs.indices) rig.fretXs[endFretIdx] else 4.95f
            rightWorldX = max(4.75f, rawEndX + 0.08f)
        } else if (capoFret > 0 && minFret <= 3) {
            val capoLeftIdx = (capoFret - 1).coerceIn(0, max(0, rig.fretXs.size - 1))
            leftWorldX = (if (capoLeftIdx in rig.fretXs.indices) rig.fretXs[capoLeftIdx] else 0f) - 0.16f
            val endFretIdx = min(rig.fretXs.size - 1, capoFret + max(4, maxFret + 1))
            val rawEndX = if (endFretIdx in rig.fretXs.indices) rig.fretXs[endFretIdx] else (leftWorldX + 5.0f)
            rightWorldX = max(leftWorldX + 4.85f, rawEndX + 0.08f)
        } else {
            val startIdx = max(0, minFret - 1)
            val endIdx = min(rig.fretXs.size - 1, max(startIdx + 4, maxFret + 1))
            leftWorldX = (if (startIdx in rig.fretXs.indices) rig.fretXs[startIdx] else 0f) + capoOffsetX - 0.22f
            val rawEndX = (if (endIdx in rig.fretXs.indices) rig.fretXs[endIdx] else 5.0f) + capoOffsetX
            rightWorldX = max(leftWorldX + 4.85f, rawEndX + 0.12f)
        }

        val spanX = (rightWorldX - leftWorldX).coerceAtLeast(4.75f)
        val midX = (leftWorldX + rightWorldX) * 0.5f
        val halfHorizTan = tan(Math.toRadians(FRETBOARD_ONLY_HORIZONTAL_FOV_DEGREES * 0.5)).toFloat()
        val requiredZ = ((spanX * 0.5f) / halfHorizTan) * 1.03f

        val camPos = floatArrayOf(midX - 0.06f, 0.94f, requiredZ)
        val lookTarget = floatArrayOf(midX + 0.02f, 0.02f, 0.10f)
        return camPos to lookTarget
    }

    private fun evaluateCamera(nowSec: Double) {
        val t = if (camMorphDurationSec <= 0.0001f) {
            1.0f
        } else {
            easeInOutCubic(((nowSec - camMorphStartSec).toFloat() / camMorphDurationSec).coerceIn(0f, 1f))
        }
        lerpVec3(fromCamPos, toCamPos, t, baseCamPos)
        lerpVec3(fromCamTarget, toCamTarget, t, curCamTarget)

        // Apply 360° touch orbit yaw/pitch & pinch zoom around curCamTarget
        val relX = (baseCamPos[0] - curCamTarget[0]) * orbitDistanceScale
        val relY = (baseCamPos[1] - curCamTarget[1]) * orbitDistanceScale
        val relZ = (baseCamPos[2] - curCamTarget[2]) * orbitDistanceScale

        val yaw = orbitYawRad
        val pitch = orbitPitchRad
        val cosY = cos(yaw)
        val sinY = sin(yaw)
        // Yaw around world +Y (up axis matching SceneKit camera look(up = (0, 1, 0)))
        val yawX = relX * cosY + relZ * sinY
        val yawZ = -relX * sinY + relZ * cosY

        // Pitch around camera right vector
        val horizLen = sqrt(yawX * yawX + yawZ * yawZ).coerceAtLeast(0.0001f)
        val cosP = cos(pitch)
        val sinP = sin(pitch)
        val newHoriz = horizLen * cosP - relY * sinP
        val newY = horizLen * sinP + relY * cosP
        val horizRatio = newHoriz / horizLen

        finalCamPos[0] = curCamTarget[0] + yawX * horizRatio
        finalCamPos[1] = curCamTarget[1] + newY
        finalCamPos[2] = curCamTarget[2] + yawZ * horizRatio

        Matrix.setLookAtM(
            viewMatrix, 0,
            finalCamPos[0], finalCamPos[1], finalCamPos[2],
            curCamTarget[0], curCamTarget[1], curCamTarget[2],
            0f, 1f, 0f
        )
    }

    private fun evaluateSkinnedBoneMatrices(currentRig: GuitarHandRigAsset, nowSec: Double) {
        val elapsedMorphSec = (nowSec - poseMorphStartSec).toFloat()
        val u = if (poseMorphDurationSec <= 0.0001f) {
            1.0f
        } else {
            (elapsedMorphSec / poseMorphDurationSec).coerceIn(0f, 1f)
        }
        curTransitionU = u

        // Zero-allocation evaluation using pre-allocated fromPressedQuats/fromHoverQuats/toHoverQuats/toPressedQuats
        val hasBoneQuatsLoaded = fromPressedQuats.isNotEmpty() &&
            fromHoverQuats.isNotEmpty() &&
            toHoverQuats.isNotEmpty() &&
            toPressedQuats.isNotEmpty()
        if (hasBoneQuatsLoaded) {
            poseTransition.evaluateInPlace(
                u = u,
                outArmPos = curArmPos,
                outArmQuat = curArmQuat,
                outBoneQuats = curBoneQuats,
                outContactWeights = fingerContactWeights
            )
        }

        // Subtle 1.6s post-transition natural physiological micro-settle (~0.22° gentle breathing when !reduceMotion)
        val settleElapsedSec = elapsedMorphSec - poseMorphDurationSec
        val microSettleHalfAngleRad = if (
            !isEffectiveReduceMotion &&
            poseMorphDurationSec > 0.0001f &&
            u >= 1.0f &&
            settleElapsedSec > 0f &&
            settleElapsedSec < MICRO_SETTLE_DURATION_SEC
        ) {
            val rampIn = (settleElapsedSec / MICRO_SETTLE_RAMP_IN_SEC).coerceIn(0f, 1f)
            val remaining = 1f - (settleElapsedSec / MICRO_SETTLE_DURATION_SEC)
            val envelope = rampIn * remaining * remaining
            val wave = sin((2.0 * PI * MICRO_SETTLE_FREQUENCY_HZ * settleElapsedSec).toFloat())
            val maxRad = Math.toRadians(MICRO_SETTLE_MAX_ANGLE_DEG.toDouble()).toFloat()
            0.5f * maxRad * envelope * wave
        } else {
            0f
        }

        setQuatTranslationColumnMajor(curArmQuat, curArmPos[0], curArmPos[1], curArmPos[2], armRootMatrix, 0)

        val boneCount = min(GlslShaders.MAX_RIG_BONES, currentRig.bones.size)
        for (i in 0 until boneCount) {
            val bone = currentRig.bones[i]
            val fg = bone.fingerGroup
            val activeQuat: FloatArray
            if (microSettleHalfAngleRad != 0f &&
                (i == WRIST_BONE_INDEX || (fg in 1..4 && !activeFingersMask[fg]))
            ) {
                val halfAngle = if (i == WRIST_BONE_INDEX) {
                    microSettleHalfAngleRad
                } else {
                    microSettleHalfAngleRad * IDLE_FINGER_SETTLE_RATIO
                }
                applyLocalPitchDeltaQuat(curBoneQuats[i], halfAngle, settledBoneQuat)
                activeQuat = settledBoneQuat
            } else {
                activeQuat = curBoneQuats[i]
            }

            val rp = bone.restLocalPosition
            setQuatTranslationColumnMajor(
                activeQuat,
                rp.getOrElse(0) { 0f },
                rp.getOrElse(1) { 0f },
                rp.getOrElse(2) { 0f },
                boneLocalMatrix,
                0
            )
            val pIdx = bone.parentIndex
            if (pIdx < 0) {
                Matrix.multiplyMM(boneWorldMatrices, i * 16, armRootMatrix, 0, boneLocalMatrix, 0)
            } else {
                Matrix.multiplyMM(boneWorldMatrices, i * 16, boneWorldMatrices, pIdx * 16, boneLocalMatrix, 0)
            }
            Matrix.multiplyMM(
                skinMatrices,
                i * 16,
                boneWorldMatrices,
                i * 16,
                bone.inverseBindColumnMajor,
                0
            )
        }
    }

    private fun applyLocalPitchDeltaQuat(baseQuat: FloatArray, halfAngleRad: Float, outQuat: FloatArray) {
        val sx = sin(halfAngleRad)
        val cw = cos(halfAngleRad)
        val qx = baseQuat[0]
        val qy = baseQuat[1]
        val qz = baseQuat[2]
        val qw = baseQuat[3]
        outQuat[0] = qx * cw + qw * sx
        outQuat[1] = qy * cw + qz * sx
        outQuat[2] = qz * cw - qy * sx
        outQuat[3] = qw * cw - qx * sx
    }

    private fun drawSkinnedHand(hProg: StudioProgramHandles, snapshot: Hand3DRenderSnapshot) {
        if (handVboId == 0 || handSubmeshes.isEmpty()) return

        GLES30.glUseProgram(hProg.programId)
        GLES30.glUniformMatrix4fv(hProg.uViewProjLoc, 1, false, viewProjMatrix, 0)
        GLES30.glUniformMatrix4fv(hProg.uBoneMatricesLoc, GlslShaders.MAX_RIG_BONES, false, skinMatrices, 0)
        GLES30.glUniform3f(hProg.uCameraPosLoc, finalCamPos[0], finalCamPos[1], finalCamPos[2])

        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, handVboId)
        val byteStride = SKINNED_VERTEX_FLOAT_STRIDE * BYTES_PER_FLOAT
        GLES30.glEnableVertexAttribArray(GlslShaders.ATTR_POSITION_LOC)
        GLES30.glVertexAttribPointer(GlslShaders.ATTR_POSITION_LOC, 3, GLES30.GL_FLOAT, false, byteStride, 0)

        GLES30.glEnableVertexAttribArray(GlslShaders.ATTR_NORMAL_LOC)
        GLES30.glVertexAttribPointer(
            GlslShaders.ATTR_NORMAL_LOC,
            3,
            GLES30.GL_FLOAT,
            false,
            byteStride,
            3 * BYTES_PER_FLOAT
        )

        GLES30.glEnableVertexAttribArray(GlslShaders.ATTR_BONE_INDICES_LOC)
        GLES30.glVertexAttribPointer(
            GlslShaders.ATTR_BONE_INDICES_LOC,
            4,
            GLES30.GL_FLOAT,
            false,
            byteStride,
            6 * BYTES_PER_FLOAT
        )

        GLES30.glEnableVertexAttribArray(GlslShaders.ATTR_BONE_WEIGHTS_LOC)
        GLES30.glVertexAttribPointer(
            GlslShaders.ATTR_BONE_WEIGHTS_LOC,
            4,
            GLES30.GL_FLOAT,
            false,
            byteStride,
            10 * BYTES_PER_FLOAT
        )

        val activeSubmeshes = if (snapshot.isFretboardOnlyFraming && fretboardOnlyHandSubmeshes.isNotEmpty()) {
            fretboardOnlyHandSubmeshes
        } else {
            handSubmeshes
        }
        for (i in 0 until activeSubmeshes.size) {
            val sub = activeSubmeshes[i]
            applyHandSubmeshMaterialUniforms(
                hProg = hProg,
                materialName = sub.materialName,
                highlightedFinger = snapshot.highlightedFinger,
                shouldShowColorBands = snapshot.shouldShowColorBands
            )
            GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, sub.iboId)
            GLES30.glDrawElements(GLES30.GL_TRIANGLES, sub.indexCount, GLES30.GL_UNSIGNED_INT, 0)
        }

        GLES30.glDisableVertexAttribArray(GlslShaders.ATTR_BONE_INDICES_LOC)
        GLES30.glDisableVertexAttribArray(GlslShaders.ATTR_BONE_WEIGHTS_LOC)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, 0)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, 0)
    }

    private fun applyHandSubmeshMaterialUniforms(
        hProg: StudioProgramHandles,
        materialName: String,
        highlightedFinger: Int?,
        shouldShowColorBands: Boolean
    ) {
        if (materialName == "Mat_HumanSkin") {
            applyMaterialUniforms(hProg, GlslShaders.MAT_HUMAN_SKIN)
            return
        }
        if (materialName == "Mat_Fingernail") {
            applyMaterialUniforms(hProg, GlslShaders.MAT_FINGERNAIL)
            return
        }

        val isBand: Boolean
        val finger: Int
        when (materialName) {
            "Mat_Band1_Sky" -> { isBand = true; finger = 1 }
            "Mat_Band2_Green", "Mat_Band2_Emerald" -> { isBand = true; finger = 2 }
            "Mat_Band3_Gold" -> { isBand = true; finger = 3 }
            "Mat_Band4_Coral" -> { isBand = true; finger = 4 }
            "Mat_Tip1_Sky" -> { isBand = false; finger = 1 }
            "Mat_Tip2_Green", "Mat_Tip2_Emerald" -> { isBand = false; finger = 2 }
            "Mat_Tip3_Gold" -> { isBand = false; finger = 3 }
            "Mat_Tip4_Coral" -> { isBand = false; finger = 4 }
            else -> {
                applyMaterialUniforms(hProg, GlslShaders.MAT_HUMAN_SKIN)
                return
            }
        }

        val isHighlighted = highlightedFinger == finger
        val isUsed = activeFingersMask[finger]
        val shouldColor = (shouldShowColorBands && isUsed) || isHighlighted

        if (!shouldColor) {
            applyMaterialUniforms(hProg, if (isBand) GlslShaders.MAT_HUMAN_SKIN else GlslShaders.MAT_FINGERNAIL)
            return
        }

        val rgb = GlslShaders.FINGER_BAND_RGB[finger]
        if (rgb == null) {
            applyMaterialUniforms(hProg, GlslShaders.MAT_HUMAN_SKIN)
            return
        }
        val contact = if (pressedFingersMask[finger]) fingerContactWeights[finger].coerceIn(0f, 1f) else 0f
        val emissionFactor = if (isHighlighted) {
            0.68f
        } else if (isBand) {
            0.09f + 0.09f * contact
        } else {
            0.10f + 0.10f * contact
        }
        applyMaterialUniformValues(
            prog = hProg,
            r = rgb[0],
            g = rgb[1],
            b = rgb[2],
            a = 1.0f,
            roughness = if (isBand) 0.34f else 0.26f,
            metalness = 0.02f,
            subsurface = 0.08f,
            emissionR = rgb[0] * emissionFactor,
            emissionG = rgb[1] * emissionFactor,
            emissionB = rgb[2] * emissionFactor,
            isDoubleSided = true
        )
    }

    private fun drawPhysicalCapoClamp(
        sProg: StudioProgramHandles,
        currentRig: GuitarHandRigAsset,
        capoFret: Int
    ) {
        val wirePrev = currentRig.fretXs[capoFret - 1]
        val wireCurr = currentRig.fretXs[capoFret]
        val capoX = wirePrev + (wireCurr - wirePrev) * 0.68f

        capoTopBarMesh?.let { mesh ->
            setTranslationMatrix(capoX, -0.05f, 0.185f, tempModelMatrix)
            drawStaticMesh(sProg, mesh, tempModelMatrix, GlslShaders.MAT_CAPO_BRUSHED_GOLD)
        }
        capoPadMesh?.let { mesh ->
            setTranslationMatrix(capoX, -0.05f, 0.105f, tempModelMatrix)
            drawStaticMesh(sProg, mesh, tempModelMatrix, GlslShaders.MAT_CAPO_SILICONE_PAD)
        }
        capoNeckCradleMesh?.let { mesh ->
            setTranslationMatrix(capoX - 0.02f, 0.86f, -0.24f, tempModelMatrix)
            drawStaticMesh(sProg, mesh, tempModelMatrix, GlslShaders.MAT_CAPO_BRUSHED_GOLD)
        }
        capoBackGripMesh?.let { mesh ->
            setTranslationMatrix(capoX - 0.03f, 0.18f, -0.58f, tempModelMatrix)
            drawStaticMesh(sProg, mesh, tempModelMatrix, GlslShaders.MAT_CAPO_SILICONE_PAD)
        }
    }

    private fun drawGuitarStrings(
        sProg: StudioProgramHandles,
        currentRig: GuitarHandRigAsset,
        snapshot: Hand3DRenderSnapshot,
        resolved: ResolvedRigBonePose,
        isClassical: Boolean,
        nowSec: Double
    ) {
        val cyl = unitCylinderMesh ?: return
        val pose = snapshot.pose
        val capoOffsetX = activeCapoOffsetX

        val barreStep = firstBarreStep(pose)
        val barreRange = barreStep?.barreRange
        val isBarreActive = barreStep != null && pressedFingersMask[1]

        val strings = currentRig.strings
        for (sIdx in strings.indices) {
            val strDef = strings[sIdx]
            val stringNum = strDef.string
            val stateIdx = 6 - stringNum
            val pHead = strDef.headstockPoint
            val pNut = strDef.nutPoint
            val pBridge = strDef.bridgePoint

            val isProblemString = snapshot.problemString == stringNum
            val effectiveRadius = if (isProblemString) strDef.radius * 1.44f else strDef.radius
            val glowStrength = evaluateStringGlow(stringNum, nowSec)
            val glowRgb = if (isGlowMicVerified) {
                GlslShaders.MIC_VERIFIED_EMERALD_RGB
            } else {
                GlslShaders.STRUM_GLOW_GOLD_RGB
            }

            val baseR: Float
            val baseG: Float
            val baseB: Float
            val metalness: Float
            val roughness: Float
            val emR: Float
            val emG: Float
            val emB: Float

            if (isProblemString) {
                baseR = PROBLEM_CORAL_R
                baseG = PROBLEM_CORAL_G
                baseB = PROBLEM_CORAL_B
                metalness = 0.22f
                roughness = 0.24f
                val coralPulse = if (isEffectiveReduceMotion) {
                    0.88f
                } else {
                    0.76f + 0.20f * ((sin(nowSec * 5.6) + 1.0) * 0.5).toFloat()
                }
                emR = PROBLEM_CORAL_R * coralPulse
                emG = PROBLEM_CORAL_G * coralPulse
                emB = PROBLEM_CORAL_B * coralPulse
            } else {
                if (strDef.isBass) {
                    if (isClassical) {
                        baseR = 0xD2 / 255.0f; baseG = 0xD0 / 255.0f; baseB = 0xCA / 255.0f
                        metalness = 0.68f
                    } else {
                        baseR = 0xD8 / 255.0f; baseG = 0x9C / 255.0f; baseB = 0x4E / 255.0f
                        metalness = 0.80f
                    }
                    roughness = 0.34f
                } else {
                    if (isClassical) {
                        baseR = 0xF5 / 255.0f; baseG = 0xF2 / 255.0f; baseB = 0xEA / 255.0f
                        metalness = 0.15f
                        roughness = 0.38f
                    } else {
                        baseR = 0xEC / 255.0f; baseG = 0xEF / 255.0f; baseB = 0xF5 / 255.0f
                        metalness = 0.80f
                        roughness = 0.20f
                    }
                }
                emR = if (glowStrength > 0f) glowRgb[0] * glowStrength else 0f
                emG = if (glowStrength > 0f) glowRgb[1] * glowStrength else 0f
                emB = if (glowStrength > 0f) glowRgb[2] * glowStrength else 0f
            }

            // Headstock -> Nut segment
            if (buildAlignedSegmentMatrix(
                    startX = pHead[0], startY = pHead[1], startZ = pHead[2],
                    endX = pNut[0], endY = pNut[1], endZ = pNut[2],
                    radiusX = effectiveRadius, radiusZ = effectiveRadius,
                    outMatrix = tempModelMatrix
                )
            ) {
                drawStaticMeshUniforms(
                    sProg = sProg,
                    mesh = cyl,
                    modelMatrix = tempModelMatrix,
                    r = baseR, g = baseG, b = baseB, a = 1.0f,
                    roughness = roughness, metalness = metalness,
                    emissionR = emR, emissionG = emG, emissionB = emB
                )
            }

            // Progressive 3D guitar string depression driven by fingerContactWeights[1..4]:
            // - Anchored fingers keep contactWeight == 1f (rock-solid depression).
            // - Departing non-anchored strings straighten smoothly during Phase 1 release (0..0.24).
            // - All un-anchored strings remain taut & straight while fingers pre-shape in mid-air (0.24..0.76).
            // - Target strings depress smoothly onto the fret wire only as fingertips touch down in Phase 3 (0.76..1.0).
            val state = pose.stringStates.getOrNull(stateIdx)
            var targetFinger = 0
            var targetFret = 0
            if (state is StringPluckState.Fretted && state.finger in 1..4 && pressedFingersMask[state.finger]) {
                targetFinger = state.finger
                targetFret = state.fret
            } else if (isBarreActive && barreRange != null && stringNum in barreRange) {
                targetFinger = 1
                targetFret = barreStep!!.fret
            }

            var hasPressPoint = false
            var depressionWeight = 0f

            if (targetFinger in 1..4 && poseTransition.isFingerAnchored(targetFinger)) {
                hasPressPoint = findStringPressPoint(
                    string = stringNum,
                    fret = targetFret,
                    finger = targetFinger,
                    resolved = resolved,
                    rig = currentRig,
                    pNut = pNut,
                    pBridge = pBridge,
                    capoOffsetX = capoOffsetX,
                    outPoint = scratchPressPoint
                )
                depressionWeight = fingerContactWeights[targetFinger]
            } else if (poseTransition.isSamePoseStep) {
                if (targetFinger in 1..4) {
                    hasPressPoint = findStringPressPoint(
                        string = stringNum,
                        fret = targetFret,
                        finger = targetFinger,
                        resolved = resolved,
                        rig = currentRig,
                        pNut = pNut,
                        pBridge = pBridge,
                        capoOffsetX = capoOffsetX,
                        outPoint = scratchPressPoint
                    )
                    depressionWeight = fingerContactWeights[targetFinger]
                } else if (stringNum in 1..6 && prevStringHasPress[stringNum]) {
                    val prevFinger = prevStringPressFinger[stringNum]
                    copyVec3(prevStringPressPoints[stringNum], scratchPressPoint)
                    hasPressPoint = true
                    depressionWeight = if (prevFinger in 1..4) fingerContactWeights[prevFinger] else 0f
                }
            } else {
                val targetFu = if (targetFinger in 1..4) {
                    Hand3DBiomechanicalTransition.staggeredFingerProgress(curTransitionU, targetFinger)
                } else {
                    0f
                }
                if (targetFinger in 1..4 &&
                    (curTransitionU >= 1.0f || targetFu >= Hand3DBiomechanicalTransition.CONTACT_LAND_START)
                ) {
                    hasPressPoint = findStringPressPoint(
                        string = stringNum,
                        fret = targetFret,
                        finger = targetFinger,
                        resolved = resolved,
                        rig = currentRig,
                        pNut = pNut,
                        pBridge = pBridge,
                        capoOffsetX = capoOffsetX,
                        outPoint = scratchPressPoint
                    )
                    depressionWeight = fingerContactWeights[targetFinger]
                } else if (stringNum in 1..6 && prevStringHasPress[stringNum]) {
                    val prevFinger = prevStringPressFinger[stringNum]
                    if (prevFinger in 1..4 && !poseTransition.isFingerAnchored(prevFinger)) {
                        val prevFu = Hand3DBiomechanicalTransition.staggeredFingerProgress(curTransitionU, prevFinger)
                        if (prevFu < Hand3DBiomechanicalTransition.CONTACT_RELEASE_END) {
                            copyVec3(prevStringPressPoints[stringNum], scratchPressPoint)
                            hasPressPoint = true
                            depressionWeight = fingerContactWeights[prevFinger]
                        }
                    }
                }
            }

            if (hasPressPoint && depressionWeight > MIN_STRING_DEPRESSION_WEIGHT) {
                val depX = scratchPressPoint[0]
                val tLine = ((depX - pNut[0]) / max(0.001f, pBridge[0] - pNut[0])).coerceIn(0f, 1f)
                val straightY = pNut[1] + (pBridge[1] - pNut[1]) * tLine
                val straightZ = pNut[2] + (pBridge[2] - pNut[2]) * tLine
                val fullDepY = scratchPressPoint[1]
                val fullDepZ = scratchPressPoint[2] - STRING_DEPRESSION_Z
                val w = depressionWeight.coerceIn(0f, 1f)
                val depY = straightY + (fullDepY - straightY) * w
                val depZ = straightZ + (fullDepZ - straightZ) * w

                if (buildAlignedSegmentMatrix(
                        startX = pNut[0], startY = pNut[1], startZ = pNut[2],
                        endX = depX, endY = depY, endZ = depZ,
                        radiusX = effectiveRadius, radiusZ = effectiveRadius,
                        outMatrix = tempModelMatrix
                    )
                ) {
                    drawStaticMeshUniforms(
                        sProg = sProg,
                        mesh = cyl,
                        modelMatrix = tempModelMatrix,
                        r = baseR, g = baseG, b = baseB, a = 1.0f,
                        roughness = roughness, metalness = metalness,
                        emissionR = emR, emissionG = emG, emissionB = emB
                    )
                }
                if (buildAlignedSegmentMatrix(
                        startX = depX, startY = depY, startZ = depZ,
                        endX = pBridge[0], endY = pBridge[1], endZ = pBridge[2],
                        radiusX = effectiveRadius, radiusZ = effectiveRadius,
                        outMatrix = tempModelMatrix
                    )
                ) {
                    drawStaticMeshUniforms(
                        sProg = sProg,
                        mesh = cyl,
                        modelMatrix = tempModelMatrix,
                        r = baseR, g = baseG, b = baseB, a = 1.0f,
                        roughness = roughness, metalness = metalness,
                        emissionR = emR, emissionG = emG, emissionB = emB
                    )
                }
            } else {
                if (buildAlignedSegmentMatrix(
                        startX = pNut[0], startY = pNut[1], startZ = pNut[2],
                        endX = pBridge[0], endY = pBridge[1], endZ = pBridge[2],
                        radiusX = effectiveRadius, radiusZ = effectiveRadius,
                        outMatrix = tempModelMatrix
                    )
                ) {
                    drawStaticMeshUniforms(
                        sProg = sProg,
                        mesh = cyl,
                        modelMatrix = tempModelMatrix,
                        r = baseR, g = baseG, b = baseB, a = 1.0f,
                        roughness = roughness, metalness = metalness,
                        emissionR = emR, emissionG = emG, emissionB = emB
                    )
                }
            }
        }
    }

    private fun firstBarreStep(pose: Hand3DPose): FingerPlacementStep? {
        val steps = pose.steps
        for (i in steps.indices) {
            val step = steps[i]
            if (step.isBarre && step.finger == 1) return step
        }
        return null
    }

    private fun evaluateStringGlow(stringNum: Int, nowSec: Double): Float {
        if (glowTriggerSec < 0.0 || glowActiveStrings.isEmpty()) return 0f
        val stepIndex = glowActiveStrings.indexOf(stringNum)
        if (stepIndex < 0) return 0f
        val localDt = (nowSec - glowTriggerSec).toFloat() - stepIndex * STRUM_STRING_STAGGER_SEC
        if (localDt < 0f) return 0f
        if (localDt < STRUM_RAMP_UP_SEC) {
            return (localDt / STRUM_RAMP_UP_SEC).coerceIn(0f, 1f) * 0.92f
        }
        val decayDt = localDt - STRUM_RAMP_UP_SEC
        if (decayDt < STRUM_DECAY_SEC) {
            return (1.0f - decayDt / STRUM_DECAY_SEC).coerceIn(0f, 1f) * 0.92f
        }
        return 0f
    }

    private fun findStringPressPoint(
        string: Int,
        fret: Int,
        finger: Int,
        resolved: ResolvedRigBonePose,
        rig: GuitarHandRigAsset,
        pNut: FloatArray,
        pBridge: FloatArray,
        capoOffsetX: Float,
        outPoint: FloatArray
    ): Boolean {
        val direct = resolved.fingerTargets[finger]
        if (direct != null && direct.worldPoint.size >= 3) {
            if (direct.string == string) {
                outPoint[0] = direct.worldPoint[0] + capoOffsetX
                outPoint[1] = direct.worldPoint[1]
                outPoint[2] = direct.worldPoint[2]
                return true
            }
            if (finger == 1) {
                val bx = direct.worldPoint[0] + capoOffsetX
                val t = ((bx - pNut[0]) / max(0.001f, pBridge[0] - pNut[0])).coerceIn(0f, 1f)
                outPoint[0] = bx
                outPoint[1] = pNut[1] + (pBridge[1] - pNut[1]) * t
                outPoint[2] = pNut[2] + (pBridge[2] - pNut[2]) * t
                return true
            }
        }
        if (fret >= 1 && fret < rig.fretXs.size) {
            val fx = (rig.fretXs[fret - 1] + rig.fretXs[fret]) * 0.5f + 0.12f + capoOffsetX
            val t = ((fx - pNut[0]) / max(0.001f, pBridge[0] - pNut[0])).coerceIn(0f, 1f)
            outPoint[0] = fx
            outPoint[1] = pNut[1] + (pBridge[1] - pNut[1]) * t
            outPoint[2] = pNut[2] + (pBridge[2] - pNut[2]) * t
            return true
        }
        return false
    }

    private fun drawNutIndicators(
        sProg: StudioProgramHandles,
        currentRig: GuitarHandRigAsset,
        pose: Hand3DPose,
        problemString: Int?
    ) {
        val sphere = unitSphereMesh ?: return
        for (idx in 0 until min(6, pose.stringStates.size)) {
            val stringNum = 6 - idx
            val strDef = findRigString(currentRig, stringNum) ?: continue
            val pNut = strDef.nutPoint
            val state = pose.stringStates[idx]
            val isProblem = problemString == stringNum
            val rColor: Float
            val gColor: Float
            val bColor: Float
            val emissionFactor: Float
            val badgeRadius: Float
            if (isProblem) {
                rColor = PROBLEM_CORAL_R
                gColor = PROBLEM_CORAL_G
                bColor = PROBLEM_CORAL_B
                emissionFactor = 0.82f
                badgeRadius = NUT_BADGE_RADIUS * 1.28f
            } else {
                when (state) {
                    is StringPluckState.Open -> {
                        rColor = GlslShaders.NUT_OPEN_EMERALD_RGB[0]
                        gColor = GlslShaders.NUT_OPEN_EMERALD_RGB[1]
                        bColor = GlslShaders.NUT_OPEN_EMERALD_RGB[2]
                        emissionFactor = 0.45f
                        badgeRadius = NUT_BADGE_RADIUS
                    }
                    is StringPluckState.Muted -> {
                        rColor = GlslShaders.NUT_MUTED_ROSE_RGB[0]
                        gColor = GlslShaders.NUT_MUTED_ROSE_RGB[1]
                        bColor = GlslShaders.NUT_MUTED_ROSE_RGB[2]
                        emissionFactor = 0.35f
                        badgeRadius = NUT_BADGE_RADIUS
                    }
                    is StringPluckState.Fretted -> continue
                }
            }
            setTranslationScaleMatrix(
                tx = pNut[0] - 0.24f,
                ty = pNut[1],
                tz = pNut[2] + 0.025f,
                sx = badgeRadius,
                sy = badgeRadius,
                sz = badgeRadius,
                out = tempModelMatrix
            )
            drawStaticMeshUniforms(
                sProg = sProg,
                mesh = sphere,
                modelMatrix = tempModelMatrix,
                r = rColor,
                g = gColor,
                b = bColor,
                a = 1.0f,
                roughness = 0.32f,
                metalness = 0.05f,
                emissionR = rColor * emissionFactor,
                emissionG = gColor * emissionFactor,
                emissionB = bColor * emissionFactor
            )
        }
    }

    private fun drawTargetAndBarreRings(
        sProg: StudioProgramHandles,
        currentRig: GuitarHandRigAsset,
        snapshot: Hand3DRenderSnapshot,
        resolved: ResolvedRigBonePose,
        drawTranslucentParts: Boolean
    ) {
        val tTorus = targetTorusMesh ?: return
        val tDisc = targetDiscMesh ?: return
        val bTorus = barreTorusMesh ?: return
        val bDisc = barreDiscMesh ?: return
        val railMesh = barreRailMesh ?: return

        val pose = snapshot.pose
        val capoOffsetX = activeCapoOffsetX
        val barreStep = firstBarreStep(pose)
        val barreRange = barreStep?.barreRange

        // Individual finger bullseye halos (fingers 1..4; skip finger 1 when barre clamp is active)
        for (finger in 1..4) {
            if (finger == 1 && barreRange != null) continue
            val target = resolved.fingerTargets[finger] ?: continue
            if (target.worldPoint.size < 3) continue
            val rgb = GlslShaders.FINGER_BAND_RGB[finger] ?: continue

            val isProblemTarget = snapshot.problemString != null && target.string == snapshot.problemString
            val ringR = if (isProblemTarget) PROBLEM_CORAL_R else rgb[0]
            val ringG = if (isProblemTarget) PROBLEM_CORAL_G else rgb[1]
            val ringB = if (isProblemTarget) PROBLEM_CORAL_B else rgb[2]

            val isHighlighted = snapshot.highlightedFinger == finger || isProblemTarget
            val isPressed = pressedFingersMask[finger]
            val contact = if (isPressed) fingerContactWeights[finger].coerceIn(0f, 1f) else 0f
            val scale = when {
                isProblemTarget -> 1.32f
                isHighlighted -> 1.25f
                isPressed -> 0.90f + 0.10f * contact
                else -> 0.86f
            }
            setTranslationScaleMatrix(
                tx = target.worldPoint[0] + capoOffsetX,
                ty = target.worldPoint[1],
                tz = target.worldPoint[2] - 0.015f,
                sx = scale,
                sy = scale,
                sz = scale,
                out = tempModelMatrix
            )
            if (!drawTranslucentParts) {
                drawStaticMeshUniforms(
                    sProg = sProg,
                    mesh = tTorus,
                    modelMatrix = tempModelMatrix,
                    r = ringR,
                    g = ringG,
                    b = ringB,
                    a = 1.0f,
                    roughness = 0.28f,
                    emissionR = ringR * 0.75f,
                    emissionG = ringG * 0.75f,
                    emissionB = ringB * 0.75f
                )
            } else {
                drawStaticMeshUniforms(
                    sProg = sProg,
                    mesh = tDisc,
                    modelMatrix = tempModelMatrix,
                    r = ringR,
                    g = ringG,
                    b = ringB,
                    a = if (isProblemTarget) 0.64f else 0.52f,
                    roughness = 0.35f,
                    emissionR = ringR * 0.55f,
                    emissionG = ringG * 0.55f,
                    emissionB = ringB * 0.55f,
                    isDoubleSided = true
                )
            }
        }

        // Smooth fade-out on departing 3D Barre Clamp when leaving a barre chord for an open chord
        val departingBarre = prevBarreStep
        val departingResolved = prevResolvedPose
        if (barreStep == null &&
            departingBarre != null &&
            departingResolved != null &&
            drawTranslucentParts &&
            curTransitionU < BARRE_FADE_OUT_END_U
        ) {
            val fadeOut = 1f - Hand3DBiomechanicalTransition.smoothstep(
                (curTransitionU / BARRE_FADE_OUT_END_U).coerceIn(0f, 1f)
            )
            if (fadeOut > 0.01f) {
                drawBarreClampAssembly(
                    sProg = sProg,
                    currentRig = currentRig,
                    barreStep = departingBarre,
                    resolved = departingResolved,
                    capoOffsetX = prevBarreCapoOffsetX,
                    isHighlighted = false,
                    isPressed = true,
                    contactWeight = fadeOut,
                    alphaScale = fadeOut,
                    drawTranslucentParts = true,
                    bTorus = bTorus,
                    bDisc = bDisc,
                    railMesh = railMesh
                )
            }
        }

        // All-String 3D Sky Barre Clamp rail + per-string clamp rings with smooth barre-transition fade
        if (barreStep != null && barreRange != null) {
            val barreAlphaScale = when {
                poseTransition.isFingerAnchored(1) ||
                    curTransitionU >= 0.999f ||
                    poseMorphDurationSec <= 0.0001f -> 1.0f
                poseTransition.isSamePoseStep -> {
                    if (pressedFingersMask[1]) {
                        0.45f + 0.55f * fingerContactWeights[1].coerceIn(0f, 1f)
                    } else {
                        0.72f
                    }
                }
                else -> {
                    Hand3DBiomechanicalTransition.smoothstep(
                        ((curTransitionU - BARRE_FADE_IN_START_U) / (1f - BARRE_FADE_IN_START_U)).coerceIn(0f, 1f)
                    )
                }
            }
            if (barreAlphaScale > 0.01f) {
                drawBarreClampAssembly(
                    sProg = sProg,
                    currentRig = currentRig,
                    barreStep = barreStep,
                    resolved = resolved,
                    capoOffsetX = capoOffsetX,
                    isHighlighted = snapshot.highlightedFinger == 1,
                    isPressed = pressedFingersMask[1],
                    contactWeight = fingerContactWeights[1].coerceIn(0f, 1f),
                    alphaScale = barreAlphaScale,
                    drawTranslucentParts = drawTranslucentParts,
                    bTorus = bTorus,
                    bDisc = bDisc,
                    railMesh = railMesh
                )
            }
        }
    }

    private fun drawBarreClampAssembly(
        sProg: StudioProgramHandles,
        currentRig: GuitarHandRigAsset,
        barreStep: FingerPlacementStep,
        resolved: ResolvedRigBonePose,
        capoOffsetX: Float,
        isHighlighted: Boolean,
        isPressed: Boolean,
        contactWeight: Float,
        alphaScale: Float,
        drawTranslucentParts: Boolean,
        bTorus: GpuStaticMesh,
        bDisc: GpuStaticMesh,
        railMesh: GpuStaticMesh
    ) {
        val barreRange = barreStep.barreRange ?: return
        val skyRgb = GlslShaders.FINGER_BAND_RGB[1] ?: return
        val isFullyOpaque = alphaScale >= 0.995f
        if (!drawTranslucentParts && !isFullyOpaque) {
            // Render fading barre torus rings during the alpha-blended translucent pass so they fade smoothly
            return
        }

        val t1 = resolved.fingerTargets[1]
        val bx = if (t1 != null && t1.worldPoint.size >= 3) {
            t1.worldPoint[0] + capoOffsetX
        } else {
            barreFretWorldX(barreStep.fret, currentRig) + capoOffsetX
        }

        val clampScale = when {
            isHighlighted -> 1.15f
            isPressed -> 0.90f + 0.10f * contactWeight
            else -> 0.88f
        }

        var hasLowPt = false
        var hasHighPt = false
        for (stringNum in 1..6) {
            if (stringNum !in barreRange) continue
            if (!stringWorldPoint(stringNum, bx, currentRig, scratchStringPoint)) continue
            val px = scratchStringPoint[0]
            val py = scratchStringPoint[1]
            val pz = scratchStringPoint[2] - 0.012f
            if (stringNum == barreRange.first) {
                scratchBarreLowPoint[0] = px
                scratchBarreLowPoint[1] = py
                scratchBarreLowPoint[2] = pz
                hasLowPt = true
            }
            if (stringNum == barreRange.last) {
                scratchBarreHighPoint[0] = px
                scratchBarreHighPoint[1] = py
                scratchBarreHighPoint[2] = pz
                hasHighPt = true
            }

            setTranslationScaleMatrix(
                tx = px,
                ty = py,
                tz = pz,
                sx = clampScale,
                sy = clampScale,
                sz = clampScale,
                out = tempModelMatrix
            )
            if (!drawTranslucentParts) {
                drawStaticMeshUniforms(
                    sProg = sProg,
                    mesh = bTorus,
                    modelMatrix = tempModelMatrix,
                    r = skyRgb[0],
                    g = skyRgb[1],
                    b = skyRgb[2],
                    a = 1.0f,
                    roughness = 0.26f,
                    emissionR = skyRgb[0] * 0.68f,
                    emissionG = skyRgb[1] * 0.68f,
                    emissionB = skyRgb[2] * 0.68f
                )
            } else {
                if (!isFullyOpaque) {
                    drawStaticMeshUniforms(
                        sProg = sProg,
                        mesh = bTorus,
                        modelMatrix = tempModelMatrix,
                        r = skyRgb[0],
                        g = skyRgb[1],
                        b = skyRgb[2],
                        a = alphaScale,
                        roughness = 0.26f,
                        emissionR = skyRgb[0] * 0.68f,
                        emissionG = skyRgb[1] * 0.68f,
                        emissionB = skyRgb[2] * 0.68f
                    )
                }
                drawStaticMeshUniforms(
                    sProg = sProg,
                    mesh = bDisc,
                    modelMatrix = tempModelMatrix,
                    r = skyRgb[0],
                    g = skyRgb[1],
                    b = skyRgb[2],
                    a = 0.50f * alphaScale,
                    roughness = 0.35f,
                    emissionR = skyRgb[0] * 0.45f,
                    emissionG = skyRgb[1] * 0.45f,
                    emissionB = skyRgb[2] * 0.45f,
                    isDoubleSided = true
                )
            }
        }

        if (drawTranslucentParts && hasLowPt && hasHighPt) {
            val dy = scratchBarreHighPoint[1] - scratchBarreLowPoint[1]
            val sign = if (dy >= 0f) 1f else -1f
            if (buildAlignedSegmentMatrix(
                    startX = scratchBarreLowPoint[0],
                    startY = scratchBarreLowPoint[1] - sign * 0.07f,
                    startZ = scratchBarreLowPoint[2],
                    endX = scratchBarreHighPoint[0],
                    endY = scratchBarreHighPoint[1] + sign * 0.07f,
                    endZ = scratchBarreHighPoint[2],
                    radiusX = 1.0f,
                    radiusZ = 1.0f,
                    outMatrix = tempModelMatrix
                )
            ) {
                drawStaticMeshUniforms(
                    sProg = sProg,
                    mesh = railMesh,
                    modelMatrix = tempModelMatrix,
                    r = skyRgb[0],
                    g = skyRgb[1],
                    b = skyRgb[2],
                    a = 0.38f * alphaScale,
                    roughness = 0.25f,
                    emissionR = skyRgb[0] * 0.52f,
                    emissionG = skyRgb[1] * 0.52f,
                    emissionB = skyRgb[2] * 0.52f,
                    isDoubleSided = true
                )
            }
        }
    }

    private fun buildPickModelMatrix(restPivot: FloatArray, nowSec: Double, outMatrix: FloatArray) {
        val rx = restPivot.getOrElse(0) { 11.2079f }
        val ry = restPivot.getOrElse(1) { 0.0841f }
        val rz = restPivot.getOrElse(2) { 0.3252f }

        val dt = (nowSec - pickAnimStartSec).toFloat()
        val total = PICK_PREP_DURATION_SEC + PICK_SWEEP_DURATION_SEC + PICK_RETURN_DURATION_SEC
        if (pickAnimStartSec < 0.0 || dt < 0f || dt >= total) {
            // Note: pickMesh vertex coordinates in guitar-hand-rig.json are in pick-local space relative to pivot!
            // Check: in iOS Hand3DCoachView, pickRestPivot = vec3(pick.pivot); pickNode.position = pickRestPivot.
            setTranslationMatrix(rx, ry, rz, outMatrix)
            return
        }

        val topX = rx
        val topY = 0.84f
        val topZ = rz + 0.06f

        val botX = rx + 0.18f
        val botY = -0.96f
        val botZ = rz + 0.04f

        val px: Float
        val py: Float
        val pz: Float
        if (dt < PICK_PREP_DURATION_SEC) {
            val u = easeOutQuad(dt / PICK_PREP_DURATION_SEC)
            px = rx + (topX - rx) * u
            py = ry + (topY - ry) * u
            pz = rz + (topZ - rz) * u
        } else if (dt < PICK_PREP_DURATION_SEC + PICK_SWEEP_DURATION_SEC) {
            val u = easeInOutCubic((dt - PICK_PREP_DURATION_SEC) / PICK_SWEEP_DURATION_SEC)
            px = topX + (botX - topX) * u
            py = topY + (botY - topY) * u
            pz = topZ + (botZ - topZ) * u
        } else {
            val u = easeInOutCubic((dt - PICK_PREP_DURATION_SEC - PICK_SWEEP_DURATION_SEC) / PICK_RETURN_DURATION_SEC)
            px = botX + (rx - botX) * u
            py = botY + (ry - botY) * u
            pz = botZ + (rz - botZ) * u
        }
        setTranslationMatrix(px, py, pz, outMatrix)
    }

    private fun drawStaticMesh(
        sProg: StudioProgramHandles,
        mesh: GpuStaticMesh,
        modelMatrix: FloatArray,
        material: StudioMaterialSpec
    ) {
        drawStaticMeshUniforms(
            sProg = sProg,
            mesh = mesh,
            modelMatrix = modelMatrix,
            r = material.r,
            g = material.g,
            b = material.b,
            a = material.a,
            roughness = material.roughness,
            metalness = material.metalness,
            subsurface = material.subsurface,
            emissionR = material.emissionR,
            emissionG = material.emissionG,
            emissionB = material.emissionB,
            isDoubleSided = material.isDoubleSided
        )
    }

    private fun drawStaticMeshUniforms(
        sProg: StudioProgramHandles,
        mesh: GpuStaticMesh,
        modelMatrix: FloatArray,
        r: Float,
        g: Float,
        b: Float,
        a: Float = 1.0f,
        roughness: Float = 0.50f,
        metalness: Float = 0.0f,
        subsurface: Float = 0.0f,
        emissionR: Float = 0.0f,
        emissionG: Float = 0.0f,
        emissionB: Float = 0.0f,
        isDoubleSided: Boolean = false
    ) {
        GLES30.glUniformMatrix4fv(sProg.uModelLoc, 1, false, modelMatrix, 0)
        applyMaterialUniformValues(
            prog = sProg,
            r = r,
            g = g,
            b = b,
            a = a,
            roughness = roughness,
            metalness = metalness,
            subsurface = subsurface,
            emissionR = emissionR,
            emissionG = emissionG,
            emissionB = emissionB,
            isDoubleSided = isDoubleSided
        )

        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, mesh.vboId)
        val byteStride = STATIC_VERTEX_FLOAT_STRIDE * BYTES_PER_FLOAT
        GLES30.glEnableVertexAttribArray(GlslShaders.ATTR_POSITION_LOC)
        GLES30.glVertexAttribPointer(GlslShaders.ATTR_POSITION_LOC, 3, GLES30.GL_FLOAT, false, byteStride, 0)

        GLES30.glEnableVertexAttribArray(GlslShaders.ATTR_NORMAL_LOC)
        GLES30.glVertexAttribPointer(
            GlslShaders.ATTR_NORMAL_LOC,
            3,
            GLES30.GL_FLOAT,
            false,
            byteStride,
            3 * BYTES_PER_FLOAT
        )

        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, mesh.iboId)
        GLES30.glDrawElements(GLES30.GL_TRIANGLES, mesh.indexCount, GLES30.GL_UNSIGNED_INT, 0)

        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, 0)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, 0)
    }

    private fun applyMaterialUniforms(prog: StudioProgramHandles, mat: StudioMaterialSpec) {
        applyMaterialUniformValues(
            prog = prog,
            r = mat.r,
            g = mat.g,
            b = mat.b,
            a = mat.a,
            roughness = mat.roughness,
            metalness = mat.metalness,
            subsurface = mat.subsurface,
            emissionR = mat.emissionR,
            emissionG = mat.emissionG,
            emissionB = mat.emissionB,
            isDoubleSided = mat.isDoubleSided
        )
    }

    private fun applyMaterialUniformValues(
        prog: StudioProgramHandles,
        r: Float,
        g: Float,
        b: Float,
        a: Float = 1.0f,
        roughness: Float = 0.50f,
        metalness: Float = 0.0f,
        subsurface: Float = 0.0f,
        emissionR: Float = 0.0f,
        emissionG: Float = 0.0f,
        emissionB: Float = 0.0f,
        isDoubleSided: Boolean = false
    ) {
        GLES30.glUniform4f(prog.uBaseColorLoc, r, g, b, a)
        GLES30.glUniform3f(prog.uMaterialParamsLoc, roughness, metalness, subsurface)
        GLES30.glUniform3f(prog.uEmissionLoc, emissionR, emissionG, emissionB)
        GLES30.glUniform1f(prog.uDoubleSidedLoc, if (isDoubleSided) 1.0f else 0.0f)
    }

    // -------------------------------------------------------------------------
    // GPU Buffer Upload & Procedural 3D Primitives
    // -------------------------------------------------------------------------

    private fun uploadRigMeshes(loadedRig: GuitarHandRigAsset) {
        for (stage in loadedRig.stageMeshes) {
            stageGpuMeshes.add(
                createGpuStaticMesh(
                    name = stage.name,
                    positions = stage.positions,
                    normals = stage.normals,
                    indices = stage.indices,
                    material = GlslShaders.stageMaterialForName(stage.material)
                )
            )
        }

        val pick = loadedRig.pickMesh
        if (pick.positions.isNotEmpty() && pick.indices.isNotEmpty()) {
            pickGpuMesh = createGpuStaticMesh(
                name = pick.name,
                positions = pick.positions,
                normals = pick.normals,
                indices = pick.indices,
                material = GlslShaders.stageMaterialForName(pick.material)
            )
        }

        val hm = loadedRig.handMesh
        val vertCount = hm.vertexCount
        if (vertCount > 0 && hm.positions.size >= vertCount * 3) {
            val interleaved = FloatArray(vertCount * SKINNED_VERTEX_FLOAT_STRIDE)
            for (v in 0 until vertCount) {
                val dst = v * SKINNED_VERTEX_FLOAT_STRIDE
                val p3 = v * 3
                val j4 = v * 4
                interleaved[dst] = hm.positions[p3]
                interleaved[dst + 1] = hm.positions[p3 + 1]
                interleaved[dst + 2] = hm.positions[p3 + 2]

                interleaved[dst + 3] = hm.normals.getOrElse(p3) { 0f }
                interleaved[dst + 4] = hm.normals.getOrElse(p3 + 1) { 0f }
                interleaved[dst + 5] = hm.normals.getOrElse(p3 + 2) { 1f }

                interleaved[dst + 6] = hm.boneIndices.getOrElse(j4) { 0 }.toFloat()
                interleaved[dst + 7] = hm.boneIndices.getOrElse(j4 + 1) { 0 }.toFloat()
                interleaved[dst + 8] = hm.boneIndices.getOrElse(j4 + 2) { 0 }.toFloat()
                interleaved[dst + 9] = hm.boneIndices.getOrElse(j4 + 3) { 0 }.toFloat()

                interleaved[dst + 10] = hm.boneWeights.getOrElse(j4) { 1f }
                interleaved[dst + 11] = hm.boneWeights.getOrElse(j4 + 1) { 0f }
                interleaved[dst + 12] = hm.boneWeights.getOrElse(j4 + 2) { 0f }
                interleaved[dst + 13] = hm.boneWeights.getOrElse(j4 + 3) { 0f }
            }

            val vboIds = IntArray(1)
            GLES30.glGenBuffers(1, vboIds, 0)
            handVboId = vboIds[0]
            GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, handVboId)
            val fb = createFloatBuffer(interleaved)
            GLES30.glBufferData(
                GLES30.GL_ARRAY_BUFFER,
                interleaved.size * BYTES_PER_FLOAT,
                fb,
                GLES30.GL_STATIC_DRAW
            )
            GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, 0)

            for (sub in hm.submeshes) {
                if (sub.indices.isEmpty()) continue
                val ibo = createIndexBuffer(sub.indices)
                val fullSubmesh = GpuSkinnedSubmesh(
                    materialName = sub.material,
                    iboId = ibo,
                    indexCount = sub.indices.size
                )
                handSubmeshes.add(fullSubmesh)

                if (sub.material == "Mat_HumanSkin") {
                    val trimmedIndices = filterForearmTriangles(sub.indices, hm.positions)
                    if (trimmedIndices.isNotEmpty()) {
                        fretboardOnlyHandSubmeshes.add(
                            GpuSkinnedSubmesh(
                                materialName = sub.material,
                                iboId = createIndexBuffer(trimmedIndices),
                                indexCount = trimmedIndices.size
                            )
                        )
                    }
                } else {
                    fretboardOnlyHandSubmeshes.add(fullSubmesh)
                }
            }
        }
    }

    /**
     * Strips lower forearm & wrist triangles (`bindZ < FRETBOARD_ONLY_MIN_BIND_Z`) from `Mat_HumanSkin`
     * aligned with the clean planar wrist bisect cut (`bindZ >= 0.78f`) so PlayAlong PiP has a 100% smooth seam.
     */
    private fun filterForearmTriangles(indices: IntArray, bindPositions: FloatArray): IntArray {
        val triCount = indices.size / 3
        val kept = IntArray(indices.size)
        var outCount = 0
        val minAllowedZ = FRETBOARD_ONLY_MIN_BIND_Z - FRETBOARD_ONLY_BIND_Z_EPSILON
        for (t in 0 until triCount) {
            val i0 = indices[t * 3]
            val i1 = indices[t * 3 + 1]
            val i2 = indices[t * 3 + 2]
            val z0 = bindPositions.getOrElse(i0 * 3 + 2) { 0f }
            val z1 = bindPositions.getOrElse(i1 * 3 + 2) { 0f }
            val z2 = bindPositions.getOrElse(i2 * 3 + 2) { 0f }
            val minZ = min(z0, min(z1, z2))
            val avgZ = (z0 + z1 + z2) * (1f / 3f)
            if (minZ >= minAllowedZ && avgZ >= FRETBOARD_ONLY_MIN_BIND_Z) {
                kept[outCount++] = i0
                kept[outCount++] = i1
                kept[outCount++] = i2
            }
        }
        return if (outCount == kept.size) kept else kept.copyOf(outCount)
    }

    private fun isBodyOnlyStageMesh(meshName: String): Boolean {
        return when (meshName) {
            "Guitar_AcousticBody",
            "Guitar_BodyBinding",
            "Guitar_MahoganySides",
            "Guitar_Soundhole",
            "Guitar_Rosette",
            "Guitar_Pickguard",
            "Guitar_Bridge",
            "Guitar_BridgeSaddle" -> true
            else -> false
        }
    }

    private fun buildFretboardClippedFragmentShader(): String {
        return GlslShaders.STUDIO_PBR_FRAGMENT_SHADER.replaceFirst(
            "void main() {",
            """
            void main() {
                if (vWorldPos.y < -1.168 && (vWorldPos.z < -0.14 || vWorldPos.y < -1.92)) {
                    discard;
                }
            """.trimIndent()
        )
    }

    private fun buildProceduralPrimitives() {
        unitCylinderMesh = buildUnitYAxisCylinder(slices = 18)
        unitSphereMesh = buildUnitSphere(latSegments = 14, lonSegments = 20)

        targetTorusMesh = buildXYPlaneTorus(
            ringRadius = TARGET_RING_RADIUS,
            pipeRadius = TARGET_PIPE_RADIUS,
            majorSegs = 28,
            minorSegs = 12
        )
        targetDiscMesh = buildXYPlaneDisc(radius = TARGET_DISC_RADIUS, thickness = 0.008f, slices = 24)

        barreTorusMesh = buildXYPlaneTorus(
            ringRadius = BARRE_RING_RADIUS,
            pipeRadius = BARRE_PIPE_RADIUS,
            majorSegs = 24,
            minorSegs = 10
        )
        barreDiscMesh = buildXYPlaneDisc(radius = BARRE_DISC_RADIUS, thickness = 0.008f, slices = 20)

        barreRailMesh = buildBeveledBoxMesh(
            name = "BarreRail",
            width = 0.115f,
            height = 1.0f,
            length = 0.044f,
            bevel = 0.018f,
            material = GlslShaders.MAT_HUMAN_SKIN
        )

        // 4 Physical 3D Capo Clamp components matching iOS buildPhysicalCapoClamp
        capoTopBarMesh = buildBeveledBoxMesh(
            name = "CapoTopBar",
            width = 0.165f,
            height = 2.08f,
            length = 0.115f,
            bevel = 0.036f,
            material = GlslShaders.MAT_CAPO_BRUSHED_GOLD
        )
        capoPadMesh = buildBeveledBoxMesh(
            name = "CapoSiliconePad",
            width = 0.145f,
            height = 1.98f,
            length = 0.065f,
            bevel = 0.018f,
            material = GlslShaders.MAT_CAPO_SILICONE_PAD
        )
        capoNeckCradleMesh = buildBeveledBoxMesh(
            name = "CapoNeckCradle",
            width = 0.15f,
            height = 0.42f,
            length = 0.82f,
            bevel = 0.040f,
            material = GlslShaders.MAT_CAPO_BRUSHED_GOLD
        )
        capoBackGripMesh = buildBeveledBoxMesh(
            name = "CapoBackGrip",
            width = 0.14f,
            height = 1.25f,
            length = 0.12f,
            bevel = 0.032f,
            material = GlslShaders.MAT_CAPO_SILICONE_PAD
        )
    }

    private fun buildUnitYAxisCylinder(slices: Int): GpuStaticMesh {
        val posList = ArrayList<Float>()
        val nrmList = ArrayList<Float>()
        val idxList = ArrayList<Int>()

        for (i in 0..slices) {
            val angle = (2.0 * PI * i / slices).toFloat()
            val nx = cos(angle)
            val nz = sin(angle)
            // Bottom ring (y = -0.5)
            posList.add(nx); posList.add(-0.5f); posList.add(nz)
            nrmList.add(nx); nrmList.add(0f); nrmList.add(nz)
            // Top ring (y = +0.5)
            posList.add(nx); posList.add(0.5f); posList.add(nz)
            nrmList.add(nx); nrmList.add(0f); nrmList.add(nz)
        }
        for (i in 0 until slices) {
            val b0 = i * 2
            val t0 = b0 + 1
            val b1 = b0 + 2
            val t1 = b0 + 3
            idxList.add(b0); idxList.add(t0); idxList.add(b1)
            idxList.add(b1); idxList.add(t0); idxList.add(t1)
        }

        return createGpuStaticMesh(
            name = "UnitCylinder",
            positions = posList.toFloatArray(),
            normals = nrmList.toFloatArray(),
            indices = idxList.toIntArray(),
            material = GlslShaders.MAT_NICKEL_FRET
        )
    }

    private fun buildUnitSphere(latSegments: Int, lonSegments: Int): GpuStaticMesh {
        val posList = ArrayList<Float>()
        val nrmList = ArrayList<Float>()
        val idxList = ArrayList<Int>()

        for (lat in 0..latSegments) {
            val theta = (PI * lat / latSegments).toFloat()
            val sinT = sin(theta)
            val cosT = cos(theta)
            for (lon in 0..lonSegments) {
                val phi = (2.0 * PI * lon / lonSegments).toFloat()
                val x = sinT * cos(phi)
                val y = cosT
                val z = sinT * sin(phi)
                posList.add(x); posList.add(y); posList.add(z)
                nrmList.add(x); nrmList.add(y); nrmList.add(z)
            }
        }
        val stride = lonSegments + 1
        for (lat in 0 until latSegments) {
            for (lon in 0 until lonSegments) {
                val first = lat * stride + lon
                val second = first + stride
                idxList.add(first); idxList.add(second); idxList.add(first + 1)
                idxList.add(second); idxList.add(second + 1); idxList.add(first + 1)
            }
        }
        return createGpuStaticMesh(
            name = "UnitSphere",
            positions = posList.toFloatArray(),
            normals = nrmList.toFloatArray(),
            indices = idxList.toIntArray(),
            material = GlslShaders.MAT_HUMAN_SKIN
        )
    }

    private fun buildXYPlaneTorus(
        ringRadius: Float,
        pipeRadius: Float,
        majorSegs: Int,
        minorSegs: Int
    ): GpuStaticMesh {
        val posList = ArrayList<Float>()
        val nrmList = ArrayList<Float>()
        val idxList = ArrayList<Int>()

        for (i in 0..majorSegs) {
            val u = (2.0 * PI * i / majorSegs).toFloat()
            val cosU = cos(u)
            val sinU = sin(u)
            for (j in 0..minorSegs) {
                val v = (2.0 * PI * j / minorSegs).toFloat()
                val cosV = cos(v)
                val sinV = sin(v)
                val r = ringRadius + pipeRadius * cosV
                val px = r * cosU
                val py = r * sinU
                val pz = pipeRadius * sinV
                val nx = cosV * cosU
                val ny = cosV * sinU
                val nz = sinV
                posList.add(px); posList.add(py); posList.add(pz)
                nrmList.add(nx); nrmList.add(ny); nrmList.add(nz)
            }
        }
        val stride = minorSegs + 1
        for (i in 0 until majorSegs) {
            for (j in 0 until minorSegs) {
                val a = i * stride + j
                val b = (i + 1) * stride + j
                idxList.add(a); idxList.add(b); idxList.add(a + 1)
                idxList.add(b); idxList.add(b + 1); idxList.add(a + 1)
            }
        }
        return createGpuStaticMesh(
            name = "XYPlaneTorus",
            positions = posList.toFloatArray(),
            normals = nrmList.toFloatArray(),
            indices = idxList.toIntArray(),
            material = GlslShaders.MAT_HUMAN_SKIN
        )
    }

    private fun buildXYPlaneDisc(radius: Float, thickness: Float, slices: Int): GpuStaticMesh {
        val posList = ArrayList<Float>()
        val nrmList = ArrayList<Float>()
        val idxList = ArrayList<Int>()
        val hz = thickness * 0.5f

        // Front face (+Z)
        posList.add(0f); posList.add(0f); posList.add(hz)
        nrmList.add(0f); nrmList.add(0f); nrmList.add(1f)
        for (i in 0..slices) {
            val a = (2.0 * PI * i / slices).toFloat()
            posList.add(radius * cos(a)); posList.add(radius * sin(a)); posList.add(hz)
            nrmList.add(0f); nrmList.add(0f); nrmList.add(1f)
        }
        for (i in 1..slices) {
            idxList.add(0); idxList.add(i); idxList.add(i + 1)
        }

        return createGpuStaticMesh(
            name = "XYPlaneDisc",
            positions = posList.toFloatArray(),
            normals = nrmList.toFloatArray(),
            indices = idxList.toIntArray(),
            material = GlslShaders.MAT_HUMAN_SKIN
        )
    }

    /**
     * Smooth rounded/beveled 3D box matching SceneKit SCNBox(width, height, length, chamferRadius)
     * so the Brushed-Gold 3D Virtual Capo catches rich specular studio highlights along its edges.
     */
    private fun buildBeveledBoxMesh(
        name: String,
        width: Float,
        height: Float,
        length: Float,
        bevel: Float,
        material: StudioMaterialSpec
    ): GpuStaticMesh {
        val hx = width * 0.5f
        val hy = height * 0.5f
        val hz = length * 0.5f
        val r = min(bevel, min(hx, min(hy, hz)) * 0.48f)
        val ix = max(0.0001f, hx - r)
        val iy = max(0.0001f, hy - r)
        val iz = max(0.0001f, hz - r)

        // Subdivided cube projected onto rounded-box surface (chamfered super-box)
        val segs = 4
        val posList = ArrayList<Float>()
        val nrmList = ArrayList<Float>()
        val idxList = ArrayList<Int>()

        fun emitFace(
            uAxis: FloatArray,
            vAxis: FloatArray,
            wAxis: FloatArray
        ) {
            val baseVertex = posList.size / 3
            for (iv in 0..segs) {
                val tv = -1f + 2f * iv / segs
                for (iu in 0..segs) {
                    val tu = -1f + 2f * iu / segs
                    val cx = uAxis[0] * tu * hx + vAxis[0] * tv * hx + wAxis[0] * hx
                    val cy = uAxis[1] * tu * hy + vAxis[1] * tv * hy + wAxis[1] * hy
                    val cz = uAxis[2] * tu * hz + vAxis[2] * tv * hz + wAxis[2] * hz

                    val clampedX = cx.coerceIn(-ix, ix)
                    val clampedY = cy.coerceIn(-iy, iy)
                    val clampedZ = cz.coerceIn(-iz, iz)

                    var dx = cx - clampedX
                    var dy = cy - clampedY
                    var dz = cz - clampedZ
                    val dLen = sqrt(dx * dx + dy * dy + dz * dz)
                    val nx: Float
                    val ny: Float
                    val nz: Float
                    val px: Float
                    val py: Float
                    val pz: Float
                    if (dLen > 1e-5f && r > 1e-5f) {
                        nx = dx / dLen
                        ny = dy / dLen
                        nz = dz / dLen
                        px = clampedX + nx * r
                        py = clampedY + ny * r
                        pz = clampedZ + nz * r
                    } else {
                        nx = wAxis[0]
                        ny = wAxis[1]
                        nz = wAxis[2]
                        px = cx
                        py = cy
                        pz = cz
                    }
                    posList.add(px); posList.add(py); posList.add(pz)
                    nrmList.add(nx); nrmList.add(ny); nrmList.add(nz)
                }
            }
            val row = segs + 1
            for (iv in 0 until segs) {
                for (iu in 0 until segs) {
                    val a = baseVertex + iv * row + iu
                    val b = a + row
                    idxList.add(a); idxList.add(a + 1); idxList.add(b)
                    idxList.add(b); idxList.add(a + 1); idxList.add(b + 1)
                }
            }
        }

        // 6 outward faces with counter-clockwise winding
        emitFace(floatArrayOf(1f, 0f, 0f), floatArrayOf(0f, 1f, 0f), floatArrayOf(0f, 0f, 1f))   // +Z
        emitFace(floatArrayOf(-1f, 0f, 0f), floatArrayOf(0f, 1f, 0f), floatArrayOf(0f, 0f, -1f)) // -Z
        emitFace(floatArrayOf(0f, 0f, -1f), floatArrayOf(0f, 1f, 0f), floatArrayOf(1f, 0f, 0f))  // +X
        emitFace(floatArrayOf(0f, 0f, 1f), floatArrayOf(0f, 1f, 0f), floatArrayOf(-1f, 0f, 0f))  // -X
        emitFace(floatArrayOf(1f, 0f, 0f), floatArrayOf(0f, 0f, -1f), floatArrayOf(0f, 1f, 0f))  // +Y
        emitFace(floatArrayOf(1f, 0f, 0f), floatArrayOf(0f, 0f, 1f), floatArrayOf(0f, -1f, 0f))  // -Y

        return createGpuStaticMesh(
            name = name,
            positions = posList.toFloatArray(),
            normals = nrmList.toFloatArray(),
            indices = idxList.toIntArray(),
            material = material
        )
    }

    private fun createGpuStaticMesh(
        name: String,
        positions: FloatArray,
        normals: FloatArray,
        indices: IntArray,
        material: StudioMaterialSpec
    ): GpuStaticMesh {
        val vertCount = positions.size / 3
        val interleaved = FloatArray(vertCount * STATIC_VERTEX_FLOAT_STRIDE)
        for (v in 0 until vertCount) {
            val dst = v * STATIC_VERTEX_FLOAT_STRIDE
            val src = v * 3
            interleaved[dst] = positions[src]
            interleaved[dst + 1] = positions[src + 1]
            interleaved[dst + 2] = positions[src + 2]
            interleaved[dst + 3] = normals.getOrElse(src) { 0f }
            interleaved[dst + 4] = normals.getOrElse(src + 1) { 0f }
            interleaved[dst + 5] = normals.getOrElse(src + 2) { 1f }
        }

        val vboArr = IntArray(1)
        GLES30.glGenBuffers(1, vboArr, 0)
        val vboId = vboArr[0]
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, vboId)
        GLES30.glBufferData(
            GLES30.GL_ARRAY_BUFFER,
            interleaved.size * BYTES_PER_FLOAT,
            createFloatBuffer(interleaved),
            GLES30.GL_STATIC_DRAW
        )
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, 0)

        val iboId = createIndexBuffer(indices)
        return GpuStaticMesh(
            name = name,
            vboId = vboId,
            iboId = iboId,
            indexCount = indices.size,
            defaultMaterial = material
        )
    }

    private fun createIndexBuffer(indices: IntArray): Int {
        val iboArr = IntArray(1)
        GLES30.glGenBuffers(1, iboArr, 0)
        val iboId = iboArr[0]
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, iboId)
        val ib: IntBuffer = ByteBuffer
            .allocateDirect(indices.size * BYTES_PER_INT)
            .order(ByteOrder.nativeOrder())
            .asIntBuffer()
            .apply {
                put(indices)
                position(0)
            }
        GLES30.glBufferData(
            GLES30.GL_ELEMENT_ARRAY_BUFFER,
            indices.size * BYTES_PER_INT,
            ib,
            GLES30.GL_STATIC_DRAW
        )
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, 0)
        return iboId
    }

    private fun createFloatBuffer(data: FloatArray): FloatBuffer {
        return ByteBuffer
            .allocateDirect(data.size * BYTES_PER_FLOAT)
            .order(ByteOrder.nativeOrder())
            .asFloatBuffer()
            .apply {
                put(data)
                position(0)
            }
    }

    // -------------------------------------------------------------------------
    // Math & Quaternion SLERP Helpers
    // -------------------------------------------------------------------------

    private fun barreFretWorldX(fret: Int, rig: GuitarHandRigAsset): Float {
        if (fret < 1 || fret >= rig.fretXs.size) return 1.0f
        return (rig.fretXs[fret - 1] + rig.fretXs[fret]) * 0.5f + 0.10f
    }

    private fun findRigString(rig: GuitarHandRigAsset, stringNum: Int): RigGuitarString? {
        val list = rig.strings
        for (i in list.indices) {
            val def = list[i]
            if (def.string == stringNum) return def
        }
        return null
    }

    private fun stringWorldPoint(
        string: Int,
        worldX: Float,
        rig: GuitarHandRigAsset,
        outPoint: FloatArray
    ): Boolean {
        val def = findRigString(rig, string) ?: return false
        val pNut = def.nutPoint
        val pBridge = def.bridgePoint
        val t = ((worldX - pNut[0]) / max(0.001f, pBridge[0] - pNut[0])).coerceIn(0f, 1f)
        outPoint[0] = worldX
        outPoint[1] = pNut[1] + (pBridge[1] - pNut[1]) * t
        outPoint[2] = pNut[2] + (pBridge[2] - pNut[2]) * t
        return true
    }

    private fun buildAlignedSegmentMatrix(
        startX: Float,
        startY: Float,
        startZ: Float,
        endX: Float,
        endY: Float,
        endZ: Float,
        radiusX: Float,
        radiusZ: Float,
        outMatrix: FloatArray
    ): Boolean {
        val dx = endX - startX
        val dy = endY - startY
        val dz = endZ - startZ
        val distance = sqrt(dx * dx + dy * dy + dz * dz)
        if (distance <= 0.001f) return false

        val midX = (startX + endX) * 0.5f
        val midY = (startY + endY) * 0.5f
        val midZ = (startZ + endZ) * 0.5f

        val dirX = dx / distance
        val dirY = dy / distance
        val dirZ = dz / distance

        // Rotate unit +Y (0, 1, 0) into dir = (dirX, dirY, dirZ)
        val dot = dirY.coerceIn(-1f, 1f)
        val qx: Float
        val qy: Float
        val qz: Float
        val qw: Float
        if (dot > 0.9999f) {
            qx = 0f; qy = 0f; qz = 0f; qw = 1f
        } else if (dot < -0.9999f) {
            qx = 1f; qy = 0f; qz = 0f; qw = 0f
        } else {
            // (0, 1, 0) x (dirX, dirY, dirZ) = (dirZ, 0, -dirX)
            val cx = dirZ
            val cz = -dirX
            val cLen = sqrt(cx * cx + cz * cz).coerceAtLeast(1e-6f)
            val halfAngle = acos(dot) * 0.5f
            val s = sin(halfAngle) / cLen
            qx = cx * s
            qy = 0f
            qz = cz * s
            qw = cos(halfAngle)
        }

        scratchSegmentQuat[0] = qx
        scratchSegmentQuat[1] = qy
        scratchSegmentQuat[2] = qz
        scratchSegmentQuat[3] = qw
        setQuatTranslationColumnMajor(scratchSegmentQuat, midX, midY, midZ, tempRotMatrix, 0)
        Matrix.setIdentityM(tempScaleMatrix, 0)
        tempScaleMatrix[0] = radiusX
        tempScaleMatrix[5] = distance
        tempScaleMatrix[10] = radiusZ
        Matrix.multiplyMM(outMatrix, 0, tempRotMatrix, 0, tempScaleMatrix, 0)
        return true
    }

    private fun setTranslationMatrix(tx: Float, ty: Float, tz: Float, out: FloatArray) {
        Matrix.setIdentityM(out, 0)
        out[12] = tx
        out[13] = ty
        out[14] = tz
    }

    private fun setTranslationScaleMatrix(
        tx: Float,
        ty: Float,
        tz: Float,
        sx: Float,
        sy: Float,
        sz: Float,
        out: FloatArray
    ) {
        Matrix.setIdentityM(out, 0)
        out[0] = sx
        out[5] = sy
        out[10] = sz
        out[12] = tx
        out[13] = ty
        out[14] = tz
    }

    private fun setQuatTranslationColumnMajor(
        q: FloatArray,
        tx: Float,
        ty: Float,
        tz: Float,
        out: FloatArray,
        offset: Int
    ) {
        var x = q[0]
        var y = q[1]
        var z = q[2]
        var w = q[3]
        val norm = sqrt(x * x + y * y + z * z + w * w)
        if (norm > 1e-6f) {
            val inv = 1.0f / norm
            x *= inv; y *= inv; z *= inv; w *= inv
        } else {
            x = 0f; y = 0f; z = 0f; w = 1f
        }

        val xx = x * x
        val yy = y * y
        val zz = z * z
        val xy = x * y
        val xz = x * z
        val yz = y * z
        val wx = w * x
        val wy = w * y
        val wz = w * z

        out[offset + 0] = 1.0f - 2.0f * (yy + zz)
        out[offset + 1] = 2.0f * (xy + wz)
        out[offset + 2] = 2.0f * (xz - wy)
        out[offset + 3] = 0.0f

        out[offset + 4] = 2.0f * (xy - wz)
        out[offset + 5] = 1.0f - 2.0f * (xx + zz)
        out[offset + 6] = 2.0f * (yz + wx)
        out[offset + 7] = 0.0f

        out[offset + 8] = 2.0f * (xz + wy)
        out[offset + 9] = 2.0f * (yz - wx)
        out[offset + 10] = 1.0f - 2.0f * (xx + yy)
        out[offset + 11] = 0.0f

        out[offset + 12] = tx
        out[offset + 13] = ty
        out[offset + 14] = tz
        out[offset + 15] = 1.0f
    }

    private fun copyVec3(src: FloatArray, dst: FloatArray) {
        dst[0] = src.getOrElse(0) { 0f }
        dst[1] = src.getOrElse(1) { 0f }
        dst[2] = src.getOrElse(2) { 0f }
    }

    private fun lerpVec3(a: FloatArray, b: FloatArray, t: Float, out: FloatArray) {
        out[0] = a[0] + (b[0] - a[0]) * t
        out[1] = a[1] + (b[1] - a[1]) * t
        out[2] = a[2] + (b[2] - a[2]) * t
    }

    private fun easeInOutCubic(x: Float): Float {
        return if (x < 0.5f) {
            4f * x * x * x
        } else {
            val u = -2f * x + 2f
            1f - (u * u * u) * 0.5f
        }
    }

    private fun easeOutQuad(x: Float): Float {
        val u = 1f - x
        return 1f - u * u
    }
}
