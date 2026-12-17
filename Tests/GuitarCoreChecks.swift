import Foundation
import CoreGraphics

// Run with: ./Tools/run_checks.sh
@main
struct GuitarCoreChecks {
    static func main() throws {
        let source = URL(fileURLWithPath: "Sakura Guitar/Resources/guitar-curriculum.json")
        let data = try Data(contentsOf: source)
        let curriculum = try Curriculum.load(from: data)
        precondition(curriculum.lessons.count >= 22 && curriculum.invalidLessonIDs.isEmpty)
        precondition(curriculum.lessons.allSatisfy(\.isValid))

        for unit in curriculum.units {
            for itemID in unit.items {
                precondition(curriculum.item(itemID) != nil, "Unresolved unit item: \(itemID)")
            }
        }
        for stage in curriculum.stages {
            for itemID in stage.items {
                precondition(curriculum.item(itemID) != nil, "Unresolved stage item: \(itemID)")
            }
        }

        let ode = curriculum.lesson("song-ode-to-joy")!
        precondition(ode.events.first?.notes.first?.string == 1 && ode.events.first?.notes.first?.fret == 0)

        let romance = curriculum.lesson("song-romance-intro")!
        let romanceFirstNotes = romance.events.first?.notes ?? []
        precondition(romanceFirstNotes.contains { $0.string == 6 && $0.fret == 0 })
        precondition(romanceFirstNotes.contains { $0.string == 1 && $0.fret == 7 })

        try TabTechniqueChecks.run(curriculum)
        CapturePipelineChecks.run()
        RhythmPracticeChecks.run()
        try checkCatalog(data, expectedCount: curriculum.lessons.count)
        checkPitch()
        checkInstruments()
        checkQuiz(curriculum)
        checkSkillTracker()
        checkFretMapper()
        checkCoach(curriculum.lesson("open-strings-01")!)
        checkCoachModel()
        checkPlayback(curriculum.lesson("fingerstyle-pima")!, upStrokeLesson: curriculum.lesson("strum-g-d-em-c")!)
        checkPlayAlongScorer(melodyLesson: curriculum.lesson("song-ode-to-joy")!, chordLesson: curriculum.lesson("strum-g-d-em-c")!)
        try checkPlacementModel()
        checkProgramPlan(curriculum)
        checkFretMapperTab()
        checkTabStaffFinderAndAssembler()
        ContentChecks.run(curriculum)
        WarmupChecks.run(curriculum)
        ReviewModelChecks.run()
        TutorChecks.run()
        HighwayChecks.run(curriculum)
        AudioDSPChecks.run(curriculum)
        StudioChecks.run(curriculum)
        LessonArtworkTests.runMappings(curriculum)
        LessonArtworkTests.runAssetsOnDisk()
        CourseProgressionTests.run(curriculum, rawCurriculumData: data)
        Hand3DTests.run(curriculum)
        checkLiveTutor(curriculum)
        checkMonetizationAndQuotaParity()
        print("PASS: curriculum, catalog, tuner, instruments, quiz, skills, fretmapper, playalong, placement, program, tabomr, coach, model integration, score timing, audio mix, highway3d, audiodsp, studio, lessonart, progression, hand3d, livetutor, monetization")
    }

    private static func checkCatalog(_ data: Data, expectedCount: Int) throws {
        var document = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        var lessons = document["lessons"] as! [[String: Any]]
        var invalid = lessons[1]
        invalid["meter"] = [4]
        lessons[1] = invalid
        lessons.append(lessons[0])
        document["lessons"] = lessons
        let catalog = try LessonCatalog.load(from: JSONSerialization.data(withJSONObject: document))
        precondition(catalog.lessons.count == expectedCount - 1 && catalog.invalidIDs == ["fret-1234", "open-strings-01"])
    }

    private static func checkPitch() {
        let rate = 12_000.0
        for reference in [435, 440, 445] {
            for tuning in Tuning.allCases {
                for string in 1...6 {
                    let midi = tuning.midi(for: string)
                    for cents in [-18.0, 0, 21] {
                        let target = Pitch.frequency(midi, reference: reference)
                        let pitch = target * pow(2, cents / 1_200)
                        let signal = (0..<840).map { index -> Float in
                            let phase = 2 * Double.pi * pitch * Double(index) / rate
                            return Float(0.17 * sin(phase) + 0.50 * sin(2 * phase) + 0.09 * sin(3 * phase))
                        }
                        guard let reading = PitchDetector.estimate(signal, sampleRate: rate) else {
                            preconditionFailure("Missing \(Pitch.name(midi)) in \(tuning.rawValue)")
                        }
                        precondition(abs(Pitch.cents(reading.frequency, from: target) - cents) < 4)
                        precondition(tuning.nearestString(to: reading.frequency, reference: reference) == string)
                    }
                }
            }
        }
        let silence = [Float](repeating: 0, count: 840)
        precondition(PitchDetector.estimate(silence, sampleRate: rate) == nil)
        var state: UInt64 = 169
        let noise = (0..<840).map { _ -> Float in
            state = state &* 6_364_136_223_846_793_005 &+ 1
            return (Float(state >> 48) / 32_768 - 1) * 0.3
        }
        precondition(PitchDetector.estimate(noise, sampleRate: rate) == nil)
        precondition(Tuning.standard.nearestString(to: 440, reference: 440) == nil)
        precondition(abs(Pitch.frequency(40) - 82.41) < 0.01)
    }

    private static func checkInstruments() {
        for instrument in GuitarInstrument.allCases {
            precondition(instrument.tunings.first == .standard)
        }
        let allInstrumentTunings = Set(GuitarInstrument.allCases.flatMap(\.tunings))
        precondition(allInstrumentTunings == Set(Tuning.allCases))

        let classical = PracticeSound.guitar(midi: 40, reference: 440, length: 0.5, instrument: .classical)
        let acoustic = PracticeSound.guitar(midi: 40, reference: 440, length: 0.5, instrument: .acoustic)
        precondition(classical != acoustic)
        precondition(classical.allSatisfy { $0.isFinite && abs($0) <= 0.75 })
        precondition(acoustic.allSatisfy { $0.isFinite && abs($0) <= 0.75 })
    }

    private static func checkQuiz(_ curriculum: Curriculum) {
        for drill in curriculum.drills {
            var rngA = SplitMix64(seed: 42)
            var rngB = SplitMix64(seed: 42)
            let qA = QuizEngine.make(drill: drill, chords: curriculum.chords, count: 8, rng: &rngA)
            let qB = QuizEngine.make(drill: drill, chords: curriculum.chords, count: 8, rng: &rngB)
            precondition(qA.count == 8 && qB.count == 8)
            for (a, b) in zip(qA, qB) {
                precondition(a.options == b.options && a.answerIndex == b.answerIndex)
                if a.kind == .noteToFret {
                    precondition(a.options.isEmpty && a.answerIndex == nil)
                    guard let posA = a.answerPosition, let posB = b.answerPosition else {
                        preconditionFailure("Missing noteToFret position")
                    }
                    precondition(posA == posB)
                } else {
                    precondition(a.options.count == 4 && Set(a.options).count == 4)
                    precondition(a.answerIndex.map { (0..<4).contains($0) } == true)
                }
            }
        }
        let placement = QuizEngine.placementQuestions(bank: curriculum.placement, chords: curriculum.chords)
        precondition(placement.count == 15)
        for q in placement {
            precondition(q.options.count == 4 && Set(q.options).count == 4)
            precondition(q.answerIndex.map { (0..<4).contains($0) } == true)
        }
    }

    private static func checkSkillTracker() {
        var tracker = SkillTracker()
        let base = tracker.level(for: "fretNotes")
        tracker.observe(skill: "fretNotes", correct: 4, total: 4)
        let raised = tracker.level(for: "fretNotes")
        precondition(raised > base)
        tracker.observe(skill: "fretNotes", correct: 0, total: 4)
        let lowered = tracker.level(for: "fretNotes")
        precondition(lowered < raised)
    }

    private static func checkFretMapper() {
        precondition(FretMapper.firstPosition(midi: 64)! == (1, 0))
        precondition(FretMapper.firstPosition(midi: 65)! == (1, 1))
        precondition(FretMapper.firstPosition(midi: 67)! == (1, 3))
        precondition(FretMapper.firstPosition(midi: 60)! == (2, 1))
        precondition(FretMapper.firstPosition(midi: 40)! == (6, 0))
    }

    private static func checkCoach(_ lesson: GuitarLesson) {
        var coach = CoachSession()
        coach.hear(PitchReading(frequency: 110, confidence: 0.98), lesson: lesson)
        precondition(coach.eventIndex == 0 && coach.feedback == .different(note: "A2"))
        let correct = PitchReading(frequency: Pitch.frequency(40), confidence: 0.98)
        coach.hear(correct, lesson: lesson)
        precondition(coach.eventIndex == 1 && coach.matched == 1)
        coach.hear(correct, lesson: lesson)
        precondition(coach.eventIndex == 1)
        coach.advance(lesson: lesson)
        precondition(coach.eventIndex == 2 && coach.matched == 1)
    }

    private static func checkCoachModel() {
        struct CoachCheckDoc: Decodable {
            struct Check: Decodable {
                let id: String
                let frequencies: [Double]
                let probability: Float
            }
            let checks: [Check]
        }

        let url = URL(fileURLWithPath: "Sakura Guitar/Resources/coach-model.json")
        guard let data = try? Data(contentsOf: url),
              let model = CoachAudioModel(url: url),
              let doc = try? JSONDecoder().decode(CoachCheckDoc.self, from: data) else {
            preconditionFailure("Missing trained weights")
        }
        precondition(doc.checks.count >= 4, "Expected >= 4 parity checks in coach-model.json")

        func tone(_ frequencies: [Double]) -> [Float] {
            (0..<840).map { index in
                let time = Double(index) / 12_000
                var sum = 0.0
                for frequency in frequencies {
                    let phase = 2 * Double.pi * frequency * time
                    sum += (0.22 * sin(phase) + 0.11 * sin(2 * phase) + 0.064 * sin(3 * phase)) * exp(-3 * time)
                }
                return Float(sum)
            }
        }

        for check in doc.checks {
            guard let predicted = model.overlapProbability(tone(check.frequencies)) else {
                preconditionFailure("CoachAudioModel rejected audible check \(check.id)")
            }
            precondition(
                abs(predicted - check.probability) < 5e-5,
                "CoachAudioModel parity mismatch on \(check.id): got \(predicted), expected \(check.probability)"
            )
        }

        guard let single = model.overlapProbability(tone([110])),
              let overlap = model.overlapProbability(tone([110, 146.83])) else {
            preconditionFailure("The model rejected audible input")
        }
        precondition(single < overlap, "Expected single-note overlap prob (\(single)) < pair (\(overlap))")
        precondition(!model.hearsOverlap(tone([110])) && model.hearsOverlap(tone([110, 146.83])))
        precondition(!model.hearsOverlap([Float](repeating: 0, count: 840)))
    }

    private static func checkPlayback(_ lesson: GuitarLesson, upStrokeLesson: GuitarLesson) {
        precondition(lesson.barCount == 2 && lesson.ticks(in: 1) == 1920..<3840)
        let window = lesson.ticks(in: 1)
        let dry = PracticeSound.render(lesson: lesson, tempo: 60, window: window, metronome: false)
        let clicked = PracticeSound.render(lesson: lesson, tempo: 60, window: window, metronome: true)
        precondition(dry.samples.count == 176_400 && dry.ticksPerSecond == 480)
        precondition(dry.samples.contains { abs($0) > 0.05 })
        precondition(clicked.samples.allSatisfy { $0.isFinite && abs($0) <= 1 })
        precondition(dry.samples.prefix(1_100) != clicked.samples.prefix(1_100))
        precondition(dry.samples[1_100..<2_000] == clicked.samples[1_100..<2_000])

        let strummed = PracticeSound.render(lesson: upStrokeLesson, tempo: 72, window: upStrokeLesson.ticks(in: 0), metronome: false)
        precondition(strummed.samples.allSatisfy { $0.isFinite && abs($0) <= 1.2 })
        precondition(strummed.samples.contains { abs($0) > 0.05 })
    }

    private static func checkPlayAlongScorer(melodyLesson: GuitarLesson, chordLesson: GuitarLesson) {
        let track = PlayTrack(lesson: melodyLesson)
        var scorer = PlayAlongScorer(track: track)
        let n0 = track.notes[0]
        let t0 = scorer.songTime(forBeat: n0.beat)
        // Wrong MIDI does not score a hit
        precondition(scorer.input(time: t0, midi: n0.midi + 1, isOnset: true) == nil)
        // Exact hit within 80ms -> perfect
        let hit0 = scorer.input(time: t0 + 0.03, midi: n0.midi, isOnset: true)
        precondition(hit0?.grade == .perfect)
        // Next note hit at +120ms -> good
        let n1 = track.notes[1]
        let t1 = scorer.songTime(forBeat: n1.beat)
        let hit1 = scorer.input(time: t1 + 0.12, midi: n1.midi, isOnset: true)
        precondition(hit1?.grade == .good)
        // Advance past n2 -> miss
        let n2 = track.notes[2]
        let t2 = scorer.songTime(forBeat: n2.beat)
        let missed = scorer.advance(to: t2 + 0.30)
        precondition(missed.contains { $0.id == n2.id } && scorer.results[n2.id] == .miss)

        // Wait mode never marks misses on advance
        var waitScorer = PlayAlongScorer(track: track, waitMode: true)
        let waitMissed = waitScorer.advance(to: 100.0)
        precondition(waitMissed.isEmpty && waitScorer.results.isEmpty)

        // Chords require pitch evidence from the attack.
        let chordTrack = PlayTrack(lesson: chordLesson)
        var chordScorer = PlayAlongScorer(track: chordTrack)
        let firstChordBeat = chordTrack.notes[0].beat
        let ct0 = chordScorer.songTime(forBeat: firstChordBeat)
        precondition(chordScorer.input(time: ct0 + 0.02, midi: nil, isOnset: true) == nil)
        let firstChord = chordTrack.notes[0]
        precondition(chordScorer.input(time: ct0 + 0.02, midi: firstChord.midi, isOnset: true) == nil)
        let chordHit = chordScorer.demoInput(for: firstChord, time: ct0 + 0.02)
        precondition(chordHit != nil && chordHit!.hitNoteIDs.count > 1 && chordHit!.grade == .perfect)
        var melodyScorer = PlayAlongScorer(track: track, waitMode: true)
        precondition(melodyScorer.input(time: t0, midi: n0.midi, isOnset: false) == nil)
        checkAttemptGates()
    }

    private static func checkAttemptGates() {
        func bins(_ pcs: Set<Int>) -> [Float] { (0..<12).map { pcs.contains($0) ? 1 : 0 } }
        let c: Set<Int> = [0, 4, 7]
        let am: Set<Int> = [9, 0, 4]
        precondition(!AttemptGate.hasChordEvidence(chroma: nil, pitchClasses: c))
        precondition(!AttemptGate.hasChordEvidence(chroma: bins([0]), pitchClasses: c))
        precondition(AttemptGate.hasChordEvidence(chroma: bins(c), pitchClasses: c))
        var gate = AttemptGate()
        gate.begin(notBefore: 10)
        precondition(!gate.canEvaluate(sessionID: 1, attackID: 1, attackTime: 9.9, captureTime: 10.1, discontinuity: false))
        precondition(gate.canEvaluate(sessionID: 1, attackID: 1, attackTime: 10.1, captureTime: 10.2, discontinuity: false))
        gate.consume(attackID: 1)
        precondition(!gate.canEvaluate(sessionID: 1, attackID: 1, attackTime: 10.1, captureTime: 10.3, discontinuity: false))
        precondition(!gate.canEvaluate(sessionID: 2, attackID: 2, attackTime: 10.4, captureTime: 10.5, discontinuity: false))
        precondition(!gate.canEvaluate(sessionID: 1, attackID: 2, attackTime: 10.4, captureTime: 10.8, discontinuity: false))
        gate.invalidate()
        precondition(!gate.canEvaluate(sessionID: 1, attackID: 3, attackTime: 11, captureTime: 11.1, discontinuity: false))
        precondition(LiveTutorEngine.hasTimingDrift(-115))
        precondition(!LiveTutorEngine.hasTimingDrift(-110))
        precondition(!LiveTutorEngine.hasTimingDrift(130))
        precondition(LiveTutorEngine.hasTimingDrift(135))
        var trainer = TrainerTransitionGate()
        trainer.begin(notBefore: 0)
        func transition(_ id: Int64, _ pcs: Set<Int>) -> TrainerTransition? {
            let time = Double(id) * 0.2
            return trainer.evaluate(sessionID: 1, attackID: id, attackTime: time, captureTime: time + 0.08,
                                    discontinuity: false, chroma: bins(pcs), target: pcs)
        }
        precondition(transition(1, c) == .established)
        precondition(transition(1, am) == nil)
        for i in 2...11 {
            let target = i % 2 == 0 ? am : c
            precondition(transition(Int64(i), target) == .switched)
            precondition(transition(Int64(i), target) == nil)
        }
        // Repeated chord in progression (previous == target, e.g. C -> C -> G) must allow a fresh attackID
        // while still blocking duplicate evaluation of the same attackID and rejecting unswitched chroma for a new chord.
        let g: Set<Int> = [7, 11, 2]
        precondition(transition(12, c) == .switched)
        precondition(transition(12, c) == nil)
        precondition(
            trainer.evaluate(
                sessionID: 1, attackID: 13, attackTime: 2.6, captureTime: 2.68,
                discontinuity: false, chroma: bins(c), target: g
            ) == nil
        )
        precondition(transition(14, g) == .switched)
        precondition(TrainerTransitionGate.recordKey(chords: ["C", "Am"]) == TrainerTransitionGate.recordKey(chords: ["Am", "C"]))
        precondition(TrainerTransitionGate.recordKey(chords: ["C", "G"]) != TrainerTransitionGate.recordKey(chords: ["C", "Am"]))
    }

    private static func checkPlacementModel() throws {
        let url = URL(fileURLWithPath: "Sakura Guitar/Resources/placement-model.json")
        let model = try PlacementModel.load(from: Data(contentsOf: url))
        precondition(model.features == PlacementFeatures.featureNames)
        precondition(model.checks.count == 5)
        for check in model.checks {
            let predicted = model.predict(vector: check.features)
            precondition(predicted.count == check.probabilities.count)
            for (p, expected) in zip(predicted, check.probabilities) {
                precondition(abs(p - expected) < 1e-6)
            }
        }
        let sample = PlacementFeatures(
            experience: 0.33, chordsKnown: 0.33, readsTab: 1,
            quizFret: 0.67, quizTab: 1, quizStaff: 0.33, quizChord: 0.67, quizRhythm: 0.67,
            responseTime: 0.4, micOpenStrings: 0.8, micFretted: 0.5, micMelody: 0.5, micStrum: 1.0, micTaken: 1
        )
        let lvl = model.level(for: sample)
        let tracker = PlacementModel.initialMastery(features: sample, level: lvl)
        for val in tracker.mastery.values {
            precondition((0.01...0.99).contains(val))
        }
    }

    private static func checkProgramPlan(_ curriculum: Curriculum) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 7 * 3600)!
        // Mon 2026-12-07 23:00 (Mon=2, Wed=4, Fri=6)
        let monday = calendar.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 23))!
        var plan = ProgramPlan(length: 90, level: 0, weekdays: [2, 4, 6], minutes: 20, now: monday, calendar: calendar)
        precondition(plan.scheduledDays(calendar: calendar).count == 39)
        precondition(plan.dayIndex(on: monday, calendar: calendar) == 0)
        precondition(plan.dayIndex(on: monday.addingTimeInterval(3600), calendar: calendar) == 1)
        precondition(plan.dayIndex(on: monday.addingTimeInterval(90 * 86400), calendar: calendar) == nil)

        var tracker = SkillTracker()
        guard let firstSession = plan.todaySession(on: monday, tracker: tracker, curriculum: curriculum, calendar: calendar) else {
            preconditionFailure("Expected session on scheduled Monday")
        }
        precondition(firstSession.newItems.count == 2)
        plan.complete(session: firstSession, results: Dictionary(uniqueKeysWithValues: firstSession.items.map { ($0, 0.8) }), curriculum: curriculum, on: monday, calendar: calendar)
        precondition(plan.pointer == 2 && plan.completedDays == [0])

        // Low mastery (< 0.5) on stage 1 triggers a remedial item on next session
        tracker.mastery["openStrings"] = 0.2
        let wednesday = calendar.date(byAdding: .day, value: 2, to: monday)!
        guard let secondSession = plan.todaySession(on: wednesday, tracker: tracker, curriculum: curriculum, calendar: calendar) else {
            preconditionFailure("Expected session on scheduled Wednesday")
        }
        precondition(secondSession.remedialItem != nil)

        // 60-day plan gets +1 item per session
        let fastPlan = ProgramPlan(length: 60, level: 0, weekdays: [2, 3, 4, 5, 6], minutes: 20, now: monday, calendar: calendar)
        precondition(fastPlan.newPerSession == plan.newPerSession + 1)
    }

    private static func checkFretMapperTab() {
        // 1. C major scale in first position (C3=48 .. C4=60) -> all frets in 0...3
        let scaleMidis = [48, 50, 52, 53, 55, 57, 59, 60]
        let scaleInput = scaleMidis.enumerated().map { idx, m in (startTick: idx * 4, durationTick: 4, midis: [m]) }
        let scaleTab = FretMapper.tab(notes: scaleInput, preferOpen: true)
        precondition(scaleTab.count == scaleMidis.count)
        for (ev, m) in zip(scaleTab, scaleMidis) {
            precondition(ev.notes.count == 1)
            let note = ev.notes[0]
            precondition(note.fret <= 3 && note.midi(in: Tuning.standard.pitches) == m)
        }

        // 2. C4 + E4 + G4 chord ([60, 64, 67]) -> 3 distinct strings, max fret span <= 4
        let chordInput = [(startTick: 0, durationTick: 4, midis: [60, 64, 67])]
        let chordTab = FretMapper.tab(notes: chordInput, preferOpen: true)
        precondition(chordTab.count == 1 && chordTab[0].notes.count == 3)
        let chordStrings = Set(chordTab[0].notes.map(\.string))
        precondition(chordStrings.count == 3)
        let chordFrets = chordTab[0].notes.map(\.fret).filter { $0 > 0 }
        precondition((chordFrets.max() ?? 0) - (chordFrets.min() ?? 0) <= 4)

        // 3. Ode to Joy melody stays in comfortable open position (0...3)
        let odeMidis = [52, 52, 53, 55, 55, 53, 52, 50, 48, 48, 50, 52, 52, 50, 50]
        let odeInput = odeMidis.enumerated().map { i, m in (startTick: i * 4, durationTick: 4, midis: [m]) }
        let odeTab = FretMapper.tab(notes: odeInput, preferOpen: true)
        precondition(odeTab.count == odeMidis.count)
        precondition(odeTab.allSatisfy { ($0.notes.first?.fret ?? 99) <= 3 })

        let lessonFromTab = GuitarLesson(
            schemaVersion: 2,
            id: "check-fret-tab",
            title: "C Major",
            track: .basics,
            detail: "Test",
            coaching: "",
            tempo: 96,
            ticksPerBeat: 4,
            meter: [4, 4],
            tuningMidiByStringFromSixToOne: Tuning.standard.pitches,
            events: scaleTab,
            unit: "imported",
            skills: ["sheetReading"],
            stage: nil
        )
        precondition(lessonFromTab.isValid)
    }

    private static func checkTabStaffFinderAndAssembler() {
        func makeTestStrip(dark: Bool, lineCount: Int) -> CGImage {
            let w = 480, h = 220
            let ctx = CGContext(
                data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )!
            if dark {
                ctx.setFillColor(red: 0.08, green: 0.06, blue: 0.14, alpha: 1)
                ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
                ctx.setStrokeColor(red: 0.72, green: 0.70, blue: 0.85, alpha: 1)
            } else {
                ctx.setFillColor(red: 0.96, green: 0.96, blue: 0.97, alpha: 1)
                ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
                ctx.setStrokeColor(red: 0.25, green: 0.25, blue: 0.28, alpha: 1)
            }
            ctx.setLineWidth(1.5)
            for idx in 0..<lineCount {
                let y = 60.0 + Double(idx) * 20.0
                ctx.move(to: CGPoint(x: 30, y: y))
                ctx.addLine(to: CGPoint(x: CGFloat(w - 30), y: y))
                ctx.strokePath()
            }
            return ctx.makeImage()!
        }

        // Light 6-line tab -> found 1 staff
        let lightCG = makeTestStrip(dark: false, lineCount: 6)
        let lightRaster = TabPageRaster(cgImage: lightCG)!
        precondition(!lightRaster.wasInverted)
        let lightStaffs = TabStaffFinder.findStaffs(in: lightRaster)
        precondition(lightStaffs.count == 1)
        precondition(abs(lightStaffs[0].spacing - 20.0) < 1.5)

        // Dark 6-line tab -> inverted and found 1 staff
        let darkCG = makeTestStrip(dark: true, lineCount: 6)
        let darkRaster = TabPageRaster(cgImage: darkCG)!
        precondition(darkRaster.wasInverted)
        let darkStaffs = TabStaffFinder.findStaffs(in: darkRaster)
        precondition(darkStaffs.count == 1)

        // 5-line sheet staff -> NOT misidentified as 6-line tab
        let sheetCG = makeTestStrip(dark: false, lineCount: 5)
        let sheetRaster = TabPageRaster(cgImage: sheetCG)!
        precondition(TabStaffFinder.findStaffs(in: sheetRaster).isEmpty)

        // TabAssembler clustering + muted "x" annotation-only + rhythm snapping
        let staff = lightStaffs[0]
        let dets = [
            TabDetection(label: "f3", confidence: 0.92, box: CGRect(x: 100, y: staff.lineYs[4] - 7, width: 14, height: 14)),
            TabDetection(label: "f0", confidence: 0.90, box: CGRect(x: 102, y: staff.lineYs[0] - 7, width: 14, height: 14)),
            TabDetection(label: "x", confidence: 0.85, box: CGRect(x: 160, y: staff.lineYs[2] - 7, width: 12, height: 12)),
            TabDetection(label: "f12", confidence: 0.88, box: CGRect(x: 220, y: staff.lineYs[1] - 7, width: 20, height: 14)),
        ]
        let assembled = TabAssembler.assemble(staffs: [staff], detectionsPerStaff: [dets], title: "Test Tab")
        precondition(assembled.lesson.events.count == 2)
        precondition(assembled.lesson.events[0].notes.count == 2)
        precondition(assembled.lesson.events[1].startTick == 8)
        precondition(assembled.lesson.events[1].notes[0].fret == 12 && assembled.lesson.events[1].notes[0].string == 2)
        precondition(assembled.annotations.count == 4 && assembled.annotations.filter(\.isMuted).count == 1)
        precondition(assembled.lesson.isValid)
    }

    private static func checkMonetizationAndQuotaParity() {
        // 1. Negative frame / latency offset wrapping on GuitarPracticeClock.stepAt
        let boleroClock = GuitarPracticePattern.bolero.clock(bpm: 120)
        precondition(boleroClock.frames == 88_200 && boleroClock.steps == 8)
        precondition(boleroClock.stepAt(-1) == 7)
        precondition(boleroClock.stepAt(-11_025) == 7)
        precondition(boleroClock.stepAt(-88_200) == 0)
        precondition(boleroClock.stepAt(-88_201) == 7)
        precondition(boleroClock.step(atElapsed: -0.05) == 7)

        // 2. 30-minute (1800s) HeartsState regeneration, MM:SS countdown, and earnHeart()
        precondition(HeartsState.regenInterval == 1_800 && HeartsState.regenIntervalSeconds == 1_800)
        var hearts = HeartsState()
        let t0: TimeInterval = 1_734_400_000
        precondition(!hearts.earnHeart(now: t0), "Cannot earn heart above 5/5 cap")
        for _ in 0..<3 {
            precondition(hearts.consumeHeart(now: t0))
        }
        precondition(hearts.hearts == 2)
        precondition(hearts.nextHeartCountdownText(now: t0 + 10) == "29:50")
        precondition(hearts.nextHeartCountdownText(now: t0 + 900) == "15:00")

        // Completing a drill/theory halfway through refill awards +1 heart immediately AND preserves refill anchor
        precondition(hearts.earnHeart(now: t0 + 900))
        precondition(hearts.hearts == 3)
        precondition(hearts.nextHeartCountdownText(now: t0 + 900) == "15:00")

        // Remaining 15 minutes completes the natural +1 regeneration -> 4/5 hearts
        hearts.refreshRegeneration(now: t0 + 1_800)
        precondition(hearts.hearts == 4)

        // Earning the 5th heart clears the regen anchor & countdown
        precondition(hearts.earnHeart(now: t0 + 1_800))
        precondition(hearts.hearts == 5 && hearts.lastRegenAnchor == nil)
        precondition(hearts.nextHeartCountdownText(now: t0 + 1_800) == nil)
        precondition(!hearts.earnHeart(now: t0 + 1_800))

        // Clock-rollback safety on HeartsState
        precondition(hearts.consumeHeart(now: t0 + 2_000) && hearts.hearts == 4)
        hearts.refreshRegeneration(now: t0 + 1_000)
        precondition(hearts.lastRegenAnchor == t0 + 1_000)
        hearts.refreshRegeneration(now: t0 + 2_800)
        precondition(hearts.hearts == 5)

        // 3. TabScanQuotaStore: 3/day free limit, clock-rollback safety, and Pro unlimited bypass
        precondition(TabScanQuotaStore.freeDailyLimit == 3)
        let suiteName = "sakura.checks.tabquota.\(UUID().uuidString)"
        guard let suite = UserDefaults(suiteName: suiteName) else {
            preconditionFailure("Failed to create isolated UserDefaults suite")
        }
        defer { suite.removePersistentDomain(forName: suiteName) }

        let utc = TimeZone(secondsFromGMT: 0)!
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = utc
        let day1 = cal.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 12))!
        let day0Rollback = cal.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12))!
        let day2 = cal.date(from: DateComponents(year: 2026, month: 12, day: 18, hour: 8))!

        let quota = TabScanQuotaStore(defaults: suite, timeZone: utc, nowProvider: { day1 })
        precondition(quota.usedToday(now: day1) == 0)
        precondition(quota.remaining(isPro: false, now: day1) == 3)
        precondition(quota.canScan(isPro: false, now: day1))

        precondition(quota.recordSuccessfulScan(isPro: false, now: day1) == 1)
        precondition(quota.recordSuccessfulScan(isPro: false, now: day1) == 2)
        precondition(quota.remaining(isPro: false, now: day1) == 1 && quota.canScan(isPro: false, now: day1))
        precondition(quota.recordSuccessfulScan(isPro: false, now: day1) == 3)
        precondition(quota.remaining(isPro: false, now: day1) == 0 && !quota.canScan(isPro: false, now: day1))

        // Clock rollback does NOT reset exhausted daily quota
        precondition(quota.usedToday(now: day0Rollback) == 3)
        precondition(!quota.canScan(isPro: false, now: day0Rollback))

        // Pro subscribers bypass daily quota completely
        precondition(quota.canScan(isPro: true, now: day1))
        precondition(quota.remaining(isPro: true, now: day1) == Int.max)

        // Advancing forward to next calendar day resets free allowance back to 3/3
        precondition(quota.usedToday(now: day2) == 0)
        precondition(quota.remaining(isPro: false, now: day2) == 3 && quota.canScan(isPro: false, now: day2))

        // 4. StoreKitManager / SakuraProCatalog 2-SKU parity (29.000₫/month & 290.000₫/year, 17% savings)
        precondition(SakuraProCatalog.monthlyID == "sakura_guitar_pro_monthly")
        precondition(SakuraProCatalog.yearlyID == "sakura_guitar_pro_yearly")
        precondition(SakuraProCatalog.allProductIDs == ["sakura_guitar_pro_monthly", "sakura_guitar_pro_yearly"])
        precondition(SakuraProCatalog.productID(forPlanKey: "month") == "sakura_guitar_pro_monthly")
        precondition(SakuraProCatalog.productID(forPlanKey: "year") == "sakura_guitar_pro_yearly")
        precondition(SakuraProCatalog.planKey(forProductID: "sakura_guitar_pro_monthly") == "month")
        precondition(SakuraProCatalog.planKey(forProductID: "sakura_guitar_pro_yearly") == "year")
        precondition(SakuraProCatalog.computeYearlySavingsPercent() == 17)
        precondition(SakuraProCatalog.privacyPolicyURLString == "https://loc169434-design.github.io/piano-for-free-privacy/")

        if let storeKitSource = try? String(contentsOfFile: "Sakura Guitar/Views/Subscription/StoreKitManager.swift", encoding: .utf8),
           let paywallSource = try? String(contentsOfFile: "Sakura Guitar/Views/Subscription/SubscriptionPaywallSheet.swift", encoding: .utf8) {
            precondition(storeKitSource.contains("SakuraProCatalog.monthlyID") && storeKitSource.contains("SakuraProCatalog.yearlyID"))
            precondition(!storeKitSource.contains("lifetime") && !storeKitSource.contains("vn.sakuraguitar"))
            precondition(!paywallSource.contains("999.000") && !paywallSource.contains("499.000") && !paywallSource.contains("79.000"))
            precondition(!paywallSource.contains("❤️"), "Paywall must use SakuraIcon vectors with zero raw heart emojis")
        } else {
            preconditionFailure("Expected StoreKitManager.swift and SubscriptionPaywallSheet.swift on disk")
        }
    }
}
