import Foundation

enum ReviewModelChecks {
    static func run() {
        let url = URL(fileURLWithPath: "Sakura Guitar/Resources/review-model.json")
        guard let data = try? Data(contentsOf: url),
              let model = try? ReviewModel.load(from: data) else {
            preconditionFailure("Failed to load Sakura Guitar/Resources/review-model.json")
        }

        precondition(model.checks.count == 5, "Expected 5 parity test vectors in review-model.json")
        for (idx, check) in model.checks.enumerated() {
            let predicted = model.recallProbability(check.features)
            let diff = abs(predicted - check.probability)
            precondition(diff < 1e-6, "Parity mismatch at vector \(idx): got \(predicted), expected \(check.probability)")
        }

        // Monotonic sanity: more daysSinceSeen -> lower recall probability
        for kind in ["tabToFret", "noteName", "chordName", "strumPattern"] {
            let days = [0.0, 1.0, 3.0, 7.0, 14.0, 30.0, 60.0]
            var prev = 1.1
            for d in days {
                let p = model.recallProbability(
                    ReviewFeatures(
                        mastery: 0.65,
                        daysSinceSeen: d,
                        attempts: 3,
                        recentAccuracy: 0.75,
                        medianResponseMs: 2500.0,
                        kind: kind
                    )
                )
                precondition(p.isFinite && p > 0.0 && p < 1.0)
                precondition(p < prev, "Expected monotonic decay for \(kind) at day \(d): \(p) < \(prev)")
                prev = p
            }
        }

        // userBias adds to logit monotonically
        let sample = model.checks[1].features
        let pZero = model.recallProbability(sample, userBias: 0.0)
        let pPos = model.recallProbability(sample, userBias: 0.5)
        let pNeg = model.recallProbability(sample, userBias: -0.5)
        precondition(pPos > pZero && pZero > pNeg, "Expected userBias to shift recallProbability monotonically")

        // updatedBias clamps and moves in expected direction
        let bUp = model.updatedBias(0.0, predicted: 0.4, correct: true)
        let bDown = model.updatedBias(0.0, predicted: 0.8, correct: false)
        precondition(bUp > 0 && bDown < 0)
        precondition(model.updatedBias(0.99, predicted: 0.0, correct: true) <= 1.0)
        precondition(model.updatedBias(-0.99, predicted: 1.0, correct: false) >= -1.0)

        // Heuristic fallback & bundled() sanity
        let bundledModel = ReviewModel.bundled()
        let pHeur = bundledModel.recallProbability(sample)
        precondition(pHeur.isFinite && pHeur >= 0.01 && pHeur <= 0.99)

        // Clamping sanity for extreme out-of-range inputs
        let extreme = ReviewFeatures(
            mastery: 5.0,
            daysSinceSeen: 5000.0,
            attempts: 500,
            recentAccuracy: -2.0,
            medianResponseMs: 1_000_000.0,
            kind: "chordName"
        )
        let pExtreme = model.recallProbability(extreme)
        precondition(pExtreme.isFinite && pExtreme > 0.0 && pExtreme < 1.0)
    }
}
