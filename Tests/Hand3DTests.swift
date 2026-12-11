import Foundation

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
        precondition(rig.handMesh.vertexCount == 7720, "Expected 7720 vertices, got \(rig.handMesh.vertexCount)")
        precondition(rig.handMesh.submeshes.count == 6, "Expected 6 hand submeshes, got \(rig.handMesh.submeshes.count)")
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
    }

    private static func assertUnitQuat(_ q: [Float], label: String) {
        precondition(q.count == 4, "Expected 4 quaternion components for \(label)")
        let norm = sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2] + q[3] * q[3])
        precondition(norm >= 0.999 && norm <= 1.001, "Non-unit quaternion \(norm) for \(label)")
    }
}
