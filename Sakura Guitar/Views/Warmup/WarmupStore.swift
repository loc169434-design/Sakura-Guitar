import Foundation

struct WarmupSummary: Equatable {
    var points: Int
    var streakDays: Int
    var passedToday: Bool
    var requiredToday: Int
}

struct WarmupDailyResult: Codable, Equatable {
    let day: Int
    var passed: Bool
    var skipped: Bool
    var pointsEarned: Int
    var correct: Int
    var total: Int
    var required: Int
}

struct WarmupStoreData: Codable, Equatable {
    var points: Int = 0
    var streakDays: Int = 0
    var lastPassedDay: Int?
    var userBias: Double = 0
    var dailyResults: [String: WarmupDailyResult] = [:]
    var itemStats: [String: WarmupItemStats] = [:]
}

private struct ReviewEventRecord: Codable {
    let v: Int
    let ts: String
    let day: Int
    let item: String
    let skill: String
    let kind: String
    let correct: Bool
    let responseMs: Int
    let attemptIndex: Int
    let skipped: Bool
}

enum WarmupStore {
    static let defaultsKey = "warmup.v1"
    static let completedDefaultsKey = "guitar.completed.v1"
    static let skillsDefaultsKey = "guitar.skills.v1"
    static let allowSkipKey = "warmup.allowSkip"

    #if DEBUG
    private static var didApplyDemo = false
    private static var didApplyReset = false
    #endif

    static var allowSkip: Bool {
        UserDefaults.standard.object(forKey: allowSkipKey) as? Bool ?? true
    }

    static var reviewEventsURL: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("SakuraGuitar", isDirectory: true)
            .appendingPathComponent("review-events.jsonl")
    }

    static func applyDebugFlagsIfNeeded(now: Date = .now) {
        #if DEBUG
        let defaults = UserDefaults.standard
        let today = WarmupEngine.dayNumber(for: now)

        if defaults.bool(forKey: "warmupDemo"), !didApplyDemo {
            didApplyDemo = true
            let existingCompleted = defaults.string(forKey: completedDefaultsKey) ?? ""
            if existingCompleted.isEmpty {
                let seedIDs = [
                    "chords-em-am",
                    "strum-g-d-em-c",
                    "song-ode-to-joy",
                    "song-happy-birthday",
                    "q-chords-1",
                    "q-staff-1",
                    "q-tab-1",
                ]
                defaults.set(seedIDs.sorted().joined(separator: "|"), forKey: completedDefaultsKey)
            }

            let existingSkillsData = defaults.data(forKey: skillsDefaultsKey) ?? Data()
            let existingTracker = SkillStore.load(from: existingSkillsData)
            if existingTracker.mastery.isEmpty {
                let seededTracker = SkillTracker(mastery: [
                    "openStrings": 0.55,
                    "fretNotes": 0.58,
                    "tabReading": 0.62,
                    "sheetReading": 0.52,
                    "openChords": 0.66,
                    "chordChanges": 0.54,
                    "strumming": 0.60,
                    "melody": 0.56,
                ])
                defaults.set(SkillStore.save(seededTracker), forKey: skillsDefaultsKey)
            }

            var data = loadRawData()
            if data.itemStats.isEmpty && data.lastPassedDay == nil {
                data.points = 120
                data.streakDays = 2
                data.lastPassedDay = today - 1
                data.itemStats = [
                    "chords-em-am": WarmupItemStats(
                        lastSeenDay: today - 2,
                        attempts: 4,
                        correct: 3,
                        recentResults: [true, false, true, true],
                        responseTimesMs: [1_900, 2_200, 1_750, 1_650]
                    ),
                    "strum-g-d-em-c": WarmupItemStats(
                        lastSeenDay: today - 2,
                        attempts: 3,
                        correct: 2,
                        recentResults: [true, false, true],
                        responseTimesMs: [2_300, 2_700, 2_100]
                    ),
                    "song-ode-to-joy": WarmupItemStats(
                        lastSeenDay: today - 1,
                        attempts: 4,
                        correct: 3,
                        recentResults: [false, true, true, true],
                        responseTimesMs: [2_100, 1_800, 1_600, 1_550]
                    ),
                    "song-happy-birthday": WarmupItemStats(
                        lastSeenDay: today - 3,
                        attempts: 2,
                        correct: 1,
                        recentResults: [false, true],
                        responseTimesMs: [3_100, 2_600]
                    ),
                ]
                saveData(data)
            }
        }

        if defaults.bool(forKey: "warmupReset"), !didApplyReset {
            didApplyReset = true
            var data = loadRawData()
            data.dailyResults.removeValue(forKey: String(today))
            if data.lastPassedDay == today {
                data.streakDays = max(0, data.streakDays - 1)
                data.lastPassedDay = data.streakDays > 0 ? (today - 1) : nil
            }
            saveData(data)
        }
        #endif
    }

    static func loadData(now: Date = .now) -> WarmupStoreData {
        applyDebugFlagsIfNeeded(now: now)
        return loadRawData()
    }

    static func saveData(_ data: WarmupStoreData) {
        if let encoded = try? JSONEncoder().encode(data) {
            UserDefaults.standard.set(encoded, forKey: defaultsKey)
        }
    }

    static func loadSummary(now: Date = .now) -> WarmupSummary {
        let data = loadData(now: now)
        let today = WarmupEngine.dayNumber(for: now)
        let todayResult = data.dailyResults[String(today)]
        let passedToday = todayResult?.passed ?? (data.lastPassedDay == today)
        let effectiveStreak = WarmupEngine.effectiveStreak(
            storedStreak: data.streakDays,
            lastPassedDay: data.lastPassedDay,
            currentDay: today
        )
        let requiredToday: Int
        if let todayResult {
            requiredToday = todayResult.required
        } else {
            requiredToday = WarmupEngine.dailyTarget(streakDays: effectiveStreak)
        }
        return WarmupSummary(
            points: data.points,
            streakDays: effectiveStreak,
            passedToday: passedToday,
            requiredToday: requiredToday
        )
    }

    static func shouldShowWarmup(
        isNewItem: Bool,
        completedIDs: Set<String>? = nil,
        tracker: SkillTracker? = nil,
        now: Date = .now
    ) -> Bool {
        guard isNewItem else { return false }
        let data = loadData(now: now)
        let today = WarmupEngine.dayNumber(for: now)
        if let todayResult = data.dailyResults[String(today)], todayResult.passed || todayResult.skipped {
            return false
        }
        if data.lastPassedDay == today {
            return false
        }
        let resolvedCompleted = completedIDs ?? currentCompletedIDs()
        let resolvedTracker = tracker ?? currentSkillTracker()
        return WarmupEngine.hasReviewMaterial(completedIDs: resolvedCompleted, tracker: resolvedTracker)
    }

    static func currentCompletedIDs() -> Set<String> {
        let raw = UserDefaults.standard.string(forKey: completedDefaultsKey) ?? ""
        return Set(raw.split(separator: "|").map(String.init))
    }

    static func currentSkillTracker() -> SkillTracker {
        let raw = UserDefaults.standard.data(forKey: skillsDefaultsKey) ?? Data()
        return SkillStore.load(from: raw)
    }

    static func recordAnswer(
        itemID: String,
        skill: String,
        kind: WarmupPromptKind,
        correct: Bool,
        responseMs: Int,
        predictedRecall: Double,
        skipped: Bool = false,
        now: Date = .now
    ) {
        var data = loadData(now: now)
        let today = WarmupEngine.dayNumber(for: now)
        var stats = data.itemStats[itemID] ?? WarmupItemStats()
        stats.lastSeenDay = today
        stats.attempts += 1
        if correct {
            stats.correct += 1
        }
        stats.recentResults.append(correct)
        if stats.recentResults.count > 10 {
            stats.recentResults.removeFirst(stats.recentResults.count - 10)
        }
        let clampedMs = max(0, responseMs)
        stats.responseTimesMs.append(clampedMs)
        if stats.responseTimesMs.count > 10 {
            stats.responseTimesMs.removeFirst(stats.responseTimesMs.count - 10)
        }
        data.itemStats[itemID] = stats

        data.userBias = ReviewModel.bundled().updatedBias(data.userBias, predicted: predictedRecall, correct: correct)
        saveData(data)

        // Update SkillStore mastery
        var tracker = currentSkillTracker()
        let guess = (kind == .tabToFret) ? 0.05 : 0.25
        tracker.observe(skill: skill, correct: correct ? 1 : 0, total: 1, guess: guess)
        UserDefaults.standard.set(SkillStore.save(tracker), forKey: skillsDefaultsKey)

        appendReviewEvent(
            item: itemID,
            skill: skill,
            kind: kind,
            correct: correct,
            responseMs: clampedMs,
            attemptIndex: stats.attempts,
            skipped: skipped,
            now: now
        )
    }

    @discardableResult
    static func recordSessionFinish(
        correct: Int,
        total: Int,
        pointsEarned: Int,
        required: Int,
        passed: Bool,
        now: Date = .now
    ) -> WarmupSummary {
        var data = loadData(now: now)
        let today = WarmupEngine.dayNumber(for: now)
        let alreadyPassed = (data.dailyResults[String(today)]?.passed == true) || (data.lastPassedDay == today)

        if passed {
            if !alreadyPassed {
                data.streakDays = WarmupEngine.nextStreakOnPass(
                    storedStreak: data.streakDays,
                    lastPassedDay: data.lastPassedDay,
                    currentDay: today
                )
                data.lastPassedDay = today
                data.points += max(0, pointsEarned)
            }
            data.dailyResults[String(today)] = WarmupDailyResult(
                day: today,
                passed: true,
                skipped: false,
                pointsEarned: pointsEarned,
                correct: correct,
                total: total,
                required: required
            )
        } else if !alreadyPassed {
            data.dailyResults[String(today)] = WarmupDailyResult(
                day: today,
                passed: false,
                skipped: false,
                pointsEarned: 0,
                correct: correct,
                total: total,
                required: required
            )
        }

        saveData(data)
        return loadSummary(now: now)
    }

    static func recordSkip(now: Date = .now) {
        var data = loadData(now: now)
        let today = WarmupEngine.dayNumber(for: now)
        let effectiveStreak = WarmupEngine.effectiveStreak(
            storedStreak: data.streakDays,
            lastPassedDay: data.lastPassedDay,
            currentDay: today
        )
        let required = WarmupEngine.dailyTarget(streakDays: effectiveStreak)
        data.dailyResults[String(today)] = WarmupDailyResult(
            day: today,
            passed: false,
            skipped: true,
            pointsEarned: 0,
            correct: 0,
            total: 0,
            required: required
        )
        saveData(data)
    }

    // MARK: - Helpers

    private static func loadRawData() -> WarmupStoreData {
        guard let raw = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(WarmupStoreData.self, from: raw) else {
            return WarmupStoreData()
        }
        return decoded
    }

    private static func appendReviewEvent(
        item: String,
        skill: String,
        kind: WarmupPromptKind,
        correct: Bool,
        responseMs: Int,
        attemptIndex: Int,
        skipped: Bool,
        now: Date
    ) {
        guard let url = reviewEventsURL else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let record = ReviewEventRecord(
            v: 1,
            ts: iso.string(from: now),
            day: WarmupEngine.dayNumber(for: now),
            item: item,
            skill: skill,
            kind: kind.rawValue,
            correct: correct,
            responseMs: responseMs,
            attemptIndex: attemptIndex,
            skipped: skipped
        )

        guard let encoded = try? JSONEncoder().encode(record),
              var line = String(data: encoded, encoding: .utf8) else { return }
        line.append("\n")

        if fm.fileExists(atPath: url.path) {
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: Data(line.utf8))
            }
        } else {
            try? Data(line.utf8).write(to: url, options: .atomic)
        }
    }
}
