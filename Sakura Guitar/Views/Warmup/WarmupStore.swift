import Foundation

struct WarmupDay: Equatable {
    let date: Date
    let points: Int
    let correct: Int
    let attempts: Int
    let passed: Bool
    let active: Bool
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
    var streak: StreakState = StreakState()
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
    private static var didApplyStreakDemo = false
    private static var didApplyIgniteDemo = false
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
            if data.itemStats.isEmpty && data.lastPassedDay == nil && data.streak.lastActiveDay == nil {
                data.points = 238
                data.streakDays = 2
                data.lastPassedDay = today - 1
                data.streak = StreakState(
                    streakDays: 2,
                    longestStreak: 4,
                    lastActiveDay: today - 1,
                    activeDays: [today - 5, today - 4, today - 2, today - 1],
                    lastFlameShownDay: nil,
                    ignitePending: false
                )
                data.dailyResults = [
                    String(today - 5): WarmupDailyResult(day: today - 5, passed: true, skipped: false, pointsEarned: 48, correct: 4, total: 5, required: 4),
                    String(today - 4): WarmupDailyResult(day: today - 4, passed: true, skipped: false, pointsEarned: 62, correct: 5, total: 6, required: 4),
                    String(today - 2): WarmupDailyResult(day: today - 2, passed: true, skipped: false, pointsEarned: 56, correct: 4, total: 4, required: 4),
                    String(today - 1): WarmupDailyResult(day: today - 1, passed: true, skipped: false, pointsEarned: 72, correct: 5, total: 6, required: 5),
                ]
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

        if let demoStreakStr = defaults.string(forKey: "streakDemo"),
           let demoStreak = Int(demoStreakStr),
           demoStreak >= 0,
           !didApplyStreakDemo {
            didApplyStreakDemo = true
            var data = loadRawData()
            let streakCount = demoStreak
            let activeOffsets: [Int]
            if streakCount == 0 {
                activeOffsets = []
            } else {
                // Seed consecutive days ending today when milestone or igniteDemo, otherwise ending yesterday (or today if >= 3)
                let endAtToday = StreakState.milestones.contains(streakCount) || defaults.bool(forKey: "igniteDemo")
                let span = min(streakCount, 7)
                if endAtToday {
                    activeOffsets = (0..<span).map { today - (span - 1 - $0) }
                } else {
                    activeOffsets = (0..<span).map { (today - 1) - (span - 1 - $0) }
                }
            }
            let lastDay = activeOffsets.last
            data.streak = StreakState(
                streakDays: streakCount,
                longestStreak: max(data.streak.longestStreak, streakCount),
                lastActiveDay: lastDay,
                activeDays: activeOffsets,
                lastFlameShownDay: nil,
                ignitePending: defaults.bool(forKey: "igniteDemo")
            )
            data.streakDays = streakCount
            data.lastPassedDay = lastDay
            var totalSeededPoints = 0
            for (idx, activeDay) in activeOffsets.enumerated() {
                if data.dailyResults[String(activeDay)] == nil {
                    let correct = 4 + (idx % 3)
                    let attempts = correct + (idx % 2)
                    let pts = 48 + ((idx * 14) % 44)
                    data.dailyResults[String(activeDay)] = WarmupDailyResult(
                        day: activeDay,
                        passed: true,
                        skipped: false,
                        pointsEarned: pts,
                        correct: correct,
                        total: attempts,
                        required: WarmupEngine.dailyTarget(streakDays: idx)
                    )
                }
                totalSeededPoints += data.dailyResults[String(activeDay)]?.pointsEarned ?? 0
            }
            data.points = max(data.points, totalSeededPoints)
            saveData(data)
        }

        if defaults.bool(forKey: "igniteDemo"), !didApplyIgniteDemo {
            didApplyIgniteDemo = true
            var data = loadRawData()
            if !data.streak.isActive(on: today) {
                data.streak.recordActivity(on: today)
            } else {
                data.streak.ignitePending = true
            }
            data.streakDays = data.streak.streakDays
            data.lastPassedDay = data.streak.lastActiveDay
            saveData(data)
        }

        if defaults.bool(forKey: "warmupReset"), !didApplyReset {
            didApplyReset = true
            var data = loadRawData()
            data.dailyResults.removeValue(forKey: String(today))
            if data.lastPassedDay == today {
                data.streakDays = max(0, data.streakDays - 1)
                data.lastPassedDay = data.streakDays > 0 ? (today - 1) : nil
            }
            data.streak.activeDays.removeAll { $0 == today }
            if data.streak.lastActiveDay == today {
                data.streak.streakDays = max(0, data.streak.streakDays - 1)
                data.streak.lastActiveDay = data.streak.activeDays.last
            }
            data.streak.ignitePending = false
            saveData(data)
        }
        #endif
    }

    static func loadData(now: Date = .now) -> WarmupStoreData {
        applyDebugFlagsIfNeeded(now: now)
        return migrateLegacyStreakIfNeeded(loadRawData())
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
        let activeToday = data.streak.isActive(on: today) || passedToday
        let effectiveStreak = data.streak.effectiveStreak(on: today)
        let requiredToday = todayResult?.required ?? WarmupEngine.dailyTarget(streakDays: effectiveStreak)

        return WarmupSummary(
            points: data.points,
            streakDays: effectiveStreak,
            passedToday: passedToday,
            requiredToday: requiredToday,
            activeToday: activeToday,
            last7Days: data.streak.last7Days(on: today),
            longestStreak: max(data.streak.longestStreak, effectiveStreak),
            milestone: data.streak.milestone(on: today),
            ignitePending: data.streak.ignitePending
        )
    }

    static func dailyHistory(days: Int = 7, now: Date = .now) -> [WarmupDay] {
        guard days > 0 else { return [] }
        let data = loadData(now: now)
        let calendar = Calendar.current
        let todayStart = calendar.startOfDay(for: now)
        let todayNumber = WarmupEngine.dayNumber(for: now, calendar: calendar)
        let activeSet = Set(data.streak.activeDays)

        return (0..<days).map { index in
            let offset = (days - 1) - index
            let date = calendar.date(byAdding: .day, value: -offset, to: todayStart) ?? todayStart
            let dayNum = todayNumber - offset
            let result = data.dailyResults[String(dayNum)]
            let passed = result?.passed ?? false
            let active = activeSet.contains(dayNum) || passed
            return WarmupDay(
                date: date,
                points: result?.pointsEarned ?? 0,
                correct: result?.correct ?? 0,
                attempts: result?.total ?? 0,
                passed: passed,
                active: active
            )
        }
    }

    static func recordActivity(now: Date = .now) {
        var data = loadData(now: now)
        let today = WarmupEngine.dayNumber(for: now)
        if data.streak.recordActivity(on: today) {
            data.streakDays = data.streak.streakDays
            data.lastPassedDay = data.streak.lastActiveDay
            saveData(data)
        }
    }

    static func shouldShowDailyFlame(now: Date = .now) -> Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "forceDailyFlame") {
            _ = loadData(now: now)
            return true
        }
        #endif
        let data = loadData(now: now)
        let today = WarmupEngine.dayNumber(for: now)
        return data.streak.shouldShowDailyFlame(on: today)
    }

    static func markDailyFlameShown(now: Date = .now) {
        var data = loadData(now: now)
        let today = WarmupEngine.dayNumber(for: now)
        data.streak.markDailyFlameShown(on: today)
        saveData(data)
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
                data.points += max(0, pointsEarned)
            }
            data.lastPassedDay = today
            data.dailyResults[String(today)] = WarmupDailyResult(
                day: today,
                passed: true,
                skipped: false,
                pointsEarned: pointsEarned,
                correct: correct,
                total: total,
                required: required
            )
            saveData(data)
            recordActivity(now: now)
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
            saveData(data)
        }

        return loadSummary(now: now)
    }

    static func recordSkip(now: Date = .now) {
        var data = loadData(now: now)
        let today = WarmupEngine.dayNumber(for: now)
        let effectiveStreak = data.streak.effectiveStreak(on: today)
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

    private static func migrateLegacyStreakIfNeeded(_ input: WarmupStoreData) -> WarmupStoreData {
        var data = input
        if data.streak.lastActiveDay == nil, let legacyLast = data.lastPassedDay, data.streakDays > 0 {
            data.streak.streakDays = data.streakDays
            data.streak.longestStreak = max(data.streak.longestStreak, data.streakDays)
            data.streak.lastActiveDay = legacyLast
            data.streak.activeDays = [legacyLast]
        }
        return data
    }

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

    // MARK: - Daily Review Deck, Weak Spots & AI Training Data Bundle

    static func dailyOverview(curriculum: Curriculum?, completed: Set<String>, now: Date = .now) -> WarmupEngine.DailyReviewOverview? {
        guard let curriculum else { return nil }
        let data = loadData(now: now)
        let skillsRaw = UserDefaults.standard.data(forKey: skillsDefaultsKey) ?? Data()
        let tracker = SkillStore.load(from: skillsRaw)
        let today = WarmupEngine.dayNumber(for: now)
        return WarmupEngine.dailyReviewOverview(
            curriculum: curriculum,
            completed: completed,
            itemStats: data.itemStats,
            skillMastery: tracker.mastery,
            today: today
        )
    }

    static func weakSpots(curriculum: Curriculum?, limit: Int = 3, now: Date = .now) -> [WarmupEngine.WeakSpotItem] {
        guard let curriculum else { return [] }
        let data = loadData(now: now)
        let skillsRaw = UserDefaults.standard.data(forKey: skillsDefaultsKey) ?? Data()
        let tracker = SkillStore.load(from: skillsRaw)
        return WarmupEngine.weakSpots(
            curriculum: curriculum,
            itemStats: data.itemStats,
            skillMastery: tracker.mastery,
            limit: limit
        )
    }

    static func reviewEventsCount() -> Int {
        guard let url = reviewEventsURL,
              let content = try? String(contentsOf: url, encoding: .utf8) else {
            return 0
        }
        return content.split(whereSeparator: \.isNewline).count
    }

    static func exportTrainingBundleURL(now: Date = .now) -> URL? {
        let data = loadData(now: now)
        let skillsRaw = UserDefaults.standard.data(forKey: skillsDefaultsKey) ?? Data()
        let tracker = SkillStore.load(from: skillsRaw)
        let starsRaw = UserDefaults.standard.string(forKey: StarProgressStore.storageKey) ?? ""
        let starStore = StarProgressStore.load(from: starsRaw)
        let chordRecordsData = UserDefaults.standard.data(forKey: "studio.chordRecords.v1")
        let chordRecords = chordRecordsData.flatMap { try? JSONDecoder().decode([String: Int].self, from: $0) } ?? [:]

        var reviewLines: [String] = []
        if let url = reviewEventsURL,
           let content = try? String(contentsOf: url, encoding: .utf8) {
            reviewLines = content.split(whereSeparator: \.isNewline).map(String.init)
        }

        var placementLines: [String] = []
        if let pUrl = PlacementHistoryStore.fileURL,
           let content = try? String(contentsOf: pUrl, encoding: .utf8) {
            placementLines = content.split(whereSeparator: \.isNewline).map(String.init)
        }

        struct TrainingBundlePayload: Codable {
            let exportedAt: String
            let schemaVersion: Int
            let reviewEventsCount: Int
            let placementEventsCount: Int
            let userBias: Double
            let skillMastery: [String: Double]
            let chordTrainerBestCPM: [String: Int]
            let subLessonStars: [String: SubLessonRecord]
            let itemStats: [String: WarmupItemStats]
            let recentReviewEventsJSONL: [String]
            let placementResultsJSONL: [String]
        }

        let iso = ISO8601DateFormatter()
        let payload = TrainingBundlePayload(
            exportedAt: iso.string(from: now),
            schemaVersion: 1,
            reviewEventsCount: reviewLines.count,
            placementEventsCount: placementLines.count,
            userBias: data.userBias,
            skillMastery: tracker.mastery,
            chordTrainerBestCPM: chordRecords,
            subLessonStars: starStore.records,
            itemStats: data.itemStats,
            recentReviewEventsJSONL: Array(reviewLines.suffix(500)),
            placementResultsJSONL: Array(placementLines.suffix(200))
        )

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let encoded = try? encoder.encode(payload) else { return nil }
        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("sakura-guitar-ai-training-bundle.json")
        try? encoded.write(to: outURL, options: .atomic)
        return outURL
    }
}
