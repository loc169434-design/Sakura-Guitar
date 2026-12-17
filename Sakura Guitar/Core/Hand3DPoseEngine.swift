import Foundation
import simd

struct Point3D: Equatable, Hashable {
    let x: Double
    let y: Double
    let z: Double

    static let zero = Point3D(x: 0, y: 0, z: 0)
}

enum StringPluckState: Equatable, Hashable {
    case muted
    case open
    case fretted(fret: Int, finger: Int)
}

struct FingerPlacementStep: Equatable, Hashable, Identifiable {
    let id: Int
    let finger: Int
    let fingerName: String
    let string: Int
    let fret: Int
    let isBarre: Bool
    let barreStringRange: ClosedRange<Int>?
    let instruction: String
}

struct FingerJointChain: Equatable, Hashable {
    let finger: Int
    let isActive: Bool
    let isBarre: Bool
    let targetString: Int?
    let targetFret: Int?
    let mcp: Point3D
    let pip: Point3D
    let dip: Point3D
    let tip: Point3D
}

struct Hand3DPose: Equatable, Hashable {
    let title: String
    let subtitle: String
    let chordName: String?
    let gripLookupKey: String?
    let steps: [FingerPlacementStep]
    let stringStates: [StringPluckState]
    let thumbNormalizedFret: Double
    let thumbVerticalOffset: Double
    let focusFretRange: ClosedRange<Int>
    let hoveringJoints: [Int: FingerJointChain]
    let pressedJoints: [Int: FingerJointChain]

    func jointChain(for finger: Int, pressedFingers: Set<Int>) -> FingerJointChain? {
        if pressedFingers.contains(finger) {
            return pressedJoints[finger]
        }
        return hoveringJoints[finger]
    }

    func resolvedRigSnapshot(in rig: GuitarHandRigAsset) -> RigPoseSnapshot? {
        if let chordName, let exactChord = rig.chordPoses[chordName] {
            return exactChord
        } else if let key = gripLookupKey, let exactGrip = rig.gripPoses[key] {
            return exactGrip
        } else if let primary = steps.first {
            let pFret = min(9, max(1, primary.fret))
            let pFinger = max(1, min(4, primary.finger))
            if let base = rig.gripPoses["\(primary.string):\(pFret):\(pFinger)"] ?? rig.chordPoses["open_idle"] {
                var pressed = base.pressedBoneOrientations
                var hover = base.hoverBoneOrientations
                var targets = base.fingerTargets
                let baseArmX = base.armaturePosition.first ?? 0

                for step in steps {
                    let fg = max(1, min(4, step.finger))
                    let fr = min(9, max(1, step.fret))
                    guard let single = rig.gripPoses["\(step.string):\(fr):\(fg)"] else { continue }
                    if let target = single.fingerTargets["\(fg)"] {
                        targets["\(fg)"] = target
                    }
                    let singleArmX = single.armaturePosition.first ?? baseArmX
                    if abs(singleArmX - baseArmX) <= 0.6 {
                        for bone in rig.bones where bone.fingerGroup == fg {
                            let idx = bone.index
                            if idx >= 0 && idx < single.pressedBoneOrientations.count && idx < pressed.count {
                                pressed[idx] = single.pressedBoneOrientations[idx]
                            }
                            if idx >= 0 && idx < single.hoverBoneOrientations.count && idx < hover.count {
                                hover[idx] = single.hoverBoneOrientations[idx]
                            }
                        }
                    }
                }

                return RigPoseSnapshot(
                    armaturePosition: base.armaturePosition,
                    armatureOrientation: base.armatureOrientation,
                    pressedBoneOrientations: pressed,
                    hoverBoneOrientations: hover,
                    fingerTargets: targets
                )
            } else {
                return rig.chordPoses["open_idle"]
            }
        } else {
            return rig.chordPoses["open_idle"]
        }
    }

    func resolvedRigPose(in rig: GuitarHandRigAsset, pressedFingers: Set<Int>) -> ResolvedRigBonePose {
        if let snapshot = resolvedRigSnapshot(in: rig) {
            return snapshot.resolving(with: rig.bones, pressedFingers: pressedFingers)
        }
        return ResolvedRigBonePose(
            armaturePosition: [0, 0, 0],
            armatureOrientation: [0, 0, 0, 1],
            boneOrientations: rig.bones.map(\.restLocalOrientation),
            fingerTargets: [:]
        )
    }
}

enum AnchorFingerKind: String, Equatable, Hashable {
    case fixed
    case guide
}

struct AnchorFingerTip: Equatable, Hashable, Identifiable {
    let finger: Int
    let kind: AnchorFingerKind
    let string: Int
    let fromFret: Int
    let toFret: Int

    var id: String { "\(finger)-\(kind.rawValue)-\(string)" }

    var summary: String {
        let name = Hand3DPoseEngine.shortFingerName(finger)
        switch kind {
        case .fixed:
            return "Giữ nguyên Ngón \(finger) (\(name)) ở Dây \(string) · Phím \(fromFret)"
        case .guide:
            return "Trượt nhẹ Ngón \(finger) (\(name)) dọc Dây \(string): Phím \(fromFret) → \(toFret)"
        }
    }
}

enum Hand3DPoseEngine {
    private static let pitchSharpNames = ["C", "C#", "D", "Eb", "E", "F", "F#", "G", "Ab", "A", "Bb", "B"]

    static func anchorFingers(from source: ChordShape, to destination: ChordShape) -> [AnchorFingerTip] {
        // Ignore full barre index finger when destination isn't the same barre
        var srcMap: [Int: [(string: Int, fret: Int)]] = [:]
        var dstMap: [Int: [(string: Int, fret: Int)]] = [:]

        for idx in 0..<min(6, source.frets.count, source.fingers.count) {
            let fg = source.fingers[idx]
            if let fr = source.frets[idx], fr > 0, (1...4).contains(fg) {
                srcMap[fg, default: []].append((6 - idx, fr))
            }
        }
        for idx in 0..<min(6, destination.frets.count, destination.fingers.count) {
            let fg = destination.fingers[idx]
            if let fr = destination.frets[idx], fr > 0, (1...4).contains(fg) {
                dstMap[fg, default: []].append((6 - idx, fr))
            }
        }

        var tips: [AnchorFingerTip] = []
        for finger in 1...4 {
            guard let sList = srcMap[finger], sList.count == 1,
                  let dList = dstMap[finger], dList.count == 1 else { continue }
            let s = sList[0]
            let d = dList[0]
            if s.string == d.string && s.fret == d.fret {
                tips.append(AnchorFingerTip(finger: finger, kind: .fixed, string: s.string, fromFret: s.fret, toFret: d.fret))
            } else if s.string == d.string && s.fret != d.fret {
                tips.append(AnchorFingerTip(finger: finger, kind: .guide, string: s.string, fromFret: s.fret, toFret: d.fret))
            }
        }
        return tips
    }

    static func anchorCoachingText(from source: ChordShape, to destination: ChordShape) -> String? {
        let tips = anchorFingers(from: source, to: destination)
        guard !tips.isEmpty else { return nil }
        let fixed = tips.filter { $0.kind == .fixed }
        if !fixed.isEmpty {
            let parts = fixed.map { "Ngón \($0.finger) (D\($0.string)·P\($0.fromFret))" }.joined(separator: " & ")
            return "Ngón trụ: Giữ nguyên \(parts)"
        }
        if let guide = tips.first {
            return "Ngón dẫn: Trượt Ngón \(guide.finger) trên Dây \(guide.string) (P\(guide.fromFret)→P\(guide.toFret))"
        }
        return nil
    }

    static func transposedFrets(_ frets: [Int?], capoFret: Int) -> [Int?] {
        let shift = max(0, min(12, capoFret))
        guard shift > 0 else { return frets }
        return frets.map { fret in
            fret.map { $0 + shift }
        }
    }

    static func transposedPitchClasses(_ pitchClasses: Set<Int>, capoFret: Int) -> Set<Int> {
        let shift = max(0, min(12, capoFret))
        guard shift > 0 else { return pitchClasses }
        return Set(pitchClasses.map { (($0 + shift) % 12 + 12) % 12 })
    }

    static func transposedChordName(_ chordName: String, capoFret: Int) -> String {
        let shift = max(0, min(12, capoFret))
        guard shift > 0, !chordName.isEmpty else { return chordName }
        let parts = chordName.split(separator: "/", maxSplits: 1)
        if parts.count == 2 {
            return parts.map { transposedChordName(String($0), capoFret: shift) }.joined(separator: "/")
        }
        let clean = chordName.replacingOccurrences(of: "·chặn", with: "")
        let chars = Array(clean)
        guard !chars.isEmpty else { return chordName }

        var rootLen = 1
        if chars.count >= 2 && (chars[1] == "#" || chars[1] == "b") {
            rootLen = 2
        }
        let rootStr = String(chars.prefix(rootLen))
        let suffix = String(chars.dropFirst(rootLen))

        let rootToPC: [String: Int] = [
            "C": 0, "C#": 1, "Db": 1, "D": 2, "D#": 3, "Eb": 3,
            "E": 4, "F": 5, "F#": 6, "Gb": 6, "G": 7, "G#": 8,
            "Ab": 8, "A": 9, "A#": 10, "Bb": 10, "B": 11,
        ]
        guard let basePC = rootToPC[rootStr] else { return chordName }
        let newPC = (basePC + shift) % 12
        return pitchSharpNames[newPC] + suffix
    }

    static func worldXOffset(capoFret: Int, rig: GuitarHandRigAsset) -> Float {
        let clamped = max(0, min(7, capoFret))
        guard clamped > 0, clamped + 2 < rig.fretXs.count else { return 0 }
        // Shift hand from nut reference (rig.fretXs[0]) to post-capo nut line (rig.fretXs[clamped])
        // with gentle taper compensation across the first 3 post-capo frets.
        let baseCenter = (rig.fretXs[1] + rig.fretXs[2]) * 0.5
        let shiftedCenter = (rig.fretXs[clamped + 1] + rig.fretXs[clamped + 2]) * 0.5
        return shiftedCenter - baseCenter
    }
    private static let fingerNames: [Int: String] = [
        1: "Ngón 1 (Trỏ)",
        2: "Ngón 2 (Giữa)",
        3: "Ngón 3 (Áp út)",
        4: "Ngón 4 (Út)",
    ]

    private static let shortFingerNames: [Int: String] = [
        1: "Trỏ",
        2: "Giữa",
        3: "Áp",
        4: "Út",
    ]

    private static let vietnameseChordNames: [String: String] = [
        "Em": "Mi thứ (Em)",
        "E": "Mi trưởng (E)",
        "Am": "La thứ (Am)",
        "A": "La trưởng (A)",
        "C": "Đô trưởng (C)",
        "G": "Son trưởng (G)",
        "D": "Rê trưởng (D)",
        "Dm": "Rê thứ (Dm)",
        "E7": "Mi bảy (E7)",
        "A7": "La bảy (A7)",
        "D7": "Rê bảy (D7)",
        "G7": "Son bảy (G7)",
        "F": "Pha trưởng (F)",
        "F·chặn": "Pha trưởng chặn (F)",
        "Bm": "Si thứ chặn (Bm)",
        "Cadd9": "Đô mở rộng (Cadd9)",
        "B7": "Si bảy (B7)",
        "F#m": "Pha thăng thứ (F#m)",
        "Am7": "La thứ bảy (Am7)",
    ]

    private static let chordPhotoRawSlugsByKey: [String: String] = [
        "em": "em",
        "e": "e",
        "am": "am",
        "a": "a",
        "c": "c",
        "g": "g",
        "d": "d",
        "dm": "dm",
        "e7": "e7",
        "a7": "a7",
        "d7": "d7",
        "g7": "g7",
        "f": "f",
        "f·chặn": "f_barre",
        "f_barre": "f_barre",
        "bm": "bm",
        "cadd9": "cadd9",
        "b7": "b7",
        "f#m": "fsharp_m",
        "am7": "am7",
    ]

    static func chordPhotoRawSlug(for chordName: String) -> String? {
        let key = chordName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty else { return nil }
        return chordPhotoRawSlugsByKey[key]
    }

    static func chordPhotoSlug(for chordName: String) -> String? {
        guard let raw = chordPhotoRawSlug(for: chordName) else { return nil }
        return "chord_photo_\(raw)"
    }

    static func fingerName(_ finger: Int) -> String {
        fingerNames[finger] ?? "Ngón \(finger)"
    }

    static func shortFingerName(_ finger: Int) -> String {
        shortFingerNames[finger] ?? "N\(finger)"
    }

    static func chordDisplayName(_ name: String) -> String {
        if Locale.preferredLanguages.first?.hasPrefix("vi") == true {
            return vietnameseChordNames[name] ?? name
        }
        return ["Em":"E minor", "E":"E major", "Am":"A minor", "A":"A major", "C":"C major",
                "G":"G major", "D":"D major", "Dm":"D minor", "E7":"E dominant 7", "A7":"A dominant 7",
                "D7":"D dominant 7", "G7":"G dominant 7", "F":"F major", "F·chặn":"F major barre",
                "Bm":"B minor barre", "Cadd9":"C add 9", "B7":"B dominant 7", "F#m":"F sharp minor",
                "Am7":"A minor 7"][name] ?? name
    }

    static func pose(for chord: ChordShape) -> Hand3DPose {
        var states: [StringPluckState] = []
        var rawFrets: [(string: Int, fret: Int, finger: Int)] = []

        for index in 0..<6 {
            let string = 6 - index
            let fret = index < chord.frets.count ? chord.frets[index] : nil
            let assignedFinger = index < chord.fingers.count ? chord.fingers[index] : 0
            if let fret {
                if fret == 0 {
                    states.append(.open)
                } else {
                    let safeFinger = (1...4).contains(assignedFinger) ? assignedFinger : 1
                    states.append(.fretted(fret: fret, finger: safeFinger))
                    rawFrets.append((string: string, fret: fret, finger: safeFinger))
                }
            } else {
                states.append(.muted)
            }
        }

        var steps: [FingerPlacementStep] = []
        var stepCounter = 1
        var activeSpecByFinger: [Int: (string: Int, fret: Int, isBarre: Bool, barreRange: ClosedRange<Int>?)] = [:]

        if let barre = chord.barre {
            let range = min(barre.from, barre.to)...max(barre.from, barre.to)
            let barreInstruction = "Đặt thẳng Ngón 1 (Trỏ · Xanh dương) chặn đè HẾT Dây \(range.upperBound) → Dây \(range.lowerBound) sát Phím \(barre.fret)"
            steps.append(FingerPlacementStep(
                id: stepCounter,
                finger: 1,
                fingerName: fingerName(1),
                string: range.upperBound,
                fret: barre.fret,
                isBarre: true,
                barreStringRange: range,
                instruction: barreInstruction
            ))
            activeSpecByFinger[1] = (string: range.upperBound, fret: barre.fret, isBarre: true, barreRange: range)
            stepCounter += 1
        }

        let remaining = rawFrets
            .filter { entry in
                if let barre = chord.barre, entry.finger == 1 && entry.fret == barre.fret {
                    return false
                }
                return true
            }
            .sorted { lhs, rhs in
                if lhs.finger != rhs.finger { return lhs.finger < rhs.finger }
                return lhs.string > rhs.string
            }

        for entry in remaining {
            let text = "Đặt \(fingerName(entry.finger)) bấm Dây \(entry.string) · Phím \(entry.fret)"
            steps.append(FingerPlacementStep(
                id: stepCounter,
                finger: entry.finger,
                fingerName: fingerName(entry.finger),
                string: entry.string,
                fret: entry.fret,
                isBarre: false,
                barreStringRange: nil,
                instruction: text
            ))
            if activeSpecByFinger[entry.finger] == nil {
                activeSpecByFinger[entry.finger] = (string: entry.string, fret: entry.fret, isBarre: false, barreRange: nil)
            }
            stepCounter += 1
        }

        let displayTitle = chordDisplayName(chord.name)
        var parts: [String] = steps.map { st in
            let sName = shortFingerNames[st.finger] ?? "Ngón \(st.finger)"
            if st.isBarre, let range = st.barreStringRange {
                return "\(sName) chặn hết D\(range.upperBound)–\(range.lowerBound) P\(st.fret)"
            }
            return "\(sName) dây \(st.string) phím \(st.fret)"
        }
        let mutedStrings = (0..<6).compactMap { states[$0] == .muted ? (6 - $0) : nil }
        if !mutedStrings.isEmpty {
            let label = mutedStrings.map(String.init).joined(separator: ",")
            parts.append("Không gảy dây \(label)")
        }
        let subtitle = parts.isEmpty
            ? "\(displayTitle): Gảy nhẹ các dây buông"
            : "\(displayTitle): " + parts.joined(separator: " · ")

        let pressedFrets = rawFrets.map(\.fret)
        let avgFret = pressedFrets.isEmpty ? 2.0 : Double(pressedFrets.reduce(0, +)) / Double(pressedFrets.count)
        let minFret = max(1, (pressedFrets.min() ?? 1) - 1)
        let maxFret = max(minFret + 4, (pressedFrets.max() ?? 3) + 1)
        let thumbOffset = chord.barre != nil ? -0.78 : -0.52

        let (hovering, pressed) = buildJointMaps(activeSpecByFinger: activeSpecByFinger, anchorFret: avgFret)

        return Hand3DPose(
            title: displayTitle,
            subtitle: subtitle,
            chordName: chord.name,
            gripLookupKey: nil,
            steps: steps,
            stringStates: states,
            thumbNormalizedFret: max(1.1, avgFret),
            thumbVerticalOffset: thumbOffset,
            focusFretRange: minFret...maxFret,
            hoveringJoints: hovering,
            pressedJoints: pressed
        )
    }

    static func pose(for notes: [GuitarNote], title: String = "Thế bấm tay trái") -> Hand3DPose {
        var states = Array(repeating: StringPluckState.muted, count: 6)
        var fretted: [(string: Int, fret: Int, finger: Int)] = []

        let pressedFrets = notes.map(\.fret).filter { $0 > 0 }
        let baseFret = max(1, pressedFrets.min() ?? 1)

        for note in notes where (1...6).contains(note.string) {
            let index = 6 - note.string
            if note.fret == 0 {
                states[index] = .open
            } else {
                let finger = note.finger ?? max(1, min(4, note.fret - baseFret + 1))
                states[index] = .fretted(fret: note.fret, finger: finger)
                fretted.append((string: note.string, fret: note.fret, finger: finger))
            }
        }

        let sorted = fretted.sorted { lhs, rhs in
            if lhs.finger != rhs.finger { return lhs.finger < rhs.finger }
            return lhs.string > rhs.string
        }

        var steps: [FingerPlacementStep] = []
        var activeSpecByFinger: [Int: (string: Int, fret: Int, isBarre: Bool, barreRange: ClosedRange<Int>?)] = [:]
        for (idx, entry) in sorted.enumerated() {
            steps.append(FingerPlacementStep(
                id: idx + 1,
                finger: entry.finger,
                fingerName: fingerName(entry.finger),
                string: entry.string,
                fret: entry.fret,
                isBarre: false,
                barreStringRange: nil,
                instruction: "Đặt \(fingerName(entry.finger)) bấm Dây \(entry.string) · Phím \(entry.fret)"
            ))
            if activeSpecByFinger[entry.finger] == nil {
                activeSpecByFinger[entry.finger] = (string: entry.string, fret: entry.fret, isBarre: false, barreRange: nil)
            }
        }

        let openStrings = (0..<6).compactMap { states[$0] == .open ? (6 - $0) : nil }
        let subtitle: String
        if !steps.isEmpty {
            subtitle = steps.map {
                let s = shortFingerNames[$0.finger] ?? "Ngón \($0.finger)"
                return "\(s) dây \($0.string) phím \($0.fret)"
            }.joined(separator: " · ")
        } else if !openStrings.isEmpty {
            let list = openStrings.map(String.init).joined(separator: ", ")
            subtitle = "Gảy dây buông \(list) — tay trái thả lỏng tự nhiên cạnh cần đàn"
        } else {
            subtitle = "Đặt ngón cái sau cần đàn, 4 ngón tay trái cong tròn phía trên dây"
        }

        let avgFret = pressedFrets.isEmpty ? 2.0 : Double(pressedFrets.reduce(0, +)) / Double(pressedFrets.count)
        let minFocus = pressedFrets.isEmpty ? 1 : max(1, (pressedFrets.min() ?? 1) - 1)
        let maxFocus = pressedFrets.isEmpty ? 5 : max(minFocus + 4, (pressedFrets.max() ?? 4) + 1)

        let (hovering, pressed) = buildJointMaps(activeSpecByFinger: activeSpecByFinger, anchorFret: avgFret)

        var byString: [Int: (fret: Int, finger: Int)] = [:]
        for entry in fretted {
            if byString[entry.string] == nil {
                byString[entry.string] = (fret: min(9, max(1, entry.fret)), finger: max(1, min(4, entry.finger)))
            }
        }
        let gripLookupKey: String? = byString.isEmpty
            ? nil
            : byString.keys.sorted().map { s in
                let entry = byString[s]!
                return "\(s):\(entry.fret):\(entry.finger)"
            }.joined(separator: "|")

        return Hand3DPose(
            title: title,
            subtitle: subtitle,
            chordName: nil,
            gripLookupKey: gripLookupKey,
            steps: steps,
            stringStates: states,
            thumbNormalizedFret: max(1.1, avgFret),
            thumbVerticalOffset: -0.52,
            focusFretRange: minFocus...maxFocus,
            hoveringJoints: hovering,
            pressedJoints: pressed
        )
    }

    static func pose(for lesson: GuitarLesson, curriculum: Curriculum) -> Hand3DPose {
        if let firstChordName = lesson.events.compactMap(\.chord).first,
           let shape = curriculum.chord(firstChordName) {
            return pose(for: shape)
        }
        if let firstFrettedEvent = lesson.events.first(where: { $0.notes.contains(where: { $0.fret > 0 }) }) {
            return pose(for: firstFrettedEvent.notes, title: lesson.title)
        }
        if let firstEvent = lesson.events.first {
            return pose(for: firstEvent.notes, title: lesson.title)
        }
        return pose(for: [], title: lesson.title)
    }

    private static func buildJointMaps(
        activeSpecByFinger: [Int: (string: Int, fret: Int, isBarre: Bool, barreRange: ClosedRange<Int>?)],
        anchorFret: Double
    ) -> ([Int: FingerJointChain], [Int: FingerJointChain]) {
        var hovering: [Int: FingerJointChain] = [:]
        var pressed: [Int: FingerJointChain] = [:]

        for finger in 1...4 {
            let spreadOffset = (Double(finger) - 2.5) * 0.52
            let baseX = max(0.35, anchorFret - 0.30 + spreadOffset)
            let mcp = Point3D(x: baseX, y: 0.14, z: 0.25)

            if let spec = activeSpecByFinger[finger] {
                let targetX = Double(spec.fret) - 0.30
                let targetZ = Double(spec.string)

                if spec.isBarre, let range = spec.barreRange {
                    let lowZ = Double(range.lowerBound)
                    let highZ = Double(range.upperBound)
                    let span = max(1.0, highZ - lowZ)
                    let barreMcp = Point3D(x: targetX - 0.05, y: 0.12, z: max(0.05, lowZ - 0.55))

                    pressed[finger] = FingerJointChain(
                        finger: finger,
                        isActive: true,
                        isBarre: true,
                        targetString: spec.string,
                        targetFret: spec.fret,
                        mcp: barreMcp,
                        pip: Point3D(x: targetX, y: 0.10, z: lowZ + span * 0.30),
                        dip: Point3D(x: targetX, y: 0.08, z: lowZ + span * 0.68),
                        tip: Point3D(x: targetX, y: 0.06, z: highZ)
                    )
                    hovering[finger] = FingerJointChain(
                        finger: finger,
                        isActive: true,
                        isBarre: true,
                        targetString: spec.string,
                        targetFret: spec.fret,
                        mcp: Point3D(x: barreMcp.x, y: 0.16, z: barreMcp.z),
                        pip: Point3D(x: targetX, y: 0.58, z: lowZ + span * 0.30),
                        dip: Point3D(x: targetX, y: 0.56, z: lowZ + span * 0.68),
                        tip: Point3D(x: targetX, y: 0.54, z: highZ)
                    )
                } else {
                    let pipZ = max(0.95, targetZ * 0.48 + 0.55)
                    let dipZ = max(0.75, targetZ - 0.14)
                    pressed[finger] = FingerJointChain(
                        finger: finger,
                        isActive: true,
                        isBarre: false,
                        targetString: spec.string,
                        targetFret: spec.fret,
                        mcp: mcp,
                        pip: Point3D(x: targetX - 0.12, y: 0.82, z: pipZ),
                        dip: Point3D(x: targetX - 0.06, y: 0.46, z: dipZ),
                        tip: Point3D(x: targetX, y: 0.06, z: targetZ)
                    )
                    hovering[finger] = FingerJointChain(
                        finger: finger,
                        isActive: true,
                        isBarre: false,
                        targetString: spec.string,
                        targetFret: spec.fret,
                        mcp: Point3D(x: mcp.x, y: 0.16, z: mcp.z),
                        pip: Point3D(x: targetX - 0.12, y: 1.02, z: pipZ),
                        dip: Point3D(x: targetX - 0.06, y: 0.86, z: dipZ),
                        tip: Point3D(x: targetX, y: 0.62, z: targetZ)
                    )
                }
            } else {
                let restZ = Double(min(6, finger + 1))
                let rest = FingerJointChain(
                    finger: finger,
                    isActive: false,
                    isBarre: false,
                    targetString: nil,
                    targetFret: nil,
                    mcp: Point3D(x: mcp.x, y: 0.15, z: mcp.z),
                    pip: Point3D(x: baseX, y: 0.92, z: restZ * 0.50),
                    dip: Point3D(x: baseX, y: 0.80, z: restZ * 0.78),
                    tip: Point3D(x: baseX, y: 0.64, z: restZ)
                )
                hovering[finger] = rest
                pressed[finger] = rest
            }
        }

        return (hovering, pressed)
    }
}

// MARK: - Biomechanical 3-Phase Chord Transition Trajectory Evaluator

struct Hand3DTransitionFrame: Equatable {
    /// World-space armature root position (already includes interpolated Virtual Capo X offset + normal clearance arc).
    var armaturePosition: SIMD3<Float>
    /// Unit quaternion for armature root orientation.
    var armatureOrientation: simd_quatf
    /// Unit local bone orientations for all rig bones (count == 22).
    var boneOrientations: [simd_quatf]
    /// Instantaneous per-finger string contact weights for fingers 1..4 in [x, y, z, w], each in 0...1.
    var stringContactWeights: SIMD4<Float>
    /// Source-chord string release weights during Phase 1 for fingers 1..4 in [x, y, z, w], each in 0...1.
    var fromReleaseWeights: SIMD4<Float>
    /// Target-chord string press weights during Phase 3 for fingers 1..4 in [x, y, z, w], each in 0...1.
    var toPressWeights: SIMD4<Float>

    init(boneCount: Int = 22) {
        self.armaturePosition = .zero
        self.armatureOrientation = simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        self.boneOrientations = Array(repeating: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), count: boneCount)
        self.stringContactWeights = .zero
        self.fromReleaseWeights = .zero
        self.toPressWeights = .zero
    }

    @inline(__always)
    func contactWeight(forFinger finger: Int) -> Float {
        switch finger {
        case 1: return stringContactWeights.x
        case 2: return stringContactWeights.y
        case 3: return stringContactWeights.z
        case 4: return stringContactWeights.w
        default: return 0
        }
    }

    @inline(__always)
    func fromReleaseWeight(forFinger finger: Int) -> Float {
        switch finger {
        case 1: return fromReleaseWeights.x
        case 2: return fromReleaseWeights.y
        case 3: return fromReleaseWeights.z
        case 4: return fromReleaseWeights.w
        default: return 0
        }
    }

    @inline(__always)
    func toPressWeight(forFinger finger: Int) -> Float {
        switch finger {
        case 1: return toPressWeights.x
        case 2: return toPressWeights.y
        case 3: return toPressWeights.z
        case 4: return toPressWeights.w
        default: return 0
        }
    }
}

struct Hand3DTransitionTrajectory {
    let anchoredFingers: Set<Int>
    let recommendedDuration: TimeInterval
    let normalClearancePeak: Float
    let isNeckGlide: Bool
    let boneCount: Int

    private let fromArmPos: SIMD3<Float>
    private let toArmPos: SIMD3<Float>
    private let fromArmQuat: simd_quatf
    private let toArmQuat: simd_quatf

    private let boneFingerGroups: [Int]
    private let isThumbReleaseBone: [Bool]
    private let useThreePhase: [Bool]
    private let restQuats: [simd_quatf]
    private let q0: [simd_quatf]
    private let q1: [simd_quatf]
    private let q2: [simd_quatf]
    private let q3: [simd_quatf]

    private let fingerStartWindow: SIMD4<Float>
    private let fingerInvSpan: SIMD4<Float>
    private let anchoredMask: SIMD4<Int32>
    private let initialReleaseBase: SIMD4<Float>
    private let targetPressBase: SIMD4<Float>

    private struct FingerPhysicalFootprint: Equatable {
        let isBarre: Bool
        let barreRange: ClosedRange<Int>?
        let packedNotes: [Int]
    }

    init(
        rig: GuitarHandRigAsset,
        fromPose: Hand3DPose,
        fromPressed: Set<Int> = [1, 2, 3, 4],
        fromCapo: Int = 0,
        toPose: Hand3DPose,
        toPressed: Set<Int> = [1, 2, 3, 4],
        toCapo: Int = 0,
        startFrameOverride: Hand3DTransitionFrame? = nil
    ) {
        let clampedFromCapo = max(0, min(7, fromCapo))
        let clampedToCapo = max(0, min(7, toCapo))
        let isSamePoseAndCapo = (fromPose == toPose && clampedFromCapo == clampedToCapo)

        self.boneCount = rig.bones.count
        self.recommendedDuration = isSamePoseAndCapo ? 0.26 : 0.42

        // 1. Anchor-Finger Pinning: pressed in both from and to at exact same physical (string, fret + capo)
        var fromFootprints: [Int: FingerPhysicalFootprint] = [:]
        var toFootprints: [Int: FingerPhysicalFootprint] = [:]
        for finger in 1...4 {
            if let fp = Self.physicalFootprint(for: finger, pose: fromPose, pressed: fromPressed, capo: clampedFromCapo) {
                fromFootprints[finger] = fp
            }
            if let tp = Self.physicalFootprint(for: finger, pose: toPose, pressed: toPressed, capo: clampedToCapo) {
                toFootprints[finger] = tp
            }
        }

        var anchors: Set<Int> = []
        for finger in 1...4 {
            if let fFrom = fromFootprints[finger], let fTo = toFootprints[finger], fFrom == fTo {
                if let override = startFrameOverride, override.contactWeight(forFinger: finger) < 0.92 {
                    continue
                }
                anchors.insert(finger)
            }
        }
        self.anchoredFingers = anchors

        // 2. Resolve rig snapshots and capo world-X offsets
        let fromSnap = fromPose.resolvedRigSnapshot(in: rig)
        let toSnap = toPose.resolvedRigSnapshot(in: rig)
        let fromOffsetX = Hand3DPoseEngine.worldXOffset(capoFret: clampedFromCapo, rig: rig)
        let toOffsetX = Hand3DPoseEngine.worldXOffset(capoFret: clampedToCapo, rig: rig)

        let rawFromPos = Self.extractVec3(fromSnap?.armaturePosition, offsetX: fromOffsetX)
        let rawToPos = Self.extractVec3(toSnap?.armaturePosition, offsetX: toOffsetX)
        let startPos = startFrameOverride?.armaturePosition ?? rawFromPos
        self.fromArmPos = startPos
        self.toArmPos = rawToPos

        let rawFromArmQuat = Self.extractQuat(fromSnap?.armatureOrientation)
        let startArmQuat = Self.normalizeQuat(startFrameOverride?.armatureOrientation ?? rawFromArmQuat)
        self.fromArmQuat = startArmQuat
        self.toArmQuat = Self.alignHemisphere(Self.extractQuat(toSnap?.armatureOrientation), reference: startArmQuat)

        // 3. Normal Clearance Arc (+Z in SceneKit rig space) & >= 2-fret Neck Glide Detection
        let lateralDist = simd_length(SIMD2<Float>(rawToPos.x - startPos.x, rawToPos.y - startPos.y))
        var nonAnchorMovingFingers = 0
        for finger in 1...4 where !anchors.contains(finger) {
            let fFrom = fromFootprints[finger]
            let fTo = toFootprints[finger]
            if fFrom != fTo && (!isSamePoseAndCapo || (fFrom != nil && fTo != nil)) {
                nonAnchorMovingFingers += 1
            }
        }

        let fromMeanFret = Self.meanPhysicalFret(pose: fromPose, capo: clampedFromCapo)
        let toMeanFret = Self.meanPhysicalFret(pose: toPose, capo: clampedToCapo)
        let fretDelta: Float
        if let f0 = fromMeanFret, let f1 = toMeanFret {
            fretDelta = abs(f1 - f0)
        } else {
            fretDelta = 0
        }
        self.isNeckGlide = !isSamePoseAndCapo && (fretDelta >= 1.8 || abs(rawToPos.x - startPos.x) >= 1.05)

        if !isSamePoseAndCapo && (nonAnchorMovingFingers > 0 || lateralDist > 0.04) {
            let basePeak = min(0.16, 0.11 + lateralDist * 0.035)
            let anchorScale: Float
            switch anchors.count {
            case 0: anchorScale = 1.00
            case 1: anchorScale = 0.28
            default: anchorScale = 0.12
            }
            self.normalClearancePeak = basePeak * anchorScale
        } else {
            self.normalClearancePeak = 0.0
        }

        // 4. Anatomical Finger Landing Stagger (lead/index/bass finger leads ring/pinky by ~0.07 phase)
        var tStarts = SIMD4<Float>(0, 0, 0, 0)
        var invSpans = SIMD4<Float>(1, 1, 1, 1)
        if !isSamePoseAndCapo {
            let isBarreTo = toPose.steps.contains(where: { $0.isBarre && $0.finger == 1 })
            for finger in 1...4 {
                let baseRank = Float(finger - 1) / 3.0 // 0.0 (index) -> 1.0 (pinky)
                let targetString = toPose.steps.first(where: { $0.finger == finger })?.string ?? (5 - finger)
                let bassLead: Float = (isBarreTo && finger == 1)
                    ? 0.12
                    : (Float(max(0, targetString - 3)) / 3.0) * 0.10
                let rank = min(1.0, max(0.0, baseRank - bassLead))
                let t0 = rank * 0.03
                let t1 = 0.93 + rank * 0.07 // lead finger finishes at ~0.93 (0.07 ahead of pinky at 1.00)
                let inv = 1.0 / max(0.05, t1 - t0)
                tStarts[finger - 1] = t0
                invSpans[finger - 1] = inv
            }
        }
        self.fingerStartWindow = tStarts
        self.fingerInvSpan = invSpans

        // 5. Contact weight masks & baselines
        var mask = SIMD4<Int32>(0, 0, 0, 0)
        var relBase = SIMD4<Float>(0, 0, 0, 0)
        var prsBase = SIMD4<Float>(0, 0, 0, 0)
        for finger in 1...4 {
            let lane = finger - 1
            if anchors.contains(finger) {
                mask[lane] = 1
                relBase[lane] = 1.0
                prsBase[lane] = 1.0
            } else {
                if let override = startFrameOverride {
                    relBase[lane] = override.contactWeight(forFinger: finger)
                } else {
                    relBase[lane] = fromFootprints[finger] != nil ? 1.0 : 0.0
                }
                prsBase[lane] = toFootprints[finger] != nil ? 1.0 : 0.0
            }
        }
        self.anchoredMask = mask
        self.initialReleaseBase = relBase
        self.targetPressBase = prsBase

        // 6. Pre-align 22 bone quaternion chains with antipodal hemisphere guard
        var groups: [Int] = []
        var thumbFlags: [Bool] = []
        var threePhaseFlags: [Bool] = []
        var rests: [simd_quatf] = []
        var arr0: [simd_quatf] = []
        var arr1: [simd_quatf] = []
        var arr2: [simd_quatf] = []
        var arr3: [simd_quatf] = []

        groups.reserveCapacity(rig.bones.count)
        thumbFlags.reserveCapacity(rig.bones.count)
        threePhaseFlags.reserveCapacity(rig.bones.count)
        rests.reserveCapacity(rig.bones.count)
        arr0.reserveCapacity(rig.bones.count)
        arr1.reserveCapacity(rig.bones.count)
        arr2.reserveCapacity(rig.bones.count)
        arr3.reserveCapacity(rig.bones.count)

        for bone in rig.bones {
            let idx = bone.index
            let fg = bone.fingerGroup
            groups.append(fg)
            thumbFlags.append(fg == 0 && (bone.name.hasPrefix("thumb_01") || bone.name.hasPrefix("thumb_02")))

            let restQ = Self.extractQuat(bone.restLocalOrientation)

            let fromPressedQ = Self.boneQuat(from: fromSnap?.pressedBoneOrientations, index: idx, fallback: restQ)
            let fromHoverQ = Self.boneQuat(from: fromSnap?.hoverBoneOrientations, index: idx, fallback: restQ)
            let toHoverQ = Self.boneQuat(from: toSnap?.hoverBoneOrientations, index: idx, fallback: restQ)
            let toPressedQ = Self.boneQuat(from: toSnap?.pressedBoneOrientations, index: idx, fallback: restQ)

            let rawStartQ: simd_quatf
            if let override = startFrameOverride, idx < override.boneOrientations.count {
                rawStartQ = Self.normalizeQuat(override.boneOrientations[idx])
            } else if fg == 0 || fromPressed.contains(fg) {
                rawStartQ = fromPressedQ
            } else {
                rawStartQ = fromHoverQ
            }

            let rawEndQ: simd_quatf = (fg == 0 || toPressed.contains(fg)) ? toPressedQ : toHoverQ

            let isSteadyStepFinger = isSamePoseAndCapo && (fromPressed.contains(fg) == toPressed.contains(fg))
            let shouldUseThreePhase = (1...4).contains(fg) && !anchors.contains(fg) && !isSteadyStepFinger

            let c0 = Self.normalizeQuat(rawStartQ)
            let c1 = Self.alignHemisphere(fromHoverQ, reference: c0)
            let c2 = Self.alignHemisphere(toHoverQ, reference: c1)
            let c3 = Self.alignHemisphere(rawEndQ, reference: shouldUseThreePhase ? c2 : c0)
            let alignedRest = Self.alignHemisphere(restQ, reference: c0)

            threePhaseFlags.append(shouldUseThreePhase)
            rests.append(alignedRest)
            arr0.append(c0)
            arr1.append(c1)
            arr2.append(c2)
            arr3.append(c3)
        }

        self.boneFingerGroups = groups
        self.isThumbReleaseBone = thumbFlags
        self.useThreePhase = threePhaseFlags
        self.restQuats = rests
        self.q0 = arr0
        self.q1 = arr1
        self.q2 = arr2
        self.q3 = arr3
    }

    // MARK: - Trajectory Math Curves & Hemisphere-Safe SLERP

    /// Fifth-order minimum-jerk polynomial: 10 t^3 - 15 t^4 + 6 t^5.
    @inline(__always)
    static func minJerk(_ t: Float) -> Float {
        let c = min(1.0, max(0.0, t))
        return c * c * c * (10.0 + c * (-15.0 + 6.0 * c))
    }

    /// Cubic Hermite smoothstep: 3 t^2 - 2 t^3 (lower peak derivative 1.5 for mid-air pre-shaping).
    @inline(__always)
    static func smoothStep(_ t: Float) -> Float {
        let c = min(1.0, max(0.0, t))
        return c * c * (3.0 - 2.0 * c)
    }

    /// Asymmetric clearance bell curve sin(pi * u^0.805)^1.3 peaking smoothly around u ≈ 0.42.
    @inline(__always)
    static func clearanceBell(_ u: Float) -> Float {
        let c = min(1.0, max(0.0, u))
        if c <= 0.0 || c >= 1.0 { return 0.0 }
        let warped = powf(c, 0.805)
        let s = max(0.0, sinf(Float.pi * warped))
        return powf(s, 1.3)
    }

    @inline(__always)
    static func normalizeQuat(_ q: simd_quatf) -> simd_quatf {
        let v = q.vector
        let lenSq = simd_length_squared(v)
        guard lenSq > 1e-12, lenSq.isFinite else {
            return simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
        }
        return simd_quatf(vector: v * (1.0 / sqrtf(lenSq)))
    }

    @inline(__always)
    static func alignHemisphere(_ target: simd_quatf, reference: simd_quatf) -> simd_quatf {
        let a = normalizeQuat(reference)
        let b = normalizeQuat(target)
        return simd_dot(a.vector, b.vector) < 0 ? simd_quatf(vector: -b.vector) : b
    }

    /// Antipodal hemisphere-safe shortest-arc SLERP (guarantees <= 180° path and unit norm).
    @inline(__always)
    static func shortestSlerp(_ qA: simd_quatf, _ qB: simd_quatf, t: Float) -> simd_quatf {
        let clampedT = min(1.0, max(0.0, t))
        let a = normalizeQuat(qA)
        var b = normalizeQuat(qB)
        var cosHalfTheta = simd_dot(a.vector, b.vector)
        if cosHalfTheta < 0 {
            b = simd_quatf(vector: -b.vector)
            cosHalfTheta = -cosHalfTheta
        }
        if clampedT <= 0.0 { return a }
        if clampedT >= 1.0 { return b }

        if cosHalfTheta > 0.9995 {
            let blended = a.vector + (b.vector - a.vector) * clampedT
            return normalizeQuat(simd_quatf(vector: blended))
        }

        let halfTheta = acosf(min(1.0, cosHalfTheta))
        let sinHalfTheta = sqrtf(max(1e-12, 1.0 - cosHalfTheta * cosHalfTheta))
        let ratioA = sinf((1.0 - clampedT) * halfTheta) / sinHalfTheta
        let ratioB = sinf(clampedT * halfTheta) / sinHalfTheta
        return normalizeQuat(simd_quatf(vector: a.vector * ratioA + b.vector * ratioB))
    }

    // MARK: - Allocation-Light Evaluation

    func evaluate(at progress: Float) -> Hand3DTransitionFrame {
        var frame = Hand3DTransitionFrame(boneCount: boneCount)
        evaluate(at: progress, into: &frame)
        return frame
    }

    func evaluate(at progress: Float, into frame: inout Hand3DTransitionFrame) {
        let u = min(1.0, max(0.0, progress))
        let sRoot = Self.minJerk(u)
        let bell = Self.clearanceBell(u)

        // Armature Root Glide + Fretboard Normal (+Z) Clearance Arc
        var armPos = fromArmPos + (toArmPos - fromArmPos) * sRoot
        armPos.z += normalClearancePeak * bell
        frame.armaturePosition = armPos
        frame.armatureOrientation = Self.shortestSlerp(fromArmQuat, toArmQuat, t: sRoot)

        // Per-finger staggered progress & instantaneous string contact weights
        var fingerU = SIMD4<Float>(u, u, u, u)
        var contactW = SIMD4<Float>(0, 0, 0, 0)
        var releaseW = SIMD4<Float>(0, 0, 0, 0)
        var pressW = SIMD4<Float>(0, 0, 0, 0)

        for lane in 0..<4 {
            let uf = min(1.0, max(0.0, (u - fingerStartWindow[lane]) * fingerInvSpan[lane]))
            fingerU[lane] = uf

            if anchoredMask[lane] != 0 {
                contactW[lane] = 1.0
                releaseW[lane] = 1.0
                pressW[lane] = 1.0
            } else {
                // Phase 1 (0..0.24): release 1 -> 0; Airborne (0.24..0.76): 0; Phase 3 (0.76..1.0): press 0 -> 1
                let rel: Float
                if uf <= 0.0 {
                    rel = initialReleaseBase[lane]
                } else if uf < 0.24 {
                    rel = initialReleaseBase[lane] * (1.0 - Self.minJerk(uf / 0.24))
                } else {
                    rel = 0.0
                }

                let prs: Float
                if uf <= 0.76 {
                    prs = 0.0
                } else if uf < 1.0 {
                    prs = targetPressBase[lane] * Self.minJerk((uf - 0.76) / 0.24)
                } else {
                    prs = targetPressBase[lane]
                }

                releaseW[lane] = rel
                pressW[lane] = prs
                contactW[lane] = max(rel, prs)
            }
        }
        frame.stringContactWeights = contactW
        frame.fromReleaseWeights = releaseW
        frame.toPressWeights = pressW

        if frame.boneOrientations.count != boneCount {
            frame.boneOrientations = Array(repeating: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1), count: boneCount)
        }

        let thumbHoverBlend: Float = isNeckGlide ? (0.04 * bell) : 0.0

        for b in 0..<boneCount {
            let fg = boneFingerGroups[b]
            if useThreePhase[b] {
                let uf = fingerU[fg - 1]
                let rot: simd_quatf
                if uf < 0.30 {
                    // Phase 1 (0.00 -> 0.30): Release & Lift (fromActual -> fromHover)
                    let t1 = Self.smoothStep(uf / 0.30)
                    rot = Self.shortestSlerp(q0[b], q1[b], t: t1)
                } else if uf < 0.72 {
                    // Phase 2 (0.30 -> 0.72): Mid-Air Pre-Shaping (fromHover -> toHover)
                    let t2 = Self.smoothStep((uf - 0.30) / 0.42)
                    rot = Self.shortestSlerp(q1[b], q2[b], t: t2)
                } else {
                    // Phase 3 (0.72 -> 1.00): Anatomical Finger Press & Settle (toHover -> toActual)
                    let t3 = Self.minJerk((uf - 0.72) / 0.28)
                    rot = Self.shortestSlerp(q2[b], q3[b], t: t3)
                }
                frame.boneOrientations[b] = rot
            } else {
                // Anchored fingers (liftWeight == 0) & Palm/Wrist/Thumb (fingerGroup == 0)
                var rot = Self.shortestSlerp(q0[b], q3[b], t: sRoot)
                if thumbHoverBlend > 0.0001 && isThumbReleaseBone[b] {
                    rot = Self.shortestSlerp(rot, restQuats[b], t: thumbHoverBlend)
                }
                frame.boneOrientations[b] = rot
            }
        }
    }

    // MARK: - Private Helpers

    private static func physicalFootprint(
        for finger: Int,
        pose: Hand3DPose,
        pressed: Set<Int>,
        capo: Int
    ) -> FingerPhysicalFootprint? {
        guard (1...4).contains(finger), pressed.contains(finger) else { return nil }
        let shift = max(0, min(12, capo))

        if let barreStep = pose.steps.first(where: { $0.finger == finger && $0.isBarre }) {
            let range = barreStep.barreStringRange ?? (1...6)
            let physFret = barreStep.fret + shift
            return FingerPhysicalFootprint(
                isBarre: true,
                barreRange: range,
                packedNotes: [range.lowerBound * 100 + physFret, range.upperBound * 100 + physFret]
            )
        }

        var packed: [Int] = []
        for idx in 0..<min(6, pose.stringStates.count) {
            if case .fretted(let fret, let fg) = pose.stringStates[idx], fret > 0, fg == finger {
                let string = 6 - idx
                packed.append(string * 100 + (fret + shift))
            }
        }
        if packed.isEmpty {
            for step in pose.steps where step.finger == finger && !step.isBarre && step.fret > 0 {
                packed.append(step.string * 100 + (step.fret + shift))
            }
        }
        guard !packed.isEmpty else { return nil }
        return FingerPhysicalFootprint(isBarre: false, barreRange: nil, packedNotes: packed.sorted())
    }

    private static func meanPhysicalFret(pose: Hand3DPose, capo: Int) -> Float? {
        guard !pose.steps.isEmpty else { return nil }
        let shift = max(0, min(12, capo))
        var sum: Float = 0
        for step in pose.steps {
            sum += Float(step.fret + shift)
        }
        return sum / Float(pose.steps.count)
    }

    private static func extractVec3(_ arr: [Float]?, offsetX: Float = 0) -> SIMD3<Float> {
        guard let arr, arr.count >= 3 else { return SIMD3<Float>(offsetX, 0, 0) }
        return SIMD3<Float>(arr[0] + offsetX, arr[1], arr[2])
    }

    private static func extractQuat(_ arr: [Float]?) -> simd_quatf {
        guard let arr, arr.count >= 4 else { return simd_quatf(ix: 0, iy: 0, iz: 0, r: 1) }
        return normalizeQuat(simd_quatf(ix: arr[0], iy: arr[1], iz: arr[2], r: arr[3]))
    }

    private static func boneQuat(from list: [[Float]]?, index: Int, fallback: simd_quatf) -> simd_quatf {
        guard let list, index >= 0, index < list.count else { return fallback }
        return extractQuat(list[index])
    }
}
