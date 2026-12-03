import Foundation

enum GuitarUIMode: String, CaseIterable, Identifiable {
    case easy
    case pro

    static let storageKey = "guitar.uiMode"

    var id: Self { self }

    var title: String {
        switch self {
        case .easy: "Dễ"
        case .pro: "Chuyên nghiệp"
        }
    }

    var icon: String {
        switch self {
        case .easy: "hand.tap.fill"
        case .pro: "slider.horizontal.3"
        }
    }
}

enum EasyStars {
    static func count(done: Int, total: Int) -> Int {
        guard done > 0, total > 0 else { return 0 }
        if done >= total { return 3 }
        if Double(done) / Double(total) >= 0.5 { return 2 }
        return 1
    }
}
