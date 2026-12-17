import Foundation

enum TutorChecks {
    static func run() {
        let seeds = -5..<20
        let vi = Locale.preferredLanguages.first?.hasPrefix("vi") == true
        let pattern = vi ? "xuống, xuống, lên, lên, xuống, lên" : "down, down, up, up, down, up"

        // 1. All lines non-empty & no back-to-back repeats over consecutive seeds
        for seed in seeds {
            let introA = TutorScript.warmupIntro(required: 4, seconds: 30, seed: seed)
            let introB = TutorScript.warmupIntro(required: 4, seconds: 30, seed: seed + 1)
            precondition(!introA.isEmpty && !introB.isEmpty && introA != introB)

            let hint = "Dây 3, phím 2"
            let wrongHintA = TutorScript.wrong(hint: hint, seed: seed)
            let wrongHintB = TutorScript.wrong(hint: hint, seed: seed + 1)
            precondition(!wrongHintA.isEmpty && !wrongHintB.isEmpty && wrongHintA != wrongHintB)
            precondition(wrongHintA.contains(hint))

            let wrongNilA = TutorScript.wrong(hint: nil, seed: seed)
            let wrongNilB = TutorScript.wrong(hint: nil, seed: seed + 1)
            precondition(!wrongNilA.isEmpty && !wrongNilB.isEmpty && wrongNilA != wrongNilB)

            let passA = TutorScript.warmupResult(correct: 5, required: 4, passed: true, seed: seed)
            let passB = TutorScript.warmupResult(correct: 5, required: 4, passed: true, seed: seed + 1)
            precondition(!passA.isEmpty && !passB.isEmpty && passA != passB)

            let failA = TutorScript.warmupResult(correct: 2, required: 4, passed: false, seed: seed)
            let failB = TutorScript.warmupResult(correct: 2, required: 4, passed: false, seed: seed + 1)
            precondition(!failA.isEmpty && !failB.isEmpty && failA != failB)

            let lessonA = TutorScript.lessonIntro(title: "Em và Am", coaching: "Quạt đều tay.", seed: seed)
            let lessonB = TutorScript.lessonIntro(title: "Em và Am", coaching: "Quạt đều tay.", seed: seed + 1)
            precondition(!lessonA.isEmpty && !lessonB.isEmpty && lessonA != lessonB)

            let sampleA = TutorScript.sampleLine(seed: seed)
            let sampleB = TutorScript.sampleLine(seed: seed + 1)
            precondition(!sampleA.isEmpty && !sampleB.isEmpty && sampleA != sampleB)
        }

        for streak in [0, 1, 2, 3, 4, 5, 10] {
            for seed in seeds {
                let a = TutorScript.correct(streak: streak, seed: seed)
                let b = TutorScript.correct(streak: streak, seed: seed + 1)
                precondition(!a.isEmpty && !b.isEmpty && a != b)
            }
        }

        // Streak milestones mention streak number
        precondition(TutorScript.correct(streak: 3, seed: 0).contains("3") || TutorScript.correct(streak: 3, seed: 0).lowercased().contains(vi ? "ba" : "three"))
        precondition(TutorScript.correct(streak: 5, seed: 0).contains("5"))
        precondition(TutorScript.correct(streak: 10, seed: 0).contains("10"))

        // PlayAlong summaries across star tiers
        for (accuracy, stars) in [(0.96, 3), (0.82, 2), (0.60, 1), (0.30, 0)] {
            for seed in seeds {
                let a = TutorScript.playAlongSummary(accuracy: accuracy, stars: stars, seed: seed)
                let b = TutorScript.playAlongSummary(accuracy: accuracy, stars: stars, seed: seed + 1)
                precondition(!a.isEmpty && !b.isEmpty && a != b)
            }
        }

        // Compatibility overloads
        precondition(!TutorScript.warmupIntro(required: 5, seconds: 45).isEmpty)
        precondition(!TutorScript.warmupResult(correct: 5, required: 5, passed: true).isEmpty)
        precondition(!TutorScript.lessonIntro(title: "Sáu dây buông", coaching: "Giữ cổ tay.").isEmpty)
        precondition(TutorScript.playAlongIntro(
            title: "Điệu Pop",
            coaching: "",
            style: "pop",
            strokes: ["d", "d", "u", "u", "d", "u"],
            seed: 0
        ).contains(pattern))

        // 2. strumCount mapping
        precondition(TutorScript.strumCount(strokes: ["d", "d", "u", "u", "d", "u"]) == pattern)
        precondition(TutorScript.strumCount(strokes: ["D", "U"]) == (vi ? "xuống, lên" : "down, up"))
        precondition(TutorScript.strumCount(strokes: []).isEmpty)

        // 3. Every style key has a non-empty one-line explanation
        let requiredStyles = [
            "pop", "ballad", "slowrock", "valse", "bolero", "rumba",
            "flamenco", "reggae", "bossa", "travis", "pima", "classical",
        ]
        for key in requiredStyles {
            let line = TutorScript.styleExplanation(for: key)
            precondition(line != nil, "Missing style explanation for \(key)")
            let trimmed = line!.trimmingCharacters(in: .whitespacesAndNewlines)
            precondition(!trimmed.isEmpty && !trimmed.contains("\n"), "Invalid style line for \(key)")
        }
        precondition(TutorScript.styleExplanation(for: "Pop") == TutorScript.styleExplanation(for: "pop"))
    }
}
