import Foundation

struct WarmupSummary: Equatable {
    var points: Int
    var streakDays: Int
    var passedToday: Bool
    var requiredToday: Int
}

enum WarmupStore {
    static func loadSummary(now: Date = .now) -> WarmupSummary {
        WarmupSummary(points: 0, streakDays: 0, passedToday: false, requiredToday: 4)
    }
}
