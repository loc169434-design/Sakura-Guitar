import Foundation

struct CoachSession {
    enum Feedback: Equatable {
        case ready, matched, different(note: String), adjusted(cents: Int), finished
    }

    private(set) var eventIndex = 0
    private(set) var matched = 0
    private(set) var feedback: Feedback = .ready
    private(set) var lastDiagnosis: TutorDiagnosis?
    private(set) var stringStatuses: [Int: Bool] = [:]
    private var lastHeard: Int?
    private var lastMatchedChordKey: String?

    mutating func resetSilence() {
        lastHeard = nil
        lastMatchedChordKey = nil
    }

    mutating func advance(lesson: GuitarLesson) {
        guard eventIndex < lesson.events.count else { return }
        eventIndex += 1
        lastDiagnosis = nil
        stringStatuses = [:]
        feedback = eventIndex == lesson.events.count ? .finished : .ready
    }

    mutating func hear(
        _ reading: PitchReading?,
        chroma: ChromaFrame? = nil,
        samples: [Float]? = nil,
        sampleRate: Double = PracticeSound.rate,
        overlapProbability: Float? = nil,
        capoFret: Int = 0,
        allChords: [ChordShape] = [],
        referenceA4: Int = 440,
        lesson: GuitarLesson
    ) {
        guard lesson.events.indices.contains(eventIndex) else { return }
        let event = lesson.events[eventIndex]

        if event.notes.count == 1, let note = event.notes.first {
            hearSingleNote(
                note: note,
                reading: reading,
                overlapProbability: overlapProbability,
                capoFret: capoFret,
                referenceA4: referenceA4,
                lesson: lesson
            )
            return
        }

        hearPolyphonicEvent(
            event: event,
            reading: reading,
            chroma: chroma,
            samples: samples,
            sampleRate: sampleRate,
            capoFret: capoFret,
            allChords: allChords,
            referenceA4: referenceA4,
            lesson: lesson
        )
    }

    mutating func evaluate(
        reading: PitchReading?,
        chroma: ChromaFrame? = nil,
        samples: [Float]? = nil,
        sampleRate: Double = PracticeSound.rate,
        overlapProbability: Float? = nil,
        capoFret: Int = 0,
        allChords: [ChordShape] = [],
        referenceA4: Int = 440,
        lesson: GuitarLesson
    ) {
        hear(
            reading,
            chroma: chroma,
            samples: samples,
            sampleRate: sampleRate,
            overlapProbability: overlapProbability,
            capoFret: capoFret,
            allChords: allChords,
            referenceA4: referenceA4,
            lesson: lesson
        )
    }

    private mutating func hearSingleNote(
        note: GuitarNote,
        reading: PitchReading?,
        overlapProbability: Float?,
        capoFret: Int,
        referenceA4: Int,
        lesson: GuitarLesson
    ) {
        guard let reading else {
            lastHeard = nil
            return
        }
        let shift = max(0, min(12, capoFret))
        let heard = Pitch.midi(reading.frequency, reference: referenceA4)
        let expected = note.midi(in: lesson.tuningMidiByStringFromSixToOne) + shift
        if let lastHeard, heard == lastHeard { return }

        let diagnosis = LiveTutorEngine.diagnoseSingleNote(
            expectedString: note.string,
            expectedFret: note.fret,
            expectedFinger: note.finger,
            capoFret: shift,
            reading: reading,
            overlapProbability: overlapProbability,
            tuning: lesson.tuningMidiByStringFromSixToOne,
            referenceA4: referenceA4
        )

        if heard != expected {
            lastDiagnosis = diagnosis
            stringStatuses = diagnosis?.stringStatuses ?? [note.string: false]
            feedback = .different(note: Pitch.name(heard))
            return
        }

        let cents = Pitch.cents(reading.frequency, from: Pitch.frequency(expected, reference: referenceA4))
        if abs(cents) > 30 {
            let roundedCents = Int(cents.rounded())
            lastDiagnosis = diagnosis ?? TutorDiagnosis(
                kind: .outOfTune,
                badgeText: roundedCents < 0 ? "D\(note.string) hơi thấp (\(roundedCents)c)" : "D\(note.string) hơi cao (+\(roundedCents)c)",
                spokenHint: roundedCents < 0 ? "Dây hơi thấp, lên dây chút nhé." : "Dây hơi cao, hạ dây chút nhé.",
                problemString: note.string,
                problemFret: note.fret,
                targetString: note.string,
                targetFret: note.fret,
                problemFinger: note.finger,
                stringStatuses: [note.string: false]
            )
            stringStatuses = [note.string: false]
            feedback = .adjusted(cents: roundedCents)
            return
        }

        if let diagnosis, diagnosis.kind == .stringOverlap {
            lastDiagnosis = diagnosis
            stringStatuses = diagnosis.stringStatuses
            feedback = .different(note: diagnosis.badgeText)
            return
        }

        lastHeard = heard
        lastMatchedChordKey = nil
        matched += 1
        advance(lesson: lesson)
        stringStatuses = [note.string: true]
        if feedback != .finished { feedback = .matched }
    }

    private mutating func hearPolyphonicEvent(
        event: TabEvent,
        reading: PitchReading?,
        chroma: ChromaFrame?,
        samples: [Float]?,
        sampleRate: Double,
        capoFret: Int,
        allChords: [ChordShape],
        referenceA4: Int,
        lesson: GuitarLesson
    ) {
        let hasSamples = (samples?.count ?? 0) >= 256
        guard hasSamples || chroma != nil else {
            if reading == nil {
                lastMatchedChordKey = nil
            }
            return
        }

        let shift = max(0, min(12, capoFret))
        let chordKey = eventSignature(for: event, shift: shift)
        if let prevKey = lastMatchedChordKey, prevKey == chordKey {
            return
        }

        let matchedShape = event.chord.flatMap { name in allChords.first { $0.name == name } }
        var frets = [Int?](repeating: nil, count: 6)
        var fingers = [Int](repeating: 0, count: 6)

        if let shape = matchedShape, (event.stroke != nil || event.notes.count >= 4) {
            frets = Array(shape.frets.prefix(6))
            fingers = Array(shape.fingers.prefix(6))
            if fingers.count < 6 {
                fingers.append(contentsOf: repeatElement(0, count: 6 - fingers.count))
            }
        } else {
            for n in event.notes where (1...6).contains(n.string) {
                let idx = 6 - n.string
                frets[idx] = n.fret
                fingers[idx] = n.finger ?? 0
            }
        }

        if let samples, samples.count >= 256 {
            let evaluation = LiveTutorEngine.diagnoseChord(
                chordName: event.chord,
                frets: frets,
                fingers: fingers,
                capoFret: shift,
                samples: samples,
                sampleRate: sampleRate,
                reading: reading,
                allChords: allChords,
                expectedStroke: event.stroke,
                detectedStroke: chroma?.detectedStroke,
                referenceA4: referenceA4
            )
            stringStatuses = evaluation.stringStatuses
            if evaluation.matched && evaluation.diagnosis == nil {
                lastMatchedChordKey = chordKey
                lastHeard = nil
                matched += 1
                advance(lesson: lesson)
                stringStatuses = evaluation.stringStatuses
                if feedback != .finished { feedback = .matched }
                return
            }
            if let diag = evaluation.diagnosis {
                lastDiagnosis = diag
                feedback = .different(note: diag.badgeText)
            }
            return
        }

        if let chroma {
            let shiftedFrets = Hand3DPoseEngine.transposedFrets(frets, capoFret: shift)
            let expectedPCs = ChordRecognizer.pitchClasses(
                frets: shiftedFrets,
                tuning: lesson.tuningMidiByStringFromSixToOne
            )
            let match = ChordRecognizer.matches(chroma: chroma.bins, pitchClasses: expectedPCs, threshold: 0.48)
            if match.matched {
                let exp = event.stroke?.lowercased()
                let det = chroma.detectedStroke?.lowercased()
                if let exp, (exp == "d" || exp == "u"), let det, (det == "d" || det == "u"), exp != det {
                    let badge = exp == "d" ? "Ngược chiều · Quạt Xuống ↓" : "Ngược chiều · Quạt Lên ↑"
                    let spoken = exp == "d" ? "Hợp âm đúng rồi, quạt xuống ở phách này nhé." : "Hợp âm đúng rồi, quạt lên ở phách này nhé."
                    lastDiagnosis = TutorDiagnosis(kind: .wrongStrumStroke, badgeText: badge, spokenHint: spoken)
                    feedback = .different(note: badge)
                    return
                }
                lastMatchedChordKey = chordKey
                lastHeard = nil
                matched += 1
                advance(lesson: lesson)
                if feedback != .finished { feedback = .matched }
            } else if !allChords.isEmpty {
                let candidates = allChords.map { shape in
                    let sf = Hand3DPoseEngine.transposedFrets(shape.frets, capoFret: shift)
                    return (name: shape.name, pitchClasses: ChordRecognizer.pitchClasses(frets: sf))
                }
                if let best = ChordRecognizer.bestMatch(chroma: chroma.bins, candidates: candidates, threshold: 0.58),
                   best.name != event.chord {
                    let targetLabel = event.chord ?? "hợp âm đúng"
                    let badge = "Nghe ra \(best.name) → đổi sang \(targetLabel)"
                    lastDiagnosis = TutorDiagnosis(
                        kind: .wrongChord,
                        badgeText: badge,
                        spokenHint: "Đang nghe ra \(best.name), đổi sang \(targetLabel) nhé."
                    )
                    feedback = .different(note: badge)
                }
            }
        }
    }

    private func eventSignature(for event: TabEvent, shift: Int) -> String {
        if let chord = event.chord, !chord.isEmpty {
            return "chord:\(chord):\(event.stroke ?? ""):\(shift)"
        }
        let parts = event.notes
            .sorted { $0.string < $1.string }
            .map { "\($0.string)-\($0.fret + shift)" }
            .joined(separator: ",")
        return "notes:\(parts)"
    }
}
