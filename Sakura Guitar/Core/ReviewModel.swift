import Foundation

struct ReviewFeatures: Equatable {
    var mastery: Double
    var daysSinceSeen: Double
    var attempts: Int
    var recentAccuracy: Double
    var medianResponseMs: Double
    var kind: String // tabToFret|noteName|chordName|strumPattern
}

struct ReviewModel {
    static let heuristic = ReviewModel()

    static func bundled() -> ReviewModel { heuristic }

    func recallProbability(_ f: ReviewFeatures, userBias: Double = 0) -> Double {
        let decay = exp(-f.daysSinceSeen / max(1, 2 + Double(f.attempts)))
        return min(0.99, max(0.01, 0.25 + 0.7 * (0.6 * f.mastery + 0.4 * f.recentAccuracy) * decay))
    }

    func updatedBias(_ bias: Double, predicted: Double, correct: Bool) -> Double {
        min(1, max(-1, bias + 0.05 * ((correct ? 1 : 0) - predicted)))
    }
}
