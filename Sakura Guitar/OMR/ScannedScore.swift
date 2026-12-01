import Foundation

nonisolated enum ScanStaffMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case treble, bass, piano
    var id: String { rawValue }
    var title: String {
        switch self {
        case .treble: "Khoá Sol"
        case .bass: "Khoá Fa"
        case .piano: "Piano: Sol + Fa"
        }
    }
}

nonisolated struct ScanBox: Codable, Equatable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    var isValid: Bool {
        [x, y, width, height].allSatisfy(\.isFinite) && x >= 0 && y >= 0 && width > 0 && height > 0
            && x + width <= 1.000001 && y + height <= 1.000001
    }
}

nonisolated struct ScannedNote: Identifiable, Codable, Equatable, Sendable {
    var id = UUID()
    var step: Int
    var accidental = 0
    var measure: Int
    var beat: Double
    var duration: Double
    var leftHand: Bool
    var box: ScanBox?
    var sourcePage: Int?
    var tiedFromPrevious: Bool?
    var suggestedFromMeasure: Int?
    var pageIndex: Int { sourcePage ?? 0 }
    var midi: Int {
        let letter = (step % 7 + 7) % 7
        return 12 * ((step - letter) / 7 + 1) + [0, 2, 4, 5, 7, 9, 11][letter] + accidental
    }
    var pitchName: String {
        let letter = (step % 7 + 7) % 7
        return ["C", "D", "E", "F", "G", "A", "B"][letter]
            + (accidental == 1 ? "♯" : accidental == -1 ? "♭" : "") + "\((step - letter) / 7)"
    }
}

nonisolated struct ScannedScore: Identifiable, Codable, Equatable, Sendable {
    static let noteLimit = 4000

    var version = 1
    var id = UUID()
    var title = "Bản nhạc từ ảnh"
    var tempo: Double = 80
    var numerator = 4
    var denominator = 4
    var mode: ScanStaffMode = .treble
    var notes: [ScannedNote] = []
    var staffCount = 0
    var warnings: [String] = []
    var sourcePageCount: Int?
    /// Số trang trong PDF gốc, tương ứng với từng ảnh nguồn đã lưu (không phải chỉ số nốt).
    var sourcePDFPages: [Int]?
    var measureCountHint: Int?
    var pageCount: Int { sourcePageCount ?? 1 }

    func pageTitle(at index: Int) -> String {
        if let pages = sourcePDFPages, pages.indices.contains(index) { return "Trang PDF \(pages[index])" }
        return "Trang \(index + 1)"
    }

    var beatsPerMeasure: Double { Double(numerator) * 4 / Double(denominator) }

    var validationErrors: [String] {
        var errors: [String] = []
        if version != 1 { errors.append("Phiên bản bản nhạc chưa được hỗ trợ.") }
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { errors.append("Hãy đặt tên bản nhạc.") }
        if !tempo.isFinite || !(30...240).contains(tempo) { errors.append("Tempo cần nằm trong 30–240 BPM.") }
        if !(1...12).contains(numerator) || ![2, 4, 8, 16].contains(denominator) { errors.append("Số chỉ nhịp chưa hợp lệ.") }
        if notes.isEmpty { errors.append("Chưa có nốt nào. Hãy nhận ảnh khác hoặc thêm nốt.") }
        if notes.count > Self.noteLimit { errors.append("Mỗi lần nhập tối đa 4.000 nốt; hãy chia ảnh thành phần nhỏ hơn.") }
        if !(1...8).contains(pageCount) { errors.append("Mỗi lần nhập từ 1 đến 8 trang.") }
        if let pages = sourcePDFPages,
           pages.count != pageCount || pages.contains(where: { $0 < 1 }) || Set(pages).count != pages.count || pages != pages.sorted() {
            errors.append("Danh sách trang PDF nguồn chưa hợp lệ.")
        }
        if Set(notes.map(\.id)).count != notes.count { errors.append("Có nốt bị trùng ID.") }
        guard errors.isEmpty else { return errors }
        for (index, note) in notes.enumerated() {
            if hasInvalidRhythm(note) {
                errors.append("Nốt \(index + 1): vị trí hoặc trường độ vượt ô nhịp. Hãy sửa trước khi lưu.")
            }
            if !(-7...67).contains(note.step) || !(-1...1).contains(note.accidental)
                || !(0...127).contains(note.midi) {
                errors.append("Nốt \(index + 1): cao độ chưa hợp lệ.")
            }
            if !(0..<pageCount).contains(note.pageIndex) || note.box.map({ !$0.isValid }) == true {
                errors.append("Nốt \(index + 1): vị trí trên ảnh chưa hợp lệ.")
            }
        }
        return Array(errors.prefix(8))
    }
}

extension ScannedScore {
    var pendingSuggestions: [ScannedNote] { notes.filter { $0.suggestedFromMeasure != nil } }

    func hasInvalidRhythm(_ note: ScannedNote) -> Bool {
        !(0...999).contains(note.measure) || !note.beat.isFinite || !note.duration.isFinite
            || note.beat < 0 || note.beat >= beatsPerMeasure || note.duration <= 0
            || abs(note.beat * 4 - (note.beat * 4).rounded()) > 1e-6
            || abs(note.duration * 4 - (note.duration * 4).rounded()) > 1e-6
            || note.beat + note.duration > beatsPerMeasure + 1e-6
    }
}

nonisolated enum ScanScoreError: LocalizedError {
    case invalid(String)
    var errorDescription: String? { if case .invalid(let message) = self { return message }; return nil }
}
