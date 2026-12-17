import Foundation

enum TabTechniqueChecks {
    static func run(_ curriculum: Curriculum) throws {
        precondition(curriculum.lessons.count == 65 && curriculum.invalidLessonIDs.isEmpty)
        let data = try Data(contentsOf: URL(fileURLWithPath: "shared/fixtures/phase26/tab-techniques-v3.json"))
        let catalog = try LessonCatalog.load(from: data)
        precondition(catalog.invalidIDs.isEmpty && catalog.lessons.count == 1)
        let lesson = catalog.lessons[0]
        precondition(lesson.isValid)
        let techniques = Set(lesson.events.flatMap(\.notes).compactMap(\.technique).map(\.rawValue))
        precondition(techniques == Set(["slide", "hammerOn", "pullOff", "mute", "slap"]))
        precondition(lesson.events[5].notes[0].isMuted)
        precondition(!lesson.events[6].notes[0].isMuted && lesson.events[6].notes[0].pluck == "p")

        func makeLesson(_ events: [TabEvent], version: Int = 3) -> GuitarLesson {
            GuitarLesson(schemaVersion: version, id: "test", title: "Test", track: .fingerstyle,
                        detail: "", coaching: "", tempo: 80, ticksPerBeat: 480, meter: [4, 4],
                        tuningMidiByStringFromSixToOne: [40, 45, 50, 55, 59, 64], events: events)
        }
        func event(_ tick: Int, _ fret: Int, _ technique: TabTechnique? = nil) -> TabEvent {
            TabEvent(startTick: tick, durationTick: 240,
                     notes: [GuitarNote(string: 1, fret: fret, technique: technique)], chord: nil)
        }
        precondition(!makeLesson([event(0, 5, .hammerOn)]).isValid)
        precondition(!makeLesson([event(0, 5), event(240, 3, .hammerOn)]).isValid)
        precondition(!makeLesson([event(0, 5), event(240, 7, .pullOff)]).isValid)
        precondition(!makeLesson([event(0, 5), event(240, 7, .hammerOn)], version: 2).isValid)
        let longEvents = (0..<1600).map { event($0 * 240, 0) }
        let longLesson = makeLesson(longEvents)
        precondition(longLesson.isValid && longLesson.barCount == 200)
        precondition(longLesson.events(in: 199).count == 8)
        precondition(!makeLesson(longEvents + [event(1600 * 240, 0)]).isValid)
    }
}
