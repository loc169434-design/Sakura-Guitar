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
    }
}
