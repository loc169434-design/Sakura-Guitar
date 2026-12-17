import Foundation

typealias ChordDefinition = ChordShape

enum TutorMistakeKind: String, Equatable, Sendable {
    case wrongFret          // Bấm lệch ngăn trên đúng dây
    case wrongString        // Gảy nhầm sang dây khác
    case mutedChordString   // Tịt / thiếu tiếng 1 dây bấm trong hợp âm
    case struckMutedBass    // Quạt phạm vào dây × (vd D6 trên C, Am, D, Dm)
    case wrongChord         // Bấm nhầm hợp âm khác (vd Am thay vì C)
    case stringOverlap      // Chạm dính nhiều dây ngân chồng khi gảy nốt đơn
    case outOfTune          // Dây đàn lệch cao độ (> 32 cent)
    case wrongStrumStroke   // Quạt ngược chiều ↓ / ↑
    case timingEarly        // Gảy sớm nhịp
    case timingLate         // Gảy trễ nhịp
}

struct TutorDiagnosis: Equatable, Sendable {
    let kind: TutorMistakeKind
    let badgeText: String           // Crisp US-clean chip (<= 6 words! e.g. "Tịt D2·P1 · Cong Ngón ①", "Nhầm D3 → gảy D4", "Phạm D6 (×) · Quạt từ D5")
    let spokenHint: String          // Short natural Vietnamese voice cue (<= 9 words, e.g. "Tịt dây hai phím một, dựng cong ngón trỏ nhé.")
    let problemString: Int?         // 1...6 offending string to highlight in coral
    let problemFret: Int?           // Heard wrong fret on fretboard
    let targetString: Int?          // 1...6 expected target string (emerald)
    let targetFret: Int?            // Expected target fret
    let problemFinger: Int?         // 1...4 finger to pulse on 3D Hand / Chord Diagram
    let stringStatuses: [Int: Bool] // Per-string (1...6) ringing verification map

    init(
        kind: TutorMistakeKind,
        badgeText: String,
        spokenHint: String,
        problemString: Int? = nil,
        problemFret: Int? = nil,
        targetString: Int? = nil,
        targetFret: Int? = nil,
        problemFinger: Int? = nil,
        stringStatuses: [Int: Bool] = [:]
    ) {
        self.kind = kind
        self.badgeText = badgeText
        self.spokenHint = spokenHint
        self.problemString = problemString
        self.problemFret = problemFret
        self.targetString = targetString
        self.targetFret = targetFret
        self.problemFinger = problemFinger
        self.stringStatuses = stringStatuses
    }
}

enum LiveTutorEngine {
    static let timingEarlyThresholdMs = -110.0
    static let timingLateThresholdMs = 130.0

    static func hasTimingDrift(_ offset: Double) -> Bool {
        offset.isFinite && (offset < timingEarlyThresholdMs - 1e-7 || offset > timingLateThresholdMs + 1e-7)
    }

    static func circledFinger(_ finger: Int) -> String {
        switch finger {
        case 1: "①"
        case 2: "②"
        case 3: "③"
        case 4: "④"
        default: "\(finger)"
        }
    }

    private static func vietnameseNumber(_ n: Int) -> String {
        switch n {
        case 0: "không"
        case 1: "một"
        case 2: "hai"
        case 3: "ba"
        case 4: "bốn"
        case 5: "năm"
        case 6: "sáu"
        default: "\(n)"
        }
    }

    private static func fingerSpokenName(_ finger: Int) -> String {
        switch finger {
        case 1: "trỏ"
        case 2: "giữa"
        case 3: "áp út"
        case 4: "út"
        default: "\(finger)"
        }
    }

    static func diagnoseSingleNote(
        expectedString: Int,
        expectedFret: Int,
        expectedFinger: Int? = nil,
        capoFret: Int = 0,
        reading: PitchReading?,
        overlapProbability: Float? = nil,
        tuning: [Int] = Tuning.standard.pitches,
        referenceA4: Int = 440
    ) -> TutorDiagnosis? {
        guard let reading,
              reading.frequency.isFinite,
              reading.frequency > 25.0,
              (1...6).contains(expectedString),
              expectedFret >= 0,
              tuning.count >= 6 else {
            return nil
        }

        let shift = max(0, min(12, capoFret))
        let expectedIdx = 6 - expectedString
        let openExpectedMidi = tuning[expectedIdx]
        let expectedMidi = openExpectedMidi + expectedFret + shift
        let targetFreq = Pitch.frequency(expectedMidi, reference: referenceA4)
        let heardMidi = Pitch.midi(reading.frequency, reference: referenceA4)
        let centsFromExpected = Pitch.cents(reading.frequency, from: targetFreq)
        let overlap = overlapProbability ?? 0

        // Clean single-note hit
        if heardMidi == expectedMidi && abs(centsFromExpected) <= 32.0 && overlap < 0.70 {
            return nil
        }

        // Exact MIDI match with tuning drift or multi-string overlap bleed
        if heardMidi == expectedMidi {
            if abs(centsFromExpected) > 32.0 {
                let rounded = Int(centsFromExpected.rounded())
                let badge = rounded < 0
                    ? "D\(expectedString) hơi thấp (\(rounded)c)"
                    : "D\(expectedString) hơi cao (+\(rounded)c)"
                let spoken = rounded < 0
                    ? "Dây \(vietnameseNumber(expectedString)) hơi thấp, lên dây chút nhé."
                    : "Dây \(vietnameseNumber(expectedString)) hơi cao, hạ dây chút nhé."
                return TutorDiagnosis(
                    kind: .outOfTune,
                    badgeText: badge,
                    spokenHint: spoken,
                    problemString: expectedString,
                    problemFret: expectedFret,
                    targetString: expectedString,
                    targetFret: expectedFret,
                    problemFinger: expectedFinger,
                    stringStatuses: [expectedString: false]
                )
            }
            if overlap >= 0.70 {
                return TutorDiagnosis(
                    kind: .stringOverlap,
                    badgeText: "Dính dây bên · Ngắt gọn ngón cũ",
                    spokenHint: "Nhiều dây ngân chồng, ngắt gọn dây cũ nhé.",
                    problemString: expectedString,
                    problemFret: expectedFret,
                    targetString: expectedString,
                    targetFret: expectedFret,
                    problemFinger: expectedFinger,
                    stringStatuses: [expectedString: true]
                )
            }
        }

        // 1. Wrong String: check open pitch of another string s != expectedString first, then same fret on neighbor string
        let otherStrings = (1...6)
            .filter { $0 != expectedString }
            .sorted { abs($0 - expectedString) < abs($1 - expectedString) }

        for s in otherStrings {
            let openPitch = tuning[6 - s] + shift
            if heardMidi == openPitch {
                return TutorDiagnosis(
                    kind: .wrongString,
                    badgeText: "Nhầm D\(s) → gảy D\(expectedString)",
                    spokenHint: "Gảy nhầm dây \(vietnameseNumber(s)), chuyển sang dây \(vietnameseNumber(expectedString)) nhé.",
                    problemString: s,
                    problemFret: 0,
                    targetString: expectedString,
                    targetFret: expectedFret,
                    problemFinger: expectedFinger,
                    stringStatuses: [s: false, expectedString: false]
                )
            }
        }

        if expectedFret > 0 {
            for s in otherStrings {
                let sameFretPitch = tuning[6 - s] + expectedFret + shift
                if heardMidi == sameFretPitch {
                    return TutorDiagnosis(
                        kind: .wrongString,
                        badgeText: "Nhầm D\(s) → gảy D\(expectedString)",
                        spokenHint: "Gảy nhầm dây \(vietnameseNumber(s)), chuyển sang dây \(vietnameseNumber(expectedString)) nhé.",
                        problemString: s,
                        problemFret: expectedFret,
                        targetString: expectedString,
                        targetFret: expectedFret,
                        problemFinger: expectedFinger,
                        stringStatuses: [s: false, expectedString: false]
                    )
                }
            }
        }

        // Nearby string overlap check when overlapping ring shifts dominant fundamental slightly
        if overlap >= 0.70 && abs(heardMidi - expectedMidi) <= 2 {
            return TutorDiagnosis(
                kind: .stringOverlap,
                badgeText: "Dính dây bên · Ngắt gọn ngón cũ",
                spokenHint: "Nhiều dây ngân chồng, ngắt gọn dây cũ nhé.",
                problemString: expectedString,
                problemFret: expectedFret,
                targetString: expectedString,
                targetFret: expectedFret,
                problemFinger: expectedFinger,
                stringStatuses: [expectedString: false]
            )
        }

        // 2. Wrong Fret on Target String
        let minTargetMidi = openExpectedMidi + shift
        let maxTargetMidi = minTargetMidi + 14
        if heardMidi >= minTargetMidi && heardMidi <= maxTargetMidi {
            let heardRelativeFret = max(0, heardMidi - minTargetMidi)
            let badge: String
            let spoken: String
            if heardRelativeFret == 0 && expectedFret > 0 {
                badge = "D\(expectedString) đang buông → bấm P\(expectedFret)"
                spoken = "Dây \(vietnameseNumber(expectedString)) đang buông, bấm phím \(vietnameseNumber(expectedFret)) nhé."
            } else {
                badge = "Lệch ngăn D\(expectedString): P\(heardRelativeFret) → P\(expectedFret)"
                spoken = "Lệch ngăn dây \(vietnameseNumber(expectedString)), bấm sang phím \(vietnameseNumber(expectedFret)) nhé."
            }
            return TutorDiagnosis(
                kind: .wrongFret,
                badgeText: badge,
                spokenHint: spoken,
                problemString: expectedString,
                problemFret: heardRelativeFret,
                targetString: expectedString,
                targetFret: expectedFret,
                problemFinger: expectedFinger,
                stringStatuses: [expectedString: false]
            )
        }

        // 3. Fallback: pitch falls on a different string's register outside expectedString's range
        var bestFallback: (string: Int, fret: Int)?
        for s in otherStrings {
            let relFret = heardMidi - (tuning[6 - s] + shift)
            if (0...14).contains(relFret) {
                if let current = bestFallback {
                    if relFret < current.fret {
                        bestFallback = (s, relFret)
                    }
                } else {
                    bestFallback = (s, relFret)
                }
            }
        }
        if let fallback = bestFallback {
            return TutorDiagnosis(
                kind: .wrongString,
                badgeText: "Nhầm D\(fallback.string) → gảy D\(expectedString)",
                spokenHint: "Gảy nhầm dây \(vietnameseNumber(fallback.string)), chuyển sang dây \(vietnameseNumber(expectedString)) nhé.",
                problemString: fallback.string,
                problemFret: fallback.fret,
                targetString: expectedString,
                targetFret: expectedFret,
                problemFinger: expectedFinger,
                stringStatuses: [fallback.string: false, expectedString: false]
            )
        }

        return nil
    }

    static func diagnoseChord(
        chordName: String?,
        frets: [Int?],
        fingers: [Int] = [],
        capoFret: Int = 0,
        samples: [Float],
        sampleRate: Double,
        reading: PitchReading? = nil,
        allChords: [ChordDefinition] = [],
        expectedStroke: String? = nil,
        detectedStroke: String? = nil,
        referenceA4: Int = 440
    ) -> (matched: Bool, score: Float, stringStatuses: [Int: Bool], diagnosis: TutorDiagnosis?) {
        let tuning = Tuning.standard.pitches
        let shift = max(0, min(12, capoFret))
        guard frets.count >= 6,
              let analysis = ChordRecognizer.analyzeNoteEnergies(
                  samples: samples,
                  sampleRate: sampleRate,
                  reference: referenceA4
              ) else {
            return (false, 0, [:], nil)
        }

        let chroma = analysis.chroma
        let midiEnergies = analysis.midiEnergies
        let maxEnergy = max(1e-6, midiEnergies.values.max() ?? 1.0)

        let clippedFrets = Array(frets.prefix(6))
        let shiftedFrets = Hand3DPoseEngine.transposedFrets(clippedFrets, capoFret: shift)
        let targetPCs = ChordRecognizer.pitchClasses(frets: shiftedFrets, tuning: tuning)
        guard !targetPCs.isEmpty else {
            return (false, 0, [:], nil)
        }

        let targetScore = ChordRecognizer.score(chroma: chroma.bins, pitchClasses: targetPCs)

        // Highest-numbered (lowest-pitched) non-muted string where strumming should begin (e.g. D5 for C/Am, D4 for D/Dm)
        let firstSoundingString: Int = (0..<6).compactMap { idx in
            clippedFrets[idx] != nil ? (6 - idx) : nil
        }.first ?? 6

        // Count pitch-class occurrences among sounding strings to distinguish unique tones vs octave doublings
        var pcCounts: [Int: Int] = [:]
        var soundingMidis = Set<Int>()
        for idx in 0..<6 {
            guard let f = clippedFrets[idx], f >= 0 else { continue }
            let m = tuning[idx] + f + shift
            soundingMidis.insert(m)
            let pc = (m % 12 + 12) % 12
            pcCounts[pc, default: 0] += 1
        }

        // Build per-string (1...6) ringing verification map
        var stringStatuses: [Int: Bool] = [:]
        var ringingSoundingCount = 0
        var deadFrettedCandidates: [(stringNum: Int, fret: Int, finger: Int, energy: Float, isUniquePC: Bool)] = []

        for idx in 0..<6 {
            let stringNum = 6 - idx
            if let f = clippedFrets[idx], f >= 0 {
                let expectedMidi = tuning[idx] + f + shift
                let pc = (expectedMidi % 12 + 12) % 12
                let isUniquePC = (pcCounts[pc] ?? 0) <= 1
                let pcEnergy = chroma.bins[pc]
                let noteEnergy: Float = if (40...76).contains(expectedMidi) {
                    (midiEnergies[expectedMidi] ?? 0) / maxEnergy
                } else {
                    pcEnergy
                }

                let isRinging: Bool
                if (40...76).contains(expectedMidi) {
                    if isUniquePC {
                        isRinging = noteEnergy >= 0.08 || pcEnergy >= 0.24
                    } else {
                        // Octave-doubled string: must verify per-MIDI partial energy rather than shared pitch class
                        let threshold: Float = expectedMidi < 50 ? 0.115 : 0.085
                        isRinging = noteEnergy >= threshold
                    }
                } else {
                    isRinging = pcEnergy >= 0.18
                }

                stringStatuses[stringNum] = isRinging
                if isRinging {
                    ringingSoundingCount += 1
                } else if f > 0 {
                    let fg = idx < fingers.count ? fingers[idx] : 0
                    deadFrettedCandidates.append((stringNum, f, fg, noteEnergy, isUniquePC))
                }
            } else {
                let mutedMidi = tuning[idx] + shift
                let mutedNorm = (40...76).contains(mutedMidi) ? ((midiEnergies[mutedMidi] ?? 0) / maxEnergy) : 0
                stringStatuses[stringNum] = mutedNorm <= 0.34
            }
        }

        // 1. Confused Neighbor Chord (check before struckMutedBass when overall target chord clearly fails < 0.54,
        //    so playing Em/G instead of C/D diagnoses wrongChord rather than just D6 bass!)
        if targetScore < 0.54 && !allChords.isEmpty {
            let candidates: [(name: String, pitchClasses: Set<Int>)] = allChords.map { shape in
                let shifted = Hand3DPoseEngine.transposedFrets(shape.frets, capoFret: shift)
                return (shape.name, ChordRecognizer.pitchClasses(frets: shifted, tuning: tuning))
            }
            if let best = ChordRecognizer.bestMatch(chroma: chroma.bins, candidates: candidates, threshold: 0.58),
               best.name != chordName,
               best.score - targetScore >= 0.10,
               let otherShape = allChords.first(where: { $0.name == best.name }) {
                let diff = primaryDifferingStep(
                    targetFrets: clippedFrets,
                    targetFingers: fingers,
                    otherFrets: otherShape.frets
                )
                let targetLabel = (chordName?.isEmpty == false) ? chordName! : "hợp âm đúng"
                return (
                    false,
                    targetScore,
                    stringStatuses,
                    TutorDiagnosis(
                        kind: .wrongChord,
                        badgeText: "Nghe ra \(otherShape.name) → đổi sang \(targetLabel)",
                        spokenHint: "Đang nghe ra \(otherShape.name), đổi sang \(targetLabel) nhé.",
                        problemString: diff.string,
                        problemFret: diff.otherFret,
                        targetString: diff.string,
                        targetFret: diff.targetFret,
                        problemFinger: diff.finger,
                        stringStatuses: stringStatuses
                    )
                )
            }
        }

        // 2. Struck Muted Bass (× string ringing strongly, e.g. D6 on C, Am, D, Dm or D5 on D, Dm)
        for idx in 0..<6 where clippedFrets[idx] == nil {
            let stringNum = 6 - idx
            let mutedMidi = tuning[idx] + shift
            guard (40...76).contains(mutedMidi), !soundingMidis.contains(mutedMidi) else { continue }
            let mutedNorm = (midiEnergies[mutedMidi] ?? 0) / maxEnergy
            let mutedPC = (mutedMidi % 12 + 12) % 12
            let pcNotPlayedInChord = (pcCounts[mutedPC] ?? 0) == 0
            // Trigger when open muted bass string energy exceeds 0.34 * maxEnergy
            // (valid both when pitch class is foreign, e.g. D6=E2 on D/Am, and when open D6=E2 itself rings on C!)
            if mutedNorm > 0.34 && (pcNotPlayedInChord || mutedMidi == tuning[0] + shift) {
                stringStatuses[stringNum] = false
                let targetRootFret = (1...6).contains(firstSoundingString) ? clippedFrets[6 - firstSoundingString] : nil
                return (
                    false,
                    targetScore,
                    stringStatuses,
                    TutorDiagnosis(
                        kind: .struckMutedBass,
                        badgeText: "Phạm D\(stringNum) (×) · Quạt từ D\(firstSoundingString)",
                        spokenHint: "Phạm dây \(vietnameseNumber(stringNum)), quạt từ dây \(vietnameseNumber(firstSoundingString)) xuống nhé.",
                        problemString: stringNum,
                        problemFret: 0,
                        targetString: firstSoundingString,
                        targetFret: targetRootFret ?? 0,
                        problemFinger: nil,
                        stringStatuses: stringStatuses
                    )
                )
            }
        }

        // 3. Missing / Muted Fingered String inside the chord
        if !deadFrettedCandidates.isEmpty && (targetScore >= 0.30 || (ringingSoundingCount >= 2 && deadFrettedCandidates.count <= 2)) {
            let primaryDead = deadFrettedCandidates.min { lhs, rhs in
                if abs(lhs.energy - rhs.energy) > 0.025 {
                    return lhs.energy < rhs.energy
                }
                if lhs.isUniquePC != rhs.isUniquePC {
                    return lhs.isUniquePC && !rhs.isUniquePC
                }
                return lhs.stringNum < rhs.stringNum
            }!
            let fg = (1...4).contains(primaryDead.finger) ? primaryDead.finger : nil
            let badge: String
            let spoken: String
            if let fg {
                badge = "Tịt D\(primaryDead.stringNum)·P\(primaryDead.fret) · Cong Ngón \(circledFinger(fg))"
                spoken = "Tịt dây \(vietnameseNumber(primaryDead.stringNum)) phím \(vietnameseNumber(primaryDead.fret)), dựng cong ngón \(fingerSpokenName(fg)) nhé."
            } else {
                badge = "Tịt D\(primaryDead.stringNum)·P\(primaryDead.fret) · Bấm sát phím"
                spoken = "Tịt dây \(vietnameseNumber(primaryDead.stringNum)) phím \(vietnameseNumber(primaryDead.fret)), bấm sát thanh phím nhé."
            }
            return (
                false,
                targetScore,
                stringStatuses,
                TutorDiagnosis(
                    kind: .mutedChordString,
                    badgeText: badge,
                    spokenHint: spoken,
                    problemString: primaryDead.stringNum,
                    problemFret: primaryDead.fret,
                    targetString: primaryDead.stringNum,
                    targetFret: primaryDead.fret,
                    problemFinger: fg,
                    stringStatuses: stringStatuses
                )
            )
        }

        // 4. Overall Chord Match + Strum Direction Check
        let matched = targetScore >= 0.50
        if matched {
            let exp = expectedStroke?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let det = (detectedStroke ?? chroma.detectedStroke)?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if let exp, (exp == "d" || exp == "u"),
               let det, (det == "d" || det == "u"),
               exp != det {
                let badge = exp == "d" ? "Ngược chiều · Quạt Xuống ↓" : "Ngược chiều · Quạt Lên ↑"
                let spoken = exp == "d" ? "Hợp âm đúng rồi, quạt xuống ở phách này nhé." : "Hợp âm đúng rồi, quạt lên ở phách này nhé."
                return (
                    true,
                    targetScore,
                    stringStatuses,
                    TutorDiagnosis(
                        kind: .wrongStrumStroke,
                        badgeText: badge,
                        spokenHint: spoken,
                        problemString: nil,
                        problemFret: nil,
                        targetString: firstSoundingString,
                        targetFret: nil,
                        problemFinger: nil,
                        stringStatuses: stringStatuses
                    )
                )
            }
            return (true, targetScore, stringStatuses, nil)
        }

        return (false, targetScore, stringStatuses, nil)
    }

    static func diagnosePlayAlongAttempt(
        track: PlayTrack,
        pendingNotes: [PlayNote],
        capoFret: Int = 0,
        timingOffsetMs: Double? = nil,
        reading: PitchReading?,
        chroma: ChromaFrame?,
        samples: [Float]? = nil,
        sampleRate: Double = 44_100,
        overlapProbability: Float? = nil,
        allChords: [ChordDefinition] = [],
        referenceA4: Int = 440
    ) -> TutorDiagnosis? {
        guard let firstNote = pendingNotes.first else { return nil }
        let shift = max(0, min(12, capoFret))

        // Multi-note / Chord Group event
        if pendingNotes.count > 1 || firstNote.chordID != nil {
            let group = firstNote.chordID.flatMap { track.chords[$0] }
            let chordName = (group?.name.isEmpty == false) ? group?.name : nil
            let matchedShape = chordName.flatMap { name in allChords.first { $0.name == name } }
            let expectedStroke = group?.stroke ?? firstNote.stroke

            var frets = [Int?](repeating: nil, count: 6)
            var fingers = [Int](repeating: 0, count: 6)

            if let shape = matchedShape, (expectedStroke != nil || pendingNotes.count >= 4) {
                frets = Array(shape.frets.prefix(6))
                fingers = Array(shape.fingers.prefix(6))
                if fingers.count < 6 {
                    fingers.append(contentsOf: repeatElement(0, count: 6 - fingers.count))
                }
            } else {
                for n in pendingNotes where (1...6).contains(n.string) {
                    let idx = 6 - n.string
                    frets[idx] = n.fret
                    fingers[idx] = n.finger ?? 0
                }
            }

            if let samples, samples.count >= 256 {
                let evaluation = diagnoseChord(
                    chordName: chordName,
                    frets: frets,
                    fingers: fingers,
                    capoFret: shift,
                    samples: samples,
                    sampleRate: sampleRate,
                    reading: reading,
                    allChords: allChords,
                    expectedStroke: expectedStroke,
                    detectedStroke: chroma?.detectedStroke,
                    referenceA4: referenceA4
                )
                if let diag = evaluation.diagnosis {
                    return diag
                }
                if evaluation.matched {
                    return diagnoseTimingDrift(
                        timingOffsetMs: timingOffsetMs,
                        targetString: firstNote.string,
                        targetFret: firstNote.fret
                    )
                }
                return nil
            }

            // Chroma-only fallback when raw PCM samples aren't available
            if let chroma {
                let basePCs = group?.pitchClasses ?? Set(pendingNotes.map { (($0.midi % 12) + 12) % 12 })
                let expectedPCs = Hand3DPoseEngine.transposedPitchClasses(basePCs, capoFret: shift)
                let match = ChordRecognizer.matches(chroma: chroma.bins, pitchClasses: expectedPCs, threshold: 0.48)
                if !match.matched && !allChords.isEmpty {
                    let tuning = Tuning.standard.pitches
                    let candidates: [(name: String, pitchClasses: Set<Int>)] = allChords.map { shape in
                        let shifted = Hand3DPoseEngine.transposedFrets(shape.frets, capoFret: shift)
                        return (shape.name, ChordRecognizer.pitchClasses(frets: shifted, tuning: tuning))
                    }
                    if let best = ChordRecognizer.bestMatch(chroma: chroma.bins, candidates: candidates, threshold: 0.58),
                       best.name != chordName,
                       best.score - match.score >= 0.10,
                       let otherShape = allChords.first(where: { $0.name == best.name }) {
                        let diff = primaryDifferingStep(targetFrets: frets, targetFingers: fingers, otherFrets: otherShape.frets)
                        let targetLabel = chordName ?? "hợp âm đúng"
                        return TutorDiagnosis(
                            kind: .wrongChord,
                            badgeText: "Nghe ra \(otherShape.name) → đổi sang \(targetLabel)",
                            spokenHint: "Đang nghe ra \(otherShape.name), đổi sang \(targetLabel) nhé.",
                            problemString: diff.string,
                            problemFret: diff.otherFret,
                            targetString: diff.string,
                            targetFret: diff.targetFret,
                            problemFinger: diff.finger
                        )
                    }
                    return nil
                }

                if match.matched {
                    let exp = expectedStroke?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    let det = chroma.detectedStroke?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                    if let exp, (exp == "d" || exp == "u"),
                       let det, (det == "d" || det == "u"),
                       exp != det {
                        let badge = exp == "d" ? "Ngược chiều · Quạt Xuống ↓" : "Ngược chiều · Quạt Lên ↑"
                        let spoken = exp == "d" ? "Hợp âm đúng rồi, quạt xuống ở phách này nhé." : "Hợp âm đúng rồi, quạt lên ở phách này nhé."
                        return TutorDiagnosis(
                            kind: .wrongStrumStroke,
                            badgeText: badge,
                            spokenHint: spoken,
                            targetString: firstNote.string
                        )
                    }
                    return diagnoseTimingDrift(
                        timingOffsetMs: timingOffsetMs,
                        targetString: firstNote.string,
                        targetFret: firstNote.fret
                    )
                }
            }
            return nil
        }

        // Single-note event
        var inferredTuning = Tuning.standard.pitches
        if (1...6).contains(firstNote.string) {
            inferredTuning[6 - firstNote.string] = firstNote.midi - firstNote.fret
        }
        if let pitchDiag = diagnoseSingleNote(
            expectedString: firstNote.string,
            expectedFret: firstNote.fret,
            expectedFinger: firstNote.finger,
            capoFret: shift,
            reading: reading,
            overlapProbability: overlapProbability,
            tuning: inferredTuning,
            referenceA4: referenceA4
        ) {
            return pitchDiag
        }

        if reading != nil {
            return diagnoseTimingDrift(
                timingOffsetMs: timingOffsetMs,
                targetString: firstNote.string,
                targetFret: firstNote.fret
            )
        }
        return nil
    }

    private static func diagnoseTimingDrift(
        timingOffsetMs: Double?,
        targetString: Int?,
        targetFret: Int?
    ) -> TutorDiagnosis? {
        guard let offset = timingOffsetMs, offset.isFinite else { return nil }
        if offset < timingEarlyThresholdMs - 1e-7 {
            let ms = Int(abs(offset).rounded())
            return TutorDiagnosis(
                kind: .timingEarly,
                badgeText: "Hơi sớm (-\(ms)ms) · Đợi phách",
                spokenHint: "Bạn vào hơi sớm, đợi đúng phách gõ nhé.",
                targetString: targetString,
                targetFret: targetFret
            )
        }
        if offset > timingLateThresholdMs + 1e-7 {
            let ms = Int(offset.rounded())
            return TutorDiagnosis(
                kind: .timingLate,
                badgeText: "Hơi trễ (+\(ms)ms) · Bám nhịp",
                spokenHint: "Hơi trễ nhịp, chuẩn bị ngón sớm hơn nhé.",
                targetString: targetString,
                targetFret: targetFret
            )
        }
        return nil
    }

    private static func primaryDifferingStep(
        targetFrets: [Int?],
        targetFingers: [Int],
        otherFrets: [Int?]
    ) -> (string: Int?, targetFret: Int?, otherFret: Int?, finger: Int?) {
        // Prefer a string where the target chord requires pressing a fretted note (f > 0) that differs from other
        for idx in 0..<min(6, targetFrets.count, otherFrets.count) {
            if let tf = targetFrets[idx], tf > 0, targetFrets[idx] != otherFrets[idx] {
                let fg = idx < targetFingers.count && (1...4).contains(targetFingers[idx]) ? targetFingers[idx] : nil
                return (6 - idx, tf, otherFrets[idx], fg)
            }
        }
        // Fallback to any differing string
        for idx in 0..<min(6, targetFrets.count, otherFrets.count) where targetFrets[idx] != otherFrets[idx] {
            let fg = idx < targetFingers.count && (1...4).contains(targetFingers[idx]) ? targetFingers[idx] : nil
            return (6 - idx, targetFrets[idx], otherFrets[idx], fg)
        }
        return (nil, nil, nil, nil)
    }
}
