import Foundation

enum TutorScript {
    static let styleKeys: [String] = [
        "pop", "ballad", "slowrock", "valse", "bolero", "rumba",
        "flamenco", "reggae", "bossa", "travis", "pima", "classical",
    ]

    static let styleExplanations: [String: String] = [
        "pop": "Điệu Pop nhịp 4/4 sôi nổi, quạt đều tay xuống, xuống, lên, lên, xuống, lên.",
        "ballad": "Điệu Ballad nhẹ nhàng, nhấn êm ở phách mạnh và nối hợp âm mượt mà.",
        "slowrock": "Điệu Slow Rock nhịp 6/8 chia ba, rải hoặc quạt đều theo từng chùm ba nốt.",
        "valse": "Điệu Valse nhịp 3/4, đếm một hai ba với nốt bass rõ ở phách một.",
        "bolero": "Điệu Bolero chậm rãi, giữ bass dẫn ở phách một rồi búng gọn dây cao.",
        "rumba": "Điệu Rumba có nhấn đảo phách nhẹ nhàng, cổ tay thả lỏng theo nhịp.",
        "flamenco": "Điệu Flamenco dứt khoát, quạt ngón sắc nét và giữ nhịp thật chắc.",
        "reggae": "Điệu Reggae nhấn gọn ở phách nghịch và ngắt tiếng nhanh sau mỗi cú quạt.",
        "bossa": "Điệu Bossa Nova ngón cái giữ bass đều, các ngón cao móc đảo phách nhẹ.",
        "travis": "Kiểu Travis ngón cái luân phiên dây bass đều đặn, ngón cao xen giai điệu.",
        "pima": "Kiểu rải P-I-M-A phân ngón cái đánh bass và ba ngón trỏ, giữa, áp út gảy dây cao.",
        "classical": "Phong cách cổ điển gảy rõ từng nốt giai điệu và giữ âm vang tự nhiên.",
    ]

    static func warmupIntro(required: Int, seconds: Int) -> String {
        warmupIntro(required: required, seconds: seconds, seed: 0)
    }

    static func warmupIntro(required: Int, seconds: Int, seed: Int) -> String {
        pick([
            "Ôn bài \(seconds) giây. Cần đúng \(required) câu.",
            "Khởi động \(seconds) giây nào. Mục tiêu \(required) câu đúng.",
            "Cùng ôn nhanh trong \(seconds) giây, cần \(required) câu chuẩn.",
        ], seed: seed)
    }

    static func correct(streak: Int, seed: Int) -> String {
        if streak == 3 {
            return pick([
                "Chuỗi 3 câu đúng rồi!",
                "Ba câu liên tiếp chuẩn xác!",
                "Tuyệt, 3 câu liền không sai!",
            ], seed: seed)
        }
        if streak >= 5 && streak % 5 == 0 {
            return pick([
                "Quá đỉnh, chuỗi \(streak) câu đúng!",
                "\(streak) câu liên tiếp chuẩn xác!",
                "Giữ phong độ, \(streak) câu liền rồi!",
            ], seed: seed)
        }
        return pick([
            "Đúng rồi!",
            "Chuẩn xác!",
            "Tuyệt vời!",
            "Hay lắm!",
            "Chính xác!",
        ], seed: seed)
    }

    static func wrong(hint: String?, seed: Int) -> String {
        let trimmed = hint?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmed.isEmpty {
            return pick([
                "Chưa đúng. \(trimmed).",
                "Gần đúng rồi. \(trimmed).",
                "Thử lại nhé: \(trimmed).",
                "Xem lại nào: \(trimmed).",
            ], seed: seed)
        }
        return pick([
            "Chưa đúng, thử lại nhé.",
            "Gần đúng rồi, nghe kỹ hơn một chút.",
            "Thử lại lần nữa nào.",
            "Chậm lại một nhịp nhé.",
        ], seed: seed)
    }

    static func warmupResult(correct: Int, required: Int, passed: Bool) -> String {
        warmupResult(correct: correct, required: required, passed: passed, seed: correct)
    }

    static func warmupResult(correct: Int, required: Int, passed: Bool, seed: Int) -> String {
        if passed {
            return pick([
                "Tuyệt, đúng \(correct) câu, mở khoá bài mới!",
                "Đạt \(correct) trên \(required) câu, vào bài mới thôi!",
                "Hoàn thành \(correct) câu chuẩn, sẵn sàng học tiếp!",
            ], seed: seed)
        }
        let remaining = max(1, required - correct)
        return pick([
            "Đúng \(correct) câu, cần thêm \(remaining) câu nữa.",
            "Cố lên, thiếu \(remaining) câu nữa là đạt.",
            "Thêm \(remaining) câu đúng nữa nhé.",
        ], seed: seed)
    }

    static func strumCount(strokes: [String]) -> String {
        strokes
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "u" ? "lên" : "xuống" }
            .joined(separator: ", ")
    }

    static func styleExplanation(for style: String) -> String? {
        let key = style.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return styleExplanations[key]
    }

    static func lessonIntro(title: String, coaching: String) -> String {
        lessonIntro(title: title, coaching: coaching, seed: 0)
    }

    static func lessonIntro(title: String, coaching: String, seed: Int) -> String {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCoaching = coaching.trimmingCharacters(in: .whitespacesAndNewlines)
        let opener = pick([
            "Bài \(cleanTitle).",
            "Cùng tập \(cleanTitle).",
            "Bắt đầu bài \(cleanTitle).",
        ], seed: seed)
        guard !cleanCoaching.isEmpty else { return opener }
        return "\(opener) \(cleanCoaching)"
    }

    static func playAlongIntro(
        title: String,
        coaching: String,
        style: String? = nil,
        strokes: [String] = [],
        seed: Int = 0
    ) -> String {
        let cleanCoaching = coaching.trimmingCharacters(in: .whitespacesAndNewlines)
        let detail: String
        if !cleanCoaching.isEmpty {
            detail = cleanCoaching
        } else if let style, let explanation = styleExplanation(for: style) {
            detail = explanation
        } else {
            detail = ""
        }
        let base = lessonIntro(title: title, coaching: detail, seed: seed)
        guard !strokes.isEmpty else { return base }
        return "\(base) Nhịp quạt: \(strumCount(strokes: strokes))."
    }

    static func playAlongSummary(accuracy: Double, stars: Int, seed: Int = 0) -> String {
        let percent = Int((max(0, min(1, accuracy)) * 100).rounded())
        switch stars {
        case 3...:
            return pick([
                "Xuất sắc! Đạt \(percent) phần trăm, trọn 3 sao!",
                "Tuyệt vời, \(percent) phần trăm và 3 sao vàng!",
                "Chơi rất mượt, \(percent) phần trăm, 3 sao luôn!",
            ], seed: seed)
        case 2:
            return pick([
                "Tốt lắm! Đạt \(percent) phần trăm, được 2 sao.",
                "Khá chắc nhịp, \(percent) phần trăm và 2 sao!",
                "Rất ổn, \(percent) phần trăm, chút nữa là 3 sao.",
            ], seed: seed)
        case 1:
            return pick([
                "Hoàn thành bài với \(percent) phần trăm, 1 sao.",
                "Đạt \(percent) phần trăm, tập thêm chút nữa nhé.",
                "Được \(percent) phần trăm rồi, thử lại để lên sao nào.",
            ], seed: seed)
        default:
            return pick([
                "Đạt \(percent) phần trăm, giảm tốc độ tập lại nhé.",
                "Mới được \(percent) phần trăm, thử chậm hơn một nhịp nào.",
                "Chưa đều lắm, \(percent) phần trăm. Thử lại lần nữa nhé.",
            ], seed: seed)
        }
    }

    static func sampleLine(seed: Int = 0) -> String {
        pick([
            "Xin chào, cùng luyện đàn với Sakura Guitar nhé.",
            "Sẵn sàng giữ nhịp và gảy thật tròn tiếng nào.",
            "Chào bạn, bắt đầu buổi tập hôm nay nhé.",
        ], seed: seed)
    }

    static func diagnosisLine(_ diagnosis: TutorDiagnosis, seed: Int = 0) -> String {
        let hint = diagnosis.spokenHint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hint.isEmpty else { return wrong(hint: diagnosis.badgeText, seed: seed) }
        return pick([
            hint,
            "Nghe kỹ nhé: \(hint)",
            "Sửa nhẹ chỗ này: \(hint)",
        ], seed: seed)
    }

    static func guidedPhraseIntro(
        phraseIndex: Int,
        totalPhrases: Int,
        barRange: ClosedRange<Int>,
        seed: Int = 0
    ) -> String {
        let startBar = barRange.lowerBound + 1
        let endBar = barRange.upperBound + 1
        let barLabel = startBar == endBar ? "ô \(startBar)" : "ô \(startBar) đến \(endBar)"
        return pick([
            "Câu \(phraseIndex + 1) trên \(totalPhrases): tập chậm \(barLabel).",
            "Bắt đầu câu \(phraseIndex + 1), giữ đều tay ở \(barLabel).",
            "Cùng tập câu \(phraseIndex + 1) trên \(totalPhrases) tại \(barLabel).",
        ], seed: seed)
    }

    static func guidedPhrasePassed(
        phraseIndex: Int,
        totalPhrases: Int,
        seed: Int = 0
    ) -> String {
        if phraseIndex + 1 >= totalPhrases {
            return pick([
                "Trọn vẹn tất cả các câu! Giờ ghép cả bài nhé.",
                "Tuyệt vời, hoàn thành câu cuối rồi!",
                "Chuẩn hết các câu, sẵn sàng chơi trọn bài!",
            ], seed: seed)
        }
        let nextNum = phraseIndex + 2
        return pick([
            "Chuẩn câu này rồi! Chuyển sang câu \(nextNum) nhé.",
            "Rất gọn tiếng! Tiếp tục câu \(nextNum) nào.",
            "Đạt câu \(phraseIndex + 1), sang câu \(nextNum) nhé.",
        ], seed: seed)
    }

    static func mistakeDrillIntro(barRange: ClosedRange<Int>, diagnosis: TutorDiagnosis, seed: Int = 0) -> String {
        let startBar = barRange.lowerBound + 1
        let endBar = barRange.upperBound + 1
        let barLabel = startBar == endBar ? "ô nhịp \(startBar)" : "ô nhịp \(startBar)–\(endBar)"
        return pick([
            "Tập chậm lại \(barLabel). \(diagnosis.spokenHint)",
            "Cùng sửa \(barLabel) ở tốc độ chậm. \(diagnosis.spokenHint)",
        ], seed: seed)
    }

    private static func pick(_ options: [String], seed: Int) -> String {
        guard !options.isEmpty else { return "" }
        let count = options.count
        let index = ((seed % count) + count) % count
        return options[index]
    }
}
