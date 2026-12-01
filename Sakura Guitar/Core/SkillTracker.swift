import Foundation

struct SkillTracker: Codable, Equatable {
    var mastery: [String: Double] = [:]

    func level(for skill: String) -> Double {
        mastery[skill] ?? 0.1
    }

    mutating func observe(skill: String, correct: Int, total: Int, guess: Double = 0.2) {
        guard total > 0 else { return }
        let cappedTotal = min(total, 10)
        let cappedCorrect: Int
        if total <= 10 {
            cappedCorrect = min(max(0, correct), total)
        } else {
            cappedCorrect = min(10, max(0, Int((Double(correct) / Double(total) * 10.0).rounded())))
        }

        let slip = 0.1
        let g = min(max(guess, 0.01), 0.99)
        var p = min(max(level(for: skill), 0.01), 0.99)

        for idx in 0..<cappedTotal {
            if idx < cappedCorrect {
                let num = p * (1 - slip)
                p = num / (num + (1 - p) * g)
            } else {
                let num = p * slip
                p = num / (num + (1 - p) * (1 - g))
            }
            p = p + (1 - p) * 0.1
            p = min(max(p, 0.01), 0.99)
        }
        mastery[skill] = p
    }

    func weakest(from skills: [String], limit: Int) -> [String] {
        guard limit > 0 else { return [] }
        let unique = Array(Set(skills))
        let sorted = unique.sorted { lhs, rhs in
            let l = level(for: lhs)
            let r = level(for: rhs)
            if l != r { return l < r }
            return lhs < rhs
        }
        return Array(sorted.prefix(limit))
    }
}
