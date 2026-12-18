package com.loctandev.sakuraguitar.core.model

import com.loctandev.sakuraguitar.ui.localized

enum class Hand3DCameraPreset {
    PLAYER_POV, SIDE_3D, TUNNEL_ARCH, FRONT;

    val label: String
        get() = when (this) {
            PLAYER_POV -> localized("Góc nhìn của bạn", "Player view")
            SIDE_3D -> localized("Nghiêng 3D", "3D side view")
            TUNNEL_ARCH -> localized("Soi vòm ngón", "Finger arch")
            FRONT -> localized("Chính diện", "Front view")
        }
    val shortLabel: String
        get() = when (this) {
            PLAYER_POV -> localized("Góc nhìn", "View")
            SIDE_3D -> localized("Nghiêng", "Side")
            TUNNEL_ARCH -> localized("Vòm", "Arch")
            FRONT -> localized("Thẳng", "Front")
        }
}

sealed interface StringPluckState {
    data object Muted : StringPluckState
    data object Open : StringPluckState
    data class Fretted(val fret: Int, val finger: Int) : StringPluckState
}

data class Point3D(
    val x: Double,
    val y: Double,
    val z: Double
) {
    companion object {
        val ZERO = Point3D(0.0, 0.0, 0.0)
    }
}

data class FingerPlacementStep(
    val id: Int,
    val finger: Int,
    val fingerName: String,
    val string: Int,
    val fret: Int,
    val isBarre: Boolean,
    val barreRange: IntRange?,
    val instruction: String
) {
    val barreStringRange: IntRange?
        get() = barreRange
}

data class FingerJointChain(
    val finger: Int,
    val isActive: Boolean,
    val isBarre: Boolean,
    val targetString: Int?,
    val targetFret: Int?,
    val mcp: Point3D,
    val pip: Point3D,
    val dip: Point3D,
    val tip: Point3D
)

data class Hand3DPose(
    val title: String,
    val subtitle: String,
    val chordName: String?,
    val gripLookupKey: String?,
    val steps: List<FingerPlacementStep>,
    val stringStates: List<StringPluckState>,
    val focusFretRange: IntRange,
    val thumbNormalizedFret: Double = 2.0,
    val thumbVerticalOffset: Double = -0.52,
    val hoveringJoints: Map<Int, FingerJointChain> = emptyMap(),
    val pressedJoints: Map<Int, FingerJointChain> = emptyMap()
) {
    fun jointChain(finger: Int, pressedFingers: Set<Int>): FingerJointChain? {
        return if (pressedFingers.contains(finger)) {
            pressedJoints[finger]
        } else {
            hoveringJoints[finger]
        }
    }

    fun fretsList(): List<Int?> = Hand3DPoseEngine.fretsForPose(this)
}

enum class AnchorFingerKind(val rawValue: String) {
    FIXED("fixed"),
    GUIDE("guide")
}

data class AnchorFingerTip(
    val finger: Int,
    val kind: AnchorFingerKind,
    val string: Int,
    val fromFret: Int,
    val toFret: Int
) {
    val id: String
        get() = "$finger-${kind.rawValue}-$string"

    val summary: String
        get() {
            val name = Hand3DPoseEngine.shortFingerName(finger)
            return when (kind) {
                AnchorFingerKind.FIXED ->
                    localized("Giữ nguyên Ngón $finger ($name) ở Dây $string · Phím $fromFret", "Hold finger $finger ($name) on string $string · Fret $fromFret")
                AnchorFingerKind.GUIDE ->
                    localized("Trượt nhẹ Ngón $finger ($name) dọc Dây $string: Phím $fromFret → $toFret", "Slide finger $finger ($name) along string $string: fret $fromFret → $toFret")
            }
        }
}

object Hand3DPoseEngine {
    private val PITCH_SHARP_NAMES = listOf("C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B")

    private val ROOT_TO_PITCH_CLASS = mapOf(
        "C" to 0,
        "C#" to 1,
        "Db" to 1,
        "D" to 2,
        "D#" to 3,
        "Eb" to 3,
        "E" to 4,
        "F" to 5,
        "F#" to 6,
        "Gb" to 6,
        "G" to 7,
        "G#" to 8,
        "Ab" to 8,
        "A" to 9,
        "A#" to 10,
        "Bb" to 10,
        "B" to 11
    )

    private val FINGER_NAMES: Map<Int, String>
        get() = mapOf(
        1 to localized("Ngón 1 (Trỏ)", "Finger 1 (Index)"),
        2 to localized("Ngón 2 (Giữa)", "Finger 2 (Middle)"),
        3 to localized("Ngón 3 (Áp út)", "Finger 3 (Ring)"),
        4 to localized("Ngón 4 (Út)", "Finger 4 (Little)")
    )

    private val SHORT_FINGER_NAMES: Map<Int, String>
        get() = mapOf(
        1 to localized("Trỏ", "Index"),
        2 to localized("Giữa", "Middle"),
        3 to localized("Áp", "Ring"),
        4 to localized("Út", "Little")
    )

    private val VIETNAMESE_CHORD_NAMES: Map<String, String>
        get() = mapOf(
        "Em" to localized("Mi thứ (Em)", "E minor (Em)"),
        "E" to localized("Mi trưởng (E)", "E major (E)"),
        "Am" to localized("La thứ (Am)", "A minor (Am)"),
        "A" to localized("La trưởng (A)", "A major (A)"),
        "C" to localized("Đô trưởng (C)", "C major (C)"),
        "G" to localized("Son trưởng (G)", "G major (G)"),
        "D" to localized("Rê trưởng (D)", "D major (D)"),
        "Dm" to localized("Rê thứ (Dm)", "D minor (Dm)"),
        "E7" to localized("Mi bảy (E7)", "E7"),
        "A7" to localized("La bảy (A7)", "A7"),
        "D7" to localized("Rê bảy (D7)", "D7"),
        "G7" to localized("Son bảy (G7)", "G7"),
        "F" to localized("Pha trưởng (F)", "F major (F)"),
        "F·chặn" to localized("Pha trưởng chặn (F)", "F major (barre)"),
        "Bm" to localized("Si thứ chặn (Bm)", "B minor (barre)"),
        "Cadd9" to localized("Đô mở rộng (Cadd9)", "Cadd9"),
        "B7" to localized("Si bảy (B7)", "B7"),
        "F#m" to localized("Pha thăng thứ (F#m)", "F# minor (F#m)"),
        "Am7" to localized("La thứ bảy (Am7)", "A minor 7 (Am7)")
    )

    private val CHORD_PHOTO_SLUGS = mapOf(
        "Em" to "em",
        "E" to "e",
        "Am" to "am",
        "A" to "a",
        "C" to "c",
        "G" to "g",
        "D" to "d",
        "Dm" to "dm",
        "E7" to "e7",
        "A7" to "a7",
        "D7" to "d7",
        "G7" to "g7",
        "F" to "f",
        "F·chặn" to "f_barre",
        "Bm" to "bm",
        "Cadd9" to "cadd9",
        "B7" to "b7",
        "F#m" to "fsharp_m",
        "Am7" to "am7"
    )

    private val CHORD_PHOTO_SLUGS_NORMALIZED: Map<String, String> = buildMap {
        for ((name, slug) in CHORD_PHOTO_SLUGS) {
            put(name.lowercase(), slug)
            put(slug, slug)
        }
        put("f chặn", "f_barre")
        put("f-chặn", "f_barre")
        put("f (chặn)", "f_barre")
        put("f♯m", "fsharp_m")
    }

    fun fingerName(finger: Int): String = FINGER_NAMES[finger] ?: localized("Ngón $finger", "Finger $finger")

    fun shortFingerName(finger: Int): String = SHORT_FINGER_NAMES[finger] ?: "N$finger"

    fun chordDisplayName(name: String): String = VIETNAMESE_CHORD_NAMES[name] ?: name

    fun chordPhotoSlug(chordName: String?): String? {
        val trimmed = chordName?.trim().orEmpty()
        if (trimmed.isEmpty()) return null
        return CHORD_PHOTO_SLUGS[trimmed] ?: CHORD_PHOTO_SLUGS_NORMALIZED[trimmed.lowercase()]
    }

    fun chordPhotoAssetPath(chordName: String?): String? {
        val slug = chordPhotoSlug(chordName) ?: return null
        return "chord_photos/$slug.jpg"
    }

    fun fretsForPose(pose: Hand3DPose): List<Int?> {
        return pose.stringStates.map { state ->
            when (state) {
                is StringPluckState.Muted -> null
                is StringPluckState.Open -> 0
                is StringPluckState.Fretted -> state.fret
            }
        }
    }

    fun anchorFingers(from: ChordShape, to: ChordShape): List<AnchorFingerTip> {
        val srcMap = mutableMapOf<Int, MutableList<Pair<Int, Int>>>()
        val dstMap = mutableMapOf<Int, MutableList<Pair<Int, Int>>>()

        val srcLimit = minOf(6, from.frets.size, from.fingers.size)
        for (idx in 0 until srcLimit) {
            val fg = from.fingers[idx]
            val fr = from.frets[idx]
            if (fr != null && fr > 0 && fg in 1..4) {
                srcMap.getOrPut(fg) { mutableListOf() }.add((6 - idx) to fr)
            }
        }

        val dstLimit = minOf(6, to.frets.size, to.fingers.size)
        for (idx in 0 until dstLimit) {
            val fg = to.fingers[idx]
            val fr = to.frets[idx]
            if (fr != null && fr > 0 && fg in 1..4) {
                dstMap.getOrPut(fg) { mutableListOf() }.add((6 - idx) to fr)
            }
        }

        val tips = mutableListOf<AnchorFingerTip>()
        for (finger in 1..4) {
            val sList = srcMap[finger] ?: continue
            val dList = dstMap[finger] ?: continue
            if (sList.size != 1 || dList.size != 1) continue
            val (sString, sFret) = sList[0]
            val (dString, dFret) = dList[0]
            if (sString == dString && sFret == dFret) {
                tips.add(AnchorFingerTip(finger, AnchorFingerKind.FIXED, sString, sFret, dFret))
            } else if (sString == dString && sFret != dFret) {
                tips.add(AnchorFingerTip(finger, AnchorFingerKind.GUIDE, sString, sFret, dFret))
            }
        }
        return tips
    }

    fun anchorCoachingText(from: ChordShape, to: ChordShape): String? {
        val tips = anchorFingers(from, to)
        if (tips.isEmpty()) return null
        val fixed = tips.filter { it.kind == AnchorFingerKind.FIXED }
        if (fixed.isNotEmpty()) {
            val parts = fixed.joinToString(" & ") { localized("Ngón ${it.finger} (D${it.string}·P${it.fromFret})", "Finger ${it.finger} (S${it.string}·F${it.fromFret})") }
            return localized("Ngón trụ: Giữ nguyên $parts", "Anchor fingers: Hold $parts")
        }
        val guide = tips.firstOrNull() ?: return null
        return localized("Ngón dẫn: Trượt Ngón ${guide.finger} trên Dây ${guide.string} (P${guide.fromFret}→P${guide.toFret})", "Guide finger: Slide finger ${guide.finger} on string ${guide.string} (F${guide.fromFret}→F${guide.toFret})")
    }

    fun transposedFrets(frets: List<Int?>, capoFret: Int): List<Int?> {
        val shift = capoFret.coerceIn(0, 12)
        if (shift == 0) return frets
        return frets.map { fret -> fret?.plus(shift) }
    }

    fun transposedPitchClasses(pitchClasses: Set<Int>, capoFret: Int): Set<Int> {
        val shift = capoFret.coerceIn(0, 12)
        if (shift == 0) return pitchClasses
        return pitchClasses.mapTo(linkedSetOf()) { ((it + shift) % 12 + 12) % 12 }
    }

    fun transposedChordName(chordName: String, capoFret: Int): String {
        val shift = capoFret.coerceIn(0, 12)
        if (shift == 0 || chordName.isEmpty()) return chordName
        val clean = chordName.replace("·chặn", "")
        if (clean.isEmpty()) return chordName

        val rootLen = if (clean.length >= 2 && (clean[1] == '#' || clean[1] == 'b')) 2 else 1
        val rootStr = clean.substring(0, rootLen)
        val suffix = clean.substring(rootLen)
        val basePc = ROOT_TO_PITCH_CLASS[rootStr] ?: return chordName
        val newPc = (basePc + shift) % 12
        val slash = suffix.lastIndexOf('/')
        if (slash < 0) return PITCH_SHARP_NAMES[newPc] + suffix
        val bass = suffix.substring(slash + 1)
        val bassPc = ROOT_TO_PITCH_CLASS[bass] ?: return PITCH_SHARP_NAMES[newPc] + suffix
        return PITCH_SHARP_NAMES[newPc] + suffix.substring(0, slash + 1) +
            PITCH_SHARP_NAMES[(bassPc + shift) % 12]
    }

    fun worldXOffset(capoFret: Int, fretXs: List<Float>): Float {
        val clamped = capoFret.coerceIn(0, 7)
        if (clamped == 0 || clamped + 2 >= fretXs.size) return 0f
        val baseCenter = (fretXs[1] + fretXs[2]) * 0.5f
        val shiftedCenter = (fretXs[clamped + 1] + fretXs[clamped + 2]) * 0.5f
        return shiftedCenter - baseCenter
    }

    private data class RawFrettedEntry(
        val string: Int,
        val fret: Int,
        val finger: Int
    )

    private data class ActiveFingerSpec(
        val string: Int,
        val fret: Int,
        val isBarre: Boolean,
        val barreRange: IntRange?
    )

    fun poseForChord(chord: ChordShape): Hand3DPose {
        val states = ArrayList<StringPluckState>(6)
        val rawFrets = mutableListOf<RawFrettedEntry>()

        for (index in 0 until 6) {
            val string = 6 - index
            val fret = chord.frets.getOrNull(index)
            val assignedFinger = chord.fingers.getOrNull(index) ?: 0
            if (fret != null) {
                if (fret == 0) {
                    states.add(StringPluckState.Open)
                } else {
                    val safeFinger = if (assignedFinger in 1..4) assignedFinger else 1
                    states.add(StringPluckState.Fretted(fret = fret, finger = safeFinger))
                    rawFrets.add(RawFrettedEntry(string = string, fret = fret, finger = safeFinger))
                }
            } else {
                states.add(StringPluckState.Muted)
            }
        }

        val steps = mutableListOf<FingerPlacementStep>()
        var stepCounter = 1
        val activeSpecByFinger = mutableMapOf<Int, ActiveFingerSpec>()

        val barre = chord.barre
        if (barre != null) {
            val range = minOf(barre.from, barre.to)..maxOf(barre.from, barre.to)
            val barreInstruction =
                localized("Đặt thẳng Ngón 1 (Trỏ · Xanh dương) chặn đè HẾT Dây ${range.last} → Dây ${range.first} sát Phím ${barre.fret}", "Barre with the index finger across strings ${range.last}–${range.first} at fret ${barre.fret}")
            steps.add(
                FingerPlacementStep(
                    id = stepCounter,
                    finger = 1,
                    fingerName = fingerName(1),
                    string = range.last,
                    fret = barre.fret,
                    isBarre = true,
                    barreRange = range,
                    instruction = barreInstruction
                )
            )
            activeSpecByFinger[1] = ActiveFingerSpec(
                string = range.last,
                fret = barre.fret,
                isBarre = true,
                barreRange = range
            )
            stepCounter += 1
        }

        val remaining = rawFrets
            .filter { entry ->
                !(barre != null && entry.finger == 1 && entry.fret == barre.fret)
            }
            .sortedWith(compareBy<RawFrettedEntry> { it.finger }.thenByDescending { it.string })

        for (entry in remaining) {
            val text = localized("Đặt ${fingerName(entry.finger)} bấm Dây ${entry.string} · Phím ${entry.fret}", "Place ${fingerName(entry.finger)} on string ${entry.string} · Fret ${entry.fret}")
            steps.add(
                FingerPlacementStep(
                    id = stepCounter,
                    finger = entry.finger,
                    fingerName = fingerName(entry.finger),
                    string = entry.string,
                    fret = entry.fret,
                    isBarre = false,
                    barreRange = null,
                    instruction = text
                )
            )
            if (!activeSpecByFinger.containsKey(entry.finger)) {
                activeSpecByFinger[entry.finger] = ActiveFingerSpec(
                    string = entry.string,
                    fret = entry.fret,
                    isBarre = false,
                    barreRange = null
                )
            }
            stepCounter += 1
        }

        val displayTitle = chordDisplayName(chord.name)
        val parts = steps.mapTo(mutableListOf()) { st ->
            val sName = SHORT_FINGER_NAMES[st.finger] ?: localized("Ngón ${st.finger}", "Finger ${st.finger}")
            val range = st.barreRange
            if (st.isBarre && range != null) {
                localized("$sName chặn hết D${range.last}–${range.first} P${st.fret}", "$sName barre S${range.last}–${range.first} F${st.fret}")
            } else {
                localized("$sName dây ${st.string} phím ${st.fret}", "$sName string ${st.string} fret ${st.fret}")
            }
        }
        val mutedStrings = (0 until 6).mapNotNull { idx ->
            if (states[idx] == StringPluckState.Muted) (6 - idx) else null
        }
        if (mutedStrings.isNotEmpty()) {
            parts.add(localized("Không gảy dây ${mutedStrings.joinToString(",")}", "Mute strings ${mutedStrings.joinToString(",")}"))
        }
        val subtitle = if (parts.isEmpty()) {
            localized("$displayTitle: Gảy nhẹ các dây buông", "$displayTitle: Gently play the open strings")
        } else {
            "$displayTitle: ${parts.joinToString(" · ")}"
        }

        val pressedFrets = rawFrets.map { it.fret }
        val avgFret = if (pressedFrets.isEmpty()) 2.0 else pressedFrets.average()
        val minFret = maxOf(1, (pressedFrets.minOrNull() ?: 1) - 1)
        val maxFret = maxOf(minFret + 4, (pressedFrets.maxOrNull() ?: 3) + 1)
        val thumbOffset = if (chord.barre != null) -0.78 else -0.52

        val (hovering, pressed) = buildJointMaps(activeSpecByFinger = activeSpecByFinger, anchorFret = avgFret)

        return Hand3DPose(
            title = displayTitle,
            subtitle = subtitle,
            chordName = chord.name,
            gripLookupKey = null,
            steps = steps,
            stringStates = states,
            focusFretRange = minFret..maxFret,
            thumbNormalizedFret = maxOf(1.1, avgFret),
            thumbVerticalOffset = thumbOffset,
            hoveringJoints = hovering,
            pressedJoints = pressed
        )
    }

    fun pose(chord: ChordShape): Hand3DPose = poseForChord(chord)

    fun poseForNotes(notes: List<GuitarNote>, title: String = localized("Thế bấm tay trái", "Left-hand fingering")): Hand3DPose {
        val states = MutableList<StringPluckState>(6) { StringPluckState.Muted }
        val fretted = mutableListOf<RawFrettedEntry>()

        val pressedFrets = notes.map { it.fret }.filter { it > 0 }
        val baseFret = maxOf(1, pressedFrets.minOrNull() ?: 1)

        for (note in notes) {
            if (note.string !in 1..6) continue
            val index = 6 - note.string
            if (note.fret == 0) {
                states[index] = StringPluckState.Open
            } else {
                val finger = note.finger ?: (note.fret - baseFret + 1).coerceIn(1, 4)
                states[index] = StringPluckState.Fretted(fret = note.fret, finger = finger)
                fretted.add(RawFrettedEntry(string = note.string, fret = note.fret, finger = finger))
            }
        }

        val sorted = fretted.sortedWith(compareBy<RawFrettedEntry> { it.finger }.thenByDescending { it.string })
        val steps = mutableListOf<FingerPlacementStep>()
        val activeSpecByFinger = mutableMapOf<Int, ActiveFingerSpec>()

        sorted.forEachIndexed { idx, entry ->
            steps.add(
                FingerPlacementStep(
                    id = idx + 1,
                    finger = entry.finger,
                    fingerName = fingerName(entry.finger),
                    string = entry.string,
                    fret = entry.fret,
                    isBarre = false,
                    barreRange = null,
                    instruction = localized("Đặt ${fingerName(entry.finger)} bấm Dây ${entry.string} · Phím ${entry.fret}", "Place ${fingerName(entry.finger)} on string ${entry.string} · Fret ${entry.fret}")
                )
            )
            if (!activeSpecByFinger.containsKey(entry.finger)) {
                activeSpecByFinger[entry.finger] = ActiveFingerSpec(
                    string = entry.string,
                    fret = entry.fret,
                    isBarre = false,
                    barreRange = null
                )
            }
        }

        val openStrings = (0 until 6).mapNotNull { idx ->
            if (states[idx] == StringPluckState.Open) (6 - idx) else null
        }
        val subtitle = when {
            steps.isNotEmpty() -> steps.joinToString(" · ") { st ->
                val sName = SHORT_FINGER_NAMES[st.finger] ?: localized("Ngón ${st.finger}", "Finger ${st.finger}")
                localized("$sName dây ${st.string} phím ${st.fret}", "$sName string ${st.string} fret ${st.fret}")
            }
            openStrings.isNotEmpty() ->
                localized("Gảy dây buông ${openStrings.joinToString(", ")} — tay trái thả lỏng tự nhiên cạnh cần đàn", "Play open strings ${openStrings.joinToString(", ")} — relax your left hand beside the neck")
            else ->
                localized("Đặt ngón cái sau cần đàn, 4 ngón tay trái cong tròn phía trên dây", "Place your thumb behind the neck and curve your four fingers above the strings")
        }

        val avgFret = if (pressedFrets.isEmpty()) 2.0 else pressedFrets.average()
        val minFocus = if (pressedFrets.isEmpty()) 1 else maxOf(1, (pressedFrets.minOrNull() ?: 1) - 1)
        val maxFocus = if (pressedFrets.isEmpty()) 5 else maxOf(minFocus + 4, (pressedFrets.maxOrNull() ?: 4) + 1)

        val (hovering, pressed) = buildJointMaps(activeSpecByFinger = activeSpecByFinger, anchorFret = avgFret)

        val byString = mutableMapOf<Int, Pair<Int, Int>>()
        for (entry in fretted) {
            if (!byString.containsKey(entry.string)) {
                byString[entry.string] = entry.fret.coerceIn(1, 9) to entry.finger.coerceIn(1, 4)
            }
        }
        val gripLookupKey = if (byString.isEmpty()) {
            null
        } else {
            byString.keys.sorted().joinToString("|") { s ->
                val (fr, fg) = byString.getValue(s)
                "$s:$fr:$fg"
            }
        }

        return Hand3DPose(
            title = title,
            subtitle = subtitle,
            chordName = null,
            gripLookupKey = gripLookupKey,
            steps = steps,
            stringStates = states,
            focusFretRange = minFocus..maxFocus,
            thumbNormalizedFret = maxOf(1.1, avgFret),
            thumbVerticalOffset = -0.52,
            hoveringJoints = hovering,
            pressedJoints = pressed
        )
    }

    fun pose(notes: List<GuitarNote>, title: String = localized("Thế bấm tay trái", "Left-hand fingering")): Hand3DPose =
        poseForNotes(notes, title)

    fun poseForLesson(lesson: GuitarLesson, curriculum: Curriculum): Hand3DPose {
        val firstChordName = lesson.events.firstNotNullOfOrNull { it.chord }
        if (firstChordName != null) {
            curriculum.chord(firstChordName)?.let { return poseForChord(it) }
        }
        val firstFrettedEvent = lesson.events.firstOrNull { ev -> ev.notes.any { it.fret > 0 } }
        if (firstFrettedEvent != null) {
            return poseForNotes(firstFrettedEvent.notes, title = lesson.title)
        }
        val firstEvent = lesson.events.firstOrNull()
        if (firstEvent != null) {
            return poseForNotes(firstEvent.notes, title = lesson.title)
        }
        return poseForNotes(emptyList(), title = lesson.title)
    }

    fun pose(lesson: GuitarLesson, curriculum: Curriculum): Hand3DPose =
        poseForLesson(lesson, curriculum)

    fun posesForLesson(lesson: GuitarLesson, curriculum: Curriculum): List<Hand3DPose> {
        val seen = mutableSetOf<String>()
        val chordPoses = mutableListOf<Hand3DPose>()
        for (event in lesson.events) {
            val name = event.chord ?: continue
            if (seen.add(name)) {
                curriculum.chord(name)?.let { chordPoses.add(poseForChord(it)) }
            }
        }
        return if (chordPoses.isNotEmpty()) chordPoses else listOf(poseForLesson(lesson, curriculum))
    }

    private fun buildJointMaps(
        activeSpecByFinger: Map<Int, ActiveFingerSpec>,
        anchorFret: Double
    ): Pair<Map<Int, FingerJointChain>, Map<Int, FingerJointChain>> {
        val hovering = mutableMapOf<Int, FingerJointChain>()
        val pressed = mutableMapOf<Int, FingerJointChain>()

        for (finger in 1..4) {
            val spreadOffset = (finger.toDouble() - 2.5) * 0.52
            val baseX = maxOf(0.35, anchorFret - 0.30 + spreadOffset)
            val mcp = Point3D(x = baseX, y = 0.14, z = 0.25)

            val spec = activeSpecByFinger[finger]
            if (spec != null) {
                val targetX = spec.fret.toDouble() - 0.30
                val targetZ = spec.string.toDouble()
                val range = spec.barreRange
                if (spec.isBarre && range != null) {
                    val lowZ = range.first.toDouble()
                    val highZ = range.last.toDouble()
                    val span = maxOf(1.0, highZ - lowZ)
                    val barreMcp = Point3D(x = targetX - 0.05, y = 0.12, z = maxOf(0.05, lowZ - 0.55))

                    pressed[finger] = FingerJointChain(
                        finger = finger,
                        isActive = true,
                        isBarre = true,
                        targetString = spec.string,
                        targetFret = spec.fret,
                        mcp = barreMcp,
                        pip = Point3D(x = targetX, y = 0.10, z = lowZ + span * 0.30),
                        dip = Point3D(x = targetX, y = 0.08, z = lowZ + span * 0.68),
                        tip = Point3D(x = targetX, y = 0.06, z = highZ)
                    )
                    hovering[finger] = FingerJointChain(
                        finger = finger,
                        isActive = true,
                        isBarre = true,
                        targetString = spec.string,
                        targetFret = spec.fret,
                        mcp = Point3D(x = barreMcp.x, y = 0.16, z = barreMcp.z),
                        pip = Point3D(x = targetX, y = 0.58, z = lowZ + span * 0.30),
                        dip = Point3D(x = targetX, y = 0.56, z = lowZ + span * 0.68),
                        tip = Point3D(x = targetX, y = 0.54, z = highZ)
                    )
                } else {
                    val pipZ = maxOf(0.95, targetZ * 0.48 + 0.55)
                    val dipZ = maxOf(0.75, targetZ - 0.14)
                    pressed[finger] = FingerJointChain(
                        finger = finger,
                        isActive = true,
                        isBarre = false,
                        targetString = spec.string,
                        targetFret = spec.fret,
                        mcp = mcp,
                        pip = Point3D(x = targetX - 0.12, y = 0.82, z = pipZ),
                        dip = Point3D(x = targetX - 0.06, y = 0.46, z = dipZ),
                        tip = Point3D(x = targetX, y = 0.06, z = targetZ)
                    )
                    hovering[finger] = FingerJointChain(
                        finger = finger,
                        isActive = true,
                        isBarre = false,
                        targetString = spec.string,
                        targetFret = spec.fret,
                        mcp = Point3D(x = mcp.x, y = 0.16, z = mcp.z),
                        pip = Point3D(x = targetX - 0.12, y = 1.02, z = pipZ),
                        dip = Point3D(x = targetX - 0.06, y = 0.86, z = dipZ),
                        tip = Point3D(x = targetX, y = 0.62, z = targetZ)
                    )
                }
            } else {
                val restZ = minOf(6, finger + 1).toDouble()
                val rest = FingerJointChain(
                    finger = finger,
                    isActive = false,
                    isBarre = false,
                    targetString = null,
                    targetFret = null,
                    mcp = Point3D(x = mcp.x, y = 0.15, z = mcp.z),
                    pip = Point3D(x = baseX, y = 0.92, z = restZ * 0.50),
                    dip = Point3D(x = baseX, y = 0.80, z = restZ * 0.78),
                    tip = Point3D(x = baseX, y = 0.64, z = restZ)
                )
                hovering[finger] = rest
                pressed[finger] = rest
            }
        }
        return hovering to pressed
    }
}
