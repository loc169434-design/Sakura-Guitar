import Foundation

struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

enum QuizKind: String, Codable {
    case stringName
    case fretNote
    case noteToFret
    case tabRead
    case staffNote
    case staffToTab
    case chordName
    case rhythmCount
    case mixed
}

enum QuizPrompt {
    case fretboard(string: Int, fret: Int)
    case fretTarget(note: String, string: Int)
    case tab(string: Int, fret: Int)
    case staff(writtenMidi: Int)
    case staffToTab(writtenMidi: Int)
    case chord(ChordShape)
    case rhythm([String])
    case string(Int)
}

struct QuizQuestion: Identifiable {
    let id: String
    let kind: QuizKind
    let prompt: QuizPrompt
    let options: [String]
    let answerIndex: Int?
    let answerPosition: (string: Int, fret: Int)?
    let skill: String
}

enum QuizEngine {
    private static let naturalLetters = ["C", "D", "E", "F", "G", "A", "B"]

    static func make(
        drill: Drill,
        chords: [ChordShape],
        count: Int = 8,
        rng: inout some RandomNumberGenerator
    ) -> [QuizQuestion] {
        guard let kind = QuizKind(rawValue: drill.quiz) else { return [] }
        if kind == .mixed {
            let subKinds: [QuizKind] = [.fretNote, .tabRead, .staffNote, .chordName]
            var result: [QuizQuestion] = []
            for sub in subKinds {
                for offset in 0..<2 {
                    let q = singleQuestion(
                        id: "\(drill.id)-\(sub.rawValue)-\(offset)",
                        kind: sub,
                        params: drill.params,
                        skill: drill.skill,
                        chords: chords,
                        rng: &rng
                    )
                    result.append(q)
                }
            }
            return result
        }
        return (0..<count).map { idx in
            singleQuestion(
                id: "\(drill.id)-\(idx)",
                kind: kind,
                params: drill.params,
                skill: drill.skill,
                chords: chords,
                rng: &rng
            )
        }
    }

    static func placementQuestions(bank: PlacementBank, chords: [ChordShape]) -> [QuizQuestion] {
        let chordByName = Dictionary(uniqueKeysWithValues: chords.map { ($0.name, $0) })
        return bank.items.compactMap { item in
            let idx = item.options.firstIndex(of: item.answer) ?? 0
            switch item.category {
            case "fret":
                guard let s = item.string, let f = item.fret else { return nil }
                return QuizQuestion(
                    id: item.id, kind: .fretNote, prompt: .fretboard(string: s, fret: f),
                    options: item.options, answerIndex: idx, answerPosition: nil, skill: "fretNotes"
                )
            case "tab":
                guard let s = item.string, let f = item.fret else { return nil }
                return QuizQuestion(
                    id: item.id, kind: .tabRead, prompt: .tab(string: s, fret: f),
                    options: item.options, answerIndex: idx, answerPosition: nil, skill: "tabReading"
                )
            case "staff":
                guard let midi = item.writtenMidi else { return nil }
                return QuizQuestion(
                    id: item.id, kind: .staffNote, prompt: .staff(writtenMidi: midi),
                    options: item.options, answerIndex: idx, answerPosition: nil, skill: "sheetReading"
                )
            case "chord":
                guard let name = item.chord, let shape = chordByName[name] else { return nil }
                return QuizQuestion(
                    id: item.id, kind: .chordName, prompt: .chord(shape),
                    options: item.options, answerIndex: idx, answerPosition: nil, skill: "openChords"
                )
            case "rhythm":
                guard let vals = item.values else { return nil }
                return QuizQuestion(
                    id: item.id, kind: .rhythmCount, prompt: .rhythm(vals),
                    options: item.options, answerIndex: idx, answerPosition: nil, skill: "rhythm"
                )
            default:
                return nil
            }
        }
    }

    private static func singleQuestion(
        id: String,
        kind: QuizKind,
        params: QuizParams,
        skill: String,
        chords: [ChordShape],
        rng: inout some RandomNumberGenerator
    ) -> QuizQuestion {
        let strings = params.strings?.isEmpty == false ? params.strings! : [1, 2, 3]
        let maxFret = params.maxFret ?? 3
        let naturalOnly = params.naturalOnly ?? true
        let tuning = Tuning.standard.pitches

        switch kind {
        case .stringName:
            let string = (1...6).randomElement(using: &rng) ?? 6
            let answer = Pitch.letter(Tuning.standard.midi(for: string))
            let (options, index) = fourOptions(answer: answer, pool: ["E", "A", "D", "G", "B"], rng: &rng)
            return QuizQuestion(id: id, kind: kind, prompt: .string(string), options: options,
                                answerIndex: index, answerPosition: nil, skill: skill)

        case .fretNote:
            let candidates = fretCandidates(strings: strings, maxFret: maxFret, naturalOnly: naturalOnly, tuning: tuning)
            let chosen = candidates.randomElement(using: &rng) ?? (1, 0)
            let midi = tuning[6 - chosen.0] + chosen.1
            let answer = Pitch.letter(midi)
            let pool = naturalOnly ? naturalLetters : Pitch.names
            let (options, index) = fourOptions(answer: answer, pool: pool, rng: &rng)
            return QuizQuestion(id: id, kind: kind, prompt: .fretboard(string: chosen.0, fret: chosen.1),
                                options: options, answerIndex: index, answerPosition: nil, skill: skill)

        case .noteToFret:
            let candidates = fretCandidates(strings: strings, maxFret: maxFret, naturalOnly: true, tuning: tuning)
            let chosen = candidates.randomElement(using: &rng) ?? (1, 0)
            let midi = tuning[6 - chosen.0] + chosen.1
            return QuizQuestion(id: id, kind: kind,
                                prompt: .fretTarget(note: Pitch.letter(midi), string: chosen.0),
                                options: [], answerIndex: nil, answerPosition: chosen, skill: skill)

        case .tabRead:
            let s = strings.randomElement(using: &rng) ?? 1
            let f = Int.random(in: 0...max(0, maxFret), using: &rng)
            let answer = "Dây \(s) · phím \(f)"
            var pool: [String] = []
            for st in 1...6 {
                for fr in 0...max(3, maxFret) {
                    pool.append("Dây \(st) · phím \(fr)")
                }
            }
            let (options, index) = fourOptions(answer: answer, pool: pool, rng: &rng)
            return QuizQuestion(id: id, kind: kind, prompt: .tab(string: s, fret: f),
                                options: options, answerIndex: index, answerPosition: nil, skill: skill)

        case .staffNote:
            let low = params.minMidi ?? 52
            let high = params.maxMidi ?? 65
            let valid = (low...high).filter { !naturalOnly || !Pitch.letter($0).contains("♯") }
            let midi = valid.randomElement(using: &rng) ?? low
            let answer = Pitch.letter(midi)
            let pool = naturalOnly ? naturalLetters : Pitch.names
            let (options, index) = fourOptions(answer: answer, pool: pool, rng: &rng)
            return QuizQuestion(id: id, kind: kind, prompt: .staff(writtenMidi: midi + 12),
                                options: options, answerIndex: index, answerPosition: nil, skill: skill)

        case .staffToTab:
            let low = params.minMidi ?? 52
            let high = params.maxMidi ?? 67
            let valid = (low...high).filter { !naturalOnly || !Pitch.letter($0).contains("♯") }
            let midi = valid.randomElement(using: &rng) ?? low
            let pos = FretMapper.firstPosition(midi: midi, tuning: tuning) ?? (1, 0)
            let answer = "Dây \(pos.string) · phím \(pos.fret)"
            var pool: [String] = []
            for st in 1...6 {
                for fr in 0...4 {
                    pool.append("Dây \(st) · phím \(fr)")
                }
            }
            let (options, index) = fourOptions(answer: answer, pool: pool, rng: &rng)
            return QuizQuestion(id: id, kind: kind, prompt: .staffToTab(writtenMidi: midi + 12),
                                options: options, answerIndex: index, answerPosition: nil, skill: skill)

        case .chordName:
            let allowedNames = Set(params.chords ?? chords.map(\.name))
            let targetPool = chords.filter { allowedNames.contains($0.name) }
            let chosen = (targetPool.isEmpty ? chords : targetPool).randomElement(using: &rng) ?? chords[0]
            let allNames = chords.map(\.name)
            let distractorPool = targetPool.count >= 4 ? targetPool.map(\.name) : allNames
            let (options, index) = fourOptions(answer: chosen.name, pool: distractorPool, rng: &rng)
            return QuizQuestion(id: id, kind: kind, prompt: .chord(chosen),
                                options: options, answerIndex: index, answerPosition: nil, skill: skill)

        case .rhythmCount:
            let allowed = params.values ?? ["whole", "half", "quarter", "eighthPair", "dottedHalf"]
            let value = allowed.randomElement(using: &rng) ?? "quarter"
            let beats: Int = switch value {
            case "whole": 4
            case "dottedHalf": 3
            case "half": 2
            default: 1
            }
            let answer = "\(beats) phách"
            let (options, index) = fourOptions(
                answer: answer,
                pool: ["1 phách", "2 phách", "3 phách", "4 phách"],
                rng: &rng
            )
            return QuizQuestion(id: id, kind: kind, prompt: .rhythm([value]),
                                options: options, answerIndex: index, answerPosition: nil, skill: skill)

        case .mixed:
            return singleQuestion(id: id, kind: .fretNote, params: params, skill: skill, chords: chords, rng: &rng)
        }
    }

    private static func fretCandidates(
        strings: [Int],
        maxFret: Int,
        naturalOnly: Bool,
        tuning: [Int]
    ) -> [(Int, Int)] {
        var result: [(Int, Int)] = []
        for s in strings {
            for f in 0...max(0, maxFret) {
                let midi = tuning[6 - s] + f
                if !naturalOnly || !Pitch.letter(midi).contains("♯") {
                    result.append((s, f))
                }
            }
        }
        return result
    }

    private static func fourOptions(
        answer: String,
        pool: [String],
        rng: inout some RandomNumberGenerator
    ) -> ([String], Int) {
        var picked = [answer]
        var remaining = Array(Set(pool.filter { $0 != answer })).sorted()
        remaining.shuffle(using: &rng)
        picked.append(contentsOf: remaining.prefix(3))
        picked.shuffle(using: &rng)
        return (picked, picked.firstIndex(of: answer) ?? 0)
    }
}
