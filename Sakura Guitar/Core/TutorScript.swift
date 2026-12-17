import Foundation

enum TutorScript {
    static let styleKeys: [String] = [
        "pop", "ballad", "slowrock", "valse", "bolero", "rumba",
        "flamenco", "reggae", "bossa", "travis", "pima", "classical",
    ]

    static var styleExplanations: [String: String] { [
        "pop": localized("Điệu Pop nhịp 4/4 sôi nổi, quạt đều tay xuống, xuống, lên, lên, xuống, lên.", "Upbeat 4/4 pop. Strum down, down, up, up, down, up."),
        "ballad": localized("Điệu Ballad nhẹ nhàng, nhấn êm ở phách mạnh và nối hợp âm mượt mà.", "Play the ballad gently, emphasize strong beats, and connect chords smoothly."),
        "slowrock": localized("Điệu Slow Rock nhịp 6/8 chia ba, rải hoặc quạt đều theo từng chùm ba nốt.", "Slow rock is in 6/8. Keep an even feel across each group of three notes."),
        "valse": localized("Điệu Valse nhịp 3/4, đếm một hai ba với nốt bass rõ ở phách một.", "Waltz is in 3/4. Count one, two, three, with a clear bass note on beat one."),
        "bolero": localized("Điệu Bolero chậm rãi, giữ bass dẫn ở phách một rồi búng gọn dây cao.", "Play bolero slowly, lead with the bass on beat one, then pick the high strings cleanly."),
        "rumba": localized("Điệu Rumba có nhấn đảo phách nhẹ nhàng, cổ tay thả lỏng theo nhịp.", "Add gentle syncopation to the rumba and keep your wrist relaxed."),
        "flamenco": localized("Điệu Flamenco dứt khoát, quạt ngón sắc nét và giữ nhịp thật chắc.", "Play flamenco with crisp finger strums and a steady beat."),
        "reggae": localized("Điệu Reggae nhấn gọn ở phách nghịch và ngắt tiếng nhanh sau mỗi cú quạt.", "Accent the offbeats in reggae and mute quickly after each strum."),
        "bossa": localized("Điệu Bossa Nova ngón cái giữ bass đều, các ngón cao móc đảo phách nhẹ.", "In bossa nova, keep a steady bass with your thumb and add light syncopation on the treble strings."),
        "travis": localized("Kiểu Travis ngón cái luân phiên dây bass đều đặn, ngón cao xen giai điệu.", "For Travis picking, alternate the bass steadily with your thumb while your fingers add the melody."),
        "pima": localized("Kiểu rải P-I-M-A phân ngón cái đánh bass và ba ngón trỏ, giữa, áp út gảy dây cao.", "For P-I-M-A picking, use your thumb for bass and index, middle, and ring fingers for the treble strings."),
        "classical": localized("Phong cách cổ điển gảy rõ từng nốt giai điệu và giữ âm vang tự nhiên.", "For classical style, pick each melody note clearly and let it ring naturally."),
    ] }

    static func warmupIntro(required: Int, seconds: Int) -> String {
        warmupIntro(required: required, seconds: seconds, seed: 0)
    }

    static func warmupIntro(required: Int, seconds: Int, seed: Int) -> String {
        pick([
            localized("Ôn bài \(seconds) giây. Cần đúng \(required) câu.", "Review for \(seconds) seconds. Get \(required) answers right."),
            localized("Khởi động \(seconds) giây nào. Mục tiêu \(required) câu đúng.", "Let's warm up for \(seconds) seconds. Aim for \(required) correct answers."),
            localized("Cùng ôn nhanh trong \(seconds) giây, cần \(required) câu chuẩn.", "Let's review for \(seconds) seconds. Get \(required) answers right."),
        ], seed: seed)
    }

    static func correct(streak: Int, seed: Int) -> String {
        if streak == 3 {
            return pick([
                localized("Chuỗi 3 câu đúng rồi!", "That's three correct in a row!"),
                localized("Ba câu liên tiếp chuẩn xác!", "Three answers right in a row!"),
                localized("Tuyệt, 3 câu liền không sai!", "Great, three correct without a mistake!"),
            ], seed: seed)
        }
        if streak >= 5 && streak % 5 == 0 {
            return pick([
                localized("Quá đỉnh, chuỗi \(streak) câu đúng!", "Amazing, \(streak) correct in a row!"),
                localized("\(streak) câu liên tiếp chuẩn xác!", "\(streak) answers right in a row!"),
                localized("Giữ phong độ, \(streak) câu liền rồi!", "Keep it up, that's \(streak) in a row!"),
            ], seed: seed)
        }
        return pick([
            localized("Đúng rồi!", "That's right!"),
            localized("Chuẩn xác!", "Correct!"),
            localized("Tuyệt vời!", "Excellent!"),
            localized("Hay lắm!", "Well done!"),
            localized("Chính xác!", "Exactly!"),
        ], seed: seed)
    }

    static func wrong(hint: String?, seed: Int) -> String {
        let trimmed = hint?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !trimmed.isEmpty {
            return pick([
                localized("Chưa đúng. \(trimmed).", "Not quite. \(trimmed)."),
                localized("Gần đúng rồi. \(trimmed).", "Almost there. \(trimmed)."),
                localized("Thử lại nhé: \(trimmed).", "Try again: \(trimmed)."),
                localized("Xem lại nào: \(trimmed).", "Let's review: \(trimmed)."),
            ], seed: seed)
        }
        return pick([
            localized("Chưa đúng, thử lại nhé.", "Not quite. Try again."),
            localized("Gần đúng rồi, nghe kỹ hơn một chút.", "Almost there. Listen a little more carefully."),
            localized("Thử lại lần nữa nào.", "Let's try once more."),
            localized("Chậm lại một nhịp nhé.", "Slow down a little."),
        ], seed: seed)
    }

    static func warmupResult(correct: Int, required: Int, passed: Bool) -> String {
        warmupResult(correct: correct, required: required, passed: passed, seed: correct)
    }

    static func warmupResult(correct: Int, required: Int, passed: Bool, seed: Int) -> String {
        if passed {
            return pick([
                localized("Tuyệt, đúng \(correct) câu, mở khoá bài mới!", "Great, \(correct) correct answers. A new lesson is unlocked!"),
                localized("Đạt \(correct) trên \(required) câu, vào bài mới thôi!", "You got \(correct) out of \(required). Let's start the next lesson!"),
                localized("Hoàn thành \(correct) câu chuẩn, sẵn sàng học tiếp!", "You got \(correct) right. Ready to keep learning!"),
            ], seed: seed)
        }
        let remaining = max(1, required - correct)
        return pick([
            localized("Đúng \(correct) câu, cần thêm \(remaining) câu nữa.", "You got \(correct) right. Get \(remaining) more to pass."),
            localized("Cố lên, thiếu \(remaining) câu nữa là đạt.", "Keep going. You need \(remaining) more to pass."),
            localized("Thêm \(remaining) câu đúng nữa nhé.", "Get \(remaining) more answers right."),
        ], seed: seed)
    }

    static func strumCount(strokes: [String]) -> String {
        strokes
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "u" ? localized("lên", "up") : localized("xuống", "down") }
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
            localized("Bài \(cleanTitle).", "Lesson: \(cleanTitle)."),
            localized("Cùng tập \(cleanTitle).", "Let's practice \(cleanTitle)."),
            localized("Bắt đầu bài \(cleanTitle).", "Starting \(cleanTitle)."),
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
        return "\(base) \(localized("Nhịp quạt", "Strum pattern")): \(strumCount(strokes: strokes))."
    }

    static func playAlongSummary(accuracy: Double, stars: Int, seed: Int = 0) -> String {
        let percent = Int((max(0, min(1, accuracy)) * 100).rounded())
        switch stars {
        case 3...:
            return pick([
                localized("Xuất sắc! Đạt \(percent) phần trăm, trọn 3 sao!", "Excellent! \(percent) percent. Three stars!"),
                localized("Tuyệt vời, \(percent) phần trăm và 3 sao vàng!", "Great! \(percent) percent and three stars!"),
                localized("Chơi rất mượt, \(percent) phần trăm, 3 sao luôn!", "Smooth playing! \(percent) percent. Three stars!"),
            ], seed: seed)
        case 2:
            return pick([
                localized("Tốt lắm! Đạt \(percent) phần trăm, được 2 sao.", "Well done! \(percent) percent. Two stars."),
                localized("Khá chắc nhịp, \(percent) phần trăm và 2 sao!", "Steady playing! \(percent) percent and two stars."),
                localized("Rất ổn, \(percent) phần trăm, chút nữa là 3 sao.", "Nice work! \(percent) percent. Nearly three stars."),
            ], seed: seed)
        case 1:
            return pick([
                localized("Hoàn thành bài với \(percent) phần trăm, 1 sao.", "Lesson complete! \(percent) percent. One star."),
                localized("Đạt \(percent) phần trăm, tập thêm chút nữa nhé.", "\(percent) percent. Keep practicing."),
                localized("Được \(percent) phần trăm rồi, thử lại để lên sao nào.", "You got \(percent) percent. Try again to earn another star."),
            ], seed: seed)
        default:
            return pick([
                localized("Đạt \(percent) phần trăm, giảm tốc độ tập lại nhé.", "You got \(percent) percent. Slow down and try again."),
                localized("Mới được \(percent) phần trăm, thử chậm hơn một nhịp nào.", "You got \(percent) percent. Try a slower tempo."),
                localized("Chưa đều lắm, \(percent) phần trăm. Thử lại lần nữa nhé.", "Your timing needs work. \(percent) percent. Try once more."),
            ], seed: seed)
        }
    }

    static func sampleLine(seed: Int = 0) -> String {
        pick([
            localized("Xin chào, cùng luyện đàn với Sakura Guitar nhé.", "Hello! Let's practice guitar with Sakura Guitar."),
            localized("Sẵn sàng giữ nhịp và gảy thật tròn tiếng nào.", "Get ready to keep time and play each note clearly."),
            localized("Chào bạn, bắt đầu buổi tập hôm nay nhé.", "Hi! Let's start today's practice."),
        ], seed: seed)
    }

    static func diagnosisLine(_ diagnosis: TutorDiagnosis, seed: Int = 0) -> String {
        let hint = diagnosis.spokenHint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hint.isEmpty else { return wrong(hint: diagnosis.badgeText, seed: seed) }
        return pick([
            hint,
            localized("Nghe kỹ nhé: \(hint)", "Listen closely: \(hint)"),
            localized("Sửa nhẹ chỗ này: \(hint)", "Make this small adjustment: \(hint)"),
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
        let barLabel = startBar == endBar
            ? localized("ô \(startBar)", "bar \(startBar)")
            : localized("ô \(startBar) đến \(endBar)", "bars \(startBar) to \(endBar)")
        return pick([
            localized("Câu \(phraseIndex + 1) trên \(totalPhrases): tập chậm \(barLabel).", "Phrase \(phraseIndex + 1) of \(totalPhrases): practice \(barLabel) slowly."),
            localized("Bắt đầu câu \(phraseIndex + 1), giữ đều tay ở \(barLabel).", "Start phrase \(phraseIndex + 1) and keep a steady rhythm in \(barLabel)."),
            localized("Cùng tập câu \(phraseIndex + 1) trên \(totalPhrases) tại \(barLabel).", "Let's practice phrase \(phraseIndex + 1) of \(totalPhrases) in \(barLabel)."),
        ], seed: seed)
    }

    static func guidedPhrasePassed(
        phraseIndex: Int,
        totalPhrases: Int,
        seed: Int = 0
    ) -> String {
        if phraseIndex + 1 >= totalPhrases {
            return pick([
                localized("Trọn vẹn tất cả các câu! Giờ ghép cả bài nhé.", "All phrases complete! Now put the whole piece together."),
                localized("Tuyệt vời, hoàn thành câu cuối rồi!", "Excellent, you've finished the last phrase!"),
                localized("Chuẩn hết các câu, sẵn sàng chơi trọn bài!", "Every phrase is ready. Play the whole piece!"),
            ], seed: seed)
        }
        let nextNum = phraseIndex + 2
        return pick([
            localized("Chuẩn câu này rồi! Chuyển sang câu \(nextNum) nhé.", "Great phrase! Move on to phrase \(nextNum)."),
            localized("Rất gọn tiếng! Tiếp tục câu \(nextNum) nào.", "That sounded clean! Continue with phrase \(nextNum)."),
            localized("Đạt câu \(phraseIndex + 1), sang câu \(nextNum) nhé.", "Phrase \(phraseIndex + 1) complete. Move to phrase \(nextNum)."),
        ], seed: seed)
    }

    static func mistakeDrillIntro(barRange: ClosedRange<Int>, diagnosis: TutorDiagnosis, seed: Int = 0) -> String {
        let startBar = barRange.lowerBound + 1
        let endBar = barRange.upperBound + 1
        let barLabel = startBar == endBar
            ? localized("ô nhịp \(startBar)", "bar \(startBar)")
            : localized("ô nhịp \(startBar)–\(endBar)", "bars \(startBar)–\(endBar)")
        return pick([
            localized("Tập chậm lại \(barLabel). \(diagnosis.spokenHint)", "Practice \(barLabel) slowly. \(diagnosis.spokenHint)"),
            localized("Cùng sửa \(barLabel) ở tốc độ chậm. \(diagnosis.spokenHint)", "Let's work on \(barLabel) at a slower tempo. \(diagnosis.spokenHint)"),
        ], seed: seed)
    }

    private static func pick(_ options: [String], seed: Int) -> String {
        guard !options.isEmpty else { return "" }
        let count = options.count
        let index = ((seed % count) + count) % count
        return options[index]
    }

    private static func localized(_ vietnamese: String, _ english: String) -> String {
        let language = Locale.preferredLanguages.first?.split(separator: "-").first.map(String.init)
        return language == "vi" ? vietnamese : english
    }
}
