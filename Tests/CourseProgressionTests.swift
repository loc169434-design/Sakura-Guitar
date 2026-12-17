import Foundation

enum CourseProgressionTests {
    static func run(_ curriculum: Curriculum, rawCurriculumData: Data) {
        // 1. Source clutter removal guard across guitar-curriculum.json
        if let rawText = String(data: rawCurriculumData, encoding: .utf8) {
            for banned in ["Chân dung", "Ảnh tư liệu", "Tranh bảo tàng", "Thư viện Quốc hội"] {
                precondition(!rawText.contains(banned), "Found leftover image-source clutter '\(banned)' in guitar-curriculum.json")
            }
        }

        // 2. DifficultyTier coverage
        for tier in DifficultyTier.allCases {
            precondition(!tier.title.isEmpty && !tier.subtitle.isEmpty, "Empty title/subtitle for tier \(tier)")
        }
        precondition(DifficultyTier.tier(forUnitID: "notes") == .beginner)
        precondition(DifficultyTier.tier(forUnitID: "chords") == .elementary)
        precondition(DifficultyTier.tier(forUnitID: "strum-styles") == .intermediate)
        precondition(DifficultyTier.tier(forUnitID: "fingerstyle") == .intermediate)
        precondition(DifficultyTier.tier(forUnitID: "songs") == .elementary)
        precondition(DifficultyTier.tier(forUnitID: "reading") == .advanced)
        precondition(DifficultyTier.tier(forUnitID: "lead-barre") == .advanced)

        // 3. SubLessons per unit + 3-5 SubExercises starting with .hand3D & ending with .spacedReview
        for unit in curriculum.units {
            let subs = CourseProgression.subLessons(for: unit, in: curriculum)
            precondition(unit.id == "songs" ? subs.count == 11 : (4...10).contains(subs.count), "Unit \(unit.id) unexpected SubLesson count \(subs.count)")

            var coveredIDs = Set<String>()
            for (idx, sub) in subs.enumerated() {
                precondition(sub.indexInUnit == idx + 1, "Unexpected indexInUnit on \(sub.id)")
                precondition(!sub.title.isEmpty && !sub.subtitle.isEmpty)
                precondition((3...5).contains(sub.exercises.count), "SubLesson \(sub.id) expected 3...5 exercises, got \(sub.exercises.count)")

                guard case .hand3D(_, let chordNames, let lessonID) = sub.exercises.first else {
                    preconditionFailure("SubLesson \(sub.id) must start with .hand3D")
                }
                for c in chordNames {
                    precondition(curriculum.chord(c) != nil, "Missing chord \(c) in .hand3D for \(sub.id)")
                }
                if let lessonID {
                    precondition(curriculum.lesson(lessonID) != nil, "Missing lesson \(lessonID) in .hand3D for \(sub.id)")
                }

                guard case .spacedReview(let reviews, let currents) = sub.exercises.last else {
                    preconditionFailure("SubLesson \(sub.id) must end with .spacedReview")
                }
                precondition(!reviews.isEmpty && !currents.isEmpty, "Empty review/current items in .spacedReview for \(sub.id)")
                for id in reviews + currents {
                    precondition(curriculum.item(id) != nil, "Unresolved item \(id) in .spacedReview for \(sub.id)")
                }

                for ex in sub.exercises {
                    switch ex {
                    case .theory(let id):
                        precondition(curriculum.theoryCard(id) != nil, "Missing theory \(id) in \(sub.id)")
                    case .drill(let id):
                        precondition(curriculum.drill(id) != nil, "Missing drill \(id) in \(sub.id)")
                    case .practice(let id):
                        precondition(curriculum.lesson(id) != nil, "Missing lesson \(id) in \(sub.id)")
                    case .hand3D, .spacedReview:
                        break
                    }
                }
                coveredIDs.formUnion(sub.primaryItemIDs)
            }
            for itemID in unit.items {
                precondition(coveredIDs.contains(itemID), "Unit item \(itemID) missing from SubLessons of \(unit.id)")
            }
        }

        // 4. Angry Birds 0-3 star store
        precondition(StarProgressStore.stars(forAccuracy: 0.95) == 3)
        precondition(StarProgressStore.stars(forAccuracy: 0.90) == 3)
        precondition(StarProgressStore.stars(forAccuracy: 0.80) == 2)
        precondition(StarProgressStore.stars(forAccuracy: 0.65) == 1)
        precondition(StarProgressStore.stars(forAccuracy: 0.45) == 0)

        var stars = StarProgressStore()
        let firstSub = CourseProgression.allSubLessons(in: curriculum).first!
        stars.recordResult(subLessonID: firstSub.id, accuracy: 0.92)
        stars.recordResult(subLessonID: firstSub.id, accuracy: 0.65)
        precondition(stars.stars(for: firstSub.id) == 3, "Best star count should not regress")
        precondition(stars.bestPercent(for: firstSub.id) == 92)
        precondition(stars.records[firstSub.id]?.completedCount == 2)
        let roundtripStars = StarProgressStore.load(from: stars.encoded())
        precondition(roundtripStars == stars)
        let totals = stars.totalStars(in: curriculum)
        precondition(totals.earned == 3 && totals.max == CourseProgression.allSubLessons(in: curriculum).count * 3)

        // 5. Hearts & Subscription state
        var hearts = HeartsState()
        let t0: TimeInterval = 1_700_000_000
        precondition(hearts.canStartLesson(now: t0))
        for _ in 0..<5 {
            precondition(hearts.consumeHeart(now: t0))
        }
        precondition(hearts.hearts == 0)
        precondition(!hearts.canStartLesson(now: t0))
        precondition(!hearts.consumeHeart(now: t0))
        let countdown = hearts.nextHeartCountdownText(now: t0 + 10)
        precondition(countdown != nil && countdown!.contains(":"))

        // 3 hours -> +1 heart
        hearts.refreshRegeneration(now: t0 + HeartsState.regenIntervalSeconds)
        precondition(hearts.hearts == 1 && hearts.canStartLesson(now: t0 + HeartsState.regenIntervalSeconds))

        // Full cap after 20 hours
        hearts.refreshRegeneration(now: t0 + 20 * 3600)
        precondition(hearts.hearts == HeartsState.maxFreeHearts && hearts.nextHeartCountdownText(now: t0 + 20 * 3600) == nil)

        // Pro subscription
        _ = hearts.consumeHeart(now: t0)
        hearts.activatePro(plan: "annual")
        precondition(hearts.isSubscriber && hearts.hearts == 5 && hearts.nextHeartCountdownText(now: t0) == nil)
        precondition(hearts.consumeHeart(now: t0) && hearts.hearts == 5)
        let roundtripHearts = HeartsState.load(from: hearts.encoded())
        precondition(roundtripHearts == hearts)
        hearts.deactivateProForTesting()
        precondition(!hearts.isSubscriber && hearts.hearts == 5)
    }
}
