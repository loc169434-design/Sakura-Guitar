import Foundation

enum TutorScript {
    static func warmupIntro(required: Int, seconds: Int) -> String { "Ôn bài \(seconds) giây. Cần đúng \(required) câu." }
    static func correct(streak: Int, seed: Int) -> String { "Đúng rồi!" }
    static func wrong(hint: String?, seed: Int) -> String { hint.map { "Chưa đúng. \($0)" } ?? "Chưa đúng, thử lại nhé." }
    static func warmupResult(correct: Int, required: Int, passed: Bool) -> String { passed ? "Tuyệt, mở khoá bài mới!" : "Cần thêm \(max(0, required - correct)) câu nữa." }
    static func strumCount(strokes: [String]) -> String { strokes.map { $0 == "u" ? "lên" : "xuống" }.joined(separator: ", ") }
    static func lessonIntro(title: String, coaching: String) -> String { "\(title). \(coaching)" }
}
