import Foundation

struct ProgramPlan: Codable, Equatable {
    struct Checkin: Codable, Equatable {
        let dayIndex: Int
        let level: Int
        let accuracy: Double
    }

    struct Session: Equatable {
        let newItems: [String]
        let reviewItem: String?
        let remedialItem: String?

        var items: [String] {
            var result: [String] = []
            if let remedialItem { result.append(remedialItem) }
            result.append(contentsOf: newItems)
            if let reviewItem { result.append(reviewItem) }
            return result
        }
    }

    var length: Int
    var level: Int
    var weekdays: Set<Int>
    var minutes: Int
    var reminderMinutes: Int?
    let startDay: DateComponents
    var startStage: Int
    var pointer: Int
    var completedDays: Set<Int>
    var checkins: [Checkin]
    var history: [String: Double]

    static func startStage(for level: Int) -> Int {
        [1, 4, 7, 9][min(max(0, level), 3)]
    }

    init(
        length: Int = 90,
        level: Int = 0,
        weekdays: Set<Int> = [2, 4, 6],
        minutes: Int = 20,
        reminderMinutes: Int? = nil,
        now: Date = .now,
        calendar: Calendar = .current
    ) {
        self.length = length == 60 ? 60 : 90
        self.level = min(max(0, level), 3)
        self.weekdays = weekdays
        self.minutes = [10, 20, 30].contains(minutes) ? minutes : 20
        self.reminderMinutes = reminderMinutes
        self.startDay = calendar.dateComponents([.year, .month, .day], from: now)
        self.startStage = Self.startStage(for: self.level)
        self.pointer = 0
        self.completedDays = []
        self.checkins = []
        self.history = [:]
    }

    var newPerSession: Int {
        let base = switch minutes {
        case 10: 1
        case 30: 3
        default: 2
        }
        return base + (length == 60 ? 1 : 0)
    }

    func sequence(curriculum: Curriculum) -> [String] {
        curriculum.stages
            .filter { $0.index >= startStage }
            .sorted { $0.index < $1.index }
            .flatMap(\.items)
    }

    func dayIndex(on date: Date, calendar: Calendar = .current) -> Int? {
        guard let start = calendar.date(from: startDay),
              let day = calendar.dateComponents(
                  [.day],
                  from: calendar.startOfDay(for: start),
                  to: calendar.startOfDay(for: date)
              ).day,
              (0..<length).contains(day) else { return nil }
        return day
    }

    func endDate(calendar: Calendar = .current) -> Date? {
        guard let start = calendar.date(from: startDay) else { return nil }
        return calendar.date(byAdding: .day, value: length - 1, to: start)
    }

    func scheduledDays(calendar: Calendar = .current) -> [Int] {
        guard let start = calendar.date(from: startDay) else { return [] }
        let startOfFirst = calendar.startOfDay(for: start)
        return (0..<length).filter { offset in
            guard let dayDate = calendar.date(byAdding: .day, value: offset, to: startOfFirst) else { return false }
            let weekday = calendar.component(.weekday, from: dayDate)
            return weekdays.contains(weekday)
        }
    }

    func currentStageIndex(curriculum: Curriculum) -> Int {
        let seq = sequence(curriculum: curriculum)
        guard !seq.isEmpty else { return startStage }
        let targetID = pointer < seq.count ? seq[pointer] : seq[seq.count - 1]
        return curriculum.stages.first { $0.items.contains(targetID) }?.index ?? startStage
    }

    func todaySession(
        on date: Date = .now,
        tracker: SkillTracker,
        curriculum: Curriculum,
        makeUp: Bool = false,
        calendar: Calendar = .current
    ) -> Session? {
        guard dayIndex(on: date, calendar: calendar) != nil else { return nil }
        if !makeUp {
            let weekday = calendar.component(.weekday, from: date)
            guard weekdays.contains(weekday) else { return nil }
        }

        let seq = sequence(curriculum: curriculum)
        let newItems: [String]
        if pointer < seq.count {
            let end = min(seq.count, pointer + newPerSession)
            newItems = Array(seq[pointer..<end])
        } else {
            newItems = []
        }

        var remedialItem: String?
        if pointer > 0 && pointer <= seq.count {
            let lastFinishedID = seq[pointer - 1]
            if let stage = curriculum.stages.first(where: { $0.items.contains(lastFinishedID) }),
               !stage.skills.isEmpty {
                let meanMastery = stage.skills.map { tracker.level(for: $0) }.reduce(0, +) / Double(stage.skills.count)
                if meanMastery < 0.5 {
                    let candidates = stage.items.filter { !newItems.contains($0) }
                    let recorded = candidates.filter { history[$0] != nil }
                    if let lowest = recorded.min(by: { (history[$0] ?? 1) < (history[$1] ?? 1) }) {
                        remedialItem = lowest
                    } else {
                        remedialItem = candidates.first
                    }
                }
            }
        }

        let stageIdx = currentStageIndex(curriculum: curriculum)
        let reachedSkills = curriculum.stages
            .filter { $0.index <= stageIdx }
            .flatMap(\.skills)
        let weakest = tracker.weakest(from: reachedSkills, limit: 2)
        var reviewItem: String?
        if !weakest.isEmpty {
            let weakSet = Set(weakest)
            let excluded = Set(newItems + (remedialItem.map { [$0] } ?? []))
            if let drill = curriculum.drills.first(where: { weakSet.contains($0.skill) && !excluded.contains($0.id) }) {
                reviewItem = drill.id
            } else if let lesson = curriculum.lessons.first(where: {
                !Set($0.skills ?? []).isDisjoint(with: weakSet) && !excluded.contains($0.id)
            }) {
                reviewItem = lesson.id
            }
        }

        let session = Session(newItems: newItems, reviewItem: reviewItem, remedialItem: remedialItem)
        return session.items.isEmpty ? nil : session
    }

    mutating func complete(
        session: Session,
        results: [String: Double],
        curriculum: Curriculum,
        on date: Date = .now,
        calendar: Calendar = .current
    ) {
        for (id, score) in results {
            history[id] = max(history[id] ?? 0, score)
        }
        let seqCount = sequence(curriculum: curriculum).count
        pointer = min(seqCount, pointer + session.newItems.count)
        if let dayIdx = dayIndex(on: date, calendar: calendar) {
            completedDays.insert(dayIdx)
        }
    }

    func behindCount(on date: Date = .now, calendar: Calendar = .current) -> Int {
        guard let dayIdx = dayIndex(on: date, calendar: calendar) else { return 0 }
        let scheduledSoFar = scheduledDays(calendar: calendar).filter { $0 < dayIdx }.count
        let expectedPointer = scheduledSoFar * newPerSession
        let gap = expectedPointer - pointer
        guard gap > newPerSession else { return 0 }
        return max(1, gap / max(1, newPerSession))
    }

    func isBehind(on date: Date = .now, calendar: Calendar = .current) -> Bool {
        behindCount(on: date, calendar: calendar) > 0
    }

    func checkinDue(on date: Date = .now, calendar: Calendar = .current) -> Bool {
        guard let dayIdx = dayIndex(on: date, calendar: calendar) else { return false }
        let week = dayIdx / 7
        guard week >= 1 else { return false }
        guard !checkins.contains(where: { $0.dayIndex / 7 == week }) else { return false }
        let weekRange = ((week - 1) * 7)..<(week * 7)
        return completedDays.contains { weekRange.contains($0) }
    }

    func shortfall(curriculum: Curriculum, calendar: Calendar = .current) -> Int {
        let capacity = scheduledDays(calendar: calendar).count * newPerSession
        let needed = sequence(curriculum: curriculum).count
        return max(0, needed - capacity)
    }
}
