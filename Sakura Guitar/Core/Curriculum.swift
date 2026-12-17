import Foundation

struct ChordBarre: Codable, Equatable, Hashable {
    let fret: Int
    let from: Int
    let to: Int
}

struct ChordShape: Codable, Equatable, Hashable, Identifiable {
    let name: String
    let frets: [Int?]
    let fingers: [Int]
    let root: Int
    let barre: ChordBarre?
    var id: String { name }
}

struct TheorySlide: Codable, Equatable, Hashable {
    let visual: String
    let caption: String
}

struct TheoryCard: Codable, Equatable, Hashable, Identifiable {
    let id: String
    let unit: String
    let title: String
    let slides: [TheorySlide]
}

struct QuizParams: Codable, Equatable, Hashable {
    let strings: [Int]?
    let maxFret: Int?
    let naturalOnly: Bool?
    let chords: [String]?
    let values: [String]?
    let minMidi: Int?
    let maxMidi: Int?
}

struct Drill: Codable, Equatable, Hashable, Identifiable {
    let id: String
    let unit: String
    let title: String
    let quiz: String
    let params: QuizParams
    let skill: String
}

struct CourseUnit: Codable, Equatable, Hashable, Identifiable {
    let id: String
    let title: String
    let icon: String
    let color: String
    let items: [String]
}

struct ProgramStage: Codable, Equatable, Hashable, Identifiable {
    let index: Int
    let title: String
    let skills: [String]
    let items: [String]
    var id: Int { index }
}

struct PlacementSelfReport: Codable, Equatable {
    let experience: [String]
    let chordsKnown: [String]
    let readsTab: [String]
}

struct PlacementItem: Codable, Equatable, Identifiable {
    let id: String
    let category: String
    let difficulty: Double
    let string: Int?
    let fret: Int?
    let writtenMidi: Int?
    let chord: String?
    let values: [String]?
    let options: [String]
    let answer: String
}

struct PlacementFrettedTarget: Codable, Equatable {
    let midi: Int
    let string: Int
    let fret: Int
}

struct PlacementMelodyNote: Codable, Equatable {
    let midi: Int
    let string: Int
    let fret: Int
}

struct PlacementOpenStringsTask: Codable, Equatable {
    let difficulty: Double
    let trials: Int
    let targets: [Int]
}

struct PlacementFrettedTask: Codable, Equatable {
    let difficulty: Double
    let trials: Int
    let targets: [PlacementFrettedTarget]
}

struct PlacementMelodyTask: Codable, Equatable {
    let difficulty: Double
    let trials: Int
    let tempo: Int
    let notes: [PlacementMelodyNote]
}

struct PlacementStrumTask: Codable, Equatable {
    let difficulty: Double
    let trials: Int
    let chords: [String]
}

struct PlacementMicTasks: Codable, Equatable {
    let openStrings: PlacementOpenStringsTask
    let fretted: PlacementFrettedTask
    let melody: PlacementMelodyTask
    let strum: PlacementStrumTask
}

struct PlacementBank: Codable, Equatable {
    let selfReport: PlacementSelfReport
    let items: [PlacementItem]
    let micTasks: PlacementMicTasks
}

enum CurriculumItem {
    case lesson(GuitarLesson)
    case theory(TheoryCard)
    case drill(Drill)

    var id: String {
        switch self {
        case .lesson(let lesson): lesson.id
        case .theory(let card): card.id
        case .drill(let drill): drill.id
        }
    }

    var title: String {
        switch self {
        case .lesson(let lesson): lesson.title
        case .theory(let card): card.title
        case .drill(let drill): drill.title
        }
    }
}

struct Curriculum {
    let schemaVersion: Int
    let chords: [ChordShape]
    let lessons: [GuitarLesson]
    let invalidLessonIDs: [String]
    let theory: [TheoryCard]
    let drills: [Drill]
    let units: [CourseUnit]
    let stages: [ProgramStage]
    let placement: PlacementBank
    var chordLabels: [String: String] = [:]

    func chordDisplayName(_ name: String) -> String { chordLabels[name] ?? name }

    private struct MetadataEnvelope: Codable {
        let schemaVersion: Int
        let chords: [ChordShape]
        let theory: [TheoryCard]
        let drills: [Drill]
        let units: [CourseUnit]
        let stages: [ProgramStage]
        let placement: PlacementBank
    }

    static func load(from data: Data, englishOverlay: Data? = nil) throws -> Curriculum {
        let localized = localizedData(data, overlay: englishOverlay)
        let decoder = JSONDecoder()
        let meta = try decoder.decode(MetadataEnvelope.self, from: localized.data)
        let catalog = try LessonCatalog.load(from: localized.data)
        return Curriculum(
            schemaVersion: meta.schemaVersion,
            chords: meta.chords,
            lessons: catalog.lessons,
            invalidLessonIDs: catalog.invalidIDs,
            theory: meta.theory,
            drills: meta.drills,
            units: meta.units,
            stages: meta.stages,
            placement: meta.placement,
            chordLabels: localized.chordLabels
        )
    }

    // Apply only display text. IDs, chord symbols, musical events and grading data stay intact.
    private static func localizedData(_ data: Data, overlay: Data?) -> (data: Data, chordLabels: [String: String]) {
        guard let overlay,
              let patch = (try? JSONSerialization.jsonObject(with: overlay)) as? [String: Any],
              patch["schemaVersion"] as? Int == 1, patch["locale"] as? String == "en",
              var root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return (data, [:])
        }
        for (section, fields) in [
            ("lessons", ["title", "detail", "coaching"]),
            ("theory", ["title"]), ("drills", ["title"]), ("units", ["title"]), ("stages", ["title"])
        ] {
            guard let rows = root[section] as? [[String: Any]],
                  let translations = patch[section] as? [String: [String: Any]] else { continue }
            root[section] = rows.map { row -> [String: Any] in
                var result = row
                let id = section == "stages" ? (row["index"] as? Int).map(String.init) : row["id"] as? String
                guard let id, let translated = translations[id] else { return row }
                for field in fields {
                    if let text = translated[field] as? String, !text.isEmpty { result[field] = text }
                }
                if section == "lessons", var credit = row["credit"] as? [String: Any],
                   let translatedCredit = translated["credit"] as? [String: String] {
                    for field in ["title", "composer", "artist", "eraNote"] {
                        if let text = translatedCredit[field], !text.isEmpty, credit[field] != nil { credit[field] = text }
                    }
                    result["credit"] = credit
                }
                if section == "theory", let captions = translated["captions"] as? [String],
                   let slides = row["slides"] as? [[String: Any]], captions.count == slides.count {
                    result["slides"] = zip(slides, captions).map { slide, caption -> [String: Any] in
                        var result = slide
                        if !caption.isEmpty { result["caption"] = caption }
                        return result
                    }
                }
                return result
            }
        }
        let translations = patch["chords"] as? [String: [String: String]] ?? [:]
        let names = Set((root["chords"] as? [[String: Any]] ?? []).compactMap { $0["name"] as? String })
        let labels = translations.compactMapValues { $0["displayName"] }.filter { names.contains($0.key) && !$0.value.isEmpty }
        guard let localized = try? JSONSerialization.data(withJSONObject: root) else { return (data, [:]) }
        return (localized, labels)
    }

    func item(_ id: String) -> CurriculumItem? {
        if let lesson = lessons.first(where: { $0.id == id }) {
            return .lesson(lesson)
        }
        if let card = theory.first(where: { $0.id == id }) {
            return .theory(card)
        }
        if let drill = drills.first(where: { $0.id == id }) {
            return .drill(drill)
        }
        return nil
    }

    func lesson(_ id: String) -> GuitarLesson? {
        lessons.first { $0.id == id }
    }

    func chord(_ name: String) -> ChordShape? {
        chords.first { $0.name == name }
    }

    func unit(_ id: String) -> CourseUnit? {
        units.first { $0.id == id }
    }

    func drill(_ id: String) -> Drill? {
        drills.first { $0.id == id }
    }

    func theoryCard(_ id: String) -> TheoryCard? {
        theory.first { $0.id == id }
    }
}
