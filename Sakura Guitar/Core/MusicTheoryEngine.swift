import Foundation

enum ScaleKind: String, CaseIterable, Identifiable {
    case minorPentatonic = "Pentatonic Thứ"
    case majorPentatonic = "Pentatonic Trưởng"
    case major = "Trưởng (Major)"
    case naturalMinor = "Thứ tự nhiên"
    case blues = "Blues"
    case spanishPhrygian = "Tây Ban Nha"

    var id: Self { self }
    var title: String { rawValue }

    var intervals: [Int] {
        switch self {
        case .minorPentatonic: [0, 3, 5, 7, 10]
        case .majorPentatonic: [0, 2, 4, 7, 9]
        case .major: [0, 2, 4, 5, 7, 9, 11]
        case .naturalMinor: [0, 2, 3, 5, 7, 8, 10]
        case .blues: [0, 3, 5, 6, 7, 10]
        case .spanishPhrygian: [0, 1, 4, 5, 7, 8, 10]
        }
    }

    var degreeLabels: [Int: String] {
        switch self {
        case .minorPentatonic:
            [0: "1", 3: "♭3", 5: "4", 7: "5", 10: "♭7"]
        case .majorPentatonic:
            [0: "1", 2: "2", 4: "3", 7: "5", 9: "6"]
        case .major:
            [0: "1", 2: "2", 4: "3", 5: "4", 7: "5", 9: "6", 11: "7"]
        case .naturalMinor:
            [0: "1", 2: "2", 3: "♭3", 5: "4", 7: "5", 8: "♭6", 10: "♭7"]
        case .blues:
            [0: "1", 3: "♭3", 5: "4", 6: "♭5", 7: "5", 10: "♭7"]
        case .spanishPhrygian:
            [0: "1", 1: "♭2", 4: "3", 5: "4", 7: "5", 8: "♭6", 10: "♭7"]
        }
    }
}

enum FretBoxPosition: String, CaseIterable, Identifiable {
    case all = "Toàn cần"
    case openBox = "Hộp 1 (0–4)"
    case midBox = "Hộp 2 (4–8)"
    case highBox = "Hộp 3 (7–12)"

    var id: Self { self }
    var title: String { rawValue }

    var fretRange: ClosedRange<Int> {
        switch self {
        case .all: 0...12
        case .openBox: 0...4
        case .midBox: 4...8
        case .highBox: 7...12
        }
    }
}

struct ScaleNotePosition: Equatable, Identifiable {
    let string: Int
    let fret: Int
    let midi: Int
    let isRoot: Bool
    let noteName: String
    let degreeLabel: String

    var id: String { "\(string)-\(fret)" }
}

enum MusicTheoryEngine {
    static func positions(
        rootPitchClass: Int,
        scale: ScaleKind,
        box: FretBoxPosition = .all,
        tuning: [Int] = Tuning.standard.pitches
    ) -> [ScaleNotePosition] {
        guard tuning.count == 6 else { return [] }
        let normalizedRoot = (rootPitchClass % 12 + 12) % 12
        let allowedIntervals = Set(scale.intervals)
        var result: [ScaleNotePosition] = []

        for string in 1...6 {
            let openMidi = tuning[6 - string]
            for fret in box.fretRange {
                let midi = openMidi + fret
                let semitone = ((midi - normalizedRoot) % 12 + 12) % 12
                guard allowedIntervals.contains(semitone) else { continue }
                result.append(
                    ScaleNotePosition(
                        string: string,
                        fret: fret,
                        midi: midi,
                        isRoot: semitone == 0,
                        noteName: Pitch.letter(midi),
                        degreeLabel: scale.degreeLabels[semitone] ?? ""
                    )
                )
            }
        }
        return result
    }
}

struct JamProgression: Equatable, Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let chordNames: [String]
    let recommendedRoot: Int
    let recommendedScale: ScaleKind
    let defaultTempo: Int
    let grooveRaw: String

    static let presets: [JamProgression] = [
        JamProgression(
            id: "pop-c",
            title: "Pop · C–G–Am–F",
            subtitle: "Đô trưởng · Vui tươi",
            chordNames: ["C", "G", "Am", "F"],
            recommendedRoot: 0,
            recommendedScale: .majorPentatonic,
            defaultTempo: 96,
            grooveRaw: "pop"
        ),
        JamProgression(
            id: "folk-g",
            title: "Folk · G–D–Em–C",
            subtitle: "Sol trưởng · Mộc mạc",
            chordNames: ["G", "D", "Em", "C"],
            recommendedRoot: 7,
            recommendedScale: .majorPentatonic,
            defaultTempo: 92,
            grooveRaw: "folk"
        ),
        JamProgression(
            id: "ballad-am",
            title: "Ballad · Am–F–C–G",
            subtitle: "La thứ · Sâu lắng",
            chordNames: ["Am", "F", "C", "G"],
            recommendedRoot: 9,
            recommendedScale: .minorPentatonic,
            defaultTempo: 78,
            grooveRaw: "ballad"
        ),
        JamProgression(
            id: "rumba-es",
            title: "Rumba · Am–G–F–E",
            subtitle: "Tây Ban Nha · Cuốn hút",
            chordNames: ["Am", "G", "F", "E"],
            recommendedRoot: 4,
            recommendedScale: .spanishPhrygian,
            defaultTempo: 104,
            grooveRaw: "rumba"
        ),
        JamProgression(
            id: "blues-a",
            title: "Blues · A–D–E",
            subtitle: "La Blues · Phóng khoáng",
            chordNames: ["A", "D", "E", "A"],
            recommendedRoot: 9,
            recommendedScale: .blues,
            defaultTempo: 88,
            grooveRaw: "blues"
        )
    ]
}

enum EarTrainingMode: String, CaseIterable, Identifiable {
    case chordQuality = "Trưởng vs Thứ"
    case openChords = "Hợp âm mở"
    case intervals = "Quãng âm"

    var id: Self { self }
    var title: String { rawValue }

    var skillKey: String {
        switch self {
        case .chordQuality, .openChords: "openChords"
        case .intervals: "melody"
        }
    }
}

struct EarQuestion: Equatable, Identifiable {
    let id: Int
    let mode: EarTrainingMode
    let prompt: String
    let options: [String]
    let answerIndex: Int
    let chordName: String?
    let firstMidi: Int?
    let secondMidi: Int?
    let harmonic: Bool
}

enum EarTrainerEngine {
    private static let intervalBank: [(semitones: Int, label: String)] = [
        (2, "Quãng 2 trưởng"),
        (3, "Quãng 3 thứ"),
        (4, "Quãng 3 trưởng"),
        (5, "Quãng 4 đúng"),
        (7, "Quãng 5 đúng"),
        (12, "Quãng 8 đúng")
    ]

    static func makeRound(
        mode: EarTrainingMode,
        chords: [ChordShape],
        count: Int = 8,
        seed: UInt64,
        allowQualityRepeats: Bool = false
    ) -> [EarQuestion] {
        guard count > 0 else { return [] }
        var rng = SplitMix64(seed: seed)
        var questions: [EarQuestion] = []
        var previousAnswer: String?

        switch mode {
        case .chordQuality:
            let filtered = chords.filter { !$0.name.contains("7") && !$0.name.contains("add") }
            let majorPool = filtered.filter { !$0.name.hasSuffix("m") }.map(\.name)
            let minorPool = filtered.filter { $0.name.hasSuffix("m") }.map(\.name)
            let majors = majorPool.isEmpty ? ["C", "G", "D", "E", "A"] : majorPool
            let minors = minorPool.isEmpty ? ["Em", "Am", "Dm"] : minorPool
            var previousChordName: String?
            var sameQualityRun = 0
            var sawMajor = false
            var sawMinor = false

            for index in 0..<count {
                let wantMinor: Bool
                if !allowQualityRepeats {
                    wantMinor = previousAnswer == "Trưởng" ? true : (previousAnswer == "Thứ" ? false : Bool.random(using: &rng))
                } else if index == count - 1 && count >= 2 && (!sawMajor || !sawMinor) {
                    wantMinor = !sawMinor
                } else if sameQualityRun >= 3, let prev = previousAnswer {
                    wantMinor = (prev == "Trưởng")
                } else {
                    wantMinor = Bool.random(using: &rng)
                }
                let rawPool = wantMinor ? minors : majors
                let distinctChords = rawPool.filter { $0 != previousChordName }
                let pool = distinctChords.isEmpty ? rawPool : distinctChords
                let chordName = pool[Int(rng.next() % UInt64(pool.count))]
                let options = ["Trưởng", "Thứ"]
                let answerIndex = wantMinor ? 1 : 0
                let chosenAnswer = options[answerIndex]
                if chosenAnswer == previousAnswer {
                    sameQualityRun += 1
                } else {
                    sameQualityRun = 1
                }
                if wantMinor { sawMinor = true } else { sawMajor = true }
                previousAnswer = chosenAnswer
                previousChordName = chordName
                questions.append(
                    EarQuestion(
                        id: index,
                        mode: .chordQuality,
                        prompt: "Hợp âm này là Trưởng hay Thứ?",
                        options: options,
                        answerIndex: answerIndex,
                        chordName: chordName,
                        firstMidi: nil,
                        secondMidi: nil,
                        harmonic: true
                    )
                )
            }

        case .openChords:
            let openOnly = chords.filter { $0.barre == nil }.map(\.name)
            let pool = openOnly.count >= 4 ? openOnly : (chords.count >= 4 ? chords.map(\.name) : ["Em", "Am", "C", "G", "D", "Dm", "E", "A"])
            for index in 0..<count {
                let candidates = pool.filter { $0 != previousAnswer }
                let target = (candidates.isEmpty ? pool : candidates)[Int(rng.next() % UInt64(max(1, candidates.isEmpty ? pool.count : candidates.count)))]
                var distractors = pool.filter { $0 != target }
                distractors.shuffle(using: &rng)
                var options = [target] + Array(distractors.prefix(3))
                options.shuffle(using: &rng)
                let answerIndex = options.firstIndex(of: target) ?? 0
                previousAnswer = target
                questions.append(
                    EarQuestion(
                        id: index,
                        mode: .openChords,
                        prompt: "Nghe và chọn hợp âm đúng",
                        options: options,
                        answerIndex: answerIndex,
                        chordName: target,
                        firstMidi: nil,
                        secondMidi: nil,
                        harmonic: true
                    )
                )
            }

        case .intervals:
            let baseNotes = [45, 48, 50, 52, 55, 57]
            for index in 0..<count {
                let candidates = intervalBank.filter { $0.label != previousAnswer }
                let pool = candidates.isEmpty ? intervalBank : candidates
                let target = pool[Int(rng.next() % UInt64(pool.count))]
                var distractors = intervalBank.filter { $0.label != target.label }.map(\.label)
                distractors.shuffle(using: &rng)
                var options = [target.label] + Array(distractors.prefix(3))
                options.shuffle(using: &rng)
                let answerIndex = options.firstIndex(of: target.label) ?? 0
                let baseMidi = baseNotes[Int(rng.next() % UInt64(baseNotes.count))]
                let harmonic = index % 2 == 1
                previousAnswer = target.label
                questions.append(
                    EarQuestion(
                        id: index,
                        mode: .intervals,
                        prompt: "Nghe và chọn quãng âm đúng",
                        options: options,
                        answerIndex: answerIndex,
                        chordName: nil,
                        firstMidi: baseMidi,
                        secondMidi: baseMidi + target.semitones,
                        harmonic: harmonic
                    )
                )
            }
        }

        return questions
    }
}

struct AchievementBadge: Equatable, Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let tintName: String
    let unlocked: Bool
    let progress: Double
    let progressText: String
}

enum AchievementEngine {
    static func evaluate(
        completed: Set<String>,
        curriculum: Curriculum?,
        streakDays: Int,
        longestStreak: Int,
        bestChordCPM: Int,
        bestEarPercent: Int
    ) -> [AchievementBadge] {
        let bestStreak = max(streakDays, longestStreak)
        let strumDone = countCompleted(unitID: "strum-styles", lessonsOnly: true, completed: completed, curriculum: curriculum)
        let songsDone = countCompletedSongs(completed: completed, curriculum: curriculum)
        let leadBarreDone = countCompletedLeadBarre(completed: completed, curriculum: curriculum)

        return [
            makeBadge(
                id: "first-lesson",
                title: "Bước đầu",
                subtitle: "Hoàn thành bài đầu tiên",
                icon: "figure.walk",
                tintName: "mint",
                value: completed.count,
                target: 1
            ),
            makeBadge(
                id: "streak-3",
                title: "Giữ lửa 3 ngày",
                subtitle: "Chuỗi luyện tập 3 ngày",
                icon: "flame.fill",
                tintName: "gold",
                value: bestStreak,
                target: 3,
                unitSuffix: " ngày"
            ),
            makeBadge(
                id: "streak-7",
                title: "Bền bỉ 7 ngày",
                subtitle: "Chuỗi luyện tập 7 ngày",
                icon: "crown.fill",
                tintName: "gold",
                value: bestStreak,
                target: 7,
                unitSuffix: " ngày"
            ),
            makeBadge(
                id: "strum-5",
                title: "Tay quạt điệu nghệ",
                subtitle: "Xong 5 điệu quạt",
                icon: "guitars.fill",
                tintName: "teal",
                value: strumDone,
                target: 5
            ),
            makeBadge(
                id: "songs-4",
                title: "Nghệ sĩ độc tấu",
                subtitle: "Xong 4 bài hát",
                icon: "music.note.list",
                tintName: "pink",
                value: songsDone,
                target: 4
            ),
            makeBadge(
                id: "lead-barre",
                title: "Chinh phục Lead & Chặn",
                subtitle: "Xong 2 bài Lead & Chặn",
                icon: "bolt.fill",
                tintName: "gold",
                value: leadBarreDone,
                target: 2
            ),
            makeBadge(
                id: "chord-cpm-25",
                title: "Chuyển hợp âm 25+",
                subtitle: "Đạt 25 lần/phút ở 60s",
                icon: "hare.fill",
                tintName: "lavender",
                value: bestChordCPM,
                target: 25,
                unitSuffix: " CPM"
            ),
            makeBadge(
                id: "golden-ear-80",
                title: "Đôi tai vàng",
                subtitle: "Đạt ≥ 80% luyện tai nghe",
                icon: "ear.fill",
                tintName: "mint",
                value: bestEarPercent,
                target: 80,
                unitSuffix: "%"
            )
        ]
    }

    private static func makeBadge(
        id: String,
        title: String,
        subtitle: String,
        icon: String,
        tintName: String,
        value: Int,
        target: Int,
        unitSuffix: String = ""
    ) -> AchievementBadge {
        let clamped = max(0, min(value, target))
        let progress = target > 0 ? Double(clamped) / Double(target) : 0
        return AchievementBadge(
            id: id,
            title: title,
            subtitle: subtitle,
            icon: icon,
            tintName: tintName,
            unlocked: value >= target,
            progress: progress,
            progressText: "\(clamped)/\(target)\(unitSuffix)"
        )
    }

    private static func countCompleted(unitID: String, lessonsOnly: Bool, completed: Set<String>, curriculum: Curriculum?) -> Int {
        guard let curriculum, let unit = curriculum.unit(unitID) else { return 0 }
        return unit.items.filter { itemID in
            guard completed.contains(itemID) else { return false }
            if lessonsOnly {
                return curriculum.lesson(itemID) != nil
            }
            return true
        }.count
    }

    private static func countCompletedSongs(completed: Set<String>, curriculum: Curriculum?) -> Int {
        guard let curriculum else { return 0 }
        return curriculum.lessons.filter { lesson in
            (lesson.unit == "songs" || lesson.credit != nil) && completed.contains(lesson.id)
        }.count
    }

    private static func countCompletedLeadBarre(completed: Set<String>, curriculum: Curriculum?) -> Int {
        if let curriculum, let unit = curriculum.unit("lead-barre") {
            return unit.items.filter { completed.contains($0) }.count
        }
        let knownLeadBarre = ["barre-f-c-am-g", "barre-bm-g-d-a", "scale-am-pentatonic", "scale-c-major-open", "lead-blues-riff", "th-barre-power", "th-pentatonic-box", "q-barre-lead"]
        return knownLeadBarre.filter { completed.contains($0) }.count
    }
}
