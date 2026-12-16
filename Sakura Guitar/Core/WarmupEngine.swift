import Foundation

enum WarmupPromptKind: String, Codable, CaseIterable, Hashable {
    case tabToFret
    case noteName
    case chordName
    case strumPattern

    static func forSkill(_ skill: String) -> WarmupPromptKind {
        switch skill {
        case "openStrings", "fretNotes", "tabReading":
            return .tabToFret
        case "sheetReading", "melody":
            return .noteName
        case "openChords", "chordChanges", "barreChords":
            return .chordName
        case "strumming", "rhythm", "fingerpicking":
            return .strumPattern
        default:
            return .tabToFret
        }
    }
}

struct FretPosition: Equatable, Hashable, Codable {
    let string: Int
    let fret: Int
}

struct WarmupItemStats: Codable, Equatable {
    var lastSeenDay: Int?
    var attempts: Int = 0
    var correct: Int = 0
    var recentResults: [Bool] = []
    var responseTimesMs: [Int] = []

    var recentAccuracy: Double {
        guard !recentResults.isEmpty else { return 0.5 }
        let hits = recentResults.filter { $0 }.count
        return Double(hits) / Double(recentResults.count)
    }

    var medianResponseMs: Double {
        guard !responseTimesMs.isEmpty else { return 2_500 }
        let sorted = responseTimesMs.sorted()
        let mid = sorted.count / 2
        if sorted.count % 2 == 1 {
            return Double(sorted[mid])
        }
        return Double(sorted[mid - 1] + sorted[mid]) / 2.0
    }
}

struct WarmupCandidate: Equatable {
    let itemID: String
    let skill: String
    let kind: WarmupPromptKind
    let predictedRecall: Double
    let mastery: Double
}

enum WarmupPromptContent: Equatable {
    case tabToFret(string: Int, fret: Int, maxFret: Int)
    case noteNameStaff(writtenMidi: Int, noteLetter: String)
    case noteNameTab(string: Int, fret: Int, noteLetter: String)
    case chordName(ChordShape)
    case strumPattern(strokes: [String], rhythmValues: [String], lessonID: String?)
}

struct WarmupPrompt: Identifiable, Equatable {
    let id: String
    let promptKey: String
    let itemID: String
    let skill: String
    let kind: WarmupPromptKind
    let content: WarmupPromptContent
    let options: [String]
    let answerIndex: Int?
    let answerPosition: FretPosition?
    let predictedRecall: Double
    let hint: String

    var guessProbability: Double {
        kind == .tabToFret ? 0.05 : 0.25
    }
}

struct WarmupSummary: Equatable {
    var points: Int
    var streakDays: Int
    var passedToday: Bool
    var requiredToday: Int
    var activeToday: Bool = false
    var last7Days: [Bool] = Array(repeating: false, count: 7)
    var longestStreak: Int = 0
    var milestone: Int? = nil
    var ignitePending: Bool = false
}

struct StreakState: Codable, Equatable {
    var streakDays: Int = 0
    var longestStreak: Int = 0
    var lastActiveDay: Int?
    var activeDays: [Int] = []
    var lastFlameShownDay: Int?
    var ignitePending: Bool = false

    static let milestones: Set<Int> = [3, 7, 14, 30, 60, 90, 100]

    func isActive(on day: Int) -> Bool {
        activeDays.contains(day)
    }

    func effectiveStreak(on day: Int) -> Int {
        WarmupEngine.effectiveStreak(storedStreak: streakDays, lastPassedDay: lastActiveDay, currentDay: day)
    }

    func last7Days(on day: Int) -> [Bool] {
        let activeSet = Set(activeDays)
        return (0..<7).map { idx in
            activeSet.contains(day - (6 - idx))
        }
    }

    func milestone(on day: Int) -> Int? {
        guard isActive(on: day) else { return nil }
        let current = effectiveStreak(on: day)
        return Self.milestones.contains(current) ? current : nil
    }

    func shouldShowDailyFlame(on day: Int) -> Bool {
        ignitePending || lastFlameShownDay != day
    }

    @discardableResult
    mutating func recordActivity(on day: Int) -> Bool {
        if activeDays.contains(day) {
            return false
        }
        var set = Set(activeDays)
        set.insert(day)
        // Keep recent 400 days to bound stored history.
        activeDays = set.filter { $0 >= day - 400 }.sorted()

        if let last = lastActiveDay {
            if day > last {
                let missed = max(0, day - last - 1)
                let decayed = max(0, streakDays - 2 * missed)
                streakDays = decayed + 1
                lastActiveDay = day
            } else {
                // Historical backfill (e.g. demo seeding)
                streakDays = max(streakDays, 1)
            }
        } else {
            streakDays = 1
            lastActiveDay = day
        }
        longestStreak = max(longestStreak, streakDays)
        ignitePending = true
        return true
    }

    mutating func markDailyFlameShown(on day: Int) {
        lastFlameShownDay = day
        ignitePending = false
    }
}

enum WarmupEngine {
    private static let naturalLetters = ["C", "D", "E", "F", "G", "A", "B"]

    private static let theorySkillMap: [String: String] = [
        "th-strings": "openStrings",
        "th-frets": "fretNotes",
        "th-chord-diagram": "openChords",
        "th-tab": "tabReading",
        "th-rhythm": "rhythm",
        "th-staff": "sheetReading",
        "th-pima": "fingerpicking",
        "th-barre": "barreChords",
        "th-classical-stroke": "fingerpicking",
        "th-travis": "fingerpicking",
        "th-strum-pop-ballad": "strumming",
        "th-strum-valse-bolero": "strumming",
        "th-strum-latin-flamenco": "strumming",
        "th-strum-reggae-bossa": "strumming",
        "th-anchor-fingers": "chordChanges",
        "th-capo-transpose": "strumming",
        "th-barre-power": "barreChords",
        "th-pentatonic-box": "fretNotes",
    ]

    private struct StrumBankEntry {
        let strokes: [String]
        let rhythm: [String]
    }

    private static let strumBank: [StrumBankEntry] = [
        StrumBankEntry(strokes: ["d", "d", "d", "d"], rhythm: ["quarter", "quarter", "quarter", "quarter"]),
        StrumBankEntry(strokes: ["d", "d", "u", "u", "d", "u"], rhythm: ["quarter", "eighthPair", "eighthPair", "eighthPair"]),
        StrumBankEntry(strokes: ["d", "u", "d", "u"], rhythm: ["eighthPair", "eighthPair"]),
        StrumBankEntry(strokes: ["d", "d", "u", "d", "u"], rhythm: ["quarter", "quarter", "eighthPair", "quarter"]),
        StrumBankEntry(strokes: ["d", "u", "u", "d", "u"], rhythm: ["eighthPair", "eighthPair", "quarter"]),
        StrumBankEntry(strokes: ["d", "d", "d"], rhythm: ["quarter", "quarter", "quarter"]),
        StrumBankEntry(strokes: ["d", "u", "d", "u", "d", "u"], rhythm: ["eighthPair", "eighthPair", "eighthPair"]),
        StrumBankEntry(strokes: ["d", "d", "u", "d"], rhythm: ["quarter", "eighthPair", "quarter"]),
    ]

    static func dayNumber(for date: Date, calendar: Calendar = .current) -> Int {
        var comps = DateComponents()
        comps.year = 2026
        comps.month = 1
        comps.day = 1
        let epoch = calendar.date(from: comps) ?? Date(timeIntervalSince1970: 1_767_225_600)
        return calendar.dateComponents([.day], from: calendar.startOfDay(for: epoch), to: calendar.startOfDay(for: date)).day ?? 0
    }

    static func durationSeconds(skillCount: Int) -> Int {
        if skillCount <= 2 { return 30 }
        if skillCount >= 6 { return 60 }
        return 45
    }

    static func dailyTarget(streakDays: Int) -> Int {
        min(4 + max(0, streakDays), 12)
    }

    static func effectiveStreak(storedStreak: Int, lastPassedDay: Int?, currentDay: Int) -> Int {
        guard let lastPassedDay else { return 0 }
        if lastPassedDay >= currentDay {
            return max(0, storedStreak)
        }
        let missedDays = max(0, currentDay - lastPassedDay - 1)
        return max(0, storedStreak - 2 * missedDays)
    }

    static func nextStreakOnPass(storedStreak: Int, lastPassedDay: Int?, currentDay: Int) -> Int {
        if lastPassedDay == currentDay {
            return max(1, storedStreak)
        }
        return effectiveStreak(storedStreak: storedStreak, lastPassedDay: lastPassedDay, currentDay: currentDay) + 1
    }

    static func pointsForCorrect(combo: Int) -> Int {
        10 + 2 * min(max(0, combo), 5)
    }

    static func isPassed(correct: Int, total: Int, required: Int) -> Bool {
        guard total > 0, correct >= required else { return false }
        return Double(correct) / Double(total) >= 0.70
    }

    static func hasReviewMaterial(completedIDs: Set<String>, tracker: SkillTracker) -> Bool {
        !completedIDs.isEmpty || tracker.mastery.values.contains { $0 > 0.1 }
    }

    static func skill(forTheoryID id: String) -> String {
        theorySkillMap[id] ?? "openStrings"
    }

    static func arrowString(for strokes: [String]) -> String {
        strokes.map { $0 == "u" ? "↑" : "↓" }.joined(separator: " ")
    }

    static func reviewSkills(
        completedIDs: Set<String>,
        tracker: SkillTracker,
        curriculum: Curriculum
    ) -> [String] {
        var skills = Set(tracker.mastery.filter { $0.value > 0.1 }.keys)
        for id in completedIDs {
            for skill in skillsForItem(id, curriculum: curriculum) {
                skills.insert(skill)
            }
        }
        return skills.sorted()
    }

    static func rankedCandidates(
        completedIDs: Set<String>,
        tracker: SkillTracker,
        statsByItem: [String: WarmupItemStats],
        userBias: Double,
        currentDay: Int,
        curriculum: Curriculum,
        model: ReviewModel = .bundled()
    ) -> [WarmupCandidate] {
        var pairs: [(itemID: String, skill: String)] = []
        var seenPairs = Set<String>()
        var coveredSkills = Set<String>()

        for itemID in completedIDs.sorted() {
            let itemSkills = skillsForItem(itemID, curriculum: curriculum)
            for skill in itemSkills {
                let key = "\(itemID)#\(skill)"
                if seenPairs.insert(key).inserted {
                    pairs.append((itemID, skill))
                    coveredSkills.insert(skill)
                }
            }
        }

        // Include skills learned via placement (mastery > 0.1) even if no item is completed yet.
        let practicedSkills = tracker.mastery.filter { $0.value > 0.1 }.keys.sorted()
        for skill in practicedSkills where !coveredSkills.contains(skill) {
            let itemID = fallbackItemID(forSkill: skill, curriculum: curriculum)
            let key = "\(itemID)#\(skill)"
            if seenPairs.insert(key).inserted {
                pairs.append((itemID, skill))
                coveredSkills.insert(skill)
            }
        }

        let candidates: [WarmupCandidate] = pairs.map { pair in
            let kind = WarmupPromptKind.forSkill(pair.skill)
            let mastery = tracker.level(for: pair.skill)
            let stats = statsByItem[pair.itemID]
            let daysSinceSeen = stats?.lastSeenDay.map { Double(max(0, currentDay - $0)) } ?? 1.0
            let attempts = stats?.attempts ?? 0
            let recentAccuracy = (stats?.recentResults.isEmpty == false) ? stats!.recentAccuracy : mastery
            let medianResponseMs = (stats?.responseTimesMs.isEmpty == false) ? stats!.medianResponseMs : 2_500.0
            let features = ReviewFeatures(
                mastery: mastery,
                daysSinceSeen: daysSinceSeen,
                attempts: attempts,
                recentAccuracy: recentAccuracy,
                medianResponseMs: medianResponseMs,
                kind: kind.rawValue
            )
            let predicted = model.recallProbability(features, userBias: userBias)
            return WarmupCandidate(
                itemID: pair.itemID,
                skill: pair.skill,
                kind: kind,
                predictedRecall: predicted,
                mastery: mastery
            )
        }

        let sweetSpot = candidates
            .filter { (0.5...0.85).contains($0.predictedRecall) }
            .sorted { lhs, rhs in
                if lhs.predictedRecall != rhs.predictedRecall { return lhs.predictedRecall < rhs.predictedRecall }
                if lhs.mastery != rhs.mastery { return lhs.mastery < rhs.mastery }
                if lhs.itemID != rhs.itemID { return lhs.itemID < rhs.itemID }
                return lhs.skill < rhs.skill
            }

        let fallback = candidates
            .filter { !(0.5...0.85).contains($0.predictedRecall) }
            .sorted { lhs, rhs in
                if lhs.mastery != rhs.mastery { return lhs.mastery < rhs.mastery }
                if lhs.predictedRecall != rhs.predictedRecall { return lhs.predictedRecall < rhs.predictedRecall }
                if lhs.itemID != rhs.itemID { return lhs.itemID < rhs.itemID }
                return lhs.skill < rhs.skill
            }

        return sweetSpot + fallback
    }

    static let starterFallbackItemIDs: Set<String> = [
        "open-strings-01",
        "q-string-names",
        "th-strings",
        "fret-1234",
    ]

    static func rankedCandidatesWithStarterFallback(
        completedIDs: Set<String>,
        tracker: SkillTracker,
        statsByItem: [String: WarmupItemStats],
        userBias: Double,
        currentDay: Int,
        curriculum: Curriculum,
        model: ReviewModel = .bundled()
    ) -> [WarmupCandidate] {
        let primary = rankedCandidates(
            completedIDs: completedIDs,
            tracker: tracker,
            statsByItem: statsByItem,
            userBias: userBias,
            currentDay: currentDay,
            curriculum: curriculum,
            model: model
        )
        if !primary.isEmpty {
            return primary
        }
        let resolvedSeed = Set(starterFallbackItemIDs.filter { curriculum.item($0) != nil })
        let fallbackIDs = resolvedSeed.isEmpty ? Set(curriculum.lessons.prefix(2).map(\.id)) : resolvedSeed
        return rankedCandidates(
            completedIDs: fallbackIDs,
            tracker: tracker,
            statsByItem: statsByItem,
            userBias: userBias,
            currentDay: currentDay,
            curriculum: curriculum,
            model: model
        )
    }

    static func nextPrompt(
        candidates: [WarmupCandidate],
        curriculum: Curriculum,
        avoidingItemSkill: (String, String)?,
        avoidingPromptKey: String?,
        rng: inout some RandomNumberGenerator
    ) -> WarmupPrompt? {
        guard !candidates.isEmpty else { return nil }
        let ordered: [WarmupCandidate]
        if let avoidingItemSkill, candidates.count > 1 {
            let others = candidates.filter { !($0.itemID == avoidingItemSkill.0 && $0.skill == avoidingItemSkill.1) }
            ordered = others + candidates.filter { $0.itemID == avoidingItemSkill.0 && $0.skill == avoidingItemSkill.1 }
        } else {
            ordered = candidates
        }

        var fallbackPrompt: WarmupPrompt?
        for candidate in ordered {
            for _ in 0..<8 {
                let prompt = makePrompt(from: candidate, curriculum: curriculum, avoidingPromptKey: avoidingPromptKey, rng: &rng)
                if fallbackPrompt == nil { fallbackPrompt = prompt }
                if prompt.promptKey != avoidingPromptKey {
                    return prompt
                }
            }
        }
        return fallbackPrompt
    }

    static func makePrompt(
        from candidate: WarmupCandidate,
        curriculum: Curriculum,
        avoidingPromptKey: String?,
        rng: inout some RandomNumberGenerator
    ) -> WarmupPrompt {
        let promptID = "\(candidate.itemID)-\(candidate.skill)-\(UInt64.random(in: 1...UInt64.max, using: &rng))"
        switch candidate.kind {
        case .tabToFret:
            return makeTabToFretPrompt(id: promptID, candidate: candidate, curriculum: curriculum, avoidingPromptKey: avoidingPromptKey, rng: &rng)
        case .noteName:
            return makeNoteNamePrompt(id: promptID, candidate: candidate, curriculum: curriculum, avoidingPromptKey: avoidingPromptKey, rng: &rng)
        case .chordName:
            return makeChordNamePrompt(id: promptID, candidate: candidate, curriculum: curriculum, avoidingPromptKey: avoidingPromptKey, rng: &rng)
        case .strumPattern:
            return makeStrumPatternPrompt(id: promptID, candidate: candidate, curriculum: curriculum, avoidingPromptKey: avoidingPromptKey, rng: &rng)
        }
    }

    // MARK: - Private Builders

    private static func skillsForItem(_ id: String, curriculum: Curriculum) -> [String] {
        guard let item = curriculum.item(id) else { return [] }
        switch item {
        case .lesson(let lesson):
            if let skills = lesson.skills, !skills.isEmpty {
                return skills
            }
            switch lesson.track {
            case .basics: return ["openStrings"]
            case .fingers: return ["fretNotes"]
            case .chords: return ["openChords"]
            case .fingerstyle: return ["fingerpicking"]
            }
        case .drill(let drill):
            return [drill.skill]
        case .theory(let card):
            return [skill(forTheoryID: card.id)]
        }
    }

    private static func fallbackItemID(forSkill skill: String, curriculum: Curriculum) -> String {
        if let drill = curriculum.drills.first(where: { $0.skill == skill }) {
            return drill.id
        }
        if let lesson = curriculum.lessons.first(where: { $0.skills?.contains(skill) == true }) {
            return lesson.id
        }
        return "skill-\(skill)"
    }

    private static func makeTabToFretPrompt(
        id: String,
        candidate: WarmupCandidate,
        curriculum: Curriculum,
        avoidingPromptKey: String?,
        rng: inout some RandomNumberGenerator
    ) -> WarmupPrompt {
        var positions: [FretPosition] = []
        if let lesson = curriculum.lesson(candidate.itemID) {
            let singleNotes = lesson.events.filter { $0.notes.count == 1 }.flatMap(\.notes)
            let sourceNotes = singleNotes.isEmpty ? lesson.events.flatMap(\.notes) : singleNotes
            positions = Array(Set(sourceNotes.map { FretPosition(string: $0.string, fret: $0.fret) }))
        } else if let drill = curriculum.drill(candidate.itemID) {
            let strings = drill.params.strings?.isEmpty == false ? drill.params.strings! : [1, 2, 3, 4, 5, 6]
            let maxFret = candidate.skill == "openStrings" ? 0 : (drill.params.maxFret ?? 4)
            for s in strings {
                for f in 0...max(0, maxFret) {
                    positions.append(FretPosition(string: s, fret: f))
                }
            }
        }

        if positions.count < 2 {
            let fretRange = candidate.skill == "openStrings" ? 0...0 : 0...4
            for s in 1...6 {
                for f in fretRange {
                    positions.append(FretPosition(string: s, fret: f))
                }
            }
        }

        let unique = Array(Set(positions)).sorted {
            if $0.string != $1.string { return $0.string < $1.string }
            return $0.fret < $1.fret
        }
        let filtered = unique.filter { "tab:\($0.string):\($0.fret)" != avoidingPromptKey }
        let chosen = (filtered.isEmpty ? unique : filtered).randomElement(using: &rng) ?? FretPosition(string: 1, fret: 0)
        let maxFret = max(4, min(12, chosen.fret))
        let key = "tab:\(chosen.string):\(chosen.fret)"
        return WarmupPrompt(
            id: id,
            promptKey: key,
            itemID: candidate.itemID,
            skill: candidate.skill,
            kind: .tabToFret,
            content: .tabToFret(string: chosen.string, fret: chosen.fret, maxFret: maxFret),
            options: [],
            answerIndex: nil,
            answerPosition: chosen,
            predictedRecall: candidate.predictedRecall,
            hint: "Dây \(chosen.string), phím \(chosen.fret)"
        )
    }

    private struct NoteSample: Hashable {
        let string: Int
        let fret: Int
        let midi: Int
    }

    private static func makeNoteNamePrompt(
        id: String,
        candidate: WarmupCandidate,
        curriculum: Curriculum,
        avoidingPromptKey: String?,
        rng: inout some RandomNumberGenerator
    ) -> WarmupPrompt {

        var samples: [NoteSample] = []
        let tuning = curriculum.lesson(candidate.itemID)?.tuningMidiByStringFromSixToOne ?? Tuning.standard.pitches
        if let lesson = curriculum.lesson(candidate.itemID) {
            let singleNotes = lesson.events.filter { $0.notes.count == 1 }.flatMap(\.notes)
            let sourceNotes = singleNotes.isEmpty ? lesson.events.flatMap(\.notes) : singleNotes
            samples = sourceNotes.map { NoteSample(string: $0.string, fret: $0.fret, midi: $0.midi(in: tuning)) }
        } else if let drill = curriculum.drill(candidate.itemID) {
            let low = drill.params.minMidi ?? 52
            let high = drill.params.maxMidi ?? 65
            let naturalOnly = drill.params.naturalOnly ?? true
            for midi in low...high {
                if !naturalOnly || !Pitch.letter(midi).contains("♯") {
                    let pos = FretMapper.firstPosition(midi: midi, tuning: tuning) ?? (1, 0)
                    samples.append(NoteSample(string: pos.string, fret: pos.fret, midi: midi))
                }
            }
        }

        if Set(samples.map { Pitch.letter($0.midi) }).count < 2 {
            for midi in 52...65 where !Pitch.letter(midi).contains("♯") {
                let pos = FretMapper.firstPosition(midi: midi, tuning: tuning) ?? (1, 0)
                samples.append(NoteSample(string: pos.string, fret: pos.fret, midi: midi))
            }
        }

        let unique = Array(Set(samples)).sorted { $0.midi < $1.midi }
        let useStaff = candidate.skill == "sheetReading" || (Bool.random(using: &rng) && candidate.skill != "melody")
        let filtered = unique.filter { sample in
            let prefix = useStaff ? "staff" : "noteTab"
            return "\(prefix):\(sample.midi):\(Pitch.letter(sample.midi))" != avoidingPromptKey
        }
        let chosen = (filtered.isEmpty ? unique : filtered).randomElement(using: &rng) ?? NoteSample(string: 1, fret: 0, midi: 64)
        let letter = Pitch.letter(chosen.midi)
        let pool = letter.contains("♯") ? Pitch.names : naturalLetters
        let (options, idx) = fourOptions(answer: letter, pool: pool, rng: &rng)
        let content: WarmupPromptContent = useStaff
            ? .noteNameStaff(writtenMidi: chosen.midi + 12, noteLetter: letter)
            : .noteNameTab(string: chosen.string, fret: chosen.fret, noteLetter: letter)
        let key = "\(useStaff ? "staff" : "noteTab"):\(chosen.midi):\(letter)"
        return WarmupPrompt(
            id: id,
            promptKey: key,
            itemID: candidate.itemID,
            skill: candidate.skill,
            kind: .noteName,
            content: content,
            options: options,
            answerIndex: idx,
            answerPosition: nil,
            predictedRecall: candidate.predictedRecall,
            hint: "Nốt \(letter)"
        )
    }

    private static func makeChordNamePrompt(
        id: String,
        candidate: WarmupCandidate,
        curriculum: Curriculum,
        avoidingPromptKey: String?,
        rng: inout some RandomNumberGenerator
    ) -> WarmupPrompt {
        let allChords = curriculum.chords
        var targetNames: [String] = []
        if let lesson = curriculum.lesson(candidate.itemID) {
            targetNames = Array(Set(lesson.events.compactMap(\.chord)))
        } else if let drill = curriculum.drill(candidate.itemID), let names = drill.params.chords {
            targetNames = names
        } else if candidate.skill == "barreChords" {
            targetNames = allChords.filter { $0.barre != nil || $0.name == "F" }.map(\.name)
        }

        var targetPool = allChords.filter { targetNames.contains($0.name) }
        if targetPool.count < 2 {
            targetPool = allChords
        }
        let filtered = targetPool.filter { "chord:\($0.name)" != avoidingPromptKey }
        let chosen = (filtered.isEmpty ? targetPool : filtered).randomElement(using: &rng) ?? allChords[0]

        let distractorPool = targetPool.count >= 4 ? targetPool.map(\.name) : allChords.map(\.name)
        let (options, idx) = fourOptions(answer: chosen.name, pool: distractorPool, rng: &rng)
        return WarmupPrompt(
            id: id,
            promptKey: "chord:\(chosen.name)",
            itemID: candidate.itemID,
            skill: candidate.skill,
            kind: .chordName,
            content: .chordName(chosen),
            options: options,
            answerIndex: idx,
            answerPosition: nil,
            predictedRecall: candidate.predictedRecall,
            hint: "Hợp âm \(chosen.name)"
        )
    }

    private static func makeStrumPatternPrompt(
        id: String,
        candidate: WarmupCandidate,
        curriculum: Curriculum,
        avoidingPromptKey: String?,
        rng: inout some RandomNumberGenerator
    ) -> WarmupPrompt {
        var lessonEntry: StrumBankEntry?
        var playableLessonID: String?
        if let lesson = curriculum.lesson(candidate.itemID) {
            let bar1Strokes = lesson.events
                .filter { lesson.ticks(in: 0).contains($0.startTick) }
                .compactMap(\.stroke)
            if !bar1Strokes.isEmpty {
                let rhythm = bar1Strokes.count >= 6
                    ? ["quarter", "eighthPair", "eighthPair", "eighthPair"]
                    : Array(repeating: "quarter", count: max(1, min(4, bar1Strokes.count)))
                lessonEntry = StrumBankEntry(strokes: bar1Strokes, rhythm: rhythm)
                playableLessonID = lesson.id
            }
        }

        var candidates = strumBank
        if let lessonEntry, !candidates.contains(where: { $0.strokes == lessonEntry.strokes }) {
            candidates.insert(lessonEntry, at: 0)
        }

        let preferred: StrumBankEntry
        if let lessonEntry,
           "strum:\(lessonEntry.strokes.joined(separator: "-"))" != avoidingPromptKey,
           Int.random(in: 0..<2, using: &rng) == 0 {
            preferred = lessonEntry
        } else {
            let filtered = candidates.filter { "strum:\($0.strokes.joined(separator: "-"))" != avoidingPromptKey }
            preferred = (filtered.isEmpty ? candidates : filtered).randomElement(using: &rng) ?? strumBank[0]
        }

        let answer = arrowString(for: preferred.strokes)
        let pool = candidates.map { arrowString(for: $0.strokes) }
        let (options, idx) = fourOptions(answer: answer, pool: pool, rng: &rng)

        let audioID: String?
        if let playableLessonID, let lessonEntry, lessonEntry.strokes == preferred.strokes {
            audioID = playableLessonID
        } else {
            audioID = curriculum.lessons.first { lesson in
                let strokes = lesson.events.filter { lesson.ticks(in: 0).contains($0.startTick) }.compactMap(\.stroke)
                return strokes == preferred.strokes
            }?.id
        }

        return WarmupPrompt(
            id: id,
            promptKey: "strum:\(preferred.strokes.joined(separator: "-"))",
            itemID: candidate.itemID,
            skill: candidate.skill,
            kind: .strumPattern,
            content: .strumPattern(strokes: preferred.strokes, rhythmValues: preferred.rhythm, lessonID: audioID),
            options: options,
            answerIndex: idx,
            answerPosition: nil,
            predictedRecall: candidate.predictedRecall,
            hint: answer
        )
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

    // MARK: - Daily Smart Review Deck & AI Weak-Spot Radar

    struct DailyReviewOverview: Equatable {
        let dueCount: Int
        let dueTitles: [String]
        let newSpotlightTitle: String?
        let weakestSkillLabel: String?
    }

    struct WeakSpotItem: Equatable, Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let accuracyPercent: Int
        let itemID: String?
        let skill: String
    }

    private static let vietnameseSkillLabels: [String: String] = [
        "openStrings": "6 Dây buông",
        "fretNotes": "Nốt trên cần đàn",
        "tabReading": "Đọc Tab",
        "sheetReading": "Đọc khuông nhạc",
        "openChords": "Hợp âm mở",
        "chordChanges": "Chuyển hợp âm",
        "barreChords": "Hợp âm chặn",
        "strumming": "Nhịp & Điệu quạt",
        "rhythm": "Trường độ nhịp",
        "fingerpicking": "Rải dây Fingerstyle",
        "melody": "Giai điệu bài hát",
    ]

    static func skillLabel(for skill: String) -> String {
        vietnameseSkillLabels[skill] ?? skill
    }

    static func dailyReviewOverview(
        curriculum: Curriculum,
        completed: Set<String>,
        itemStats: [String: WarmupItemStats],
        skillMastery: [String: Double],
        today: Int
    ) -> DailyReviewOverview {
        var scoredDue: [(id: String, title: String, urgency: Double)] = []
        let poolIDs = Set(completed).union(itemStats.keys)

        for id in poolIDs {
            guard let item = curriculum.item(id) else { continue }
            let stats = itemStats[id]
            let daysSince = Double(max(0, today - (stats?.lastSeenDay ?? (today - 2))))
            let acc = stats?.recentAccuracy ?? 0.65
            // Urgency combines spaced-repetition decay and error rate
            let urgency = (1.0 - acc) * 0.65 + min(1.0, daysSince / 5.0) * 0.35
            if daysSince >= 1 || acc < 0.85 {
                scoredDue.append((id, item.title, urgency))
            }
        }

        if scoredDue.isEmpty {
            let starterDefaults = ["chords-em-am", "strum-tet-festival", "song-beo-dat-may-troi", "open-strings-01"]
            for id in starterDefaults {
                if let item = curriculum.item(id) {
                    scoredDue.append((id, item.title, 0.5))
                }
            }
        }

        scoredDue.sort {
            if abs($0.urgency - $1.urgency) > 1e-6 { return $0.urgency > $1.urgency }
            return $0.id < $1.id
        }

        let topTitles = Array(scoredDue.prefix(3).map(\.title))
        let newSpotlight = curriculum.lessons.first(where: { !completed.contains($0.id) })?.title

        let weakestSkill = skillMastery
            .min { lhs, rhs in
                if abs(lhs.value - rhs.value) > 1e-6 { return lhs.value < rhs.value }
                return lhs.key < rhs.key
            }
            .map { skillLabel(for: $0.key) }

        return DailyReviewOverview(
            dueCount: max(1, scoredDue.count),
            dueTitles: topTitles,
            newSpotlightTitle: newSpotlight,
            weakestSkillLabel: weakestSkill
        )
    }

    static func weakSpots(
        curriculum: Curriculum,
        itemStats: [String: WarmupItemStats],
        skillMastery: [String: Double],
        limit: Int = 3
    ) -> [WeakSpotItem] {
        var spots: [(WeakSpotItem, Double)] = []

        for (id, stat) in itemStats where stat.attempts > 0 {
            guard let item = curriculum.item(id) else { continue }
            let acc = stat.recentAccuracy
            let medianSec = stat.medianResponseMs / 1000.0
            let score = (1.0 - acc) + min(0.45, max(0, (medianSec - 1.8) * 0.18))
            guard acc < 0.88 || medianSec > 2.2 else { continue }
            let pct = Int((acc * 100).rounded())
            let skill = resolvedSkill(for: item)
            let sub = String(format: "Chính xác %d%% · Phản xạ %.1fs", pct, medianSec)
            spots.append((
                WeakSpotItem(
                    id: "item-\(id)",
                    title: item.title,
                    subtitle: sub,
                    accuracyPercent: pct,
                    itemID: id,
                    skill: skill
                ),
                score
            ))
        }

        if spots.count < limit {
            let sortedSkills = skillMastery.sorted {
                if abs($0.value - $1.value) > 1e-6 { return $0.value < $1.value }
                return $0.key < $1.key
            }
            for (skill, mastery) in sortedSkills where spots.count < limit * 2 {
                if spots.contains(where: { $0.0.skill == skill }) { continue }
                let pct = Int((max(0.15, min(0.95, mastery)) * 100).rounded())
                let label = skillLabel(for: skill)
                let fallbackLesson = curriculum.lessons.first { ($0.skills ?? []).contains(skill) }
                spots.append((
                    WeakSpotItem(
                        id: "skill-\(skill)",
                        title: label,
                        subtitle: "Độ thuần thục \(pct)% · Nên ôn thêm hôm nay",
                        accuracyPercent: pct,
                        itemID: fallbackLesson?.id,
                        skill: skill
                    ),
                    1.0 - mastery
                ))
            }
        }

        if spots.isEmpty {
            let defaults: [(String, String, String)] = [
                ("chords-anchor-c-am-dm-g7", "chordChanges", "Giữ ngón trụ C ↔ Am để đổi nhanh gấp đôi"),
                ("strum-tet-festival", "strumming", "Luyện nhịp quạt Hội Xuân đều cổ tay"),
                ("song-beo-dat-may-troi", "fingerpicking", "Rải ngũ cung Dân ca Việt Nam mềm mại"),
            ]
            for (lid, sk, hint) in defaults {
                if let item = curriculum.item(lid) {
                    spots.append((
                        WeakSpotItem(
                            id: "seed-\(lid)",
                            title: item.title,
                            subtitle: hint,
                            accuracyPercent: 65,
                            itemID: lid,
                            skill: sk
                        ),
                        0.5
                    ))
                }
            }
        }

        return spots
            .sorted {
                if abs($0.1 - $1.1) > 1e-6 { return $0.1 > $1.1 }
                return $0.0.id < $1.0.id
            }
            .prefix(max(1, limit))
            .map(\.0)
    }

    private static func resolvedSkill(for item: CurriculumItem) -> String {
        switch item {
        case .lesson(let l): return l.skills?.first ?? "melody"
        case .drill(let d): return d.skill
        case .theory(let t): return theorySkillMap[t.id] ?? "openStrings"
        }
    }
}
