import Foundation

extension Curriculum {
    static func bundled() -> Curriculum? {
        guard let url = Bundle.main.url(forResource: "guitar-curriculum", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        return try? Curriculum.load(from: data)
    }
}
