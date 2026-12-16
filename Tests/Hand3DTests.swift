import Foundation
import simd

enum Hand3DTests {
    static func run(_ curriculum: Curriculum) {
        precondition(curriculum.chords.count == 18, "Expected 18 chords, got \(curriculum.chords.count)")

        for chord in curriculum.chords {
            let pose = Hand3DPoseEngine.pose(for: chord)
            precondition(!pose.title.isEmpty && !pose.subtitle.isEmpty, "Empty title/subtitle for \(chord.name)")
            precondition(pose.stringStates.count == 6, "Expected 6 stringStates for \(chord.name)")
            precondition(!pose.steps.isEmpty, "Expected finger steps for \(chord.name)")
            precondition(pose.hoveringJoints.count == 4 && pose.pressedJoints.count == 4, "Expected 4 finger chains for \(chord.name)")

            for step in pose.steps {
                precondition((1...4).contains(step.finger), "Bad finger \(step.finger) in \(chord.name)")
                precondition((1...6).contains(step.string), "Bad string \(step.string) in \(chord.name)")
                precondition((1...24).contains(step.fret), "Bad fret \(step.fret) in \(chord.name)")
                precondition(!step.instruction.isEmpty)

                if let pressed = pose.pressedJoints[step.finger], let hover = pose.hoveringJoints[step.finger] {
                    precondition(pressed.tip.y < 0.12, "Pressed tip must touch string plane for \(chord.name)")
                    precondition(hover.tip.y > 0.40, "Hovering tip must lift above strings for \(chord.name)")
                } else {
                    preconditionFailure("Missing joint chain for finger \(step.finger) in \(chord.name)")
                }
            }
        }

        // Verify C chord specifics
        let cShape = curriculum.chord("C")!
        let cPose = Hand3DPoseEngine.pose(for: cShape)
        precondition(cPose.stringStates[0] == .muted, "String 6 must be muted on C")
        precondition(cPose.stringStates[3] == .open && cPose.stringStates[5] == .open, "Strings 3 and 1 must be open on C")
        precondition(cPose.steps.count == 3, "C chord should have 3 steps")

        // Verify Barre chords (F·chặn, Bm, F#m)
        for barreName in ["F·chặn", "Bm", "F#m"] {
            let shape = curriculum.chord(barreName)!
            let pose = Hand3DPoseEngine.pose(for: shape)
            precondition(pose.steps.first?.isBarre == true, "First step on \(barreName) should be barre")
            precondition(pose.steps.first?.barreStringRange != nil)
            precondition(pose.thumbVerticalOffset < -0.70, "Thumb should brace lower for barre leverage on \(barreName)")
            if let indexChain = pose.pressedJoints[1] {
                precondition(indexChain.isBarre && indexChain.pip.y < 0.20, "Barre index finger should lie flat across strings")
            }
        }

        // Verify single-note & open-string poses
        let fret5Pose = Hand3DPoseEngine.pose(for: [GuitarNote(string: 1, fret: 5, finger: nil, pluck: nil)], title: "Am Pentatonic")
        precondition(fret5Pose.steps.count == 1 && fret5Pose.focusFretRange.contains(5))
        let openPose = Hand3DPoseEngine.pose(for: [GuitarNote(string: 6, fret: 0, finger: nil, pluck: nil)], title: "Dây 6")
        precondition(openPose.steps.isEmpty && openPose.stringStates[0] == .open)

        // Verify lesson pose convenience
        let lessonPose = Hand3DPoseEngine.pose(for: curriculum.lesson("strum-g-d-em-c")!, curriculum: curriculum)
        precondition(lessonPose.chordName == "G")

        // Phase 17 Blender MakeHuman/MPFB2 CC0-1.0 22-bone Skinned Rig checks
        guard let rig = GuitarHandRigAsset.bundled() else {
            preconditionFailure("Failed to load bundled GuitarHandRigAsset")
        }
        precondition(rig.bones.count == 22, "Expected 22 bones, got \(rig.bones.count)")
        precondition((7720...11_500).contains(rig.handMesh.vertexCount), "Expected 7720...11500 vertices, got \(rig.handMesh.vertexCount)")
        precondition(rig.handMesh.submeshes.count == 10, "Expected 10 hand submeshes, got \(rig.handMesh.submeshes.count)")
        let submeshMaterials = Set(rig.handMesh.submeshes.map(\.material))
        for expectedTipMat in ["Mat_Tip1_Sky", "Mat_Tip2_Green", "Mat_Tip3_Gold", "Mat_Tip4_Coral"] {
            precondition(submeshMaterials.contains(expectedTipMat), "Missing fingertip cap material \(expectedTipMat)")
        }
        precondition(rig.gripPoses.count >= 249, "Expected >= 249 gripPoses, got \(rig.gripPoses.count)")
        precondition(rig.stageMeshes.count == 14, "Expected 14 stage meshes, got \(rig.stageMeshes.count)")
        precondition(rig.strings.count == 6, "Expected 6 strings, got \(rig.strings.count)")
        precondition(rig.fretXs.count == 10, "Expected 10 fretXs, got \(rig.fretXs.count)")

        let boneNames = Set(rig.bones.map(\.name))
        for expectedBone in ["forearm_L", "forearm_twist_L", "wrist_L", "index_03_L", "middle_03_L", "ring_03_L", "pinky_03_L", "thumb_03_L"] {
            precondition(boneNames.contains(expectedBone), "Missing anatomical bone \(expectedBone)")
        }

        // Vertex skinning invariants
        let vCount = rig.handMesh.vertexCount
        precondition(rig.handMesh.positions.count == vCount * 3)
        precondition(rig.handMesh.normals.count == vCount * 3)
        precondition(rig.handMesh.boneIndices.count == vCount * 4)
        precondition(rig.handMesh.boneWeights.count == vCount * 4)
        for v in 0..<vCount {
            var weightSum: Float = 0
            for j in 0..<4 {
                let bi = rig.handMesh.boneIndices[v * 4 + j]
                precondition(bi < 22, "Bone index out of bounds at vertex \(v): \(bi)")
                weightSum += rig.handMesh.boneWeights[v * 4 + j]
            }
            precondition(abs(weightSum - 1.0) <= 0.002, "Bone weights sum \(weightSum) != 1 at vertex \(v)")
        }

        // Topological bone ordering
        for (arrayIdx, bone) in rig.bones.enumerated() {
            precondition(bone.index == arrayIdx, "Bone index mismatch at \(arrayIdx)")
            precondition(bone.parentIndex < bone.index, "Bone \(bone.name) parentIndex \(bone.parentIndex) >= \(bone.index)")
            assertUnitQuat(bone.restLocalOrientation, label: "restLocalOrientation \(bone.name)")
        }

        // All 18 chords + open_idle present and unit quaternions valid
        for chord in curriculum.chords {
            precondition(rig.chordPoses[chord.name] != nil, "Missing chordPose for \(chord.name)")
        }
        precondition(rig.chordPoses["open_idle"] != nil, "Missing open_idle chordPose")

        for (name, snapshot) in rig.chordPoses {
            assertUnitQuat(snapshot.armatureOrientation, label: "armatureOrientation \(name)")
            precondition(snapshot.pressedBoneOrientations.count == 22 && snapshot.hoverBoneOrientations.count == 22)
            for b in 0..<22 {
                assertUnitQuat(snapshot.pressedBoneOrientations[b], label: "pressed \(name) bone \(b)")
                assertUnitQuat(snapshot.hoverBoneOrientations[b], label: "hover \(name) bone \(b)")
            }
        }

        // Active vs hover bone resolution & trunk invariance
        for chordName in ["C", "Em", "F·chặn", "Bm"] {
            let pose = Hand3DPoseEngine.pose(for: curriculum.chord(chordName)!)
            let allPressed = pose.resolvedRigPose(in: rig, pressedFingers: [1, 2, 3, 4])
            let allHover = pose.resolvedRigPose(in: rig, pressedFingers: [])
            precondition(allPressed.boneOrientations.count == 22 && allHover.boneOrientations.count == 22)

            // Trunk / thumb (fingerGroup == 0) remains identical regardless of pressedFingers
            for bone in rig.bones where bone.fingerGroup == 0 {
                precondition(
                    allPressed.boneOrientations[bone.index] == allHover.boneOrientations[bone.index],
                    "Trunk/thumb bone \(bone.name) should stay steady on \(chordName)"
                )
            }

            // At least one active finger bone differs between pressed and hover
            let activeGroups = Set(pose.steps.map(\.finger))
            let hasFingerDiff = rig.bones.contains { bone in
                activeGroups.contains(bone.fingerGroup) &&
                    allPressed.boneOrientations[bone.index] != allHover.boneOrientations[bone.index]
            }
            precondition(hasFingerDiff, "Expected pressed vs hover bone orientation difference for \(chordName)")
        }

        // Single-note, open-string, and multi-note (including unseen synthetic) resolution
        let singleNoteResolved = fret5Pose.resolvedRigPose(in: rig, pressedFingers: [1])
        precondition(fret5Pose.gripLookupKey == "1:5:1")
        precondition(singleNoteResolved.boneOrientations.count == 22 && singleNoteResolved.fingerTargets[1] != nil)

        let openResolved = openPose.resolvedRigPose(in: rig, pressedFingers: [])
        precondition(openPose.gripLookupKey == nil && openResolved.boneOrientations.count == 22)

        let unseenMultiPose = Hand3DPoseEngine.pose(for: [
            GuitarNote(string: 1, fret: 5, finger: 1, pluck: nil),
            GuitarNote(string: 4, fret: 7, finger: 3, pluck: nil),
        ], title: "Synthetic Multi")
        let unseenResolved = unseenMultiPose.resolvedRigPose(in: rig, pressedFingers: [1, 3])
        precondition(unseenResolved.boneOrientations.count == 22 && unseenResolved.fingerTargets[1] != nil && unseenResolved.fingerTargets[3] != nil)

        for lesson in curriculum.lessons {
            let p = Hand3DPoseEngine.pose(for: lesson, curriculum: curriculum)
            let resolved = p.resolvedRigPose(in: rig, pressedFingers: Set(p.steps.map(\.finger)))
            precondition(resolved.boneOrientations.count == 22)
        }

        // Phase 18 Mathematical 3D Forward-Kinematics (FK) Precision Gate (< 0.03 units / < 0.7 mm)
        let distalBoneNames: [Int: String] = [
            1: "index_03_L",
            2: "middle_03_L",
            3: "ring_03_L",
            4: "pinky_03_L",
        ]
        let boneByName = Dictionary(uniqueKeysWithValues: rig.bones.map { ($0.name, $0) })

        var maxChordFKError: Float = 0
        for chord in curriculum.chords {
            let pose = Hand3DPoseEngine.pose(for: chord)
            let resolved = pose.resolvedRigPose(in: rig, pressedFingers: [1, 2, 3, 4])
            let worldMats = computeBoneWorldMatrices(
                rig: rig,
                armaturePos: resolved.armaturePosition,
                armatureQuat: resolved.armatureOrientation,
                boneQuats: resolved.boneOrientations
            )
            let hasBarre = pose.steps.contains(where: { $0.isBarre && $0.finger == 1 })
            for (fg, target) in resolved.fingerTargets {
                guard (1...4).contains(fg), !(hasBarre && fg == 1) else { continue }
                guard let distalName = distalBoneNames[fg],
                      let bone = boneByName[distalName],
                      target.worldPoint.count >= 3 else {
                    preconditionFailure("Missing distal bone or target for finger \(fg) on \(chord.name)")
                }
                let padZ: Float = (fg == 4 ? -0.095 : -0.110) * (29.2 / 34.5)
                let padLocal = SIMD4<Float>(0, 0.87 * bone.length, padZ, 1)
                let padWorld = worldMats[bone.index] * padLocal
                let targetWorld = SIMD3<Float>(target.worldPoint[0], target.worldPoint[1], target.worldPoint[2])
                let err = simd_length(SIMD3<Float>(padWorld.x, padWorld.y, padWorld.z) - targetWorld)
                maxChordFKError = max(maxChordFKError, err)
                precondition(err < 0.03, "Chord \(chord.name) finger \(fg) FK error \(err) >= 0.03")
            }
        }

        var maxGripFKError: Float = 0
        for (key, grip) in rig.gripPoses {
            let parts = key.split(separator: "|").compactMap { token -> (string: Int, fret: Int, finger: Int)? in
                let nums = token.split(separator: ":").compactMap { Int($0) }
                guard nums.count == 3 else { return nil }
                return (nums[0], nums[1], nums[2])
            }
            let f1Frets = parts.filter { $0.finger == 1 }.map(\.fret)
            let isBarreGrip = f1Frets.count >= 2 && Set(f1Frets).count == 1

            let worldMats = computeBoneWorldMatrices(
                rig: rig,
                armaturePos: grip.armaturePosition,
                armatureQuat: grip.armatureOrientation,
                boneQuats: grip.pressedBoneOrientations
            )
            precondition(!grip.fingerTargets.isEmpty, "Empty fingerTargets in gripPose \(key)")
            for (rawFg, target) in grip.fingerTargets {
                guard let fg = Int(rawFg), (1...4).contains(fg) else {
                    preconditionFailure("Invalid gripPose finger target \(rawFg) for \(key)")
                }
                if isBarreGrip && fg == 1 {
                    guard let indexTip = boneByName["index_03_L"],
                          target.worldPoint.count >= 3 else {
                        preconditionFailure("Missing barre index tip bone/target on gripPose \(key)")
                    }
                    let tipWorld = worldMats[indexTip.index] * SIMD4<Float>(0, indexTip.length, 0, 1)
                    let fretX = target.worldPoint[0]
                    precondition(abs(tipWorld.x - fretX) < 0.55 && tipWorld.z < 0.30,
                                 "Barre index tip should press along barre fret on gripPose \(key)")
                    continue
                }
                guard let distalName = distalBoneNames[fg],
                      let bone = boneByName[distalName],
                      target.worldPoint.count >= 3 else {
                    preconditionFailure("Invalid gripPose finger target \(rawFg) for \(key)")
                }
                let padZ: Float = (fg == 4 ? -0.095 : -0.110) * (29.2 / 34.5)
                let padLocal = SIMD4<Float>(0, 0.87 * bone.length, padZ, 1)
                let padWorld = worldMats[bone.index] * padLocal
                let targetWorld = SIMD3<Float>(target.worldPoint[0], target.worldPoint[1], target.worldPoint[2])
                let err = simd_length(SIMD3<Float>(padWorld.x, padWorld.y, padWorld.z) - targetWorld)
                maxGripFKError = max(maxGripFKError, err)
                precondition(err < 0.03, "GripPose \(key) finger \(fg) FK error \(err) >= 0.03")
            }
        }

        // Verify barre Finger 1 spans flat across barred strings along the barre fret
        for barreName in ["F·chặn", "Bm", "F#m"] {
            let pose = Hand3DPoseEngine.pose(for: curriculum.chord(barreName)!)
            let resolved = pose.resolvedRigPose(in: rig, pressedFingers: [1, 2, 3, 4])
            let worldMats = computeBoneWorldMatrices(
                rig: rig,
                armaturePos: resolved.armaturePosition,
                armatureQuat: resolved.armatureOrientation,
                boneQuats: resolved.boneOrientations
            )
            guard let indexBase = boneByName["index_01_L"],
                  let indexTip = boneByName["index_03_L"],
                  let target1 = resolved.fingerTargets[1],
                  target1.worldPoint.count >= 3 else {
                preconditionFailure("Missing barre index bones/target on \(barreName)")
            }
            let baseWorld = worldMats[indexBase.index] * SIMD4<Float>(0, 0, 0, 1)
            let tipWorld = worldMats[indexTip.index] * SIMD4<Float>(0, indexTip.length, 0, 1)
            let fretX = target1.worldPoint[0]
            precondition(abs(baseWorld.x - fretX) < 0.45 && abs(tipWorld.x - fretX) < 0.45,
                         "Barre index should align with barre fret on \(barreName)")
            precondition(baseWorld.z < 0.30 && tipWorld.z < 0.30,
                         "Barre index should press flat along strings on \(barreName)")
            precondition(abs(baseWorld.y - tipWorld.y) > 0.70,
                         "Barre index should span across barred strings on \(barreName)")
        }

        precondition(maxChordFKError < 0.03 && maxGripFKError < 0.03)

        // Phase 19: Anchor Finger Solver, Virtual Capo 3D Offset & Strum Direction / Capo Scoring
        let chordC = curriculum.chord("C")!
        let chordAm = curriculum.chord("Am")!
        let chordE = curriculum.chord("E")!
        let chordEm = curriculum.chord("Em")!
        let chordD = curriculum.chord("D")!
        let chordDm = curriculum.chord("Dm")!

        let cToAmAnchors = Hand3DPoseEngine.anchorFingers(from: chordC, to: chordAm)
        let fixedFingersCAm = Set(cToAmAnchors.filter { $0.kind == .fixed }.map(\.finger))
        precondition(fixedFingersCAm == [1, 2], "C <-> Am must keep fixed anchor fingers 1 and 2, got \(fixedFingersCAm)")
        let cToAmText = Hand3DPoseEngine.anchorCoachingText(from: chordC, to: chordAm) ?? ""
        precondition(cToAmText.contains("Ngón 1") && cToAmText.contains("Ngón 2"), "Missing anchor coaching text for C -> Am")

        let eToEmAnchors = Hand3DPoseEngine.anchorFingers(from: chordE, to: chordEm)
        let fixedEEm = Set(eToEmAnchors.filter { $0.kind == .fixed }.map(\.finger))
        precondition(fixedEEm == [2, 3], "E <-> Em must keep fingers 2 and 3 anchored, got \(fixedEEm)")

        let dToDm = Hand3DPoseEngine.anchorFingers(from: chordD, to: chordDm)
        precondition(dToDm.contains(where: { $0.finger == 3 && $0.kind == .fixed }), "D <-> Dm must keep finger 3 anchored on D2 P3")

        // Virtual Capo chord name, fret, pitch-class, and monotonic 3D world-X shift
        precondition(Hand3DPoseEngine.transposedChordName("C", capoFret: 2) == "D")
        precondition(Hand3DPoseEngine.transposedChordName("Am", capoFret: 2) == "Bm")
        precondition(Hand3DPoseEngine.transposedChordName("Em", capoFret: 3) == "Gm")
        precondition(Hand3DPoseEngine.transposedChordName("F·chặn", capoFret: 1) == "F#")
        precondition(Hand3DPoseEngine.transposedFrets([nil, 3, 2, 0, 1, 0], capoFret: 2) == [nil, 5, 4, 2, 3, 2])
        precondition(Hand3DPoseEngine.transposedPitchClasses([0, 4, 7], capoFret: 2) == [2, 6, 9])

        var prevOffset: Float = 0
        for capo in 1...7 {
            let off = Hand3DPoseEngine.worldXOffset(capoFret: capo, rig: rig)
            precondition(off > prevOffset, "Virtual capo 3D worldXOffset must strictly increase at fret \(capo)")
            prevOffset = off
        }

        // PlayAlongScorer Virtual Capo + Strum Direction grading
        if let strumLesson = curriculum.lesson("strum-tet-festival") {
            let track = PlayTrack(lesson: strumLesson)
            var scorer = PlayAlongScorer(track: track, speed: 1.0, waitMode: false, capoFret: 2)
            if let firstGroup = track.chords.values.sorted(by: { $0.beat < $1.beat }).first {
                let t = scorer.songTime(forBeat: firstGroup.beat)
                let shiftedPCs = Hand3DPoseEngine.transposedPitchClasses(firstGroup.pitchClasses, capoFret: 2)
                var fakeChroma = [Float](repeating: 0.02, count: 12)
                for pc in shiftedPCs { fakeChroma[pc] = 1.0 }
                let hit = scorer.input(time: t, midi: nil, isOnset: true, chroma: fakeChroma, strumDirection: .down)
                precondition(hit != nil, "Expected capo-shifted chord hit on strum-tet-festival")
                precondition(scorer.checkedStrumDirections == 1 && scorer.matchedStrumDirections == 1)
            }
        }

        // App Store Readiness & Quantized CoreML Size Gate
        let fm = FileManager.default
        precondition(fm.fileExists(atPath: "Sakura Guitar/PrivacyInfo.xcprivacy"), "Missing PrivacyInfo.xcprivacy")
        precondition(fm.fileExists(atPath: "SakuraGuitar.storekit"), "Missing SakuraGuitar.storekit")
        for modelFile in ["Sakura Guitar/MLModels/TabSymbols.mlmodel", "Sakura Guitar/MLModels/MusicSymbols.mlmodel"] {
            let attrs = try? fm.attributesOfItem(atPath: modelFile)
            let bytes = (attrs?[.size] as? NSNumber)?.intValue ?? 0
            precondition(bytes > 5_000_000 && bytes < 22_000_000, "Expected quantized 8-bit CoreML model < 22 MB for \(modelFile), got \(bytes)")
        }

        // Phase 21: Wikimedia Commons CC BY-SA 3.0 Real Chord Photographs (18 curriculum chords + Am7)
        precondition(Hand3DPoseEngine.chordPhotoSlug(for: "") == nil, "Empty chordName must return nil slug")
        precondition(Hand3DPoseEngine.chordPhotoSlug(for: "D1 · P5") == nil, "Single-note title must return nil slug")

        var verifiedPhotoSlugs: Set<String> = []
        let allExpectedChordNames = curriculum.chords.map(\.name) + ["Am7"]
        for chordName in allExpectedChordNames {
            guard let iosAssetName = Hand3DPoseEngine.chordPhotoSlug(for: chordName),
                  let rawSlug = Hand3DPoseEngine.chordPhotoRawSlug(for: chordName) else {
                preconditionFailure("Missing chordPhotoSlug mapping for \(chordName)")
            }
            precondition(iosAssetName == "chord_photo_\(rawSlug)", "Unexpected iOS asset name \(iosAssetName)")
            verifiedPhotoSlugs.insert(rawSlug)

            let imagesetDir = "Sakura Guitar/Assets.xcassets/ChordPhotos/\(iosAssetName).imageset"
            let contentsPath = "\(imagesetDir)/Contents.json"
            let jpgPath = "\(imagesetDir)/\(iosAssetName).jpg"
            precondition(fm.fileExists(atPath: contentsPath), "Missing Contents.json for \(chordName) at \(contentsPath)")
            precondition(fm.fileExists(atPath: jpgPath), "Missing chord photo JPEG for \(chordName) at \(jpgPath)")

            if let data = try? Data(contentsOf: URL(fileURLWithPath: jpgPath)) {
                precondition(data.count > 20_000 && data.count < 200_000, "Unexpected chord photo size \(data.count) for \(jpgPath)")
                precondition(data[0] == 0xFF && data[1] == 0xD8, "Invalid JPEG magic header for \(jpgPath)")
            } else {
                preconditionFailure("Unable to read chord photo data at \(jpgPath)")
            }

            let androidJpgPath = "android/app/src/main/assets/chord_photos/\(rawSlug).jpg"
            precondition(fm.fileExists(atPath: androidJpgPath), "Missing synced Android chord photo at \(androidJpgPath)")
        }
        precondition(verifiedPhotoSlugs.count == 19, "Expected 19 distinct chord photo slugs, got \(verifiedPhotoSlugs.count)")

        // Phase 22: Biomechanical 3-Phase Chord Transition Trajectory Verification (18 x 18 = 324 transitions)
        verifyBiomechanicalTransitions(curriculum: curriculum, rig: rig)
    }

    private static func verifyBiomechanicalTransitions(curriculum: Curriculum, rig: GuitarHandRigAsset) {
        let allChordPoses = curriculum.chords.map { Hand3DPoseEngine.pose(for: $0) }
        precondition(allChordPoses.count == 18, "Expected 18 chord poses for trajectory verification")

        let checkpointUs: [Float] = [0.0, 0.2, 0.5, 0.8, 1.0]
        let frameSteps = 25 // ~60fps across 0.42s chord transition (du = 0.04)
        var maxObservedStepDeg: Float = 0
        var prevFrame = Hand3DTransitionFrame(boneCount: rig.bones.count)
        var currFrame = Hand3DTransitionFrame(boneCount: rig.bones.count)

        for fromPose in allChordPoses {
            let fromName = fromPose.chordName ?? fromPose.title
            let fromResolved = fromPose.resolvedRigPose(in: rig, pressedFingers: [1, 2, 3, 4])

            for toPose in allChordPoses {
                let toName = toPose.chordName ?? toPose.title
                let toResolved = toPose.resolvedRigPose(in: rig, pressedFingers: [1, 2, 3, 4])
                let label = "\(fromName) -> \(toName)"

                let traj = Hand3DTransitionTrajectory(
                    rig: rig,
                    fromPose: fromPose,
                    fromPressed: [1, 2, 3, 4],
                    fromCapo: 0,
                    toPose: toPose,
                    toPressed: [1, 2, 3, 4],
                    toCapo: 0
                )

                // 1. Finite normalized quaternions across all 22 bones at u = 0, 0.2, 0.5, 0.8, 1.0
                for u in checkpointUs {
                    traj.evaluate(at: u, into: &currFrame)
                    assertFiniteVec3(currFrame.armaturePosition, label: "\(label) armPos u=\(u)")
                    assertUnitSimdQuat(currFrame.armatureOrientation, label: "\(label) armQuat u=\(u)")
                    precondition(currFrame.boneOrientations.count == 22, "Expected 22 bones on \(label)")
                    for b in 0..<22 {
                        assertUnitSimdQuat(currFrame.boneOrientations[b], label: "\(label) bone \(b) u=\(u)")
                    }
                    for finger in 1...4 {
                        let cw = currFrame.contactWeight(forFinger: finger)
                        precondition(cw.isFinite && cw >= -1e-5 && cw <= 1.00001, "Invalid contactWeight \(cw) on \(label) finger \(finger) u=\(u)")
                    }
                }

                // 2. Continuous quaternion trajectory across 0...1 (max step angle < 25°, zero antipodal flips)
                traj.evaluate(at: 0.0, into: &prevFrame)
                assertPoseMatchesResolved(prevFrame, resolved: fromResolved, label: "\(label) u=0")

                for step in 1...frameSteps {
                    let u = Float(step) / Float(frameSteps)
                    traj.evaluate(at: u, into: &currFrame)

                    let armDot = simd_dot(prevFrame.armatureOrientation.vector, currFrame.armatureOrientation.vector)
                    precondition(armDot > 0.0, "Antipodal armature flip on \(label) step \(step): dot=\(armDot)")
                    let armDeg = quatAngleDegrees(prevFrame.armatureOrientation, currFrame.armatureOrientation)
                    precondition(armDeg < 25.0, "Armature step angle \(armDeg)° >= 25° on \(label) step \(step)")
                    maxObservedStepDeg = max(maxObservedStepDeg, armDeg)

                    for b in 0..<22 {
                        let dotVal = simd_dot(prevFrame.boneOrientations[b].vector, currFrame.boneOrientations[b].vector)
                        precondition(dotVal > 0.0, "Antipodal bone flip on \(label) bone \(b) (\(rig.bones[b].name)) step \(step): dot=\(dotVal)")
                        let deg = quatAngleDegrees(prevFrame.boneOrientations[b], currFrame.boneOrientations[b])
                        precondition(deg < 25.0, "Bone \(b) (\(rig.bones[b].name)) step angle \(deg)° >= 25° on \(label) step \(step)")
                        maxObservedStepDeg = max(maxObservedStepDeg, deg)
                    }

                    swap(&prevFrame, &currFrame)
                }

                // Exact target convergence at u = 1.0 (now in prevFrame after swap on step == frameSteps)
                assertPoseMatchesResolved(prevFrame, resolved: toResolved, label: "\(label) u=1")
            }
        }

        // 3. Anchor-Finger Pinning: C -> Am (fingers 1 & 2) and D -> Dm (finger 3)
        let poseC = Hand3DPoseEngine.pose(for: curriculum.chord("C")!)
        let poseAm = Hand3DPoseEngine.pose(for: curriculum.chord("Am")!)
        let poseD = Hand3DPoseEngine.pose(for: curriculum.chord("D")!)
        let poseDm = Hand3DPoseEngine.pose(for: curriculum.chord("Dm")!)
        let poseG = Hand3DPoseEngine.pose(for: curriculum.chord("G")!)
        let poseE = Hand3DPoseEngine.pose(for: curriculum.chord("E")!)
        let poseEm = Hand3DPoseEngine.pose(for: curriculum.chord("Em")!)
        let poseFBarre = Hand3DPoseEngine.pose(for: curriculum.chord("F·chặn")!)

        let trajCAm = Hand3DTransitionTrajectory(rig: rig, fromPose: poseC, toPose: poseAm)
        precondition(trajCAm.anchoredFingers == [1, 2], "C -> Am must anchor fingers [1, 2], got \(trajCAm.anchoredFingers)")
        for sample in 0...20 {
            let u = Float(sample) / 20.0
            let f = trajCAm.evaluate(at: u)
            precondition(f.contactWeight(forFinger: 1) == 1.0 && f.contactWeight(forFinger: 2) == 1.0,
                         "C -> Am anchor fingers 1 & 2 must keep contactWeight == 1.0 at u=\(u)")
        }
        precondition(trajCAm.evaluate(at: 0.5).contactWeight(forFinger: 3) == 0.0,
                     "C -> Am moving finger 3 must release string (contactWeight == 0) at u=0.5")
        precondition(trajCAm.evaluate(at: 1.0).contactWeight(forFinger: 3) == 1.0,
                     "C -> Am moving finger 3 must press target string (contactWeight == 1) at u=1.0")

        let trajDDm = Hand3DTransitionTrajectory(rig: rig, fromPose: poseD, toPose: poseDm)
        precondition(trajDDm.anchoredFingers == [3], "D -> Dm must anchor finger [3], got \(trajDDm.anchoredFingers)")
        for sample in 0...20 {
            let u = Float(sample) / 20.0
            let f = trajDDm.evaluate(at: u)
            precondition(f.contactWeight(forFinger: 3) == 1.0,
                         "D -> Dm anchor finger 3 must keep contactWeight == 1.0 at u=\(u)")
        }
        precondition(trajDDm.evaluate(at: 0.5).contactWeight(forFinger: 1) == 0.0 &&
                     trajDDm.evaluate(at: 0.5).contactWeight(forFinger: 2) == 0.0,
                     "D -> Dm moving fingers 1 & 2 must achieve contactWeight == 0 at u=0.5")

        let trajEEm = Hand3DTransitionTrajectory(rig: rig, fromPose: poseE, toPose: poseEm)
        precondition(trajEEm.anchoredFingers == [2, 3], "E -> Em must anchor fingers [2, 3], got \(trajEEm.anchoredFingers)")
        precondition(trajEEm.evaluate(at: 0.0).contactWeight(forFinger: 1) == 1.0 &&
                     trajEEm.evaluate(at: 0.5).contactWeight(forFinger: 1) == 0.0 &&
                     trajEEm.evaluate(at: 1.0).contactWeight(forFinger: 1) == 0.0,
                     "E -> Em releasing finger 1 must ramp 1 -> 0 and stay released")

        // Capo shift breaks anchor because physical fret (fret + capo) changes
        let trajCapoShift = Hand3DTransitionTrajectory(
            rig: rig,
            fromPose: poseC,
            fromCapo: 0,
            toPose: poseAm,
            toCapo: 2
        )
        precondition(trajCapoShift.anchoredFingers.isEmpty, "Capo 0 -> Capo 2 shift must lift fingers across frets")

        // 4. Mid-air moving fingers (C -> G, E -> F·chặn) achieve contactWeight == 0 at u = 0.5 and exact target at u = 1.0
        let trajCG = Hand3DTransitionTrajectory(rig: rig, fromPose: poseC, toPose: poseG)
        precondition(trajCG.anchoredFingers.isEmpty, "C -> G has no shared anchor fingers")
        precondition(abs(trajCG.recommendedDuration - 0.42) < 1e-6, "Expected 0.42s chord duration")
        let cgMid = trajCG.evaluate(at: 0.5)
        for finger in 1...4 {
            precondition(cgMid.contactWeight(forFinger: finger) == 0.0,
                         "C -> G finger \(finger) must be airborne (contactWeight == 0) at u=0.5")
        }
        let cgStartZ = trajCG.evaluate(at: 0.0).armaturePosition.z
        let cgEndZ = trajCG.evaluate(at: 1.0).armaturePosition.z
        precondition(cgMid.armaturePosition.z > 0.5 * (cgStartZ + cgEndZ) + 0.08,
                     "C -> G mid-transition must apply normal +Z clearance lift above strings")
        let cgEnd = trajCG.evaluate(at: 1.0)
        assertPoseMatchesResolved(cgEnd, resolved: poseG.resolvedRigPose(in: rig, pressedFingers: [1, 2, 3, 4]), label: "C -> G u=1")
        precondition(cgEnd.contactWeight(forFinger: 1) == 1.0 &&
                     cgEnd.contactWeight(forFinger: 2) == 1.0 &&
                     cgEnd.contactWeight(forFinger: 3) == 1.0 &&
                     cgEnd.contactWeight(forFinger: 4) == 0.0,
                     "C -> G end contact weights must match G chord active fingers 1, 2, 3")

        let trajEFBarre = Hand3DTransitionTrajectory(rig: rig, fromPose: poseE, toPose: poseFBarre)
        precondition(trajEFBarre.anchoredFingers.isEmpty, "E -> F·chặn has no shared anchor fingers")
        let efMid = trajEFBarre.evaluate(at: 0.5)
        for finger in 1...4 {
            precondition(efMid.contactWeight(forFinger: finger) == 0.0,
                         "E -> F·chặn finger \(finger) must be airborne (contactWeight == 0) at u=0.5")
        }
        // Verify anatomical landing stagger: lead barre index (finger 1) touches down ahead of pinky (finger 4)
        let efLanding = trajEFBarre.evaluate(at: 0.88)
        precondition(efLanding.contactWeight(forFinger: 1) > efLanding.contactWeight(forFinger: 4),
                     "Lead barre index finger 1 must land ahead of pinky finger 4 during Phase 3")
        let efEnd = trajEFBarre.evaluate(at: 1.0)
        assertPoseMatchesResolved(efEnd, resolved: poseFBarre.resolvedRigPose(in: rig, pressedFingers: [1, 2, 3, 4]), label: "E -> F·chặn u=1")
        for finger in 1...4 {
            precondition(efEnd.contactWeight(forFinger: finger) == 1.0,
                         "E -> F·chặn finger \(finger) must reach full contactWeight == 1.0 at u=1.0")
        }

        // 5. Single-finger step press duration (~0.26s) & zero unnecessary wrist lift
        let trajStep = Hand3DTransitionTrajectory(
            rig: rig,
            fromPose: poseC,
            fromPressed: [1],
            fromCapo: 0,
            toPose: poseC,
            toPressed: [1, 2],
            toCapo: 0
        )
        precondition(abs(trajStep.recommendedDuration - 0.26) < 1e-6, "Expected 0.26s single-finger step duration")
        precondition(trajStep.anchoredFingers == [1], "Already-placed finger 1 must stay anchored during step 2")
        precondition(trajStep.normalClearancePeak == 0.0, "Same-chord step press must not lift anchored wrist")
        precondition(maxObservedStepDeg < 25.0)
    }

    private static func assertFiniteVec3(_ v: SIMD3<Float>, label: String) {
        precondition(v.x.isFinite && v.y.isFinite && v.z.isFinite, "Non-finite vec3 \(v) for \(label)")
    }

    private static func assertUnitSimdQuat(_ q: simd_quatf, label: String) {
        let v = q.vector
        precondition(v.x.isFinite && v.y.isFinite && v.z.isFinite && v.w.isFinite, "Non-finite quat \(v) for \(label)")
        let norm = simd_length(v)
        precondition(norm >= 0.999 && norm <= 1.001, "Non-unit simd_quatf \(norm) for \(label)")
    }

    private static func quatAngleDegrees(_ a: simd_quatf, _ b: simd_quatf) -> Float {
        let ua = Hand3DTransitionTrajectory.normalizeQuat(a).vector
        var ub = Hand3DTransitionTrajectory.normalizeQuat(b).vector
        if simd_dot(ua, ub) < 0 {
            ub = -ub
        }
        let rad = 4.0 * atan2f(simd_length(ua - ub), simd_length(ua + ub))
        return rad * 180.0 / Float.pi
    }

    private static func assertPoseMatchesResolved(
        _ frame: Hand3DTransitionFrame,
        resolved: ResolvedRigBonePose,
        label: String
    ) {
        let targetPos = SIMD3<Float>(resolved.armaturePosition[0], resolved.armaturePosition[1], resolved.armaturePosition[2])
        let posErr = simd_length(frame.armaturePosition - targetPos)
        precondition(posErr < 1e-4, "Armature position mismatch \(posErr) on \(label)")

        let targetArmQ = Hand3DTransitionTrajectory.normalizeQuat(simd_quatf(
            ix: resolved.armatureOrientation[0],
            iy: resolved.armatureOrientation[1],
            iz: resolved.armatureOrientation[2],
            r: resolved.armatureOrientation[3]
        ))
        let armDeg = quatAngleDegrees(frame.armatureOrientation, targetArmQ)
        precondition(armDeg < 0.05, "Armature orientation mismatch \(armDeg)° on \(label)")

        for b in 0..<22 {
            let rq = resolved.boneOrientations[b]
            let targetBoneQ = Hand3DTransitionTrajectory.normalizeQuat(simd_quatf(
                ix: rq[0],
                iy: rq[1],
                iz: rq[2],
                r: rq[3]
            ))
            let boneDeg = quatAngleDegrees(frame.boneOrientations[b], targetBoneQ)
            precondition(boneDeg < 0.05, "Bone \(b) orientation mismatch \(boneDeg)° on \(label)")
        }
    }

    private static func computeBoneWorldMatrices(
        rig: GuitarHandRigAsset,
        armaturePos: [Float],
        armatureQuat: [Float],
        boneQuats: [[Float]]
    ) -> [simd_float4x4] {
        let armT = simd_float4x4(translation: SIMD3<Float>(armaturePos[0], armaturePos[1], armaturePos[2]))
        let armR = simd_float4x4(
            simd_quatf(ix: armatureQuat[0], iy: armatureQuat[1], iz: armatureQuat[2], r: armatureQuat[3])
        )
        let armWorld = armT * armR

        var worldMats = Array(repeating: matrix_identity_float4x4, count: rig.bones.count)
        for bone in rig.bones {
            let localT = simd_float4x4(translation: SIMD3<Float>(
                bone.restLocalPosition[0],
                bone.restLocalPosition[1],
                bone.restLocalPosition[2]
            ))
            let q = boneQuats[bone.index]
            let localR = simd_float4x4(simd_quatf(ix: q[0], iy: q[1], iz: q[2], r: q[3]))
            let local = localT * localR
            let parent = bone.parentIndex < 0 ? armWorld : worldMats[bone.parentIndex]
            worldMats[bone.index] = parent * local
        }
        return worldMats
    }

    private static func assertUnitQuat(_ q: [Float], label: String) {
        precondition(q.count == 4, "Expected 4 quaternion components for \(label)")
        let norm = sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3])
        precondition(norm >= 0.999 && norm <= 1.001, "Non-unit quaternion \(norm) for \(label)")
    }
}

private extension simd_float4x4 {
    init(translation t: SIMD3<Float>) {
        self.init(columns: (
            SIMD4<Float>(1, 0, 0, 0),
            SIMD4<Float>(0, 1, 0, 0),
            SIMD4<Float>(0, 0, 1, 0),
            SIMD4<Float>(t.x, t.y, t.z, 1)
        ))
    }
}
