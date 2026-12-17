package com.locnguyen.sakuraguitar.core.audio

import com.locnguyen.sakuraguitar.ui.localized
import com.locnguyen.sakuraguitar.core.model.ChordShape
import com.locnguyen.sakuraguitar.core.model.Hand3DPose
import com.locnguyen.sakuraguitar.core.model.Hand3DPoseEngine
import com.locnguyen.sakuraguitar.core.model.Pitch
import com.locnguyen.sakuraguitar.core.model.StringPluckState
import com.locnguyen.sakuraguitar.core.progression.PlayNote
import com.locnguyen.sakuraguitar.core.progression.PlayTrack
import kotlin.math.abs
import kotlin.math.roundToInt

enum class TutorMistakeKind(val rawValue: String) {
    WRONG_FRET("wrongFret"),
    WRONG_STRING("wrongString"),
    MUTED_CHORD_STRING("mutedChordString"),
    STRUCK_MUTED_BASS("struckMutedBass"),
    WRONG_CHORD("wrongChord"),
    STRING_OVERLAP("stringOverlap"),
    OUT_OF_TUNE("outOfTune"),
    WRONG_STRUM_STROKE("wrongStrumStroke"),
    TIMING_EARLY("timingEarly"),
    TIMING_LATE("timingLate");

    companion object {
        fun fromDebugDemoKey(raw: String?): TutorMistakeKind? {
            val normalized = raw?.trim()?.lowercase()?.replace("_", "")?.replace("-", "") ?: return null
            if (normalized.isEmpty()) return null
            return when (normalized) {
                "true", "1", "demo", "mutedchordstring", "muted" -> MUTED_CHORD_STRING
                "struckmutedbass", "mutedbass", "bass" -> STRUCK_MUTED_BASS
                "wrongchord", "chord" -> WRONG_CHORD
                "wrongfret", "fret" -> WRONG_FRET
                "wrongstring", "string" -> WRONG_STRING
                "stringoverlap", "overlap" -> STRING_OVERLAP
                "outoftune", "tune" -> OUT_OF_TUNE
                "wrongstrumstroke", "wrongstroke", "stroke" -> WRONG_STRUM_STROKE
                "timingearly", "early" -> TIMING_EARLY
                "timinglate", "late" -> TIMING_LATE
                else -> null
            }
        }
    }
}

data class TutorDiagnosis(
    val kind: TutorMistakeKind,
    val badgeText: String,
    val spokenHint: String,
    val problemString: Int? = null,
    val problemFret: Int? = null,
    val targetString: Int? = null,
    val targetFret: Int? = null,
    val problemFinger: Int? = null,
    val stringStatuses: Map<Int, Boolean> = emptyMap()
)

data class ChordDiagnosisOutcome(
    val matched: Boolean,
    val score: Float,
    val stringStatuses: Map<Int, Boolean>,
    val diagnosis: TutorDiagnosis?
)

/**
 * Real-time acoustic guitar diagnostic engine pinpointing exact string, fret, finger, chord,
 * strum direction, overlap bleed, tuning drift, and rhythm timing errors from live audio.
 */
object LiveTutorEngine {
    const val CLEAN_NOTE_CENTS_TOLERANCE = 32.0
    const val OVERLAP_PROBABILITY_THRESHOLD = 0.70f
    const val CHORD_MATCH_THRESHOLD = 0.50f
    const val WRONG_CHORD_TARGET_CEILING = 0.54f
    const val WRONG_CHORD_CANDIDATE_FLOOR = 0.58f
    const val WRONG_CHORD_MARGIN = 0.10f
    const val STRUCK_MUTED_BASS_ENERGY_THRESHOLD = 0.34f
    const val STRING_RINGING_UNIQUE_ENERGY_THRESHOLD = 0.08f
    const val STRING_RINGING_LOW_OCTAVE_THRESHOLD = 0.115f
    const val STRING_RINGING_HIGH_OCTAVE_THRESHOLD = 0.085f
    const val UNIQUE_PC_CHROMA_THRESHOLD = 0.24f
    const val PARTIAL_CHORD_SCORE_FLOOR = 0.30f
    const val TIMING_EARLY_THRESHOLD_MS = -110.0
    const val TIMING_LATE_THRESHOLD_MS = 130.0

    fun circledFinger(finger: Int?): String {
        return when (finger) {
            1 -> "①"
            2 -> "②"
            3 -> "③"
            4 -> "④"
            else -> ""
        }
    }

    private fun vietnameseFingerWord(finger: Int?): String {
        return when (finger) {
            1 -> localized("ngón trỏ", "index finger")
            2 -> localized("ngón giữa", "middle finger")
            3 -> localized("ngón áp út", "ring finger")
            4 -> localized("ngón út", "little finger")
            else -> localized("đầu ngón", "fingertip")
        }
    }

    fun diagnoseSingleNote(
        expectedString: Int,
        expectedFret: Int,
        expectedFinger: Int? = null,
        capoFret: Int = 0,
        reading: PitchReading?,
        overlapProbability: Float? = null,
        tuning: List<Int> = GuitarTuning.STANDARD.pitches,
        referenceA4: Int = 440
    ): TutorDiagnosis? {
        if (reading == null || !reading.frequency.isFinite() || reading.frequency <= 35.0) return null
        if (tuning.size != 6 || expectedString !in 1..6) return null

        val safeCapo = capoFret.coerceIn(0, 12)
        val safeRef = referenceA4.coerceIn(435, 445)
        val openExpectedMidi = tuning[6 - expectedString] + safeCapo
        val expectedMidi = openExpectedMidi + expectedFret
        val expectedFreq = Pitch.frequency(expectedMidi, reference = safeRef)
        val centsOff = Pitch.cents(reading.frequency, from = expectedFreq)
        val heardMidi = Pitch.midi(reading.frequency, reference = safeRef)
        val overlap = overlapProbability ?: 0.0f

        // Clean hit within ±32 cents and no multi-string overlap bleed
        if (abs(centsOff) <= CLEAN_NOTE_CENTS_TOLERANCE && overlap < OVERLAP_PROBABILITY_THRESHOLD) {
            return null
        }

        // 1. Overlapping string bleed when target pitch is present
        if (heardMidi == expectedMidi && abs(centsOff) <= 45.0 && overlap >= OVERLAP_PROBABILITY_THRESHOLD) {
            return TutorDiagnosis(
                kind = TutorMistakeKind.STRING_OVERLAP,
                badgeText = localized("Dính dây bên · Ngắt ngón", "String overlap · Release finger"),
                spokenHint = localized("Tiếng dây cũ còn ngân, nhấc gọn ngón trước nhé.", "The previous string is still ringing. Release your finger cleanly."),
                problemString = expectedString,
                targetString = expectedString,
                targetFret = expectedFret,
                problemFinger = expectedFinger
            )
        }

        // 2. Out-of-tune target pitch (> 32 cents flat or sharp on the right note)
        if (heardMidi == expectedMidi && abs(centsOff) > CLEAN_NOTE_CENTS_TOLERANCE) {
            val rounded = centsOff.roundToInt()
            val badge = if (centsOff < 0.0) {
                localized("D$expectedString hơi thấp (${rounded}c)", "String $expectedString is flat (${rounded}c)")
            } else {
                localized("D$expectedString hơi cao (+${rounded}c)", "String $expectedString is sharp (+${rounded}c)")
            }
            val spoken = if (centsOff < 0.0) {
                localized("Dây $expectedString hơi thấp, lên dây lại nhé.", "String $expectedString is flat. Tune it up slightly.")
            } else {
                localized("Dây $expectedString hơi cao, hạ nhẹ dây nhé.", "String $expectedString is sharp. Tune it down slightly.")
            }
            return TutorDiagnosis(
                kind = TutorMistakeKind.OUT_OF_TUNE,
                badgeText = badge,
                spokenHint = spoken,
                problemString = expectedString,
                problemFret = expectedFret,
                targetString = expectedString,
                targetFret = expectedFret,
                problemFinger = expectedFinger
            )
        }

        // 3. Wrong string: prefer open-string match on another string first, then same-fret neighbor string
        val openOtherMatch = (1..6)
            .filter { it != expectedString && tuning[6 - it] + safeCapo == heardMidi }
            .minByOrNull { abs(it - expectedString) }
        if (openOtherMatch != null) {
            return TutorDiagnosis(
                kind = TutorMistakeKind.WRONG_STRING,
                badgeText = localized("Nhầm D$openOtherMatch → gảy D$expectedString", "String $openOtherMatch → play $expectedString"),
                spokenHint = localized("Bạn vừa gảy dây $openOtherMatch, chuyển sang dây $expectedString nhé.", "You played string $openOtherMatch. Try string $expectedString."),
                problemString = openOtherMatch,
                problemFret = 0,
                targetString = expectedString,
                targetFret = expectedFret,
                problemFinger = expectedFinger
            )
        }

        if (expectedFret > 0) {
            val sameFretOtherMatch = (1..6)
                .filter { it != expectedString && tuning[6 - it] + safeCapo + expectedFret == heardMidi }
                .minByOrNull { abs(it - expectedString) }
            if (sameFretOtherMatch != null) {
                return TutorDiagnosis(
                    kind = TutorMistakeKind.WRONG_STRING,
                    badgeText = localized("Nhầm D$sameFretOtherMatch → gảy D$expectedString", "String $sameFretOtherMatch → play $expectedString"),
                    spokenHint = localized("Nhầm sang dây $sameFretOtherMatch rồi, đặt vào dây $expectedString nhé.", "You played string $sameFretOtherMatch. Move to string $expectedString."),
                    problemString = sameFretOtherMatch,
                    problemFret = expectedFret,
                    targetString = expectedString,
                    targetFret = expectedFret,
                    problemFinger = expectedFinger
                )
            }
        }

        // 4. Wrong fret on target string (including unpressed open string when fret > 0 expected)
        if (heardMidi in openExpectedMidi..(openExpectedMidi + 14)) {
            val heardRelativeFret = (heardMidi - openExpectedMidi).coerceAtLeast(0)
            val badge = if (heardRelativeFret == 0 && expectedFret > 0) {
                localized("D$expectedString đang buông → bấm P$expectedFret", "String $expectedString open → fret $expectedFret")
            } else {
                localized("Lệch ngăn D$expectedString: P$heardRelativeFret → P$expectedFret", "String $expectedString: fret $heardRelativeFret → $expectedFret")
            }
            val spoken = if (heardRelativeFret == 0 && expectedFret > 0) {
                localized("Dây $expectedString đang buông, bấm sát phím $expectedFret nhé.", "String $expectedString is open. Fret close to fret $expectedFret.")
            } else {
                localized("Lệch ngăn dây $expectedString, dời sang phím $expectedFret nhé.", "Move string $expectedString to fret $expectedFret.")
            }
            return TutorDiagnosis(
                kind = TutorMistakeKind.WRONG_FRET,
                badgeText = badge,
                spokenHint = spoken,
                problemString = expectedString,
                problemFret = heardRelativeFret,
                targetString = expectedString,
                targetFret = expectedFret,
                problemFinger = expectedFinger
            )
        }

        // 5. Fallback wrong string anywhere on fretboard (frets 0..12)
        val fallbackStringMatch = (1..6)
            .filter { it != expectedString }
            .mapNotNull { s ->
                val relFret = heardMidi - (tuning[6 - s] + safeCapo)
                if (relFret in 0..12) s to relFret else null
            }
            .minWithOrNull(compareBy<Pair<Int, Int>> { it.second }.thenBy { abs(it.first - expectedString) })
        if (fallbackStringMatch != null) {
            val (wrongStr, wrongFret) = fallbackStringMatch
            return TutorDiagnosis(
                kind = TutorMistakeKind.WRONG_STRING,
                badgeText = localized("Nhầm D$wrongStr → gảy D$expectedString", "String $wrongStr → play $expectedString"),
                spokenHint = localized("Nhầm dây $wrongStr rồi, gảy dây $expectedString phím $expectedFret nhé.", "You played string $wrongStr. Play string $expectedString at fret $expectedFret."),
                problemString = wrongStr,
                problemFret = wrongFret,
                targetString = expectedString,
                targetFret = expectedFret,
                problemFinger = expectedFinger
            )
        }

        return null
    }

    fun diagnoseChord(
        chordName: String?,
        frets: List<Int?>,
        fingers: List<Int> = emptyList(),
        capoFret: Int = 0,
        samples: FloatArray,
        sampleRate: Double,
        @Suppress("UNUSED_PARAMETER") reading: PitchReading? = null,
        allChords: List<ChordShape> = emptyList(),
        expectedStroke: String? = null,
        detectedStroke: String? = null,
        tuning: List<Int> = GuitarTuning.STANDARD.pitches,
        referenceA4: Int = 440
    ): ChordDiagnosisOutcome {
        val safeRef = referenceA4.coerceIn(435, 445)
        val safeCapo = capoFret.coerceIn(0, 12)
        val analysis = ChordRecognizer.analyzeWithNoteEnergies(
            samples = samples,
            sampleRate = sampleRate,
            reference = safeRef
        ) ?: return ChordDiagnosisOutcome(
            matched = false,
            score = 0.0f,
            stringStatuses = emptyMap(),
            diagnosis = null
        )

        val chroma = analysis.chroma
        val midiEnergies = analysis.midiEnergies
        val shiftedFrets = Hand3DPoseEngine.transposedFrets(frets, safeCapo)
        val targetPcs = ChordRecognizer.pitchClasses(shiftedFrets, tuning)
        val matchEval = ChordRecognizer.matches(
            chroma = chroma.bins,
            pitchClasses = targetPcs,
            threshold = CHORD_MATCH_THRESHOLD
        )
        val targetScore = matchEval.score

        // Count pitch-class occurrences across expected sounding strings so octave doubles
        // (e.g. C3 on D5·P3 and C4 on D2·P1 in C major) MUST verify via per-MIDI energy
        val pcCounts = HashMap<Int, Int>()
        val soundingMidis = HashSet<Int>()
        var firstSoundingString = 6
        var foundFirstSounding = false
        val stringCount = minOf(6, frets.size, tuning.size)
        for (idx in 0 until stringCount) {
            val relFret = frets[idx] ?: continue
            if (relFret < 0) continue
            val stringNum = 6 - idx
            if (!foundFirstSounding) {
                firstSoundingString = stringNum
                foundFirstSounding = true
            }
            val midi = tuning[idx] + relFret + safeCapo
            soundingMidis.add(midi)
            val pc = ((midi % 12) + 12) % 12
            pcCounts[pc] = (pcCounts[pc] ?: 0) + 1
        }

        val maxEnergy = maxOf(1e-6f, midiEnergies.values.maxOrNull() ?: 1.0f)
        val statuses = LinkedHashMap<Int, Boolean>()
        val soundingStatuses = LinkedHashMap<Int, Boolean>()
        var struckMutedString: Int? = null
        var struckMutedBestEnergy = 0.0f

        for (idx in 0 until stringCount) {
            val stringNum = 6 - idx
            val relFret = frets[idx]
            if (relFret == null) {
                val mutedMidi = tuning[idx] + safeCapo
                val mutedEnergy = if (mutedMidi in ChordRecognizer.MIDI_LOW..ChordRecognizer.MIDI_HIGH) {
                    (midiEnergies[mutedMidi] ?: 0.0f) / maxEnergy
                } else {
                    0.0f
                }
                val mutedPc = ((mutedMidi % 12) + 12) % 12
                val pcNotPlayedInChord = (pcCounts[mutedPc] ?: 0) == 0
                val triggered = mutedMidi in ChordRecognizer.MIDI_LOW..ChordRecognizer.MIDI_HIGH &&
                    !soundingMidis.contains(mutedMidi) &&
                    mutedEnergy > STRUCK_MUTED_BASS_ENERGY_THRESHOLD &&
                    (pcNotPlayedInChord || mutedMidi == tuning[0] + safeCapo)
                statuses[stringNum] = !triggered
                if (triggered && mutedEnergy > struckMutedBestEnergy) {
                    struckMutedBestEnergy = mutedEnergy
                    struckMutedString = stringNum
                }
            } else if (relFret >= 0) {
                val expectedMidi = tuning[idx] + relFret + safeCapo
                val pc = ((expectedMidi % 12) + 12) % 12
                val isUniquePc = (pcCounts[pc] ?: 0) <= 1
                val chromaBin = chroma.bins.getOrElse(pc) { 0.0f }
                val noteEnergy = if (expectedMidi in ChordRecognizer.MIDI_LOW..ChordRecognizer.MIDI_HIGH) {
                    (midiEnergies[expectedMidi] ?: 0.0f) / maxEnergy
                } else {
                    chromaBin
                }
                val isRinging = if (expectedMidi in ChordRecognizer.MIDI_LOW..ChordRecognizer.MIDI_HIGH) {
                    if (isUniquePc) {
                        noteEnergy >= STRING_RINGING_UNIQUE_ENERGY_THRESHOLD || chromaBin >= UNIQUE_PC_CHROMA_THRESHOLD
                    } else {
                        val octThreshold = if (expectedMidi < 50) {
                            STRING_RINGING_LOW_OCTAVE_THRESHOLD
                        } else {
                            STRING_RINGING_HIGH_OCTAVE_THRESHOLD
                        }
                        noteEnergy >= octThreshold
                    }
                } else {
                    chromaBin >= 0.18f
                }
                statuses[stringNum] = isRinging
                soundingStatuses[stringNum] = isRinging
            }
        }

        // 1. Confused neighbor chord (e.g. playing Am when C is expected)
        if (targetScore < WRONG_CHORD_TARGET_CEILING && allChords.isNotEmpty()) {
            val candidates = allChords
                .filter { it.name != chordName }
                .map { shape ->
                    val shifted = Hand3DPoseEngine.transposedFrets(shape.frets, safeCapo)
                    shape.name to ChordRecognizer.pitchClasses(shifted, tuning)
                }
            val bestOther = ChordRecognizer.bestMatch(
                chroma = chroma.binsList,
                candidates = candidates,
                threshold = WRONG_CHORD_CANDIDATE_FLOOR
            )
            if (bestOther != null && bestOther.score - targetScore >= WRONG_CHORD_MARGIN) {
                val otherShape = allChords.firstOrNull { it.name == bestOther.name }
                val (diffString, diffFret, diffFinger) = primaryChordDifference(
                    fromShape = otherShape,
                    targetFrets = frets,
                    targetFingers = fingers
                )
                val targetLabel = chordName?.takeIf { it.isNotBlank() } ?: localized("mẫu", "target")
                return ChordDiagnosisOutcome(
                    matched = false,
                    score = targetScore,
                    stringStatuses = statuses,
                    diagnosis = TutorDiagnosis(
                        kind = TutorMistakeKind.WRONG_CHORD,
                        badgeText = localized("Nghe ${bestOther.name} → đổi sang $targetLabel", "Heard ${bestOther.name} → play $targetLabel"),
                        spokenHint = localized("Đang nghe ra ${bestOther.name}, chuyển sang $targetLabel nhé.", "That sounds like ${bestOther.name}. Switch to $targetLabel."),
                        problemString = diffString,
                        targetString = diffString,
                        targetFret = diffFret,
                        problemFinger = diffFinger,
                        stringStatuses = statuses
                    )
                )
            }
        }

        val ringingCount = soundingStatuses.values.count { it }
        val expectedSoundingCount = soundingStatuses.size.coerceAtLeast(1)

        // 2. Struck muted × bass string (e.g. open D6 hit on D or C major)
        if (struckMutedString != null && (targetScore >= PARTIAL_CHORD_SCORE_FLOOR || ringingCount >= maxOf(2, expectedSoundingCount / 2))) {
            val badStr = struckMutedString
            val targetRootFret = if (firstSoundingString in 1..6) frets.getOrNull(6 - firstSoundingString) ?: 0 else 0
            val statusesWithMutedFault = LinkedHashMap(statuses).apply {
                put(badStr, false)
            }
            return ChordDiagnosisOutcome(
                matched = false,
                score = targetScore,
                stringStatuses = statusesWithMutedFault,
                diagnosis = TutorDiagnosis(
                    kind = TutorMistakeKind.STRUCK_MUTED_BASS,
                    badgeText = localized("Phạm D$badStr(×) · Quạt từ D$firstSoundingString", "Avoid D$badStr · Start D$firstSoundingString"),
                    spokenHint = localized("Phạm dây $badStr câm, quạt từ dây $firstSoundingString xuống nhé.", "Avoid muted string $badStr. Strum down from string $firstSoundingString."),
                    problemString = badStr,
                    problemFret = 0,
                    targetString = firstSoundingString,
                    targetFret = targetRootFret,
                    stringStatuses = statusesWithMutedFault
                )
            )
        }

        // 3. Missing / dead fretted string inside an attempted chord (e.g. D2·P1 muted in C major)
        data class DeadFrettedEntry(
            val stringNum: Int,
            val fret: Int,
            val finger: Int?,
            val energy: Float,
            val isUniquePc: Boolean
        )
        val deadFretted = ArrayList<DeadFrettedEntry>()
        for (idx in 0 until stringCount) {
            val relFret = frets[idx] ?: continue
            if (relFret <= 0) continue
            val stringNum = 6 - idx
            if (soundingStatuses[stringNum] == false) {
                val fg = fingers.getOrNull(idx)?.takeIf { it in 1..4 }
                val expectedMidi = tuning[idx] + relFret + safeCapo
                val pc = ((expectedMidi % 12) + 12) % 12
                val ne = (midiEnergies[expectedMidi] ?: 0.0f) / maxEnergy
                deadFretted.add(
                    DeadFrettedEntry(
                        stringNum = stringNum,
                        fret = relFret,
                        finger = fg,
                        energy = ne,
                        isUniquePc = (pcCounts[pc] ?: 0) <= 1
                    )
                )
            }
        }

        if (deadFretted.isNotEmpty() &&
            (targetScore >= PARTIAL_CHORD_SCORE_FLOOR || (ringingCount >= 2 && deadFretted.size <= 2))
        ) {
            val primaryDead = deadFretted.minWithOrNull { lhs, rhs ->
                when {
                    abs(lhs.energy - rhs.energy) > 0.025f -> lhs.energy.compareTo(rhs.energy)
                    lhs.isUniquePc != rhs.isUniquePc -> if (lhs.isUniquePc) -1 else 1
                    (lhs.finger != null) != (rhs.finger != null) -> if (lhs.finger != null) -1 else 1
                    else -> lhs.stringNum.compareTo(rhs.stringNum)
                }
            } ?: deadFretted.first()
            val fingerCircle = circledFinger(primaryDead.finger)
            val badge = if (fingerCircle.isNotEmpty()) {
                localized("Tịt D${primaryDead.stringNum}·P${primaryDead.fret} · Cong Ngón $fingerCircle", "Muted string ${primaryDead.stringNum}·F${primaryDead.fret} · Curve $fingerCircle")
            } else {
                localized("Tịt D${primaryDead.stringNum}·P${primaryDead.fret} · Bấm sát phím", "Muted string ${primaryDead.stringNum}·F${primaryDead.fret} · Fret closer")
            }
            val fingerWord = vietnameseFingerWord(primaryDead.finger)
            val spoken = localized("Tịt dây ${primaryDead.stringNum} phím ${primaryDead.fret}, dựng cong $fingerWord nhé.", "String ${primaryDead.stringNum} at fret ${primaryDead.fret} is muted. Curve your $fingerWord.")
            return ChordDiagnosisOutcome(
                matched = false,
                score = targetScore,
                stringStatuses = statuses,
                diagnosis = TutorDiagnosis(
                    kind = TutorMistakeKind.MUTED_CHORD_STRING,
                    badgeText = badge,
                    spokenHint = spoken,
                    problemString = primaryDead.stringNum,
                    problemFret = primaryDead.fret,
                    targetString = primaryDead.stringNum,
                    targetFret = primaryDead.fret,
                    problemFinger = primaryDead.finger,
                    stringStatuses = statuses
                )
            )
        }

        // 4. Clean chord tones matched — verify strum stroke direction if specified
        val resolvedDetectedStroke = (detectedStroke ?: chroma.detectedStroke)?.trim()?.lowercase()
        val resolvedExpectedStroke = expectedStroke?.trim()?.lowercase()
        if (matchEval.matched) {
            if ((resolvedExpectedStroke == "d" || resolvedExpectedStroke == "u") &&
                (resolvedDetectedStroke == "d" || resolvedDetectedStroke == "u") &&
                resolvedExpectedStroke != resolvedDetectedStroke
            ) {
                val isExpectingDown = resolvedExpectedStroke == "d"
                return ChordDiagnosisOutcome(
                    matched = true,
                    score = targetScore,
                    stringStatuses = statuses,
                    diagnosis = TutorDiagnosis(
                        kind = TutorMistakeKind.WRONG_STRUM_STROKE,
                        badgeText = if (isExpectingDown) {
                            localized("Ngược chiều · Quạt Xuống ↓", "Wrong direction · Strum down ↓")
                        } else {
                            localized("Ngược chiều · Quạt Lên ↑", "Wrong direction · Strum up ↑")
                        },
                        spokenHint = if (isExpectingDown) {
                            localized("Hợp âm đúng rồi, nhớ quạt xuống ở phách này nhé.", "The chord is right. Strum down on this beat.")
                        } else {
                            localized("Hợp âm đúng rồi, nhớ hất quạt lên nhé.", "The chord is right. Strum up on this beat.")
                        },
                        stringStatuses = statuses
                    )
                )
            }
            return ChordDiagnosisOutcome(
                matched = true,
                score = targetScore,
                stringStatuses = statuses,
                diagnosis = null
            )
        }

        return ChordDiagnosisOutcome(
            matched = false,
            score = targetScore,
            stringStatuses = statuses,
            diagnosis = null
        )
    }

    fun diagnosePlayAlongAttempt(
        track: PlayTrack,
        pendingNotes: List<PlayNote>,
        capoFret: Int = 0,
        timingOffsetMs: Double? = null,
        reading: PitchReading?,
        chroma: ChromaFrame?,
        samples: FloatArray? = null,
        sampleRate: Double = PracticeSound.SAMPLE_RATE,
        overlapProbability: Float? = null,
        allChords: List<ChordShape> = emptyList(),
        tuning: List<Int> = GuitarTuning.STANDARD.pitches,
        referenceA4: Int = 440
    ): TutorDiagnosis? {
        if (pendingNotes.isEmpty()) return null
        val firstNote = pendingNotes.first()
        val chordGroup = firstNote.chordId?.let { track.chords[it] }

        if (chordGroup != null || pendingNotes.size > 1) {
            val chordName = chordGroup?.name?.takeIf { it.isNotBlank() }
            val shape = chordName?.let { name -> allChords.firstOrNull { it.name == name } }
            val expectedStroke = chordGroup?.stroke ?: pendingNotes.firstNotNullOfOrNull { it.stroke }
            val frets: List<Int?>
            val fingers: List<Int>
            if (shape != null && (expectedStroke != null || pendingNotes.size >= 4)) {
                frets = shape.frets
                fingers = shape.fingers
            } else {
                val builtFrets = MutableList<Int?>(6) { null }
                val builtFingers = MutableList(6) { 0 }
                for (n in pendingNotes) {
                    if (n.string in 1..6) {
                        val idx = 6 - n.string
                        builtFrets[idx] = n.fret
                        builtFingers[idx] = n.finger ?: 0
                    }
                }
                frets = builtFrets
                fingers = builtFingers
            }

            if (samples != null && samples.size >= 256) {
                val outcome = diagnoseChord(
                    chordName = chordName,
                    frets = frets,
                    fingers = fingers,
                    capoFret = capoFret,
                    samples = samples,
                    sampleRate = sampleRate,
                    reading = reading,
                    allChords = allChords,
                    expectedStroke = expectedStroke,
                    detectedStroke = chroma?.detectedStroke,
                    tuning = tuning,
                    referenceA4 = referenceA4
                )
                if (outcome.diagnosis != null) return outcome.diagnosis
                if (outcome.matched) return diagnoseTimingDrift(timingOffsetMs)
                return null
            }

            // Lightweight chroma-only fallback if raw PCM window is unavailable
            if (chroma != null) {
                val safeCapo = capoFret.coerceIn(0, 12)
                val shiftedFrets = Hand3DPoseEngine.transposedFrets(frets, safeCapo)
                val targetPcs = ChordRecognizer.pitchClasses(shiftedFrets, tuning)
                val matchEval = ChordRecognizer.matches(chroma.bins, targetPcs, CHORD_MATCH_THRESHOLD)
                if (!matchEval.matched && matchEval.score < WRONG_CHORD_TARGET_CEILING && allChords.isNotEmpty()) {
                    val candidates = allChords
                        .filter { it.name != chordName }
                        .map { s ->
                            s.name to ChordRecognizer.pitchClasses(
                                Hand3DPoseEngine.transposedFrets(s.frets, safeCapo),
                                tuning
                            )
                        }
                    val bestOther = ChordRecognizer.bestMatch(chroma.binsList, candidates, WRONG_CHORD_CANDIDATE_FLOOR)
                    if (bestOther != null && bestOther.score - matchEval.score >= WRONG_CHORD_MARGIN) {
                        val otherShape = allChords.firstOrNull { it.name == bestOther.name }
                        val (diffStr, diffFret, diffFg) = primaryChordDifference(otherShape, frets, fingers)
                        val targetLabel = chordName ?: localized("mẫu", "target")
                        return TutorDiagnosis(
                            kind = TutorMistakeKind.WRONG_CHORD,
                            badgeText = localized("Nghe ${bestOther.name} → đổi sang $targetLabel", "Heard ${bestOther.name} → play $targetLabel"),
                            spokenHint = localized("Đang nghe ra ${bestOther.name}, chuyển sang $targetLabel nhé.", "That sounds like ${bestOther.name}. Switch to $targetLabel."),
                            problemString = diffStr,
                            targetString = diffStr,
                            targetFret = diffFret,
                            problemFinger = diffFg
                        )
                    }
                }
                if (matchEval.matched) {
                    val exp = expectedStroke?.trim()?.lowercase()
                    val det = chroma.detectedStroke?.trim()?.lowercase()
                    if ((exp == "d" || exp == "u") && (det == "d" || det == "u") && exp != det) {
                        val isDown = exp == "d"
                        return TutorDiagnosis(
                            kind = TutorMistakeKind.WRONG_STRUM_STROKE,
                            badgeText = if (isDown) localized("Ngược chiều · Quạt Xuống ↓", "Wrong direction · Strum down ↓") else localized("Ngược chiều · Quạt Lên ↑", "Wrong direction · Strum up ↑"),
                            spokenHint = if (isDown) localized("Nhớ quạt xuống ở phách này nhé.", "Strum down on this beat.") else localized("Nhớ hất quạt lên nhé.", "Strum up on this beat.")
                        )
                    }
                    return diagnoseTimingDrift(timingOffsetMs)
                }
            }
            return null
        }

        // Single-note PlayAlong event
        val noteDiag = diagnoseSingleNote(
            expectedString = firstNote.string,
            expectedFret = firstNote.fret,
            expectedFinger = firstNote.finger,
            capoFret = capoFret,
            reading = reading,
            overlapProbability = overlapProbability,
            tuning = tuning,
            referenceA4 = referenceA4
        )
        if (noteDiag != null) return noteDiag
        if (reading != null) return diagnoseTimingDrift(timingOffsetMs)
        return null
    }

    fun diagnoseTimingDrift(timingOffsetMs: Double?): TutorDiagnosis? {
        val offset = timingOffsetMs ?: return null
        return when {
            offset < TIMING_EARLY_THRESHOLD_MS - 1e-7 -> TutorDiagnosis(
                kind = TutorMistakeKind.TIMING_EARLY,
                badgeText = localized("Hơi sớm · Đợi đúng phách", "Early · Wait for the beat"),
                spokenHint = localized("Bạn gảy hơi sớm, lắng nghe phách trống nhé.", "You played a little early. Listen for the beat.")
            )
            offset > TIMING_LATE_THRESHOLD_MS + 1e-7 -> TutorDiagnosis(
                kind = TutorMistakeKind.TIMING_LATE,
                badgeText = localized("Hơi trễ · Bấm sẵn trước", "Late · Prepare earlier"),
                spokenHint = localized("Hơi trễ nhịp một chút, chuẩn bị ngón sớm hơn nhé.", "You played a little late. Prepare your fingers earlier.")
            )
            else -> null
        }
    }

    /**
     * Builds a deterministic, musically accurate diagnosis for QA visual inspection on emulators
     * without physical guitar audio input (`--es debug_tutor_demo <kind>`).
     */
    fun demoDiagnosis(
        kind: TutorMistakeKind,
        pose: Hand3DPose? = null,
        chordShape: ChordShape? = null
    ): TutorDiagnosis {
        val frets = chordShape?.frets ?: pose?.let { Hand3DPoseEngine.fretsForPose(it) } ?: listOf(null, 3, 2, 0, 1, 0)
        val fingers = chordShape?.fingers ?: buildList {
            for (idx in 0 until 6) {
                val st = pose?.stringStates?.getOrNull(idx)
                add(if (st is StringPluckState.Fretted) st.finger else 0)
            }
        }
        val chordName = chordShape?.name ?: pose?.chordName ?: "C"

        // Find primary fretted string (prefer finger 1 on D2·P1 if present, else first fretted string)
        var targetStr = 2
        var targetFret = 1
        var targetFinger = 1
        for (idx in frets.indices) {
            val f = frets[idx] ?: continue
            if (f > 0) {
                val s = 6 - idx
                val fg = fingers.getOrElse(idx) { 1 }.coerceIn(1, 4)
                targetStr = s
                targetFret = f
                targetFinger = fg
                if (fg == 1) break
            }
        }

        val cleanStatuses = LinkedHashMap<Int, Boolean>()
        var firstSounding = 5
        var foundFirst = false
        for (idx in 0 until minOf(6, frets.size)) {
            val f = frets[idx]
            val s = 6 - idx
            if (f != null && f >= 0) {
                if (!foundFirst) {
                    firstSounding = s
                    foundFirst = true
                }
                cleanStatuses[s] = true
            }
        }

        return when (kind) {
            TutorMistakeKind.MUTED_CHORD_STRING -> {
                val statuses = LinkedHashMap(cleanStatuses).apply { put(targetStr, false) }
                TutorDiagnosis(
                    kind = TutorMistakeKind.MUTED_CHORD_STRING,
                    badgeText = localized("Tịt D$targetStr·P$targetFret · Cong Ngón ${circledFinger(targetFinger)}", "Muted string $targetStr·F$targetFret · Curve ${circledFinger(targetFinger)}"),
                    spokenHint = localized("Tịt dây $targetStr phím $targetFret, dựng cong ${vietnameseFingerWord(targetFinger)} nhé.", "String $targetStr at fret $targetFret is muted. Curve your ${vietnameseFingerWord(targetFinger)}."),
                    problemString = targetStr,
                    targetString = targetStr,
                    targetFret = targetFret,
                    problemFinger = targetFinger,
                    stringStatuses = statuses
                )
            }
            TutorMistakeKind.STRUCK_MUTED_BASS -> {
                val mutedStr = frets.indexOfFirst { it == null }.takeIf { it >= 0 }?.let { 6 - it } ?: 6
                val statuses = LinkedHashMap(cleanStatuses).apply { put(mutedStr, false) }
                TutorDiagnosis(
                    kind = TutorMistakeKind.STRUCK_MUTED_BASS,
                    badgeText = localized("Phạm D$mutedStr(×) · Quạt từ D$firstSounding", "Avoid D$mutedStr · Start D$firstSounding"),
                    spokenHint = localized("Phạm dây $mutedStr câm, quạt từ dây $firstSounding xuống nhé.", "Avoid muted string $mutedStr. Strum down from string $firstSounding."),
                    problemString = mutedStr,
                    targetString = firstSounding,
                    stringStatuses = statuses
                )
            }
            TutorMistakeKind.WRONG_CHORD -> {
                val confused = if (chordName == "Am") "C" else "Am"
                TutorDiagnosis(
                    kind = TutorMistakeKind.WRONG_CHORD,
                    badgeText = localized("Nghe $confused → đổi sang $chordName", "Heard $confused → play $chordName"),
                    spokenHint = localized("Đang nghe ra $confused, chuyển sang $chordName nhé.", "That sounds like $confused. Switch to $chordName."),
                    problemString = targetStr,
                    targetString = targetStr,
                    targetFret = targetFret,
                    problemFinger = targetFinger,
                    stringStatuses = cleanStatuses
                )
            }
            TutorMistakeKind.WRONG_FRET -> TutorDiagnosis(
                kind = TutorMistakeKind.WRONG_FRET,
                badgeText = localized("D$targetStr đang buông → bấm P$targetFret", "String $targetStr open → fret $targetFret"),
                spokenHint = localized("Dây $targetStr đang buông, bấm sát phím $targetFret nhé.", "String $targetStr is open. Fret close to fret $targetFret."),
                problemString = targetStr,
                problemFret = 0,
                targetString = targetStr,
                targetFret = targetFret,
                problemFinger = targetFinger
            )
            TutorMistakeKind.WRONG_STRING -> {
                val wrongStr = if (targetStr < 6) targetStr + 1 else 5
                TutorDiagnosis(
                    kind = TutorMistakeKind.WRONG_STRING,
                    badgeText = localized("Nhầm D$wrongStr → gảy D$targetStr", "String $wrongStr → play $targetStr"),
                    spokenHint = localized("Nhầm sang dây $wrongStr rồi, gảy dây $targetStr nhé.", "You played string $wrongStr. Try string $targetStr."),
                    problemString = wrongStr,
                    problemFret = 0,
                    targetString = targetStr,
                    targetFret = targetFret,
                    problemFinger = targetFinger
                )
            }
            TutorMistakeKind.WRONG_STRUM_STROKE -> TutorDiagnosis(
                kind = TutorMistakeKind.WRONG_STRUM_STROKE,
                badgeText = localized("Ngược chiều · Quạt Xuống ↓", "Wrong direction · Strum down ↓"),
                spokenHint = localized("Hợp âm đúng rồi, nhớ quạt xuống ở phách này nhé.", "The chord is right. Strum down on this beat."),
                stringStatuses = cleanStatuses
            )
            TutorMistakeKind.OUT_OF_TUNE -> TutorDiagnosis(
                kind = TutorMistakeKind.OUT_OF_TUNE,
                badgeText = localized("D$targetStr hơi thấp (-42c)", "String $targetStr is flat (-42c)"),
                spokenHint = localized("Dây $targetStr hơi thấp, lên dây lại nhé.", "String $targetStr is flat. Tune it up slightly."),
                problemString = targetStr,
                problemFret = targetFret,
                targetString = targetStr,
                targetFret = targetFret
            )
            TutorMistakeKind.STRING_OVERLAP -> TutorDiagnosis(
                kind = TutorMistakeKind.STRING_OVERLAP,
                badgeText = localized("Dính dây bên · Ngắt ngón", "String overlap · Release finger"),
                spokenHint = localized("Tiếng dây cũ còn ngân, nhấc gọn ngón trước nhé.", "The previous string is still ringing. Release your finger cleanly."),
                problemString = targetStr,
                targetString = targetStr,
                targetFret = targetFret
            )
            TutorMistakeKind.TIMING_EARLY -> TutorDiagnosis(
                kind = TutorMistakeKind.TIMING_EARLY,
                badgeText = localized("Hơi sớm · Đợi đúng phách", "Early · Wait for the beat"),
                spokenHint = localized("Bạn gảy hơi sớm, lắng nghe phách trống nhé.", "You played a little early. Listen for the beat.")
            )
            TutorMistakeKind.TIMING_LATE -> TutorDiagnosis(
                kind = TutorMistakeKind.TIMING_LATE,
                badgeText = localized("Hơi trễ · Bấm sẵn trước", "Late · Prepare earlier"),
                spokenHint = localized("Hơi trễ nhịp một chút, chuẩn bị ngón sớm hơn nhé.", "You played a little late. Prepare your fingers earlier.")
            )
        }
    }

    private fun primaryChordDifference(
        fromShape: ChordShape?,
        targetFrets: List<Int?>,
        targetFingers: List<Int>
    ): Triple<Int?, Int?, Int?> {
        val count = minOf(6, targetFrets.size)
        for (idx in 0 until count) {
            val targetFret = targetFrets[idx]
            val fromFret = fromShape?.frets?.getOrNull(idx)
            if (targetFret != null && targetFret > 0 && targetFret != fromFret) {
                val stringNum = 6 - idx
                val finger = targetFingers.getOrNull(idx)?.takeIf { it in 1..4 }
                return Triple(stringNum, targetFret, finger)
            }
        }
        for (idx in 0 until count) {
            val targetFret = targetFrets[idx]
            if (targetFret != null && targetFret > 0) {
                val stringNum = 6 - idx
                val finger = targetFingers.getOrNull(idx)?.takeIf { it in 1..4 }
                return Triple(stringNum, targetFret, finger)
            }
        }
        return Triple(null, null, null)
    }
}
