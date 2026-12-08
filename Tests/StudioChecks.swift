import Foundation

enum StudioChecks {
    static func run(_ curriculum: Curriculum) {
        // 1. MusicTheoryEngine: Am Minor Pentatonic (pitch classes A=9, C=0, D=2, E=4, G=7)
        let amPent = MusicTheoryEngine.positions(rootPitchClass: 9, scale: .minorPentatonic, box: .all)
        let amPitchClasses = Set(amPent.map { ($0.midi % 12 + 12) % 12 })
        precondition(amPitchClasses == Set([9, 0, 2, 4, 7]), "Unexpected Am pentatonic pitch classes: \(amPitchClasses)")
        precondition(amPent.contains { $0.string == 6 && $0.fret == 5 && $0.isRoot && $0.noteName == "A" && $0.degreeLabel == "1" })
        precondition(amPent.contains { $0.string == 1 && $0.fret == 8 && !$0.isRoot && $0.noteName == "C" && $0.degreeLabel == "♭3" })

        let midBox = MusicTheoryEngine.positions(rootPitchClass: 9, scale: .minorPentatonic, box: .midBox)
        precondition(midBox.allSatisfy { (4...8).contains($0.fret) })
        precondition(midBox.count == 12, "Expected 12 midBox Am pentatonic positions, got \(midBox.count)")

        precondition(JamProgression.presets.count == 5)
        for preset in JamProgression.presets {
            precondition(!preset.chordNames.isEmpty)
            for chordName in preset.chordNames {
                precondition(curriculum.chord(chordName) != nil, "Preset chord missing: \(chordName)")
            }
        }

        // 2. EarTrainerEngine determinism, option counts, and no back-to-back repeats
        for mode in EarTrainingMode.allCases {
            let roundA = EarTrainerEngine.makeRound(mode: mode, chords: curriculum.chords, count: 8, seed: 42)
            let roundB = EarTrainerEngine.makeRound(mode: mode, chords: curriculum.chords, count: 8, seed: 42)
            precondition(roundA == roundB && roundA.count == 8)
            let expectedOptions = mode == .chordQuality ? 2 : 4
            for idx in roundA.indices {
                let q = roundA[idx]
                precondition(q.options.count == expectedOptions && Set(q.options).count == expectedOptions)
                precondition((0..<q.options.count).contains(q.answerIndex))
                if idx > 0 {
                    let prev = roundA[idx - 1]
                    precondition(q.options[q.answerIndex] != prev.options[prev.answerIndex], "Back-to-back answer repeat in \(mode)")
                }
            }
        }

        // 3. AchievementEngine unlock thresholds
        let locked = AchievementEngine.evaluate(
            completed: [],
            curriculum: curriculum,
            streakDays: 0,
            longestStreak: 0,
            bestChordCPM: 10,
            bestEarPercent: 40
        )
        precondition(locked.count == 8 && locked.allSatisfy { !$0.unlocked })

        let unlocked = AchievementEngine.evaluate(
            completed: Set(["open-strings-01", "strum-style-pop", "strum-style-ballad", "strum-style-slow-rock", "strum-style-valse", "strum-style-bolero", "song-lagrima", "song-adelita", "song-ode-to-joy", "song-greensleeves", "barre-f-c-am-g", "scale-am-pentatonic"]),
            curriculum: curriculum,
            streakDays: 7,
            longestStreak: 7,
            bestChordCPM: 28,
            bestEarPercent: 88
        )
        precondition(unlocked.count == 8 && unlocked.allSatisfy(\.unlocked), "Expected all 8 badges unlocked: \(unlocked.filter { !$0.unlocked }.map(\.id))")
    }
}
