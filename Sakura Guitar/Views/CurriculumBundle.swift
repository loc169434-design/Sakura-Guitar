import Foundation

extension Curriculum {
    static func bundled() -> Curriculum? {
        guard let url = Bundle.main.url(forResource: "guitar-curriculum", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return nil }
        let language = Locale.preferredLanguages.first?.lowercased().split(separator: "-").first
        let overlay = language == "vi" ? nil : Bundle.main.url(forResource: "guitar-curriculum-en", withExtension: "json")
            .flatMap { try? Data(contentsOf: $0) }
        return try? Curriculum.load(from: data, englishOverlay: overlay)
    }
}
