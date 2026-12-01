import Foundation

struct PlacementFeatures: Codable, Equatable {
    static let featureNames = [
        "experience",
        "chordsKnown",
        "readsTab",
        "quizFret",
        "quizTab",
        "quizStaff",
        "quizChord",
        "quizRhythm",
        "responseTime",
        "micOpenStrings",
        "micFretted",
        "micMelody",
        "micStrum",
        "micTaken",
    ]

    var experience: Double
    var chordsKnown: Double
    var readsTab: Double
    var quizFret: Double
    var quizTab: Double
    var quizStaff: Double
    var quizChord: Double
    var quizRhythm: Double
    var responseTime: Double
    var micOpenStrings: Double
    var micFretted: Double
    var micMelody: Double
    var micStrum: Double
    var micTaken: Double

    var vector: [Double] {
        [
            experience,
            chordsKnown,
            readsTab,
            quizFret,
            quizTab,
            quizStaff,
            quizChord,
            quizRhythm,
            responseTime,
            micOpenStrings,
            micFretted,
            micMelody,
            micStrum,
            micTaken,
        ]
    }
}

struct PlacementModel: Codable {
    struct Check: Codable {
        let features: [Double]
        let probabilities: [Double]
    }

    let schemaVersion: Int
    let features: [String]
    let mean: [Double]
    let scale: [Double]
    let weights: [[Double]]
    let bias: [Double]
    let levels: [String]
    let checks: [Check]

    static func load(from data: Data) throws -> PlacementModel {
        try JSONDecoder().decode(PlacementModel.self, from: data)
    }

    func predict(_ f: PlacementFeatures) -> [Double] {
        predict(vector: f.vector)
    }

    func predict(vector x: [Double]) -> [Double] {
        guard x.count == mean.count, scale.count == mean.count, !weights.isEmpty else {
            return []
        }
        var z = [Double](repeating: 0, count: x.count)
        for i in 0..<x.count {
            let s = scale[i] == 0 ? 1.0 : scale[i]
            z[i] = (x[i] - mean[i]) / s
        }

        var logits = [Double](repeating: 0, count: weights.count)
        for k in 0..<weights.count {
            var sum = bias[k]
            let w = weights[k]
            for i in 0..<min(w.count, z.count) {
                sum += w[i] * z[i]
            }
            logits[k] = sum
        }

        let maxLogit = logits.max() ?? 0
        let exps = logits.map { exp($0 - maxLogit) }
        let total = exps.reduce(0, +)
        guard total > 0 else { return logits }
        return exps.map { $0 / total }
    }

    func level(for f: PlacementFeatures) -> Int {
        let probs = predict(f)
        return probs.enumerated().max(by: { $0.element < $1.element })?.offset ?? 0
    }

    static func initialMastery(features f: PlacementFeatures, level: Int) -> SkillTracker {
        let clampedLevel = min(max(0, level), 3)
        let prior = [0.1, 0.35, 0.6, 0.8][clampedLevel]
        let hasMic = f.micTaken > 0.5

        var tracker = SkillTracker()
        func blend(_ evidence: Double?) -> Double {
            let raw = evidence.map { 0.5 * prior + 0.5 * $0 } ?? prior
            return min(max(raw, 0.01), 0.99)
        }

        tracker.mastery["openStrings"] = blend(hasMic ? f.micOpenStrings : nil)
        tracker.mastery["fretNotes"] = blend(hasMic ? 0.5 * (f.quizFret + f.micFretted) : f.quizFret)
        tracker.mastery["tabReading"] = blend(f.quizTab)
        tracker.mastery["sheetReading"] = blend(f.quizStaff)
        tracker.mastery["openChords"] = blend(f.quizChord)
        tracker.mastery["rhythm"] = blend(hasMic ? 0.5 * (f.quizRhythm + f.micMelody) : f.quizRhythm)
        tracker.mastery["melody"] = blend(hasMic ? 0.5 * (f.micFretted + f.micMelody) : nil)
        tracker.mastery["strumming"] = blend(hasMic ? f.micStrum : nil)
        tracker.mastery["chordChanges"] = blend(hasMic ? f.micStrum : nil)
        tracker.mastery["fingerpicking"] = min(max(prior * 0.7, 0.01), 0.99)
        tracker.mastery["barreChords"] = min(max(prior * 0.7, 0.01), 0.99)

        return tracker
    }
}
