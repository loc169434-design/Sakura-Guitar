import Foundation

struct CoachSession {
    enum Feedback: Equatable {
        case ready, matched, different(note: String), adjusted(cents: Int), finished
    }

    private(set) var eventIndex = 0
    private(set) var matched = 0
    private(set) var feedback: Feedback = .ready
    private var lastHeard: Int?

    mutating func advance(lesson: GuitarLesson) {
        guard eventIndex < lesson.events.count else { return }
        eventIndex += 1
        feedback = eventIndex == lesson.events.count ? .finished : .ready
    }

    mutating func hear(_ reading: PitchReading?, lesson: GuitarLesson) {
        guard let reading else {
            lastHeard = nil
            return
        }
        guard lesson.events.indices.contains(eventIndex),
              lesson.events[eventIndex].notes.count == 1,
              let note = lesson.events[eventIndex].notes.first else { return }

        let heard = Pitch.midi(reading.frequency)
        let expected = note.midi(in: lesson.tuningMidiByStringFromSixToOne)
        if let lastHeard, heard == lastHeard { return }
        if heard != expected {
            feedback = .different(note: Pitch.name(heard))
            return
        }
        let cents = Pitch.cents(reading.frequency, from: Pitch.frequency(expected))
        if abs(cents) > 30 {
            feedback = .adjusted(cents: Int(cents.rounded()))
            return
        }
        lastHeard = heard
        matched += 1
        advance(lesson: lesson)
        if feedback != .finished { feedback = .matched }
    }
}
