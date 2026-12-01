import Foundation

enum SkillStore {
    static func load(from data: Data) -> SkillTracker {
        (try? JSONDecoder().decode(SkillTracker.self, from: data)) ?? SkillTracker()
    }

    static func save(_ tracker: SkillTracker) -> Data {
        (try? JSONEncoder().encode(tracker)) ?? Data()
    }
}
