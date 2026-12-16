import Foundation

func checkLiveTutor() throws {
    let source = URL(fileURLWithPath: "Sakura Guitar/Resources/guitar-curriculum.json")
    let data = try Data(contentsOf: source)
    let curriculum = try Curriculum.load(from: data)
    checkLiveTutor(curriculum)
}

func checkLiveTutor(_ curriculum: Curriculum) {
    LiveTutorChecks.run(curriculum)
}

enum LiveTutorChecks {
    private static func estimateSingleNoteReading(midi: Int, centsOffset: Double = 0) -> PitchReading {
        let baseSamples = PracticeSound.guitar(midi: midi, reference: 440, length: 0.6, instrument: .acoustic)
        let steady = Array(baseSamples[5_000..<14_000])
        guard let detected = PitchDetector.estimate(steady, sampleRate: PracticeSound.rate) else {
            preconditionFailure("PitchDetector failed on synthetic guitar MIDI \(midi)")
        }
        if abs(centsOffset) < 1e-6 {
            return detected
        }
        let exact = Pitch.frequency(midi, reference: 440) * pow(2.0, centsOffset / 1_200.0)
        return PitchReading(frequency: exact, confidence: detected.confidence)
    }

    static func run(_ curriculum: Curriculum) {
        let chordByName = Dictionary(uniqueKeysWithValues: curriculum.chords.map { ($0.name, $0) })
        guard let cShape = chordByName["C"],
              let amShape = chordByName["Am"],
              let dShape = chordByName["D"],
              let emShape = chordByName["Em"] else {
            preconditionFailure("Missing core chords in curriculum")
        }

        // (a) Clean C chord -> matched == true, diagnosis == nil
        let cleanCAudio = PracticeSound.chord(frets: cShape.frets, stroke: "d", length: 1.2, instrument: .acoustic)
        let cleanCResult = LiveTutorEngine.diagnoseChord(
            chordName: "C",
            frets: cShape.frets,
            fingers: cShape.fingers,
            samples: cleanCAudio,
            sampleRate: PracticeSound.rate,
            allChords: curriculum.chords,
            expectedStroke: "d"
        )
        precondition(
            cleanCResult.matched && cleanCResult.diagnosis == nil,
            "Expected clean C chord to match with nil diagnosis, got matched=\(cleanCResult.matched), diag=\(String(describing: cleanCResult.diagnosis))"
        )
        for s in 1...5 {
            precondition(cleanCResult.stringStatuses[s] == true, "Expected string D\(s) ringing on clean C chord")
        }

        // Verify all 18 curriculum chords cleanly pass with matched == true and diagnosis == nil
        for shape in curriculum.chords {
            let audio = PracticeSound.chord(frets: shape.frets, stroke: "d", length: 1.2, instrument: .acoustic)
            let res = LiveTutorEngine.diagnoseChord(
                chordName: shape.name,
                frets: shape.frets,
                fingers: shape.fingers,
                samples: audio,
                sampleRate: PracticeSound.rate,
                allChords: curriculum.chords
            )
            precondition(
                res.matched && res.diagnosis == nil,
                "Expected clean \(shape.name) to match without false diagnosis, got matched=\(res.matched), score=\(res.score), diag=\(String(describing: res.diagnosis))"
            )
        }

        // (b) C chord with D2·P1 muted ([nil, 3, 2, 0, nil, 0]) -> .mutedChordString pinpointing problemString == 2, problemFinger == 1
        let mutedD2CAudio = PracticeSound.chord(
            frets: [nil, 3, 2, 0, nil, 0],
            stroke: "d",
            length: 1.2,
            instrument: .acoustic
        )
        let mutedD2Result = LiveTutorEngine.diagnoseChord(
            chordName: "C",
            frets: cShape.frets,
            fingers: cShape.fingers,
            samples: mutedD2CAudio,
            sampleRate: PracticeSound.rate,
            allChords: curriculum.chords
        )
        precondition(!mutedD2Result.matched, "C chord with D2·P1 muted should not verify as clean")
        precondition(
            mutedD2Result.diagnosis?.kind == .mutedChordString,
            "Expected .mutedChordString on C with D2 muted, got \(String(describing: mutedD2Result.diagnosis))"
        )
        precondition(mutedD2Result.diagnosis?.problemString == 2, "Expected problemString == 2, got \(String(describing: mutedD2Result.diagnosis?.problemString))")
        precondition(mutedD2Result.diagnosis?.problemFinger == 1, "Expected problemFinger == 1, got \(String(describing: mutedD2Result.diagnosis?.problemFinger))")
        precondition(mutedD2Result.diagnosis?.targetFret == 1)
        precondition(mutedD2Result.stringStatuses[2] == false)

        // Verify decimated (~14.7 kHz) microphone stream also pinpoints muted D2·P1 on C
        let stride3 = 3
        let mutedD2Decimated = stride(from: 0, to: mutedD2CAudio.count - stride3 + 1, by: stride3).map { i in
            mutedD2CAudio[i..<(i + stride3)].reduce(0, +) / Float(stride3)
        }
        let mutedD2DecResult = LiveTutorEngine.diagnoseChord(
            chordName: "C",
            frets: cShape.frets,
            fingers: cShape.fingers,
            samples: mutedD2Decimated,
            sampleRate: PracticeSound.rate / Double(stride3),
            allChords: curriculum.chords
        )
        precondition(
            mutedD2DecResult.diagnosis?.kind == .mutedChordString && mutedD2DecResult.diagnosis?.problemString == 2,
            "Expected 14.7 kHz mic stream to pinpoint muted D2·P1 on C, got \(String(describing: mutedD2DecResult.diagnosis))"
        )

        // (c) D chord with accidental open D6 ([0, nil, 0, 2, 3, 2]) -> .struckMutedBass pinpointing problemString == 6
        let dWithOpenD6Audio = PracticeSound.chord(
            frets: [0, nil, 0, 2, 3, 2],
            stroke: "d",
            length: 1.2,
            instrument: .acoustic
        )
        let dStruckBassResult = LiveTutorEngine.diagnoseChord(
            chordName: "D",
            frets: dShape.frets,
            fingers: dShape.fingers,
            samples: dWithOpenD6Audio,
            sampleRate: PracticeSound.rate,
            allChords: curriculum.chords
        )
        precondition(
            dStruckBassResult.diagnosis?.kind == .struckMutedBass && dStruckBassResult.diagnosis?.problemString == 6,
            "Expected .struckMutedBass on D6 for D chord, got \(String(describing: dStruckBassResult.diagnosis))"
        )
        precondition(dStruckBassResult.diagnosis?.targetString == 4)

        // Also verify C chord with accidental open D6 ([0, 3, 2, 0, 1, 0]) -> .struckMutedBass on D6
        let cWithOpenD6Audio = PracticeSound.chord(
            frets: [0, 3, 2, 0, 1, 0],
            stroke: "d",
            length: 1.2,
            instrument: .acoustic
        )
        let cStruckBassResult = LiveTutorEngine.diagnoseChord(
            chordName: "C",
            frets: cShape.frets,
            fingers: cShape.fingers,
            samples: cWithOpenD6Audio,
            sampleRate: PracticeSound.rate,
            allChords: curriculum.chords
        )
        precondition(
            cStruckBassResult.diagnosis?.kind == .struckMutedBass && cStruckBassResult.diagnosis?.problemString == 6,
            "Expected .struckMutedBass on D6 for C chord, got \(String(describing: cStruckBassResult.diagnosis))"
        )

        // (d) Playing Am when C is expected -> .wrongChord
        let amAudio = PracticeSound.chord(frets: amShape.frets, stroke: "d", length: 1.2, instrument: .acoustic)
        let wrongChordResult = LiveTutorEngine.diagnoseChord(
            chordName: "C",
            frets: cShape.frets,
            fingers: cShape.fingers,
            samples: amAudio,
            sampleRate: PracticeSound.rate,
            allChords: curriculum.chords
        )
        precondition(
            wrongChordResult.diagnosis?.kind == .wrongChord,
            "Expected .wrongChord when playing Am instead of C, got \(String(describing: wrongChordResult.diagnosis))"
        )
        precondition(wrongChordResult.diagnosis?.badgeText.contains("Am") == true)
        precondition(wrongChordResult.diagnosis?.problemFinger == 3 && wrongChordResult.diagnosis?.targetString == 5 && wrongChordResult.diagnosis?.targetFret == 3)

        // Wrong strum direction: playing C upstroke when downstroke is expected -> matched == true + .wrongStrumStroke
        let cUpstrokeAudio = PracticeSound.chord(frets: cShape.frets, stroke: "u", length: 0.8, instrument: .acoustic)
        let wrongStrokeResult = LiveTutorEngine.diagnoseChord(
            chordName: "C",
            frets: cShape.frets,
            fingers: cShape.fingers,
            samples: cUpstrokeAudio,
            sampleRate: PracticeSound.rate,
            allChords: curriculum.chords,
            expectedStroke: "d"
        )
        precondition(
            wrongStrokeResult.matched && wrongStrokeResult.diagnosis?.kind == .wrongStrumStroke,
            "Expected matched=true with .wrongStrumStroke on upstroke vs expected downstroke, got \(wrongStrokeResult)"
        )

        // (e) Single note D2·P1 played open D2·P0 -> .wrongFret
        let openD2Reading = estimateSingleNoteReading(midi: 59) // B3 = D2·P0
        let wrongFretDiag = LiveTutorEngine.diagnoseSingleNote(
            expectedString: 2,
            expectedFret: 1,
            expectedFinger: 1,
            reading: openD2Reading
        )
        precondition(
            wrongFretDiag?.kind == .wrongFret && wrongFretDiag?.problemString == 2 && wrongFretDiag?.problemFret == 0 && wrongFretDiag?.targetFret == 1,
            "Expected .wrongFret for D2·P0 vs D2·P1, got \(String(describing: wrongFretDiag))"
        )
        precondition(wrongFretDiag?.badgeText == "D2 đang buông → bấm P1")

        // Clean D2·P1 -> nil
        let cleanD2P1Reading = estimateSingleNoteReading(midi: 60)
        precondition(
            LiveTutorEngine.diagnoseSingleNote(expectedString: 2, expectedFret: 1, expectedFinger: 1, reading: cleanD2P1Reading) == nil,
            "Clean D2·P1 reading should produce nil diagnosis"
        )

        // (f) Single note D4·P2 played on open D3·P0 -> .wrongString
        let openD3Reading = estimateSingleNoteReading(midi: 55) // G3 = D3·P0
        let wrongStringDiag = LiveTutorEngine.diagnoseSingleNote(
            expectedString: 4,
            expectedFret: 2,
            expectedFinger: 2,
            reading: openD3Reading
        )
        precondition(
            wrongStringDiag?.kind == .wrongString && wrongStringDiag?.problemString == 3 && wrongStringDiag?.targetString == 4,
            "Expected .wrongString (D3 -> D4), got \(String(describing: wrongStringDiag))"
        )
        precondition(wrongStringDiag?.badgeText == "Nhầm D3 → gảy D4")

        // (g) -42 cents flat pitch -> .outOfTune
        let flatReading = estimateSingleNoteReading(midi: 60, centsOffset: -42.0)
        let flatDiag = LiveTutorEngine.diagnoseSingleNote(
            expectedString: 2,
            expectedFret: 1,
            expectedFinger: 1,
            reading: flatReading
        )
        precondition(
            flatDiag?.kind == .outOfTune && flatDiag?.problemString == 2,
            "Expected .outOfTune for -42c flat note, got \(String(describing: flatDiag))"
        )

        // String overlap bleed -> .stringOverlap
        let overlapDiag = LiveTutorEngine.diagnoseSingleNote(
            expectedString: 2,
            expectedFret: 1,
            expectedFinger: 1,
            reading: cleanD2P1Reading,
            overlapProbability: 0.85
        )
        precondition(overlapDiag?.kind == .stringOverlap, "Expected .stringOverlap when overlapProbability >= 0.70")

        // PlayAlong unified dispatcher: timing early / late + guided phrase ranges + polyphonic CoachSession
        let odeLesson = curriculum.lesson("song-ode-to-joy")!
        let odeTrack = PlayTrack(lesson: odeLesson)
        precondition(odeTrack.guidedPhraseRanges(barsPerPhrase: 2).count == 4)
        let firstPending = [odeTrack.notes[0]]
        let cleanE4 = estimateSingleNoteReading(midi: 64)
        let earlyDiag = LiveTutorEngine.diagnosePlayAlongAttempt(
            track: odeTrack,
            pendingNotes: firstPending,
            timingOffsetMs: -140,
            reading: cleanE4,
            chroma: nil
        )
        precondition(earlyDiag?.kind == .timingEarly)
        let lateDiag = LiveTutorEngine.diagnosePlayAlongAttempt(
            track: odeTrack,
            pendingNotes: firstPending,
            timingOffsetMs: 165,
            reading: cleanE4,
            chroma: nil
        )
        precondition(lateDiag?.kind == .timingLate)

        // Polyphonic CoachSession on chord lesson (Em -> Am)
        let chordLesson = curriculum.lesson("chords-em-am")!
        var chordCoach = CoachSession()
        // Play wrong chord (C instead of Em) -> stays on event 0 with .wrongChord diagnosis
        chordCoach.evaluate(
            reading: nil,
            samples: cleanCAudio,
            sampleRate: PracticeSound.rate,
            allChords: curriculum.chords,
            lesson: chordLesson
        )
        precondition(chordCoach.eventIndex == 0 && chordCoach.lastDiagnosis?.kind == .wrongChord)
        // Play clean Em -> advances to event 1
        let cleanEmAudio = PracticeSound.chord(frets: emShape.frets, stroke: "d", length: 1.0, instrument: .acoustic)
        chordCoach.evaluate(
            reading: nil,
            samples: cleanEmAudio,
            sampleRate: PracticeSound.rate,
            allChords: curriculum.chords,
            lesson: chordLesson
        )
        precondition(chordCoach.eventIndex == 1 && chordCoach.matched == 1 && chordCoach.lastDiagnosis == nil)

        // Verify the 3 new picture-first posture/technique micro-guides in curriculum & beginner SubLessons
        let expectedGuides: [(id: String, visual: String)] = [
            ("th-arch-no-mute", "fingerArchTunnel"),
            ("th-thumb-neck", "thumbNeckPivot"),
            ("th-strum-wrist", "wristStrumArc"),
        ]
        let allSubs = CourseProgression.allSubLessons(in: curriculum)
        for guide in expectedGuides {
            guard let card = curriculum.theoryCard(guide.id) else {
                preconditionFailure("Missing technique micro-guide \(guide.id)")
            }
            precondition(card.slides.first?.visual == guide.visual, "Expected visual \(guide.visual) on \(guide.id)")
            let appearsInBeginner = allSubs.contains { sub in
                sub.tier == .beginner && sub.exercises.contains(.theory(cardID: guide.id))
            }
            precondition(appearsInBeginner, "Expected \(guide.id) to appear as a .theory step in a beginner SubLesson")
        }
    }
}
