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
    struct Check: Codable, Equatable {
        let mastery: Double
        let daysSinceSeen: Double
        let attempts: Int
        let recentAccuracy: Double
        let medianResponseMs: Double
        let kind: String
        let probability: Double

        var features: ReviewFeatures {
            ReviewFeatures(
                mastery: mastery,
                daysSinceSeen: daysSinceSeen,
                attempts: attempts,
                recentAccuracy: recentAccuracy,
                medianResponseMs: medianResponseMs,
                kind: kind
            )
        }
    }

    struct Parameters: Codable, Equatable {
        let schemaVersion: Int
        let features: [String]
        let rtLogMean: Double
        let rtLogStd: Double
        let clampMin: [Double]
        let clampMax: [Double]
        let mean: [Double]
        let scale: [Double]
        let weights: [Double]
        let bias: Double
        let checks: [Check]
    }

    static let heuristic = ReviewModel(parameters: nil)

    private let parameters: Parameters?

    var checks: [Check] {
        parameters?.checks ?? []
    }

    private init(parameters: Parameters?) {
        self.parameters = parameters
    }

    static func load(from data: Data) throws -> ReviewModel {
        let params = try JSONDecoder().decode(Parameters.self, from: data)
        let count = params.features.count
        guard count == 10,
              params.clampMin.count == count,
              params.clampMax.count == count,
              params.mean.count == count,
              params.scale.count == count,
              params.weights.count == count else {
            throw DecodingError.dataCorrupted(
                DecodingError.Context(
                    codingPath: [],
                    debugDescription: "Invalid review-model.json feature dimensions"
                )
            )
        }
        return ReviewModel(parameters: params)
    }

    static func bundled() -> ReviewModel {
        guard let url = Bundle.main.url(forResource: "review-model", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let model = try? ReviewModel.load(from: data) else {
            return .heuristic
        }
        return model
    }

    func recallProbability(_ f: ReviewFeatures, userBias: Double = 0) -> Double {
        guard let p = parameters else {
            let decay = exp(-f.daysSinceSeen / max(1, 2 + Double(f.attempts)))
            let base = min(0.99, max(0.01, 0.25 + 0.7 * (0.6 * f.mastery + 0.4 * f.recentAccuracy) * decay))
            if userBias == 0 {
                return base
            }
            let logit = log(base / (1.0 - base)) + userBias
            let clamped = min(30.0, max(-30.0, logit))
            return min(0.99, max(0.01, 1.0 / (1.0 + exp(-clamped))))
        }

        let logDays = log(1.0 + max(0.0, f.daysSinceSeen))
        let logAttempts = log(1.0 + max(0.0, Double(f.attempts)))
        let rtLog = log(1.0 + max(0.0, f.medianResponseMs))
        let rtStdSafe = p.rtLogStd > 1e-9 ? p.rtLogStd : 1.0
        let responseTimeZ = (rtLog - p.rtLogMean) / rtStdSafe

        let raw: [Double] = [
            f.mastery,
            logDays,
            logAttempts,
            f.recentAccuracy,
            responseTimeZ,
            f.kind == "tabToFret" ? 1.0 : 0.0,
            f.kind == "noteName" ? 1.0 : 0.0,
            f.kind == "chordName" ? 1.0 : 0.0,
            f.kind == "strumPattern" ? 1.0 : 0.0,
            f.mastery * logDays,
        ]

        var logit = p.bias + userBias
        for i in 0..<raw.count {
            let clampedX = min(max(raw[i], p.clampMin[i]), p.clampMax[i])
            let s = p.scale[i] == 0 ? 1.0 : p.scale[i]
            let z = (clampedX - p.mean[i]) / s
            logit += p.weights[i] * z
        }

        let boundedLogit = min(30.0, max(-30.0, logit))
        return 1.0 / (1.0 + exp(-boundedLogit))
    }

    func updatedBias(_ bias: Double, predicted: Double, correct: Bool) -> Double {
        min(1, max(-1, bias + 0.05 * ((correct ? 1 : 0) - predicted)))
    }
}
