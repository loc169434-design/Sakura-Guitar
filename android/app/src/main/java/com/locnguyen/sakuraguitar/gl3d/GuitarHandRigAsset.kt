package com.locnguyen.sakuraguitar.gl3d

import android.content.Context
import com.locnguyen.sakuraguitar.core.model.Hand3DPose
import java.io.File
import java.io.InputStream
import kotlin.math.abs

private const val RIG_ASSET_FILE_NAME = "guitar-hand-rig.json"
private const val OPEN_IDLE_POSE_KEY = "open_idle"
private const val MAX_CAPO_FRET = 7
private const val MIN_GRIP_FRET = 1
private const val MAX_GRIP_FRET = 9
private const val MIN_FINGER_INDEX = 1
private const val MAX_FINGER_INDEX = 4
private const val ARMATURE_MERGE_TOLERANCE_X = 0.6f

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
        val combined = Array(bones.size) { i ->
            val bone = bones[i]
            val idx = bone.index
            val shouldUsePressed = bone.fingerGroup == 0 || pressedFingers.contains(bone.fingerGroup)
            val source = if (shouldUsePressed) pressedBoneOrientations else hoverBoneOrientations
            if (idx in source.indices) {
                source[idx]
            } else {
                bone.restLocalOrientation
            }
        }
        return ResolvedRigBonePose(
            armaturePosition = armaturePosition,
            armatureOrientation = armatureOrientation,
            boneOrientations = combined,
            fingerTargets = fingerTargets
        )
    }
}

class ResolvedRigBonePose(
    val armaturePosition: FloatArray,
    val armatureOrientation: FloatArray,
    val boneOrientations: Array<FloatArray>,
    val fingerTargets: Map<Int, RigFingerTarget>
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

    return ResolvedRigBonePose(
        armaturePosition = floatArrayOf(0f, 0f, 0f),
        armatureOrientation = floatArrayOf(0f, 0f, 0f, 1f),
        boneOrientations = Array(rig.bones.size) { i -> rig.bones[i].restLocalOrientation },
        fingerTargets = emptyMap()
    )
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
                "positions" -> positions = readFloatArray(24_000)
                "normals" -> normals = readFloatArray(24_000)
                "boneIndices" -> boneIndices = readIntArray(31_000)
                "boneWeights" -> boneWeights = readFloatArray(31_000)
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
