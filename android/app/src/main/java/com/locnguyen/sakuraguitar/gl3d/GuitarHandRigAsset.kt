package com.locnguyen.sakuraguitar.gl3d

import android.content.Context
import com.locnguyen.sakuraguitar.core.model.Hand3DPose
import java.io.File
import java.io.InputStream
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

private const val RIG_ASSET_FILE_NAME = "guitar-hand-rig.json"
private const val OPEN_IDLE_POSE_KEY = "open_idle"
private const val MAX_CAPO_FRET = 7
private const val MIN_GRIP_FRET = 1
private const val MAX_GRIP_FRET = 9
private const val MIN_FINGER_INDEX = 1
private const val MAX_FINGER_INDEX = 4
private const val FINGER_SLOT_COUNT = 5
private const val MAX_SUPPORTED_RIG_BONES = 22
private const val ARMATURE_MERGE_TOLERANCE_X = 0.6f
private const val QUAT_SLERP_LINEAR_DOT_THRESHOLD = 0.9995f
private const val MIN_QUAT_NORM_EPSILON = 1e-6f

class RigGuitarString(
    val string: Int,
    val isBass: Boolean,
    val radius: Float,
    val headstockPoint: FloatArray,
    val nutPoint: FloatArray,
    val bridgePoint: FloatArray
)

class RigStaticMesh(
    val name: String,
    val material: String,
    val positions: FloatArray,
    val normals: FloatArray,
    val indices: IntArray
)

class RigPickMesh(
    val name: String,
    val material: String,
    val pivot: FloatArray,
    val positions: FloatArray,
    val normals: FloatArray,
    val indices: IntArray
)

class RigBoneDef(
    val index: Int,
    val name: String,
    val fingerGroup: Int,
    val parentIndex: Int,
    val length: Float,
    val restLocalPosition: FloatArray,
    val restLocalOrientation: FloatArray,
    val inverseBindColumnMajor: FloatArray
)

class RigSubmesh(
    val material: String,
    val indices: IntArray
)

class RigSkinnedHandMesh(
    val vertexCount: Int,
    val positions: FloatArray,
    val normals: FloatArray,
    val boneIndices: IntArray,
    val boneWeights: FloatArray,
    val submeshes: List<RigSubmesh>
)

class RigFingerTarget(
    val string: Int,
    val fret: Int,
    val worldPoint: FloatArray
)

class RigPoseSnapshot(
    val armaturePosition: FloatArray,
    val armatureOrientation: FloatArray,
    val pressedBoneOrientations: Array<FloatArray>,
    val hoverBoneOrientations: Array<FloatArray>,
    val fingerTargets: Map<Int, RigFingerTarget>
) {
    fun resolve(bones: List<RigBoneDef>, pressedFingers: Set<Int>): ResolvedRigBonePose {
        val pressed = Array(bones.size) { i ->
            val bone = bones[i]
            val idx = bone.index
            if (idx in pressedBoneOrientations.indices) {
                pressedBoneOrientations[idx]
            } else {
                bone.restLocalOrientation
            }
        }
        val hover = Array(bones.size) { i ->
            val bone = bones[i]
            val idx = bone.index
            if (idx in hoverBoneOrientations.indices) {
                hoverBoneOrientations[idx]
            } else {
                pressed[i]
            }
        }
        val combined = Array(bones.size) { i ->
            val bone = bones[i]
            val shouldUsePressed = bone.fingerGroup == 0 || pressedFingers.contains(bone.fingerGroup)
            if (shouldUsePressed) pressed[i] else hover[i]
        }
        return ResolvedRigBonePose(
            armaturePosition = armaturePosition,
            armatureOrientation = armatureOrientation,
            boneOrientations = combined,
            fingerTargets = fingerTargets,
            pressedBoneOrientations = pressed,
            hoverBoneOrientations = hover
        )
    }
}

class ResolvedRigBonePose(
    val armaturePosition: FloatArray,
    val armatureOrientation: FloatArray,
    val boneOrientations: Array<FloatArray>,
    val fingerTargets: Map<Int, RigFingerTarget>,
    val pressedBoneOrientations: Array<FloatArray> = boneOrientations,
    val hoverBoneOrientations: Array<FloatArray> = boneOrientations
)

class GuitarHandRigAsset(
    val schemaVersion: Int,
    val fretXs: FloatArray,
    val strings: List<RigGuitarString>,
    val stageMeshes: List<RigStaticMesh>,
    val pickMesh: RigPickMesh,
    val bones: List<RigBoneDef>,
    val handMesh: RigSkinnedHandMesh,
    val chordPoses: Map<String, RigPoseSnapshot>,
    val gripPoses: Map<String, RigPoseSnapshot>
) {
    companion object {
        @Volatile
        private var cachedInstance: GuitarHandRigAsset? = null
        private val cacheLock = Any()

        fun loadBundled(context: Context): GuitarHandRigAsset? {
            cachedInstance?.let { return it }
            synchronized(cacheLock) {
                cachedInstance?.let { return it }
                return try {
                    context.assets.open(RIG_ASSET_FILE_NAME).use { stream ->
                        val parsed = loadFromStream(stream)
                        cachedInstance = parsed
                        parsed
                    }
                } catch (_: Exception) {
                    loadFallbackFromDisk()?.also { cachedInstance = it }
                }
            }
        }

        fun loadFallbackFromDisk(): GuitarHandRigAsset? {
            cachedInstance?.let { return it }
            val candidates = listOf(
                File("src/main/assets/$RIG_ASSET_FILE_NAME"),
                File("app/src/main/assets/$RIG_ASSET_FILE_NAME"),
                File("android/app/src/main/assets/$RIG_ASSET_FILE_NAME"),
                File("../Sakura Guitar/Resources/$RIG_ASSET_FILE_NAME"),
                File("Sakura Guitar/Resources/$RIG_ASSET_FILE_NAME")
            )
            val found = candidates.firstOrNull { it.isFile } ?: return null
            return try {
                found.inputStream().use { stream ->
                    loadFromStream(stream)
                }
            } catch (_: Exception) {
                null
            }
        }

        fun loadFromStream(inputStream: InputStream): GuitarHandRigAsset {
            val jsonText = inputStream.bufferedReader(Charsets.UTF_8).use { it.readText() }
            return loadFromJson(jsonText)
        }

        fun loadFromJson(jsonText: String): GuitarHandRigAsset {
            return FastRigJsonParser(jsonText).parseAsset()
        }

        fun worldXOffset(capoFret: Int, rig: GuitarHandRigAsset): Float {
            return com.locnguyen.sakuraguitar.gl3d.worldXOffset(capoFret, rig)
        }
    }
}

fun worldXOffset(capoFret: Int, rig: GuitarHandRigAsset): Float {
    val clamped = capoFret.coerceIn(0, MAX_CAPO_FRET)
    if (clamped <= 0 || clamped + 2 >= rig.fretXs.size) return 0f
    val baseCenter = (rig.fretXs[1] + rig.fretXs[2]) * 0.5f
    val shiftedCenter = (rig.fretXs[clamped + 1] + rig.fretXs[clamped + 2]) * 0.5f
    return shiftedCenter - baseCenter
}

fun Hand3DPose.resolveRigBonePose(
    rig: GuitarHandRigAsset,
    pressedFingers: Set<Int>
): ResolvedRigBonePose {
    val exactChord = chordName?.let { rig.chordPoses[it] }
    val exactGrip = if (exactChord == null) gripLookupKey?.let { rig.gripPoses[it] } else null

    val snapshot: RigPoseSnapshot? = when {
        exactChord != null -> exactChord
        exactGrip != null -> exactGrip
        steps.isNotEmpty() -> {
            val primary = steps.first()
            val primaryFret = primary.fret.coerceIn(MIN_GRIP_FRET, MAX_GRIP_FRET)
            val primaryFinger = primary.finger.coerceIn(MIN_FINGER_INDEX, MAX_FINGER_INDEX)
            val base = rig.gripPoses["${primary.string}:$primaryFret:$primaryFinger"]
                ?: rig.chordPoses[OPEN_IDLE_POSE_KEY]

            if (base != null) {
                val pressed = Array(base.pressedBoneOrientations.size) { i ->
                    base.pressedBoneOrientations[i].copyOf()
                }
                val hover = Array(base.hoverBoneOrientations.size) { i ->
                    base.hoverBoneOrientations[i].copyOf()
                }
                val targets = base.fingerTargets.toMutableMap()
                val baseArmX = base.armaturePosition.firstOrNull() ?: 0f

                for (step in steps) {
                    val fingerGroup = step.finger.coerceIn(MIN_FINGER_INDEX, MAX_FINGER_INDEX)
                    val clampedFret = step.fret.coerceIn(MIN_GRIP_FRET, MAX_GRIP_FRET)
                    val single = rig.gripPoses["${step.string}:$clampedFret:$fingerGroup"] ?: continue
                    single.fingerTargets[fingerGroup]?.let { target ->
                        targets[fingerGroup] = target
                    }
                    val singleArmX = single.armaturePosition.firstOrNull() ?: baseArmX
                    if (abs(singleArmX - baseArmX) <= ARMATURE_MERGE_TOLERANCE_X) {
                        for (bone in rig.bones) {
                            if (bone.fingerGroup == fingerGroup) {
                                val idx = bone.index
                                if (idx in single.pressedBoneOrientations.indices && idx in pressed.indices) {
                                    pressed[idx] = single.pressedBoneOrientations[idx]
                                }
                                if (idx in single.hoverBoneOrientations.indices && idx in hover.indices) {
                                    hover[idx] = single.hoverBoneOrientations[idx]
                                }
                            }
                        }
                    }
                }

                RigPoseSnapshot(
                    armaturePosition = base.armaturePosition,
                    armatureOrientation = base.armatureOrientation,
                    pressedBoneOrientations = pressed,
                    hoverBoneOrientations = hover,
                    fingerTargets = targets
                )
            } else {
                rig.chordPoses[OPEN_IDLE_POSE_KEY]
            }
        }
        else -> rig.chordPoses[OPEN_IDLE_POSE_KEY]
    }

    if (snapshot != null) {
        return snapshot.resolve(rig.bones, pressedFingers)
    }

    val restBones = Array(rig.bones.size) { i -> rig.bones[i].restLocalOrientation }
    return ResolvedRigBonePose(
        armaturePosition = floatArrayOf(0f, 0f, 0f),
        armatureOrientation = floatArrayOf(0f, 0f, 0f, 1f),
        boneOrientations = restBones,
        fingerTargets = emptyMap(),
        pressedBoneOrientations = restBones,
        hoverBoneOrientations = restBones
    )
}

/**
 * Snapshot of an evaluated 3-phase biomechanical chord transition frame at normalized progress `u in 0f..1f`.
 */
class BiomechanicalTransitionFrame(
    val u: Float,
    val armaturePosition: FloatArray,
    val armatureOrientation: FloatArray,
    val boneOrientations: Array<FloatArray>,
    val fingerContactWeights: FloatArray,
    val clearanceLiftZ: Float
)

/**
 * Pure-Kotlin, zero-GL-dependency 3-phase human guitarist chord-transition evaluator.
 *
 * Models:
 * 1. Anchor-Finger Pinning (`Ngón trụ`): fingers pressed on the exact same physical `(string, fret + capo)`
 *    in both `from` and `to` stay planted (`contactWeight = 1f`, `0f` hover lift).
 * 2. Fifth-Order Minimum-Jerk Wrist Glide + Normal Fretboard Clearance Lift (`+Z` bell peaking near `u = 0.42f`
 *    via `sin(PI * u^0.8)^1.3`, attenuated smoothly when anchor fingers are pinned).
 * 3. Staggered 3-Phase Moving-Finger Bone SLERP (`0..0.30` release -> `0.30..0.72` mid-air pre-shape ->
 *    `0.72..1.00` press & settle) with index/bass lead landing `~0.07` phase ahead of pinky.
 * 4. Strict Antipodal Hemisphere Guard (`shortestSlerp`) across every hop so no bone ever flips 360°.
 * 5. Progressive Per-Finger String Contact Weights (`1f -> 0f` in `0..0.24`, `0f` airborne `0.24..0.76`,
 *    `0f -> 1f` in `0.76..1.00`).
 *
 * Pre-allocates all internal quaternion/vector buffers so [configure] and [evaluateInPlace] perform
 * zero heap allocations on the 60 FPS OpenGL render thread while remaining directly testable in JUnit.
 */
class Hand3DBiomechanicalTransition(
    maxBoneCount: Int = MAX_SUPPORTED_RIG_BONES
) {
    val fromArmPos = FloatArray(3)
    val toArmPos = FloatArray(3)
    val fromArmQuat = floatArrayOf(0f, 0f, 0f, 1f)
    val toArmQuat = floatArrayOf(0f, 0f, 0f, 1f)

    val fromPressedQuats = Array(maxBoneCount) { floatArrayOf(0f, 0f, 0f, 1f) }
    val fromHoverQuats = Array(maxBoneCount) { floatArrayOf(0f, 0f, 0f, 1f) }
    val toHoverQuats = Array(maxBoneCount) { floatArrayOf(0f, 0f, 0f, 1f) }
    val toPressedQuats = Array(maxBoneCount) { floatArrayOf(0f, 0f, 0f, 1f) }

    private val boneFingerGroups = IntArray(maxBoneCount)
    private val isBoneThumb = BooleanArray(maxBoneCount)
    private val isFingerAnchoredMask = BooleanArray(FINGER_SLOT_COUNT)
    private val wasFingerContactingMask = BooleanArray(FINGER_SLOT_COUNT)
    private val willFingerContactMask = BooleanArray(FINGER_SLOT_COUNT)
    private val scratchThumbHoverQuat = floatArrayOf(0f, 0f, 0f, 1f)

    var activeBoneCount: Int = 0
        private set
    var durationSec: Float = CHORD_TRANSITION_DURATION_SEC
        private set
    var clearanceLiftPeakZ: Float = 0f
        private set
    var isSamePoseStep: Boolean = false
        private set
    var isIdentityTransition: Boolean = false
        private set
    var hasThumbGlideRelease: Boolean = false
        private set
    var anchoredFingerCount: Int = 0
        private set

    fun isFingerAnchored(finger: Int): Boolean {
        return finger in MIN_FINGER_INDEX..MAX_FINGER_INDEX && isFingerAnchoredMask[finger]
    }

    fun wasFingerContacting(finger: Int): Boolean {
        return finger in MIN_FINGER_INDEX..MAX_FINGER_INDEX && wasFingerContactingMask[finger]
    }

    fun willFingerContact(finger: Int): Boolean {
        return finger in MIN_FINGER_INDEX..MAX_FINGER_INDEX && willFingerContactMask[finger]
    }

    fun anchoredFingers(): Set<Int> {
        if (anchoredFingerCount == 0) return emptySet()
        val result = LinkedHashSet<Int>(anchoredFingerCount)
        for (finger in MIN_FINGER_INDEX..MAX_FINGER_INDEX) {
            if (isFingerAnchoredMask[finger]) {
                result.add(finger)
            }
        }
        return result
    }

    fun configure(
        rig: GuitarHandRigAsset,
        fromPose: Hand3DPose,
        fromPressedFingers: Set<Int>,
        fromCapoFret: Int,
        fromResolved: ResolvedRigBonePose,
        toPose: Hand3DPose,
        toPressedFingers: Set<Int>,
        toCapoFret: Int,
        toResolved: ResolvedRigBonePose,
        overrideStartArmPos: FloatArray? = null,
        overrideStartArmQuat: FloatArray? = null,
        overrideStartBoneQuats: Array<FloatArray>? = null,
        overrideStartContactWeights: FloatArray? = null
    ) {
        val clampedFromCapo = fromCapoFret.coerceIn(0, MAX_CAPO_FRET)
        val clampedToCapo = toCapoFret.coerceIn(0, MAX_CAPO_FRET)
        val fromCapoOffsetX = worldXOffset(clampedFromCapo, rig)
        val toCapoOffsetX = worldXOffset(clampedToCapo, rig)

        if (overrideStartArmPos != null && overrideStartArmPos.size >= 3) {
            fromArmPos[0] = overrideStartArmPos[0]
            fromArmPos[1] = overrideStartArmPos[1]
            fromArmPos[2] = overrideStartArmPos[2]
        } else {
            fromArmPos[0] = fromResolved.armaturePosition.getOrElse(0) { 0f } + fromCapoOffsetX
            fromArmPos[1] = fromResolved.armaturePosition.getOrElse(1) { 0f }
            fromArmPos[2] = fromResolved.armaturePosition.getOrElse(2) { 0f }
        }

        toArmPos[0] = toResolved.armaturePosition.getOrElse(0) { 0f } + toCapoOffsetX
        toArmPos[1] = toResolved.armaturePosition.getOrElse(1) { 0f }
        toArmPos[2] = toResolved.armaturePosition.getOrElse(2) { 0f }

        if (overrideStartArmQuat != null && overrideStartArmQuat.size >= 4) {
            normalizeQuat(overrideStartArmQuat, fromArmQuat)
        } else {
            normalizeQuat(fromResolved.armatureOrientation, fromArmQuat)
        }
        alignQuatHemisphere(fromArmQuat, toResolved.armatureOrientation, toArmQuat)

        val sameUnderlying = isSameUnderlyingPose(fromPose, clampedFromCapo, toPose, clampedToCapo)
        isSamePoseStep = sameUnderlying && fromPressedFingers != toPressedFingers
        isIdentityTransition = sameUnderlying && fromPressedFingers == toPressedFingers
        durationSec = if (isSamePoseStep) {
            STEP_TRANSITION_DURATION_SEC
        } else {
            CHORD_TRANSITION_DURATION_SEC
        }

        var anchors = 0
        var movingActiveCount = 0
        for (finger in MIN_FINGER_INDEX..MAX_FINGER_INDEX) {
            val anchored = isFingerAnchoredBetween(
                finger = finger,
                fromPose = fromPose,
                fromPressedFingers = fromPressedFingers,
                fromCapoFret = clampedFromCapo,
                toPose = toPose,
                toPressedFingers = toPressedFingers,
                toCapoFret = clampedToCapo
            )
            isFingerAnchoredMask[finger] = anchored
            if (anchored) {
                anchors += 1
            }

            val fromHasActiveStep = hasActiveStepForFinger(fromPose, finger)
            val toHasActiveStep = hasActiveStepForFinger(toPose, finger)
            val wasContacting = if (overrideStartContactWeights != null && finger < overrideStartContactWeights.size) {
                overrideStartContactWeights[finger] >= 0.5f
            } else {
                fromHasActiveStep && fromPressedFingers.contains(finger)
            }
            val willContact = toHasActiveStep && toPressedFingers.contains(finger)
            wasFingerContactingMask[finger] = wasContacting
            willFingerContactMask[finger] = willContact

            if (!anchored && (fromHasActiveStep || toHasActiveStep)) {
                movingActiveCount += 1
            }
        }
        anchoredFingerCount = anchors

        val dx = toArmPos[0] - fromArmPos[0]
        val dy = toArmPos[1] - fromArmPos[1]
        val lateralDist = hypot(dx, dy)
        hasThumbGlideRelease = !sameUnderlying && abs(dx) >= THUMB_GLIDE_THRESHOLD_X

        clearanceLiftPeakZ = if (isSamePoseStep || isIdentityTransition || (movingActiveCount == 0 && lateralDist <= MIN_LATERAL_SHIFT_FOR_LIFT)) {
            0f
        } else {
            val normalizedTravel = (lateralDist / LATERAL_DIST_AT_MAX_LIFT).coerceIn(0f, 1f)
            val rawPeak = BASE_CLEARANCE_LIFT_Z + (MAX_CLEARANCE_LIFT_Z - BASE_CLEARANCE_LIFT_Z) * normalizedTravel
            val anchorAttenuation = when {
                anchors >= 2 -> MULTI_ANCHOR_LIFT_SCALE
                anchors == 1 -> SINGLE_ANCHOR_LIFT_SCALE
                else -> 1.0f
            }
            rawPeak * anchorAttenuation
        }

        val count = min(fromPressedQuats.size, rig.bones.size)
        activeBoneCount = count
        for (i in 0 until count) {
            val bone = rig.bones[i]
            val fg = bone.fingerGroup
            boneFingerGroups[i] = fg
            isBoneThumb[i] = fg == 0 && bone.name.startsWith("thumb_")

            val startSrc = if (overrideStartBoneQuats != null && i < overrideStartBoneQuats.size) {
                overrideStartBoneQuats[i]
            } else if (i < fromResolved.boneOrientations.size) {
                fromResolved.boneOrientations[i]
            } else {
                bone.restLocalOrientation
            }
            val fromHoverSrc = if (i < fromResolved.hoverBoneOrientations.size) {
                fromResolved.hoverBoneOrientations[i]
            } else {
                startSrc
            }
            val toHoverSrc = if (i < toResolved.hoverBoneOrientations.size) {
                toResolved.hoverBoneOrientations[i]
            } else {
                bone.restLocalOrientation
            }
            val endSrc = if (i < toResolved.boneOrientations.size) {
                toResolved.boneOrientations[i]
            } else {
                bone.restLocalOrientation
            }

            normalizeQuat(startSrc, fromPressedQuats[i])
            alignQuatHemisphere(fromPressedQuats[i], fromHoverSrc, fromHoverQuats[i])
            alignQuatHemisphere(fromHoverQuats[i], toHoverSrc, toHoverQuats[i])

            val usesDirectPath = fg == 0 ||
                (fg in MIN_FINGER_INDEX..MAX_FINGER_INDEX && isFingerAnchoredMask[fg]) ||
                isSamePoseStep ||
                isIdentityTransition
            if (usesDirectPath) {
                alignQuatHemisphere(fromPressedQuats[i], endSrc, toPressedQuats[i])
            } else {
                alignQuatHemisphere(toHoverQuats[i], endSrc, toPressedQuats[i])
            }
        }
    }

    /**
     * Evaluates the biomechanical transition at normalized progress `u in 0f..1f` directly into
     * caller-owned arrays with zero heap allocations. Returns the current normal clearance lift (`+Z`).
     */
    fun evaluateInPlace(
        u: Float,
        outArmPos: FloatArray,
        outArmQuat: FloatArray,
        outBoneQuats: Array<FloatArray>,
        outContactWeights: FloatArray
    ): Float {
        val clampedU = u.coerceIn(0f, 1f)
        if (outContactWeights.isNotEmpty()) {
            outContactWeights[0] = 0f
        }

        if (clampedU <= 0f) {
            outArmPos[0] = fromArmPos[0]
            outArmPos[1] = fromArmPos[1]
            outArmPos[2] = fromArmPos[2]
            copyQuatValues(fromArmQuat, outArmQuat)
            val boneLimit = min(activeBoneCount, outBoneQuats.size)
            for (i in 0 until boneLimit) {
                copyQuatValues(fromPressedQuats[i], outBoneQuats[i])
            }
            for (finger in MIN_FINGER_INDEX..MAX_FINGER_INDEX) {
                if (finger < outContactWeights.size) {
                    outContactWeights[finger] = if (isFingerAnchoredMask[finger] || wasFingerContactingMask[finger]) {
                        1f
                    } else {
                        0f
                    }
                }
            }
            return 0f
        }

        if (clampedU >= 1f) {
            outArmPos[0] = toArmPos[0]
            outArmPos[1] = toArmPos[1]
            outArmPos[2] = toArmPos[2]
            copyQuatValues(toArmQuat, outArmQuat)
            val boneLimit = min(activeBoneCount, outBoneQuats.size)
            for (i in 0 until boneLimit) {
                copyQuatValues(toPressedQuats[i], outBoneQuats[i])
            }
            for (finger in MIN_FINGER_INDEX..MAX_FINGER_INDEX) {
                if (finger < outContactWeights.size) {
                    outContactWeights[finger] = if (isFingerAnchoredMask[finger] || willFingerContactMask[finger]) {
                        1f
                    } else {
                        0f
                    }
                }
            }
            return 0f
        }

        val wRoot = minJerk(clampedU)
        val liftBell = clearanceBell(clampedU)
        val liftZ = clearanceLiftPeakZ * liftBell

        outArmPos[0] = fromArmPos[0] + (toArmPos[0] - fromArmPos[0]) * wRoot
        outArmPos[1] = fromArmPos[1] + (toArmPos[1] - fromArmPos[1]) * wRoot
        outArmPos[2] = fromArmPos[2] + (toArmPos[2] - fromArmPos[2]) * wRoot + liftZ
        shortestSlerp(fromArmQuat, toArmQuat, wRoot, outArmQuat)

        for (finger in MIN_FINGER_INDEX..MAX_FINGER_INDEX) {
            if (finger < outContactWeights.size) {
                outContactWeights[finger] = evaluateFingerContactWeight(finger, clampedU)
            }
        }

        val boneLimit = min(activeBoneCount, outBoneQuats.size)
        for (i in 0 until boneLimit) {
            val fg = boneFingerGroups[i]
            if (fg == 0) {
                shortestSlerp(fromPressedQuats[i], toPressedQuats[i], wRoot, outBoneQuats[i])
                if (hasThumbGlideRelease && isBoneThumb[i]) {
                    shortestSlerp(fromHoverQuats[i], toHoverQuats[i], wRoot, scratchThumbHoverQuat)
                    shortestSlerp(
                        outBoneQuats[i],
                        scratchThumbHoverQuat,
                        THUMB_GLIDE_HOVER_BLEND * liftBell,
                        outBoneQuats[i]
                    )
                }
            } else if (fg in MIN_FINGER_INDEX..MAX_FINGER_INDEX && isFingerAnchoredMask[fg]) {
                shortestSlerp(fromPressedQuats[i], toPressedQuats[i], wRoot, outBoneQuats[i])
            } else if (isIdentityTransition) {
                shortestSlerp(fromPressedQuats[i], toPressedQuats[i], wRoot, outBoneQuats[i])
            } else if (isSamePoseStep) {
                val fu = staggeredFingerProgress(clampedU, fg)
                shortestSlerp(fromPressedQuats[i], toPressedQuats[i], minJerk(fu), outBoneQuats[i])
            } else {
                val fu = staggeredFingerProgress(clampedU, fg)
                when {
                    fu < PHASE_RELEASE_END -> {
                        val s = (fu / PHASE_RELEASE_END).coerceIn(0f, 1f)
                        shortestSlerp(fromPressedQuats[i], fromHoverQuats[i], easePhaseRelease(s), outBoneQuats[i])
                    }
                    fu < PHASE_PRESHAPE_END -> {
                        val s = ((fu - PHASE_RELEASE_END) / (PHASE_PRESHAPE_END - PHASE_RELEASE_END)).coerceIn(0f, 1f)
                        shortestSlerp(fromHoverQuats[i], toHoverQuats[i], easePhasePreshape(s), outBoneQuats[i])
                    }
                    else -> {
                        val s = ((fu - PHASE_PRESHAPE_END) / (1f - PHASE_PRESHAPE_END)).coerceIn(0f, 1f)
                        shortestSlerp(toHoverQuats[i], toPressedQuats[i], easePhaseLand(s), outBoneQuats[i])
                    }
                }
            }
        }

        return liftZ
    }

    /**
     * Convenience allocator wrapper for unit tests and offline biomechanical validation.
     */
    fun evaluate(u: Float): BiomechanicalTransitionFrame {
        val armPos = FloatArray(3)
        val armQuat = FloatArray(4)
        val boneQuats = Array(activeBoneCount) { FloatArray(4) }
        val contacts = FloatArray(FINGER_SLOT_COUNT)
        val liftZ = evaluateInPlace(u, armPos, armQuat, boneQuats, contacts)
        return BiomechanicalTransitionFrame(
            u = u.coerceIn(0f, 1f),
            armaturePosition = armPos,
            armatureOrientation = armQuat,
            boneOrientations = boneQuats,
            fingerContactWeights = contacts,
            clearanceLiftZ = liftZ
        )
    }

    private fun evaluateFingerContactWeight(finger: Int, u: Float): Float {
        if (finger !in MIN_FINGER_INDEX..MAX_FINGER_INDEX) return 0f
        if (isFingerAnchoredMask[finger]) return 1f

        val wasContacting = wasFingerContactingMask[finger]
        val willContact = willFingerContactMask[finger]
        if (!wasContacting && !willContact) return 0f

        val fu = staggeredFingerProgress(u, finger)
        if (isSamePoseStep) {
            return when {
                !wasContacting && willContact -> smoothstep(((fu - 0.32f) / 0.68f).coerceIn(0f, 1f))
                wasContacting && !willContact -> 1f - smoothstep((fu / 0.68f).coerceIn(0f, 1f))
                willContact -> 1f
                else -> 0f
            }
        }

        return when {
            fu < CONTACT_RELEASE_END -> {
                if (wasContacting) {
                    1f - smoothstep((fu / CONTACT_RELEASE_END).coerceIn(0f, 1f))
                } else {
                    0f
                }
            }
            fu <= CONTACT_LAND_START -> 0f
            else -> {
                if (willContact) {
                    smoothstep(((fu - CONTACT_LAND_START) / (1f - CONTACT_LAND_START)).coerceIn(0f, 1f))
                } else {
                    0f
                }
            }
        }
    }

    companion object {
        const val CHORD_TRANSITION_DURATION_SEC = 0.42f
        const val STEP_TRANSITION_DURATION_SEC = 0.26f
        const val PHASE_RELEASE_END = 0.30f
        const val PHASE_PRESHAPE_END = 0.72f
        const val CONTACT_RELEASE_END = 0.24f
        const val CONTACT_LAND_START = 0.76f
        const val FINGER_RELEASE_STAGGER = 0.02f
        const val FINGER_LANDING_STAGGER = 0.07f
        const val BASE_CLEARANCE_LIFT_Z = 0.115f
        const val MAX_CLEARANCE_LIFT_Z = 0.150f

        private const val LATERAL_DIST_AT_MAX_LIFT = 2.20f
        private const val MIN_LATERAL_SHIFT_FOR_LIFT = 0.04f
        private const val CLEARANCE_PEAK_SKEW_EXPONENT = 0.80f // Maps u = 0.42f to 0.50f peak
        private const val CLEARANCE_BELL_POWER = 1.30f
        private const val SINGLE_ANCHOR_LIFT_SCALE = 0.28f
        private const val MULTI_ANCHOR_LIFT_SCALE = 0.14f
        private const val THUMB_GLIDE_THRESHOLD_X = 1.60f
        private const val THUMB_GLIDE_HOVER_BLEND = 0.04f

        val ALL_FINGERS_PRESSED: Set<Int> = setOf(1, 2, 3, 4)

        fun create(
            rig: GuitarHandRigAsset,
            fromPose: Hand3DPose,
            toPose: Hand3DPose,
            fromPressedFingers: Set<Int> = ALL_FINGERS_PRESSED,
            toPressedFingers: Set<Int> = ALL_FINGERS_PRESSED,
            fromCapoFret: Int = 0,
            toCapoFret: Int = 0
        ): Hand3DBiomechanicalTransition {
            val fromResolved = fromPose.resolveRigBonePose(rig, fromPressedFingers)
            val toResolved = toPose.resolveRigBonePose(rig, toPressedFingers)
            val transition = Hand3DBiomechanicalTransition(max(MAX_SUPPORTED_RIG_BONES, rig.bones.size))
            transition.configure(
                rig = rig,
                fromPose = fromPose,
                fromPressedFingers = fromPressedFingers,
                fromCapoFret = fromCapoFret,
                fromResolved = fromResolved,
                toPose = toPose,
                toPressedFingers = toPressedFingers,
                toCapoFret = toCapoFret,
                toResolved = toResolved
            )
            return transition
        }

        fun identifyAnchoredFingers(
            fromPose: Hand3DPose,
            toPose: Hand3DPose,
            fromPressedFingers: Set<Int> = ALL_FINGERS_PRESSED,
            toPressedFingers: Set<Int> = ALL_FINGERS_PRESSED,
            fromCapoFret: Int = 0,
            toCapoFret: Int = 0
        ): Set<Int> {
            val clampedFromCapo = fromCapoFret.coerceIn(0, MAX_CAPO_FRET)
            val clampedToCapo = toCapoFret.coerceIn(0, MAX_CAPO_FRET)
            var result: LinkedHashSet<Int>? = null
            for (finger in MIN_FINGER_INDEX..MAX_FINGER_INDEX) {
                if (isFingerAnchoredBetween(
                        finger = finger,
                        fromPose = fromPose,
                        fromPressedFingers = fromPressedFingers,
                        fromCapoFret = clampedFromCapo,
                        toPose = toPose,
                        toPressedFingers = toPressedFingers,
                        toCapoFret = clampedToCapo
                    )
                ) {
                    val set = result ?: LinkedHashSet<Int>(4).also { result = it }
                    set.add(finger)
                }
            }
            return result ?: emptySet()
        }

        /** Fifth-order minimum-jerk human trajectory profile: `10 t^3 - 15 t^4 + 6 t^5`. */
        fun minJerk(t: Float): Float {
            val c = t.coerceIn(0f, 1f)
            return c * c * c * (10f + c * (-15f + 6f * c))
        }

        fun smoothstep(t: Float): Float {
            val c = t.coerceIn(0f, 1f)
            return c * c * (3f - 2f * c)
        }

        /**
         * Normal fretboard clearance arc peaking at `u ~ 0.42f` via `sin(PI * u^0.80)^1.30`.
         */
        fun clearanceBell(u: Float): Float {
            val c = u.coerceIn(0f, 1f)
            if (c <= 0f || c >= 1f) return 0f
            val warped = c.pow(CLEARANCE_PEAK_SKEW_EXPONENT)
            val s = sin((PI * warped).toFloat()).coerceAtLeast(0f)
            return s.pow(CLEARANCE_BELL_POWER)
        }

        /**
         * Anatomical finger stagger (`1 -> 2 -> 3 -> 4`) so bass/index lead fingers land
         * `0.07` normalized phase earlier than ring/pinky while converging to exact `0` and `1` at endpoints.
         */
        fun staggeredFingerProgress(u: Float, fingerGroup: Int): Float {
            if (u <= 0f) return 0f
            if (u >= 1f) return 1f
            val clampedFinger = fingerGroup.coerceIn(MIN_FINGER_INDEX, MAX_FINGER_INDEX)
            val rank = (clampedFinger - MIN_FINGER_INDEX) / 3.0f
            val startU = rank * FINGER_RELEASE_STAGGER
            val endU = (1.0f - FINGER_LANDING_STAGGER) + rank * FINGER_LANDING_STAGGER
            return ((u - startU) / (endU - startU)).coerceIn(0f, 1f)
        }

        /**
         * Hemisphere-guarded shortest-arc quaternion SLERP (`if dot < 0 -> negate target`)
         * guaranteeing unit-length output and zero 360° antipodal flips.
         */
        fun shortestSlerp(a: FloatArray, b: FloatArray, t: Float, out: FloatArray) {
            var ax = a.getOrElse(0) { 0f }
            var ay = a.getOrElse(1) { 0f }
            var az = a.getOrElse(2) { 0f }
            var aw = a.getOrElse(3) { 1f }
            val aLen = sqrt(ax * ax + ay * ay + az * az + aw * aw)
            if (aLen > MIN_QUAT_NORM_EPSILON) {
                val invA = 1f / aLen
                ax *= invA; ay *= invA; az *= invA; aw *= invA
            } else {
                ax = 0f; ay = 0f; az = 0f; aw = 1f
            }

            var bx = b.getOrElse(0) { 0f }
            var by = b.getOrElse(1) { 0f }
            var bz = b.getOrElse(2) { 0f }
            var bw = b.getOrElse(3) { 1f }
            val bLen = sqrt(bx * bx + by * by + bz * bz + bw * bw)
            if (bLen > MIN_QUAT_NORM_EPSILON) {
                val invB = 1f / bLen
                bx *= invB; by *= invB; bz *= invB; bw *= invB
            } else {
                bx = 0f; by = 0f; bz = 0f; bw = 1f
            }

            var cosHalfTheta = ax * bx + ay * by + az * bz + aw * bw
            if (cosHalfTheta < 0f) {
                bx = -bx; by = -by; bz = -bz; bw = -bw
                cosHalfTheta = -cosHalfTheta
            }

            val clampedT = t.coerceIn(0f, 1f)
            if (cosHalfTheta >= QUAT_SLERP_LINEAR_DOT_THRESHOLD) {
                val rx = ax + (bx - ax) * clampedT
                val ry = ay + (by - ay) * clampedT
                val rz = az + (bz - az) * clampedT
                val rw = aw + (bw - aw) * clampedT
                val rLen = sqrt(rx * rx + ry * ry + rz * rz + rw * rw).coerceAtLeast(MIN_QUAT_NORM_EPSILON)
                out[0] = rx / rLen
                out[1] = ry / rLen
                out[2] = rz / rLen
                out[3] = rw / rLen
                return
            }

            val halfTheta = acos(cosHalfTheta.coerceIn(-1f, 1f))
            val sinHalfTheta = sqrt(1f - cosHalfTheta * cosHalfTheta).coerceAtLeast(MIN_QUAT_NORM_EPSILON)
            val ratioA = sin((1f - clampedT) * halfTheta) / sinHalfTheta
            val ratioB = sin(clampedT * halfTheta) / sinHalfTheta
            val rx = ax * ratioA + bx * ratioB
            val ry = ay * ratioA + by * ratioB
            val rz = az * ratioA + bz * ratioB
            val rw = aw * ratioA + bw * ratioB
            val rLen = sqrt(rx * rx + ry * ry + rz * rz + rw * rw).coerceAtLeast(MIN_QUAT_NORM_EPSILON)
            out[0] = rx / rLen
            out[1] = ry / rLen
            out[2] = rz / rLen
            out[3] = rw / rLen
        }

        fun normalizeQuat(src: FloatArray, out: FloatArray) {
            val x = src.getOrElse(0) { 0f }
            val y = src.getOrElse(1) { 0f }
            val z = src.getOrElse(2) { 0f }
            val w = src.getOrElse(3) { 1f }
            val len = sqrt(x * x + y * y + z * z + w * w)
            if (len > MIN_QUAT_NORM_EPSILON) {
                val inv = 1f / len
                out[0] = x * inv
                out[1] = y * inv
                out[2] = z * inv
                out[3] = w * inv
            } else {
                out[0] = 0f; out[1] = 0f; out[2] = 0f; out[3] = 1f
            }
        }

        fun alignQuatHemisphere(reference: FloatArray, target: FloatArray, out: FloatArray) {
            normalizeQuat(target, out)
            val dot = reference[0] * out[0] + reference[1] * out[1] + reference[2] * out[2] + reference[3] * out[3]
            if (dot < 0f) {
                out[0] = -out[0]
                out[1] = -out[1]
                out[2] = -out[2]
                out[3] = -out[3]
            }
        }

        /** Geodesic SO(3) rotation angle in degrees (`0°..180°`) between two quaternions. */
        fun quatAngleDegrees(a: FloatArray, b: FloatArray): Float {
            val ax = a.getOrElse(0) { 0f }; val ay = a.getOrElse(1) { 0f }
            val az = a.getOrElse(2) { 0f }; val aw = a.getOrElse(3) { 1f }
            val bx = b.getOrElse(0) { 0f }; val by = b.getOrElse(1) { 0f }
            val bz = b.getOrElse(2) { 0f }; val bw = b.getOrElse(3) { 1f }
            val aLen = sqrt(ax * ax + ay * ay + az * az + aw * aw).coerceAtLeast(MIN_QUAT_NORM_EPSILON)
            val bLen = sqrt(bx * bx + by * by + bz * bz + bw * bw).coerceAtLeast(MIN_QUAT_NORM_EPSILON)
            val absDot = abs((ax * bx + ay * by + az * bz + aw * bw) / (aLen * bLen)).coerceIn(0f, 1f)
            return Math.toDegrees(2.0 * acos(absDot.toDouble())).toFloat()
        }

        private fun easePhaseRelease(s: Float): Float = s * s * (2f - s)

        private fun easePhasePreshape(s: Float): Float = 0.25f * s + 0.75f * (s * s * (3f - 2f * s))

        private fun easePhaseLand(s: Float): Float {
            val inv = 1f - s
            return 1f - inv * inv * (2f - inv)
        }

        private fun copyQuatValues(src: FloatArray, dst: FloatArray) {
            dst[0] = src[0]
            dst[1] = src[1]
            dst[2] = src[2]
            dst[3] = src[3]
        }

        private fun isSameUnderlyingPose(
            fromPose: Hand3DPose,
            fromCapoFret: Int,
            toPose: Hand3DPose,
            toCapoFret: Int
        ): Boolean {
            if (fromCapoFret != toCapoFret) return false
            if (fromPose === toPose) return true
            if (fromPose.chordName != null || toPose.chordName != null) {
                return fromPose.chordName == toPose.chordName
            }
            if (fromPose.gripLookupKey != null || toPose.gripLookupKey != null) {
                return fromPose.gripLookupKey == toPose.gripLookupKey
            }
            return fromPose.steps == toPose.steps
        }

        private fun hasActiveStepForFinger(pose: Hand3DPose, finger: Int): Boolean {
            val steps = pose.steps
            for (i in steps.indices) {
                val step = steps[i]
                if (step.finger == finger && step.fret > 0) return true
            }
            return false
        }

        private fun isFingerAnchoredBetween(
            finger: Int,
            fromPose: Hand3DPose,
            fromPressedFingers: Set<Int>,
            fromCapoFret: Int,
            toPose: Hand3DPose,
            toPressedFingers: Set<Int>,
            toCapoFret: Int
        ): Boolean {
            if (finger !in MIN_FINGER_INDEX..MAX_FINGER_INDEX) return false
            if (!fromPressedFingers.contains(finger) || !toPressedFingers.contains(finger)) return false

            var fromMatchCount = 0
            var fromString = -1
            var fromPhysicalFret = -1
            var fromIsBarre = false
            var fromBarreFirst = -1
            var fromBarreLast = -1

            val fromSteps = fromPose.steps
            for (i in fromSteps.indices) {
                val step = fromSteps[i]
                if (step.finger == finger && step.fret > 0) {
                    fromMatchCount += 1
                    if (fromMatchCount == 1) {
                        fromString = step.string
                        fromPhysicalFret = step.fret + fromCapoFret
                        fromIsBarre = step.isBarre
                        fromBarreFirst = step.barreRange?.first ?: -1
                        fromBarreLast = step.barreRange?.last ?: -1
                    }
                }
            }
            if (fromMatchCount != 1) return false

            var toMatchCount = 0
            var toString = -1
            var toPhysicalFret = -1
            var toIsBarre = false
            var toBarreFirst = -1
            var toBarreLast = -1

            val toSteps = toPose.steps
            for (i in toSteps.indices) {
                val step = toSteps[i]
                if (step.finger == finger && step.fret > 0) {
                    toMatchCount += 1
                    if (toMatchCount == 1) {
                        toString = step.string
                        toPhysicalFret = step.fret + toCapoFret
                        toIsBarre = step.isBarre
                        toBarreFirst = step.barreRange?.first ?: -1
                        toBarreLast = step.barreRange?.last ?: -1
                    }
                }
            }
            if (toMatchCount != 1) return false

            if (fromPhysicalFret != toPhysicalFret || fromIsBarre != toIsBarre) return false
            return if (fromIsBarre) {
                fromBarreFirst == toBarreFirst && fromBarreLast == toBarreLast
            } else {
                fromString == toString
            }
        }
    }
}

/**
 * Zero-dependency, primitive-array streaming JSON parser tailored for `guitar-hand-rig.json`
 * (7,720 skinned vertices, 22 bones, 14 stage meshes, 19 chord poses, and 249 grip poses).
 * Works identically on Android runtime and pure JVM JUnit tests without boxing 100k+ numbers.
 */
private class FastRigJsonParser(private val src: String) {
    private var cursor = 0
    private val length = src.length

    fun parseAsset(): GuitarHandRigAsset {
        var schemaVersion = 1
        var fretXs = FloatArray(0)
        var strings: List<RigGuitarString> = emptyList()
        var stageMeshes: List<RigStaticMesh> = emptyList()
        var pickMesh = RigPickMesh(
            name = "RightHand_Pick",
            material = "Mat_CoralPick",
            pivot = floatArrayOf(0f, 0f, 0f),
            positions = FloatArray(0),
            normals = FloatArray(0),
            indices = IntArray(0)
        )
        var bones: List<RigBoneDef> = emptyList()
        var handMesh = RigSkinnedHandMesh(
            vertexCount = 0,
            positions = FloatArray(0),
            normals = FloatArray(0),
            boneIndices = IntArray(0),
            boneWeights = FloatArray(0),
            submeshes = emptyList()
        )
        var chordPoses: Map<String, RigPoseSnapshot> = emptyMap()
        var gripPoses: Map<String, RigPoseSnapshot> = emptyMap()

        readObject { key ->
            when (key) {
                "schemaVersion" -> schemaVersion = readInt()
                "fretXs" -> fretXs = readFloatArray(16)
                "strings" -> strings = readList { parseGuitarString() }
                "stageMeshes" -> stageMeshes = readList { parseStaticMesh() }
                "pickMesh" -> pickMesh = parsePickMesh()
                "bones" -> bones = readList { parseBoneDef() }
                "handMesh" -> handMesh = parseSkinnedHandMesh()
                "chordPoses" -> chordPoses = parsePoseMap()
                "gripPoses" -> gripPoses = parsePoseMap()
                else -> skipValue()
            }
        }

        return GuitarHandRigAsset(
            schemaVersion = schemaVersion,
            fretXs = fretXs,
            strings = strings,
            stageMeshes = stageMeshes,
            pickMesh = pickMesh,
            bones = bones.sortedBy { it.index },
            handMesh = handMesh,
            chordPoses = chordPoses,
            gripPoses = gripPoses
        )
    }

    private fun parseGuitarString(): RigGuitarString {
        var stringNum = 1
        var isBass = false
        var radius = 0.01f
        var headstockPoint = floatArrayOf(0f, 0f, 0f)
        var nutPoint = floatArrayOf(0f, 0f, 0f)
        var bridgePoint = floatArrayOf(0f, 0f, 0f)
        readObject { key ->
            when (key) {
                "string" -> stringNum = readInt()
                "isBass" -> isBass = readBoolean()
                "radius" -> radius = readFloat()
                "headstockPoint" -> headstockPoint = readFloatArray(3)
                "nutPoint" -> nutPoint = readFloatArray(3)
                "bridgePoint" -> bridgePoint = readFloatArray(3)
                else -> skipValue()
            }
        }
        return RigGuitarString(
            string = stringNum,
            isBass = isBass,
            radius = radius,
            headstockPoint = headstockPoint,
            nutPoint = nutPoint,
            bridgePoint = bridgePoint
        )
    }

    private fun parseStaticMesh(): RigStaticMesh {
        var name = ""
        var material = ""
        var positions = FloatArray(0)
        var normals = FloatArray(0)
        var indices = IntArray(0)
        readObject { key ->
            when (key) {
                "name" -> name = readString()
                "material" -> material = readString()
                "positions" -> positions = readFloatArray(512)
                "normals" -> normals = readFloatArray(512)
                "indices" -> indices = readIntArray(512)
                else -> skipValue()
            }
        }
        return RigStaticMesh(
            name = name,
            material = material,
            positions = positions,
            normals = normals,
            indices = indices
        )
    }

    private fun parsePickMesh(): RigPickMesh {
        var name = ""
        var material = ""
        var pivot = floatArrayOf(0f, 0f, 0f)
        var positions = FloatArray(0)
        var normals = FloatArray(0)
        var indices = IntArray(0)
        readObject { key ->
            when (key) {
                "name" -> name = readString()
                "material" -> material = readString()
                "pivot" -> pivot = readFloatArray(3)
                "positions" -> positions = readFloatArray(512)
                "normals" -> normals = readFloatArray(512)
                "indices" -> indices = readIntArray(512)
                else -> skipValue()
            }
        }
        return RigPickMesh(
            name = name,
            material = material,
            pivot = pivot,
            positions = positions,
            normals = normals,
            indices = indices
        )
    }

    private fun parseBoneDef(): RigBoneDef {
        var index = 0
        var name = ""
        var fingerGroup = 0
        var parentIndex = -1
        var boneLength = 0f
        var restLocalPosition = floatArrayOf(0f, 0f, 0f)
        var restLocalOrientation = floatArrayOf(0f, 0f, 0f, 1f)
        var inverseBindColumnMajor = FloatArray(16)
        readObject { key ->
            when (key) {
                "index" -> index = readInt()
                "name" -> name = readString()
                "fingerGroup" -> fingerGroup = readInt()
                "parentIndex" -> parentIndex = readInt()
                "length" -> boneLength = readFloat()
                "restLocalPosition" -> restLocalPosition = readFloatArray(3)
                "restLocalOrientation" -> restLocalOrientation = readFloatArray(4)
                "inverseBindColumnMajor" -> inverseBindColumnMajor = readFloatArray(16)
                else -> skipValue()
            }
        }
        return RigBoneDef(
            index = index,
            name = name,
            fingerGroup = fingerGroup,
            parentIndex = parentIndex,
            length = boneLength,
            restLocalPosition = restLocalPosition,
            restLocalOrientation = restLocalOrientation,
            inverseBindColumnMajor = inverseBindColumnMajor
        )
    }

    private fun parseSkinnedHandMesh(): RigSkinnedHandMesh {
        var vertexCount = 0
        var positions = FloatArray(0)
        var normals = FloatArray(0)
        var boneIndices = IntArray(0)
        var boneWeights = FloatArray(0)
        var submeshes: List<RigSubmesh> = emptyList()
        readObject { key ->
            when (key) {
                "vertexCount" -> vertexCount = readInt()
                "positions" -> positions = readFloatArray(36_000)
                "normals" -> normals = readFloatArray(36_000)
                "boneIndices" -> boneIndices = readIntArray(48_000)
                "boneWeights" -> boneWeights = readFloatArray(48_000)
                "submeshes" -> submeshes = readList { parseSubmesh() }
                else -> skipValue()
            }
        }
        return RigSkinnedHandMesh(
            vertexCount = vertexCount,
            positions = positions,
            normals = normals,
            boneIndices = boneIndices,
            boneWeights = boneWeights,
            submeshes = submeshes
        )
    }

    private fun parseSubmesh(): RigSubmesh {
        var material = ""
        var indices = IntArray(0)
        readObject { key ->
            when (key) {
                "material" -> material = readString()
                "indices" -> indices = readIntArray(1024)
                else -> skipValue()
            }
        }
        return RigSubmesh(material = material, indices = indices)
    }

    private fun parsePoseMap(): Map<String, RigPoseSnapshot> {
        val map = LinkedHashMap<String, RigPoseSnapshot>()
        readObject { poseKey ->
            map[poseKey] = parsePoseSnapshot()
        }
        return map
    }

    private fun parsePoseSnapshot(): RigPoseSnapshot {
        var armaturePosition = floatArrayOf(0f, 0f, 0f)
        var armatureOrientation = floatArrayOf(0f, 0f, 0f, 1f)
        var pressedBoneOrientations: Array<FloatArray> = emptyArray()
        var hoverBoneOrientations: Array<FloatArray> = emptyArray()
        val fingerTargets = LinkedHashMap<Int, RigFingerTarget>()
        readObject { key ->
            when (key) {
                "armaturePosition" -> armaturePosition = readFloatArray(3)
                "armatureOrientation" -> armatureOrientation = readFloatArray(4)
                "pressedBoneOrientations" -> pressedBoneOrientations = readNestedFloatArrays()
                "hoverBoneOrientations" -> hoverBoneOrientations = readNestedFloatArrays()
                "fingerTargets" -> {
                    readObject { fingerKey ->
                        val parsedTarget = parseFingerTarget()
                        fingerKey.toIntOrNull()?.let { fingerIdx ->
                            fingerTargets[fingerIdx] = parsedTarget
                        }
                    }
                }
                else -> skipValue()
            }
        }
        return RigPoseSnapshot(
            armaturePosition = armaturePosition,
            armatureOrientation = armatureOrientation,
            pressedBoneOrientations = pressedBoneOrientations,
            hoverBoneOrientations = hoverBoneOrientations,
            fingerTargets = fingerTargets
        )
    }

    private fun parseFingerTarget(): RigFingerTarget {
        var stringNum = 1
        var fret = 1
        var worldPoint = floatArrayOf(0f, 0f, 0f)
        readObject { key ->
            when (key) {
                "string" -> stringNum = readInt()
                "fret" -> fret = readInt()
                "worldPoint" -> worldPoint = readFloatArray(3)
                else -> skipValue()
            }
        }
        return RigFingerTarget(
            string = stringNum,
            fret = fret,
            worldPoint = worldPoint
        )
    }

    private fun readNestedFloatArrays(): Array<FloatArray> {
        val list = readList { readFloatArray(4) }
        return list.toTypedArray()
    }

    private inline fun readObject(onField: (String) -> Unit) {
        skipWhitespace()
        expect('{')
        skipWhitespace()
        if (peek() == '}') {
            cursor++
            return
        }
        while (cursor < length) {
            skipWhitespace()
            val key = readString()
            skipWhitespace()
            expect(':')
            onField(key)
            skipWhitespace()
            when (val ch = nextChar()) {
                ',' -> continue
                '}' -> return
                else -> error("Expected ',' or '}' at $cursor but found '$ch'")
            }
        }
    }

    private inline fun <T> readList(parseElement: () -> T): List<T> {
        skipWhitespace()
        expect('[')
        skipWhitespace()
        if (peek() == ']') {
            cursor++
            return emptyList()
        }
        val items = ArrayList<T>()
        while (cursor < length) {
            items.add(parseElement())
            skipWhitespace()
            when (val ch = nextChar()) {
                ',' -> continue
                ']' -> return items
                else -> error("Expected ',' or ']' at $cursor but found '$ch'")
            }
        }
        return items
    }

    private fun readFloatArray(initialCapacity: Int): FloatArray {
        skipWhitespace()
        expect('[')
        skipWhitespace()
        if (peek() == ']') {
            cursor++
            return FloatArray(0)
        }
        var buffer = FloatArray(initialCapacity.coerceAtLeast(4))
        var count = 0
        while (cursor < length) {
            val value = readFloat()
            if (count == buffer.size) {
                buffer = buffer.copyOf(buffer.size * 2)
            }
            buffer[count++] = value
            skipWhitespace()
            when (val ch = nextChar()) {
                ',' -> continue
                ']' -> return if (count == buffer.size) buffer else buffer.copyOf(count)
                else -> error("Expected ',' or ']' in float array at $cursor but found '$ch'")
            }
        }
        return buffer.copyOf(count)
    }

    private fun readIntArray(initialCapacity: Int): IntArray {
        skipWhitespace()
        expect('[')
        skipWhitespace()
        if (peek() == ']') {
            cursor++
            return IntArray(0)
        }
        var buffer = IntArray(initialCapacity.coerceAtLeast(4))
        var count = 0
        while (cursor < length) {
            val value = readInt()
            if (count == buffer.size) {
                buffer = buffer.copyOf(buffer.size * 2)
            }
            buffer[count++] = value
            skipWhitespace()
            when (val ch = nextChar()) {
                ',' -> continue
                ']' -> return if (count == buffer.size) buffer else buffer.copyOf(count)
                else -> error("Expected ',' or ']' in int array at $cursor but found '$ch'")
            }
        }
        return buffer.copyOf(count)
    }

    private fun readString(): String {
        skipWhitespace()
        expect('"')
        val start = cursor
        while (cursor < length) {
            val ch = src[cursor]
            if (ch == '"') {
                val result = src.substring(start, cursor)
                cursor++
                return result
            }
            if (ch == '\\') {
                return readEscapedString(start)
            }
            cursor++
        }
        error("Unterminated JSON string starting at $start")
    }

    private fun readEscapedString(start: Int): String {
        val sb = StringBuilder(32)
        sb.append(src, start, cursor)
        while (cursor < length) {
            val ch = src[cursor++]
            if (ch == '"') {
                return sb.toString()
            }
            if (ch == '\\') {
                if (cursor >= length) error("Unexpected end of escape sequence")
                when (val esc = src[cursor++]) {
                    '"', '\\', '/' -> sb.append(esc)
                    'b' -> sb.append('\b')
                    'f' -> sb.append('\u000C')
                    'n' -> sb.append('\n')
                    'r' -> sb.append('\r')
                    't' -> sb.append('\t')
                    'u' -> {
                        if (cursor + 4 > length) error("Incomplete unicode escape at $cursor")
                        val hex = src.substring(cursor, cursor + 4)
                        sb.append(hex.toInt(16).toChar())
                        cursor += 4
                    }
                    else -> sb.append(esc)
                }
            } else {
                sb.append(ch)
            }
        }
        error("Unterminated escaped JSON string")
    }

    private fun readFloat(): Float {
        skipWhitespace()
        val start = cursor
        while (cursor < length) {
            val ch = src[cursor]
            if ((ch in '0'..'9') || ch == '-' || ch == '+' || ch == '.' || ch == 'e' || ch == 'E') {
                cursor++
            } else {
                break
            }
        }
        if (cursor == start) error("Expected float at $start")
        return java.lang.Float.parseFloat(src.substring(start, cursor))
    }

    private fun readInt(): Int {
        skipWhitespace()
        var negative = false
        if (cursor < length && src[cursor] == '-') {
            negative = true
            cursor++
        }
        val start = cursor
        var result = 0
        while (cursor < length) {
            val ch = src[cursor]
            if (ch in '0'..'9') {
                result = result * 10 + (ch - '0')
                cursor++
            } else {
                break
            }
        }
        if (cursor == start) error("Expected int at $start")
        return if (negative) -result else result
    }

    private fun readBoolean(): Boolean {
        skipWhitespace()
        return when {
            src.startsWith("true", cursor) -> {
                cursor += 4
                true
            }
            src.startsWith("false", cursor) -> {
                cursor += 5
                false
            }
            else -> error("Expected boolean at $cursor")
        }
    }

    private fun skipValue() {
        skipWhitespace()
        when (peek()) {
            '{' -> readObject { skipValue() }
            '[' -> readList { skipValue() }
            '"' -> readString()
            't', 'f' -> readBoolean()
            'n' -> {
                if (src.startsWith("null", cursor)) cursor += 4 else error("Expected null at $cursor")
            }
            else -> readFloat()
        }
    }

    private fun skipWhitespace() {
        while (cursor < length && src[cursor] <= ' ') {
            cursor++
        }
    }

    private fun peek(): Char = if (cursor < length) src[cursor] else '\u0000'

    private fun nextChar(): Char {
        if (cursor >= length) error("Unexpected EOF at $cursor")
        return src[cursor++]
    }

    private fun expect(expected: Char) {
        val actual = nextChar()
        if (actual != expected) {
            error("Expected '$expected' at ${cursor - 1} but found '$actual'")
        }
    }
}
