import Foundation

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

    func resolvedRigPose(in rig: GuitarHandRigAsset, pressedFingers: Set<Int>) -> ResolvedRigBonePose {
        let snapshot: RigPoseSnapshot?
        if let chordName, let exactChord = rig.chordPoses[chordName] {
            snapshot = exactChord
        } else if let key = gripLookupKey, let exactGrip = rig.gripPoses[key] {
            snapshot = exactGrip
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

                snapshot = RigPoseSnapshot(
                    armaturePosition: base.armaturePosition,
                    armatureOrientation: base.armatureOrientation,
                    pressedBoneOrientations: pressed,
                    hoverBoneOrientations: hover,
                    fingerTargets: targets
                )
            } else {
                snapshot = rig.chordPoses["open_idle"]
            }
        } else {
            snapshot = rig.chordPoses["open_idle"]
        }

        if let snapshot {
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
        vietnameseChordNames[name] ?? name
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
