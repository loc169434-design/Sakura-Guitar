import Foundation

enum WarmupChecks {
    static func run(_ curriculum: Curriculum) {
        checkDurationsAndTargets()
        checkStreakDecay()
        checkScoringAndPassRule()
        checkReviewMaterialAndSkillMapping()
        checkRankingOrder(curriculum)
        checkPromptGenerationAndNoImmediateRepeats(curriculum)
        checkDailyStreakState()
        checkDailyReviewAndWeakSpots(curriculum)
    }

    private static func checkDurationsAndTargets() {
        precondition(WarmupEngine.durationSeconds(skillCount: 0) == 30)
        precondition(WarmupEngine.durationSeconds(skillCount: 2) == 30)
        precondition(WarmupEngine.durationSeconds(skillCount: 3) == 45)
        precondition(WarmupEngine.durationSeconds(skillCount: 5) == 45)
        precondition(WarmupEngine.durationSeconds(skillCount: 6) == 60)
        precondition(WarmupEngine.durationSeconds(skillCount: 10) == 60)

        precondition(WarmupEngine.dailyTarget(streakDays: 0) == 4)
        precondition(WarmupEngine.dailyTarget(streakDays: 3) == 7)
        precondition(WarmupEngine.dailyTarget(streakDays: 8) == 12)
        precondition(WarmupEngine.dailyTarget(streakDays: 20) == 12)
    }

    private static func checkStreakDecay() {
        precondition(WarmupEngine.effectiveStreak(storedStreak: 0, lastPassedDay: nil, currentDay: 10) == 0)
        precondition(WarmupEngine.effectiveStreak(storedStreak: 5, lastPassedDay: 9, currentDay: 10) == 5)
        precondition(WarmupEngine.effectiveStreak(storedStreak: 5, lastPassedDay: 10, currentDay: 10) == 5)
        // 1 missed day (day 9 missed) -> -2
        precondition(WarmupEngine.effectiveStreak(storedStreak: 5, lastPassedDay: 8, currentDay: 10) == 3)
        // 2 missed days -> -4
        precondition(WarmupEngine.effectiveStreak(storedStreak: 5, lastPassedDay: 7, currentDay: 10) == 1)
        // Floor at 0
        precondition(WarmupEngine.effectiveStreak(storedStreak: 3, lastPassedDay: 5, currentDay: 10) == 0)

        precondition(WarmupEngine.nextStreakOnPass(storedStreak: 5, lastPassedDay: 9, currentDay: 10) == 6)
        precondition(WarmupEngine.nextStreakOnPass(storedStreak: 5, lastPassedDay: 8, currentDay: 10) == 4)
        precondition(WarmupEngine.nextStreakOnPass(storedStreak: 3, lastPassedDay: 5, currentDay: 10) == 1)
    }

    private static func checkScoringAndPassRule() {
        precondition(WarmupEngine.pointsForCorrect(combo: 0) == 10)
        precondition(WarmupEngine.pointsForCorrect(combo: 1) == 12)
        precondition(WarmupEngine.pointsForCorrect(combo: 3) == 16)
        precondition(WarmupEngine.pointsForCorrect(combo: 5) == 20)
        precondition(WarmupEngine.pointsForCorrect(combo: 9) == 20)

        precondition(WarmupEngine.isPassed(correct: 4, total: 4, required: 4))
        precondition(WarmupEngine.isPassed(correct: 4, total: 5, required: 4))
        precondition(WarmupEngine.isPassed(correct: 7, total: 10, required: 7))
        precondition(!WarmupEngine.isPassed(correct: 4, total: 6, required: 4))
        precondition(!WarmupEngine.isPassed(correct: 3, total: 3, required: 4))
        precondition(!WarmupEngine.isPassed(correct: 0, total: 0, required: 4))
    }

    private static func checkReviewMaterialAndSkillMapping() {
        let emptyTracker = SkillTracker()
        precondition(!WarmupEngine.hasReviewMaterial(completedIDs: [], tracker: emptyTracker))
        precondition(WarmupEngine.hasReviewMaterial(completedIDs: ["open-strings-01"], tracker: emptyTracker))

        var placementTracker = SkillTracker()
        placementTracker.mastery["openChords"] = 0.45
        precondition(WarmupEngine.hasReviewMaterial(completedIDs: [], tracker: placementTracker))

        precondition(WarmupPromptKind.forSkill("openStrings") == .tabToFret)
        precondition(WarmupPromptKind.forSkill("fretNotes") == .tabToFret)
        precondition(WarmupPromptKind.forSkill("tabReading") == .tabToFret)
        precondition(WarmupPromptKind.forSkill("sheetReading") == .noteName)
        precondition(WarmupPromptKind.forSkill("melody") == .noteName)
        precondition(WarmupPromptKind.forSkill("openChords") == .chordName)
        precondition(WarmupPromptKind.forSkill("chordChanges") == .chordName)
        precondition(WarmupPromptKind.forSkill("barreChords") == .chordName)
        precondition(WarmupPromptKind.forSkill("strumming") == .strumPattern)
        precondition(WarmupPromptKind.forSkill("rhythm") == .strumPattern)
        precondition(WarmupPromptKind.forSkill("fingerpicking") == .strumPattern)
    }

    private static func checkRankingOrder(_ curriculum: Curriculum) {
        var tracker = SkillTracker()
        // open-strings-01 (openStrings) -> very high mastery/recent -> p > 0.85
        tracker.mastery["openStrings"] = 0.99
        // chords-em-am (openChords, chordChanges) -> moderate -> p in 0.5...0.85
        tracker.mastery["openChords"] = 0.65
        tracker.mastery["chordChanges"] = 0.55
        // song-happy-birthday (sheetReading, melody) -> low -> p < 0.5
        tracker.mastery["sheetReading"] = 0.15
        tracker.mastery["melody"] = 0.25

        let stats: [String: WarmupItemStats] = [
            "open-strings-01": WarmupItemStats(lastSeenDay: 100, attempts: 10, correct: 10, recentResults: [true, true, true, true], responseTimesMs: [900]),
            "chords-em-am": WarmupItemStats(lastSeenDay: 99, attempts: 3, correct: 2, recentResults: [true, false, true], responseTimesMs: [1800]),
            "song-happy-birthday": WarmupItemStats(lastSeenDay: 90, attempts: 2, correct: 0, recentResults: [false, false], responseTimesMs: [4000]),
        ]

        let ranked = WarmupEngine.rankedCandidates(
            completedIDs: ["open-strings-01", "chords-em-am", "song-happy-birthday"],
            tracker: tracker,
            statsByItem: stats,
            userBias: 0,
            currentDay: 100,
            curriculum: curriculum,
            model: .heuristic
        )

        precondition(!ranked.isEmpty)
        let inBandIndices = ranked.indices.filter { (0.5...0.85).contains(ranked[$0].predictedRecall) }
        let outBandIndices = ranked.indices.filter { !(0.5...0.85).contains(ranked[$0].predictedRecall) }
        if let maxIn = inBandIndices.max(), let minOut = outBandIndices.min() {
            precondition(maxIn < minOut, "Sweet-spot candidates (0.5...0.85) must come before fallback candidates")
        }
        // Within sweet spot, lowest p comes first
        for pair in zip(inBandIndices, inBandIndices.dropFirst()) {
            precondition(ranked[pair.0].predictedRecall <= ranked[pair.1].predictedRecall)
        }
        // Outside sweet spot, weakest mastery comes first
        for pair in zip(outBandIndices, outBandIndices.dropFirst()) {
            precondition(ranked[pair.0].mastery <= ranked[pair.1].mastery)
        }
    }

    private static func checkPromptGenerationAndNoImmediateRepeats(_ curriculum: Curriculum) {
        var tracker = SkillTracker()
        tracker.mastery["openStrings"] = 0.6
        tracker.mastery["openChords"] = 0.65
        tracker.mastery["strumming"] = 0.55
        tracker.mastery["sheetReading"] = 0.58

        let multiCandidates = WarmupEngine.rankedCandidates(
            completedIDs: ["open-strings-01", "chords-em-am", "strum-g-d-em-c", "song-happy-birthday"],
            tracker: tracker,
            statsByItem: [:],
            userBias: 0,
            currentDay: 50,
            curriculum: curriculum
        )
        precondition(multiCandidates.count >= 4)

        var rng = SplitMix64(seed: 12345)
        var previousItemSkill: (String, String)?
        var previousKey: String?
        for _ in 0..<24 {
            guard let prompt = WarmupEngine.nextPrompt(
                candidates: multiCandidates,
                curriculum: curriculum,
                avoidingItemSkill: previousItemSkill,
                avoidingPromptKey: previousKey,
                rng: &rng
            ) else {
                preconditionFailure("Expected prompt")
            }
            precondition(prompt.promptKey != previousKey, "Prompt repeated immediately: \(prompt.promptKey)")
            if prompt.kind == .tabToFret {
                precondition(prompt.options.isEmpty && prompt.answerIndex == nil && prompt.answerPosition != nil)
            } else {
                precondition(prompt.options.count == 4 && Set(prompt.options).count == 4)
                precondition(prompt.answerIndex.map { (0..<4).contains($0) } == true)
            }
            previousItemSkill = (prompt.itemID, prompt.skill)
            previousKey = prompt.promptKey
        }

        // Single completed item still avoids immediate prompt repeats
        var singleTracker = SkillTracker()
        singleTracker.mastery["openStrings"] = 0.6
        let singleCandidate = WarmupEngine.rankedCandidates(
            completedIDs: ["open-strings-01"],
            tracker: singleTracker,
            statsByItem: [:],
            userBias: 0,
            currentDay: 50,
            curriculum: curriculum
        )
        precondition(singleCandidate.count == 1)
        previousItemSkill = nil
        previousKey = nil
        for _ in 0..<12 {
            guard let prompt = WarmupEngine.nextPrompt(
                candidates: singleCandidate,
                curriculum: curriculum,
                avoidingItemSkill: previousItemSkill,
                avoidingPromptKey: previousKey,
                rng: &rng
            ) else {
                preconditionFailure("Expected single-candidate prompt")
            }
            precondition(prompt.promptKey != previousKey, "Single-candidate prompt repeated immediately")
            previousItemSkill = (prompt.itemID, prompt.skill)
            previousKey = prompt.promptKey
        }
    }

    private static func checkDailyStreakState() {
        var streak = StreakState()
        let day = 100

        // First open of day -> should show flame
        precondition(streak.shouldShowDailyFlame(on: day))
        precondition(!streak.isActive(on: day))
        precondition(streak.last7Days(on: day) == Array(repeating: false, count: 7))

        // Dismiss without activity -> hidden for rest of day
        streak.markDailyFlameShown(on: day)
        precondition(!streak.shouldShowDailyFlame(on: day))
        precondition(streak.shouldShowDailyFlame(on: day + 1))

        // Brand-new user completes activity -> streak starts at 1, ignitePending = true
        let activated1 = streak.recordActivity(on: day)
        precondition(activated1)
        precondition(streak.streakDays == 1 && streak.longestStreak == 1)
        precondition(streak.isActive(on: day))
        precondition(streak.ignitePending)
        precondition(streak.shouldShowDailyFlame(on: day))

        // Second activity on same day is idempotent -> no double count, no re-ignite after shown
        streak.markDailyFlameShown(on: day)
        precondition(!streak.ignitePending)
        let activatedAgain = streak.recordActivity(on: day)
        precondition(!activatedAgain)
        precondition(streak.streakDays == 1)
        precondition(!streak.ignitePending)
        precondition(!streak.shouldShowDailyFlame(on: day))

        // Consecutive days -> reaches milestone 3 on day + 2
        precondition(streak.recordActivity(on: day + 1))
        precondition(streak.streakDays == 2)
        precondition(streak.milestone(on: day + 1) == nil)

        precondition(streak.recordActivity(on: day + 2))
        precondition(streak.streakDays == 3)
        precondition(streak.milestone(on: day + 2) == 3)
        precondition(streak.last7Days(on: day + 2) == [false, false, false, false, true, true, true])

        // Missed 1 day (skip day + 3, active on day + 4) -> decay -2 then +1 => max(0, 3 - 2) + 1 = 2
        precondition(streak.effectiveStreak(on: day + 4) == 1)
        precondition(streak.recordActivity(on: day + 4))
        precondition(streak.streakDays == 2)
        precondition(streak.longestStreak == 3)
        precondition(streak.last7Days(on: day + 4) == [false, false, true, true, true, false, true])

        // All milestone values recognized when active
        for m in [3, 7, 14, 30, 60, 90, 100] {
            var ms = StreakState(streakDays: m, longestStreak: m, lastActiveDay: 200, activeDays: [200])
            precondition(ms.milestone(on: 200) == m)
            ms.activeDays = [199]
            ms.lastActiveDay = 199
            precondition(ms.milestone(on: 200) == nil)
        }
    }

    private static func checkDailyReviewAndWeakSpots(_ curriculum: Curriculum) {
        let stats: [String: WarmupItemStats] = [
            "song-beo-dat-may-troi": WarmupItemStats(
                lastSeenDay: 97,
                attempts: 4,
                correct: 2,
                recentResults: [true, false, false, true],
                responseTimesMs: [2_800, 3_100, 2_600, 2_500]
            ),
            "chords-em-am": WarmupItemStats(
                lastSeenDay: 100,
                attempts: 5,
                correct: 5,
                recentResults: [true, true, true, true, true],
                responseTimesMs: [1_200, 1_100, 1_150]
            ),
        ]
        let mastery: [String: Double] = [
            "chordChanges": 0.42,
            "openChords": 0.78,
            "fingerpicking": 0.55,
        ]
        let overview = WarmupEngine.dailyReviewOverview(
            curriculum: curriculum,
            completed: ["song-beo-dat-may-troi", "chords-em-am"],
            itemStats: stats,
            skillMastery: mastery,
            today: 100
        )
        precondition(overview.dueCount >= 1, "Expected at least 1 due item in daily overview")
        precondition(overview.dueTitles.first == "Bèo Dạt Mây Trôi", "Most urgent due item should be Bèo Dạt Mây Trôi")
        precondition(overview.weakestSkillLabel == "Chuyển hợp âm")

        let spots = WarmupEngine.weakSpots(
            curriculum: curriculum,
            itemStats: stats,
            skillMastery: mastery,
            limit: 3
        )
        precondition(spots.count == 3, "Expected 3 weak spots, got \(spots.count)")
        precondition(spots.first?.title == "Bèo Dạt Mây Trôi", "Top weak spot should be low-accuracy item")
    }
}
