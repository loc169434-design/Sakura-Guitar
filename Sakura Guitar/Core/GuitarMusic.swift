import Foundation

enum Tuning: String, CaseIterable, Identifiable {
    case standard = "Chuẩn"
    case dropD = "Drop D"
    case halfStepDown = "Hạ nửa cung"
    case openG = "Open G"
    case openD = "Open D"
    case dadgad = "DADGAD"
    case dropDG = "Drop D·G"

    var id: Self { self }
    var pitches: [Int] {
        switch self {
        case .standard: [40, 45, 50, 55, 59, 64]
        case .dropD: [38, 45, 50, 55, 59, 64]
        case .halfStepDown: [39, 44, 49, 54, 58, 63]
        case .openG: [38, 43, 50, 55, 59, 62]
        case .openD: [38, 45, 50, 54, 57, 62]
        case .dadgad: [38, 45, 50, 55, 57, 62]
        case .dropDG: [38, 43, 50, 55, 59, 64]
        }
    }

    var noteLetters: String {
        pitches.map { Pitch.letter($0) }.joined(separator: " ")
    }

    func midi(for string: Int) -> Int { pitches[6 - string] }

    func nearestString(to frequency: Double, reference: Int) -> Int? {
        let string = (1...6).min {
            abs(Pitch.cents(frequency, from: Pitch.frequency(midi(for: $0), reference: reference))) <
                abs(Pitch.cents(frequency, from: Pitch.frequency(midi(for: $1), reference: reference)))
        }
        guard let string, abs(Pitch.cents(frequency, from: Pitch.frequency(midi(for: string), reference: reference))) <= 135 else {
            return nil
        }
        return string
    }
}

enum Pitch {
    static let names = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]

    static func frequency(_ midi: Int, reference: Int = 440) -> Double {
        Double(reference) * pow(2, Double(midi - 69) / 12)
    }

    static func midi(_ frequency: Double, reference: Int = 440) -> Int {
        Int((69 + 12 * log2(frequency / Double(reference))).rounded())
    }

    static func cents(_ frequency: Double, from target: Double) -> Double {
        1_200 * log2(frequency / target)
    }

    static func letter(_ midi: Int) -> String {
        let pitchClass = (midi % 12 + 12) % 12
        return names[pitchClass]
    }

    static func name(_ midi: Int) -> String {
        let pitchClass = (midi % 12 + 12) % 12
        return "\(names[pitchClass])\((midi - pitchClass) / 12 - 1)"
    }
}

enum GuitarInstrument: String, CaseIterable, Identifiable {
    case classical, acoustic

    var id: Self { self }

    var title: String {
        switch self {
        case .classical: "Classic"
        case .acoustic: "Acoustic"
        }
    }

    var tunings: [Tuning] {
        switch self {
        case .classical: [.standard, .dropD, .dropDG, .halfStepDown]
        case .acoustic: [.standard, .dropD, .halfStepDown, .openG, .openD, .dadgad]
        }
    }

    var harmonics: [Double] {
        switch self {
        case .acoustic: [1, 0.62, 0.42, 0.30, 0.22, 0.15, 0.10, 0.07]
        case .classical: [1, 0.38, 0.16, 0.08, 0.04, 0.02]
        }
    }

    var decayBase: Double {
        switch self {
        case .acoustic: 2.0
        case .classical: 2.8
        }
    }

    var decaySlope: Double {
        switch self {
        case .acoustic: 1.1
        case .classical: 2.0
        }
    }

    var attackFrames: Double {
        switch self {
        case .acoustic: 110
        case .classical: 220
        }
    }
}

struct GuitarNote: Codable, Equatable {
    let string: Int
    let fret: Int
    let finger: Int?
    let pluck: String?

    func midi(in tuning: [Int]) -> Int { tuning[6 - string] + fret }
}

struct TabEvent: Codable, Identifiable {
    let startTick: Int
    let durationTick: Int
    let notes: [GuitarNote]
    let chord: String?
    let stroke: String?
    var id: Int { startTick }

    init(startTick: Int, durationTick: Int, notes: [GuitarNote], chord: String?, stroke: String? = nil) {
        self.startTick = startTick
        self.durationTick = durationTick
        self.notes = notes
        self.chord = chord
        self.stroke = stroke
    }
}

struct LessonCredit: Codable, Equatable, Hashable {
    let title: String?
    let composer: String
    let arranger: String
    let license: String
    let source: String?
    let artist: String?
    let year: Int?
    let eraNote: String?
    let portraitAsset: String?

    init(
        title: String? = nil,
        composer: String,
        arranger: String,
        license: String,
        source: String? = nil,
        artist: String? = nil,
        year: Int? = nil,
        eraNote: String? = nil,
        portraitAsset: String? = nil
    ) {
        self.title = title
        self.composer = composer
        self.arranger = arranger
        self.license = license
        self.source = source
        self.artist = artist
        self.year = year
        self.eraNote = eraNote
        self.portraitAsset = portraitAsset
    }

    var displayLine: String {
        "\(composer) · Soạn: \(arranger) · \(license == "public-domain" ? "Phạm vi công cộng" : license)"
    }
}

struct GuitarLesson: Codable, Identifiable, Hashable {
    enum Track: String, Codable, CaseIterable {
        case basics = "Cơ bản", fingers = "Luyện ngón", chords = "Hợp âm", fingerstyle = "Fingerstyle"

        var icon: String {
            switch self {
            case .basics: "guitars"
            case .fingers: "hand.point.up.left"
            case .chords: "square.grid.3x3"
            case .fingerstyle: "waveform.path"
            }
        }
    }

    let schemaVersion: Int
    let id: String
    let title: String
    let track: Track
    let detail: String
    let coaching: String
    let tempo: Int
    let ticksPerBeat: Int
    let meter: [Int]
    let tuningMidiByStringFromSixToOne: [Int]
    let events: [TabEvent]
    let unit: String?
    let skills: [String]?
    let stage: Int?
    let style: String?
    let credit: LessonCredit?

    init(
        schemaVersion: Int,
        id: String,
        title: String,
        track: Track,
        detail: String,
        coaching: String,
        tempo: Int,
        ticksPerBeat: Int,
        meter: [Int],
        tuningMidiByStringFromSixToOne: [Int],
        events: [TabEvent],
        unit: String? = nil,
        skills: [String]? = nil,
        stage: Int? = nil,
        style: String? = nil,
        credit: LessonCredit? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.id = id
        self.title = title
        self.track = track
        self.detail = detail
        self.coaching = coaching
        self.tempo = tempo
        self.ticksPerBeat = ticksPerBeat
        self.meter = meter
        self.tuningMidiByStringFromSixToOne = tuningMidiByStringFromSixToOne
        self.events = events
        self.unit = unit
        self.skills = skills
        self.stage = stage
        self.style = style
        self.credit = credit
    }

    var ticksPerBar: Int { ticksPerBeat * meter[0] * 4 / meter[1] }
    var barCount: Int { max(1, ((events.map { $0.startTick + $0.durationTick }.max() ?? 1) - 1) / ticksPerBar + 1) }
    var noteCount: Int { events.lazy.filter { $0.notes.count == 1 }.count }

    func ticks(in bar: Int) -> Range<Int> {
        (bar * ticksPerBar)..<((bar + 1) * ticksPerBar)
    }

    var isValid: Bool {
        guard (1...2).contains(schemaVersion), !id.isEmpty, !title.isEmpty, (35...180).contains(tempo),
              (1...960).contains(ticksPerBeat), meter.count == 2, (1...12).contains(meter[0]),
              [2, 4, 8].contains(meter[1]), ticksPerBeat * 4 % meter[1] == 0,
              tuningMidiByStringFromSixToOne.count == 6,
              tuningMidiByStringFromSixToOne.allSatisfy({ (36...70).contains($0) }),
              !events.isEmpty, events.count <= 1024 else { return false }

        var previousEnd = 0
        for event in events {
            guard event.startTick >= previousEnd, event.startTick < ticksPerBar * 64,
                  event.durationTick > 0, event.durationTick <= ticksPerBar,
                  event.startTick + event.durationTick <= ticksPerBar * 64,
                  (event.stroke.map { ["d", "u"].contains($0) } ?? true),
                  !event.notes.isEmpty, Set(event.notes.map(\.string)).count == event.notes.count,
                  event.notes.allSatisfy({ note in
                      (1...6).contains(note.string) && (0...24).contains(note.fret) &&
                          (note.finger.map { (1...4).contains($0) } ?? true) &&
                          (note.pluck.map { ["p", "i", "m", "a"].contains($0) } ?? true)
                  }) else { return false }
            previousEnd = event.startTick + event.durationTick
        }
        return true
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

struct LessonCatalog {
    let lessons: [GuitarLesson]
    let invalidIDs: [String]

    static func load(from data: Data) throws -> Self {
        guard let document = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let schema = document["schemaVersion"] as? Int, (1...2).contains(schema),
              let records = document["lessons"] as? [Any] else { throw CocoaError(.fileReadCorruptFile) }
        var lessons: [GuitarLesson] = []
        var invalid: [String] = []
        var seen: Set<String> = []
        for (index, record) in records.enumerated() {
            guard JSONSerialization.isValidJSONObject(record),
                  let data = try? JSONSerialization.data(withJSONObject: record),
                  let lesson = try? JSONDecoder().decode(GuitarLesson.self, from: data),
                  lesson.isValid, seen.insert(lesson.id).inserted else {
                invalid.append((record as? [String: Any])?["id"] as? String ?? "#\(index + 1)")
                continue
            }
            lessons.append(lesson)
        }
        return Self(lessons: lessons, invalidIDs: invalid)
    }
}
