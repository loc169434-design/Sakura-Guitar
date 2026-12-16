import Foundation

enum DifficultyTier: Int, CaseIterable, Codable, Hashable, Identifiable {
    case beginner = 0
    case elementary = 1
    case intermediate = 2
    case advanced = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .beginner: "Cấp 1 · Nhập môn"
        case .elementary: "Cấp 2 · Cơ bản"
        case .intermediate: "Cấp 3 · Trung cấp"
        case .advanced: "Cấp 4 · Nâng cao"
        }
    }

    var shortTitle: String {
        "Cấp \(rawValue + 1)"
    }

    var subtitle: String {
        switch self {
        case .beginner: "Làm quen đàn, chỉnh dây & hợp âm 2 ngón"
        case .elementary: "Hợp âm mở C–G–D & nhịp quạt đầu tiên"
        case .intermediate: "Fingerstyle p–i–m–a, điệu quạt & bài hát"
        case .advanced: "Hợp âm chặn F/Bm, Đọc Tab/Sheet & Solo Lead"
        }
    }

    static func tier(forUnitID unitID: String) -> DifficultyTier {
        switch unitID {
        case "notes": .beginner
        case "chords": .elementary
        case "strum-styles": .intermediate
        case "fingerstyle": .intermediate
        case "songs": .elementary
        case "reading": .advanced
        case "lead-barre": .advanced
        default: .beginner
        }
    }
}

enum SubExercise: Equatable, Hashable {
    case hand3D(title: String, chordNames: [String], lessonID: String?)
    case theory(cardID: String)
    case drill(drillID: String)
    case practice(lessonID: String)
    case spacedReview(reviewItemIDs: [String], currentItemIDs: [String])

    var shortLabel: String {
        switch self {
        case .hand3D: "Tay 3D"
        case .theory: "Ghi nhớ"
        case .drill: "Kiểm tra"
        case .practice: "Chơi đàn"
        case .spacedReview: "Ôn bài cũ"
        }
    }
}

struct SubLesson: Equatable, Identifiable, Hashable {
    let id: String
    let unitID: String
    let indexInUnit: Int
    let tier: DifficultyTier
    let title: String
    let subtitle: String
    let coverSpec: LessonCoverStyle
    let primaryItemIDs: [String]
    let exercises: [SubExercise]
}

struct SubLessonRecord: Codable, Equatable, Hashable {
    var stars: Int
    var bestPercent: Int
    var completedCount: Int
}

struct StarProgressStore: Codable, Equatable {
    static let storageKey = "guitar.sublessonStars.v1"

    var records: [String: SubLessonRecord] = [:]

    static func stars(forAccuracy accuracy: Double) -> Int {
        if accuracy >= 0.90 { return 3 }
        if accuracy >= 0.75 { return 2 }
        if accuracy >= 0.60 { return 1 }
        return 0
    }

    func stars(for subLessonID: String) -> Int {
        records[subLessonID]?.stars ?? 0
    }

    func bestPercent(for subLessonID: String) -> Int {
        records[subLessonID]?.bestPercent ?? 0
    }

    mutating func recordResult(subLessonID: String, accuracy: Double) {
        let clamped = max(0, min(1, accuracy))
        let earned = Self.stars(forAccuracy: clamped)
        let pct = Int((clamped * 100).rounded())
        var entry = records[subLessonID] ?? SubLessonRecord(stars: 0, bestPercent: 0, completedCount: 0)
        entry.stars = max(entry.stars, earned)
        entry.bestPercent = max(entry.bestPercent, pct)
        entry.completedCount += 1
        records[subLessonID] = entry
    }

    func unitStars(for unit: CourseUnit, in curriculum: Curriculum) -> (earned: Int, max: Int) {
        let subs = CourseProgression.subLessons(for: unit, in: curriculum)
        let earned = subs.reduce(0) { $0 + stars(for: $1.id) }
        return (earned, subs.count * 3)
    }

    func totalStars(in curriculum: Curriculum) -> (earned: Int, max: Int) {
        let subs = CourseProgression.allSubLessons(in: curriculum)
        let earned = subs.reduce(0) { $0 + stars(for: $1.id) }
        return (earned, subs.count * 3)
    }

    static func load(from raw: String) -> StarProgressStore {
        guard !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(StarProgressStore.self, from: data) else {
            return StarProgressStore()
        }
        return decoded
    }

    func encoded() -> String {
        guard let data = try? JSONEncoder().encode(self),
              let text = String(data: data, encoding: .utf8) else {
            return ""
        }
        return text
    }
}

struct HeartsState: Codable, Equatable {
    static let maxFreeHearts = 5
    static let regenIntervalSeconds: TimeInterval = 3 * 3600
    static let storageKey = "guitar.hearts.v1"

    var hearts: Int = Self.maxFreeHearts
    var isSubscriber: Bool = false
    var subscriptionPlan: String? = nil
    var lastRegenAnchor: TimeInterval? = nil

    mutating func refreshRegeneration(now: TimeInterval) {
        if isSubscriber {
            hearts = Self.maxFreeHearts
            lastRegenAnchor = nil
            return
        }
        if hearts >= Self.maxFreeHearts {
            hearts = Self.maxFreeHearts
            lastRegenAnchor = nil
            return
        }
        guard let anchor = lastRegenAnchor else {
            lastRegenAnchor = now
            return
        }
        let elapsed = max(0, now - anchor)
        let gained = Int(elapsed / Self.regenIntervalSeconds)
        if gained > 0 {
            hearts = min(Self.maxFreeHearts, hearts + gained)
            if hearts >= Self.maxFreeHearts {
                lastRegenAnchor = nil
            } else {
                lastRegenAnchor = anchor + Double(gained) * Self.regenIntervalSeconds
            }
        }
    }

    func canStartLesson(now: TimeInterval) -> Bool {
        if isSubscriber { return true }
        var copy = self
        copy.refreshRegeneration(now: now)
        return copy.hearts > 0
    }

    mutating func consumeHeart(now: TimeInterval) -> Bool {
        if isSubscriber { return true }
        refreshRegeneration(now: now)
        if hearts <= 0 {
            if lastRegenAnchor == nil {
                lastRegenAnchor = now
            }
            return false
        }
        hearts -= 1
        if lastRegenAnchor == nil {
            lastRegenAnchor = now
        }
        return true
    }

    mutating func refillFull() {
        hearts = Self.maxFreeHearts
        lastRegenAnchor = nil
    }

    mutating func activatePro(plan: String) {
        isSubscriber = true
        subscriptionPlan = plan
        hearts = Self.maxFreeHearts
        lastRegenAnchor = nil
    }

    mutating func deactivateProForTesting() {
        isSubscriber = false
        subscriptionPlan = nil
        hearts = Self.maxFreeHearts
        lastRegenAnchor = nil
    }

    func nextHeartCountdownText(now: TimeInterval) -> String? {
        if isSubscriber || hearts >= Self.maxFreeHearts { return nil }
        var copy = self
        copy.refreshRegeneration(now: now)
        if copy.hearts >= Self.maxFreeHearts { return nil }
        let anchor = copy.lastRegenAnchor ?? now
        let elapsed = max(0, now - anchor)
        let remaining = max(1, Int((Self.regenIntervalSeconds - elapsed).rounded(.up)))
        let h = remaining / 3600
        let m = (remaining % 3600) / 60
        let s = remaining % 60
        return String(format: "%02d:%02d:%02d", h, m, s)
    }

    static func load(from raw: String) -> HeartsState {
        guard !raw.isEmpty,
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(HeartsState.self, from: data) else {
            return HeartsState()
        }
        return decoded
    }

    func encoded() -> String {
        guard let data = try? JSONEncoder().encode(self),
              let text = String(data: data, encoding: .utf8) else {
            return ""
        }
        return text
    }
}

enum CourseProgression {
    private struct Blueprint {
        let tier: DifficultyTier
        let title: String
        let subtitle: String
        let handTitle: String
        let chords: [String]
        let handLessonID: String?
        let itemIDs: [String]
        let reviewIDs: [String]
    }

    private static let blueprintsByUnit: [String: [Blueprint]] = [
        "notes": [
            Blueprint(
                tier: .beginner,
                title: "Làm quen 6 dây buông",
                subtitle: "Tên dây E–A–D–G–B–e & gảy đều tay phải",
                handTitle: "Tư thế ôm đàn & 6 dây buông",
                chords: [],
                handLessonID: "open-strings-01",
                itemIDs: ["th-strings", "q-string-names", "open-strings-01"],
                reviewIDs: ["q-string-names", "open-strings-01"]
            ),
            Blueprint(
                tier: .beginner,
                title: "Chuyển 6 dây nhịp đều",
                subtitle: "Giữ phách ổn định khi đổi dây liên tiếp",
                handTitle: "Giữ tay trái thả lỏng & đổi dây",
                chords: [],
                handLessonID: "open-strings-02",
                itemIDs: ["th-thumb-neck", "open-strings-02"],
                reviewIDs: ["open-strings-01", "q-string-names"]
            ),
            Blueprint(
                tier: .beginner,
                title: "Luyện 4 ngón 1–2–3–4",
                subtitle: "Đặt đầu ngón vuông góc sát thanh phím",
                handTitle: "Mô phỏng 4 ngón phím 1–2–3–4",
                chords: [],
                handLessonID: "fret-1234",
                itemIDs: ["th-arch-no-mute", "th-frets", "fret-1234"],
                reviewIDs: ["open-strings-01", "open-strings-02"]
            ),
            Blueprint(
                tier: .beginner,
                title: "Nốt trên dây 1 & 2",
                subtitle: "Đọc & bấm các nốt tự nhiên phím 0–3",
                handTitle: "Đặt ngón trên dây 1 & dây 2",
                chords: [],
                handLessonID: "notes-s1",
                itemIDs: ["q-notes-s12", "notes-s1", "notes-s2"],
                reviewIDs: ["fret-1234", "q-string-names"]
            ),
            Blueprint(
                tier: .elementary,
                title: "Bản đồ nốt phím 1–3",
                subtitle: "Phản xạ nhanh nốt dây 3–4 & cần đàn",
                handTitle: "Ôn vị trí nốt trên 4 dây đầu",
                chords: ["Am", "C"],
                handLessonID: "notes-s2",
                itemIDs: ["q-notes-s34", "q-find-notes"],
                reviewIDs: ["q-notes-s12", "notes-s1", "fret-1234"]
            ),
        ],
        "chords": [
            Blueprint(
                tier: .beginner,
                title: "Hợp âm 2 ngón Em & Am",
                subtitle: "Đọc sơ đồ & đặt ngón tay 3D chính xác",
                handTitle: "Mô phỏng 3D hợp âm Em & Am",
                chords: ["Em", "Am"],
                handLessonID: "chords-em-am",
                itemIDs: ["th-chord-diagram", "q-chords-1", "chords-em-am"],
                reviewIDs: ["open-strings-01", "q-string-names"]
            ),
            Blueprint(
                tier: .beginner,
                title: "Quạt nhịp 4/4 với Em – Am",
                subtitle: "Chuyển tay đúng phách 1 không bị trễ",
                handTitle: "Chuyển nhanh Em ↔ Am",
                chords: ["Em", "Am"],
                handLessonID: "strum-em-am-quarters",
                itemIDs: ["th-strum-wrist", "strum-em-am-quarters"],
                reviewIDs: ["chords-em-am", "q-chords-1"]
            ),
            Blueprint(
                tier: .elementary,
                title: "Bộ hợp âm mở C – G – D",
                subtitle: "3 hợp âm phổ biến nhất cho đệm hát",
                handTitle: "Mô phỏng 3D hợp âm C, G & D",
                chords: ["C", "G", "D"],
                handLessonID: "strum-g-d-em-c",
                itemIDs: ["q-chords-2", "strum-c-g", "strum-g-d-em-c"],
                reviewIDs: ["chords-em-am", "strum-em-am-quarters"]
            ),
            Blueprint(
                tier: .elementary,
                title: "Bí quyết Ngón trụ C–Am–Dm–G7",
                subtitle: "Giữ ngón trỏ làm trụ đổi hợp âm nhanh gấp đôi",
                handTitle: "Ngón trụ giữ nguyên khi đổi C ↔ Am ↔ G7",
                chords: ["C", "Am", "Dm", "G7"],
                handLessonID: "chords-anchor-c-am-dm-g7",
                itemIDs: ["th-anchor-fingers", "chords-anchor-c-am-dm-g7", "q-capo-anchor"],
                reviewIDs: ["strum-c-g", "q-chords-2"]
            ),
            Blueprint(
                tier: .elementary,
                title: "Vòng hợp âm Am – Dm – E",
                subtitle: "Mở rộng sang thế tay Am, Dm, E & A",
                handTitle: "Thế tay hợp âm Am, Dm & E",
                chords: ["Am", "Dm", "E"],
                handLessonID: "strum-am-dm-e",
                itemIDs: ["q-chords-3", "q-chords-4", "strum-am-dm-e"],
                reviewIDs: ["q-chords-2", "strum-g-d-em-c"]
            ),
            Blueprint(
                tier: .advanced,
                title: "Bước đầu Hợp âm chặn F",
                subtitle: "Xoay nhẹ ngón trỏ chặn đều 6 dây",
                handTitle: "Kỹ thuật chặn ngón trỏ hợp âm F",
                chords: ["F·chặn", "F"],
                handLessonID: "strum-f-barre",
                itemIDs: ["th-barre", "strum-f-barre"],
                reviewIDs: ["q-chords-3", "strum-am-dm-e"]
            ),
        ],
        "strum-styles": [
            Blueprint(
                tier: .elementary,
                title: "Điệu Pop & Ballad 4/4",
                subtitle: "Quạt D–DU–UDU đều tay cho bài hát hiện đại",
                handTitle: "Thế tay vòng G – D – Em – C",
                chords: ["G", "D", "Em", "C"],
                handLessonID: "strum-style-pop",
                itemIDs: ["th-strum-pop-ballad", "strum-style-pop", "strum-style-ballad"],
                reviewIDs: ["strum-g-d-em-c", "q-chords-2"]
            ),
            Blueprint(
                tier: .elementary,
                title: "Điệu Quạt Countdown Tết Tây",
                subtitle: "Quạt Pop G–D–Em–C sôi động đêm đếm ngược Năm Mới",
                handTitle: "Vòng hợp âm Countdown G – D – Em – C",
                chords: ["G", "D", "Em", "C"],
                handLessonID: "strum-newyear-countdown",
                itemIDs: ["strum-newyear-countdown"],
                reviewIDs: ["strum-style-pop", "strum-g-d-em-c"]
            ),
            Blueprint(
                tier: .elementary,
                title: "Kẹp Capo & Quạt Nhạc Tết",
                subtitle: "Nâng tông theo giọng hát & quạt hội xuân rộn ràng",
                handTitle: "Kẹp Capo & vòng C – G – Am – F đón Xuân",
                chords: ["C", "G", "Am", "F"],
                handLessonID: "strum-tet-festival",
                itemIDs: ["th-capo-transpose", "strum-tet-festival"],
                reviewIDs: ["strum-newyear-countdown", "chords-anchor-c-am-dm-g7"]
            ),
            Blueprint(
                tier: .elementary,
                title: "Slow Rock 6/8 & Valse 3/4",
                subtitle: "Nhấn phách bass đầu ô nhịp 3/4 và 6/8",
                handTitle: "Chuyển hợp âm C – Am – F – G",
                chords: ["C", "Am", "F", "G"],
                handLessonID: "strum-style-valse",
                itemIDs: ["strum-style-slow-rock", "th-strum-valse-bolero", "strum-style-valse"],
                reviewIDs: ["strum-style-pop", "strum-style-ballad"]
            ),
            Blueprint(
                tier: .intermediate,
                title: "Điệu Bolero Trữ Tình",
                subtitle: "Bass dẫn kết hợp luyến xuống-lên đặc trưng",
                handTitle: "Thế tay vòng Am – Dm – E7",
                chords: ["Am", "Dm", "E7"],
                handLessonID: "strum-style-bolero",
                itemIDs: ["strum-style-bolero"],
                reviewIDs: ["strum-style-valse", "strum-am-dm-e"]
            ),
            Blueprint(
                tier: .intermediate,
                title: "Reggae & Bossa Nova",
                subtitle: "Quạt phách nghịch & móc dây p+ima",
                handTitle: "Hợp âm ngắt tiếng Reggae & Bossa",
                chords: ["Am", "Dm", "G", "C"],
                handLessonID: "strum-style-reggae",
                itemIDs: ["th-strum-reggae-bossa", "strum-style-reggae", "strum-style-bossa-nova"],
                reviewIDs: ["strum-style-bolero", "strum-style-pop"]
            ),
            Blueprint(
                tier: .intermediate,
                title: "Rumba & Flamenco Rasgueado",
                subtitle: "Tiết tấu 16 Tây Ban Nha & bung ngón nhanh",
                handTitle: "Vòng hợp âm Tây Ban Nha Am–G–F–E",
                chords: ["Am", "G", "F", "E"],
                handLessonID: "strum-style-rumba",
                itemIDs: ["th-strum-latin-flamenco", "strum-style-rumba", "strum-style-flamenco"],
                reviewIDs: ["strum-style-bossa-nova", "strum-style-bolero"]
            ),
        ],
        "fingerstyle": [
            Blueprint(
                tier: .intermediate,
                title: "Rải dây p–i–m–a căn bản",
                subtitle: "Kỹ thuật móc dây tirando & ép dây apoyando",
                handTitle: "Thế tay rải dây p–i–m–a",
                chords: ["Em", "C", "G"],
                handLessonID: "fingerstyle-pima",
                itemIDs: ["th-pima", "fingerstyle-pima", "th-classical-stroke"],
                reviewIDs: ["chords-em-am", "open-strings-02"]
            ),
            Blueprint(
                tier: .intermediate,
                title: "Arpeggio C–Am–G–Em & Canon",
                subtitle: "Chuyển hợp âm mượt trong tiếng đàn rải",
                handTitle: "Đặt ngón rải C, Am, G, Em",
                chords: ["C", "Am", "G", "Em"],
                handLessonID: "fs-arpeggio-c-am-g-em",
                itemIDs: ["fs-arpeggio-c-am-g-em", "song-pachelbel-canon"],
                reviewIDs: ["fingerstyle-pima", "strum-c-g"]
            ),
            Blueprint(
                tier: .intermediate,
                title: "Ngũ cung & Dân ca Quan họ",
                subtitle: "Gảy mềm mại Bèo Dạt Mây Trôi & Cây Trúc Xinh",
                handTitle: "Thế tay ngũ cung C–Am–F–G dân ca Việt",
                chords: ["C", "Am", "F", "G"],
                handLessonID: "song-beo-dat-may-troi",
                itemIDs: ["fs-vn-pentatonic", "song-beo-dat-may-troi", "song-cay-truc-xinh"],
                reviewIDs: ["fs-arpeggio-c-am-g-em", "fingerstyle-pima"]
            ),
            Blueprint(
                tier: .intermediate,
                title: "Bass giai điệu & Travis Picking",
                subtitle: "Ngón cái p giữ bass luân phiên đều đặn",
                handTitle: "Hợp âm Travis Picking C & G",
                chords: ["C", "G"],
                handLessonID: "fs-travis-c-g",
                itemIDs: ["fingerstyle-bass-melody", "th-travis", "fs-travis-c-g"],
                reviewIDs: ["fs-arpeggio-c-am-g-em", "song-pachelbel-canon"]
            ),
            Blueprint(
                tier: .intermediate,
                title: "Folk & Ballad cổ điển",
                subtitle: "House of the Rising Sun, Greensleeves & Scarborough Fair",
                handTitle: "Thế tay rải Am–C–D–F",
                chords: ["Am", "C", "D", "F"],
                handLessonID: "song-rising-sun",
                itemIDs: ["song-rising-sun", "song-greensleeves", "song-scarborough-fair"],
                reviewIDs: ["fs-travis-c-g", "q-chords-3"]
            ),
            Blueprint(
                tier: .advanced,
                title: "Bach & Beethoven kinh điển",
                subtitle: "Londonderry Air, Minuet in G & Für Elise",
                handTitle: "Thế tay giai điệu cổ điển",
                chords: ["Am", "G", "C", "E7"],
                handLessonID: "song-fur-elise",
                itemIDs: ["song-londonderry-air", "song-minuet-in-g", "song-fur-elise"],
                reviewIDs: ["song-greensleeves", "song-scarborough-fair"]
            ),
            Blueprint(
                tier: .advanced,
                title: "Tárrega & Romance Tây Ban Nha",
                subtitle: "Lágrima, Adelita & khúc Romance bất hủ",
                handTitle: "Thế tay Lágrima & Adelita",
                chords: ["G", "Em", "B7"],
                handLessonID: "song-lagrima",
                itemIDs: ["song-lagrima", "song-adelita", "song-romance-intro"],
                reviewIDs: ["song-minuet-in-g", "song-fur-elise"]
            ),
        ],
        "reading": [
            Blueprint(
                tier: .intermediate,
                title: "Đọc Tab 6 dây Guitar",
                subtitle: "Hiểu 6 dòng dây & vị trí phím trên cần đàn",
                handTitle: "Đối chiếu Tab trên bàn tay 3D",
                chords: [],
                handLessonID: "fret-1234",
                itemIDs: ["th-tab", "q-tab-1"],
                reviewIDs: ["q-string-names", "q-notes-s12"]
            ),
            Blueprint(
                tier: .intermediate,
                title: "Trường độ & Đếm nhịp",
                subtitle: "Nốt tròn, trắng, đen, đơn & giữ nhịp đều",
                handTitle: "Giữ nhịp quạt 4 phách",
                chords: ["Em", "Am"],
                handLessonID: "strum-em-am-quarters",
                itemIDs: ["th-rhythm", "q-rhythm-1"],
                reviewIDs: ["q-tab-1", "strum-em-am-quarters"]
            ),
            Blueprint(
                tier: .advanced,
                title: "Khuông nhạc & Khóa Sol",
                subtitle: "Đọc nốt trên 5 dòng kẻ & chuyển sang Tab",
                handTitle: "Vị trí nốt khuông nhạc phím 0–3",
                chords: [],
                handLessonID: "notes-s1",
                itemIDs: ["th-staff", "q-staff-1", "q-staff-tab"],
                reviewIDs: ["q-notes-s34", "q-rhythm-1"]
            ),
            Blueprint(
                tier: .advanced,
                title: "Tổng hợp Đọc nhạc nâng cao",
                subtitle: "Phối hợp Tab, cao độ, nhịp & hợp âm",
                handTitle: "Ôn lại nốt & hợp âm tổng hợp",
                chords: ["C", "G", "D", "Am"],
                handLessonID: "song-ode-to-joy",
                itemIDs: ["q-final-mix"],
                reviewIDs: ["q-staff-1", "q-staff-tab", "q-rhythm-1"]
            ),
        ],
        "songs": [
            Blueprint(
                tier: .elementary,
                title: "Đêm Giao Thừa Tết Tây & Năm Mới",
                subtitle: "Auld Lang Syne, Hành Khúc Năm Mới Radetzky & Pháo Hoa Giao Thừa",
                handTitle: "Thế tay giai điệu Giao Thừa Tết Tây",
                chords: ["C", "G", "D", "Am"],
                handLessonID: "song-radetzky-new-year",
                itemIDs: ["song-auld-lang-syne", "song-radetzky-new-year", "song-handel-fireworks"],
                reviewIDs: ["strum-newyear-countdown", "notes-s1"]
            ),
            Blueprint(
                tier: .elementary,
                title: "Dân ca Quan họ & Bắc Bộ",
                subtitle: "Bèo Dạt Mây Trôi, Trống Cơm & Cây Trúc Xinh",
                handTitle: "Thế tay ngũ cung Dân ca Bắc Bộ",
                chords: ["C", "Am", "Dm", "G"],
                handLessonID: "song-beo-dat-may-troi",
                itemIDs: ["song-beo-dat-may-troi", "song-trong-com", "song-cay-truc-xinh"],
                reviewIDs: ["fs-vn-pentatonic", "chords-anchor-c-am-dm-g7"]
            ),
            Blueprint(
                tier: .elementary,
                title: "Dân ca Nam Bộ & Hội Xuân",
                subtitle: "Lý Cây Bông, Lý Ngựa Ô & Khúc Hội Xuân",
                handTitle: "Thế tay rộn ràng Dân ca & Khúc Hội Xuân",
                chords: ["C", "G", "Am", "F"],
                handLessonID: "song-tet-hoi-xuan",
                itemIDs: ["song-ly-cay-bong", "song-ly-ngua-o", "song-tet-hoi-xuan"],
                reviewIDs: ["strum-tet-festival", "song-beo-dat-may-troi"]
            ),
            Blueprint(
                tier: .elementary,
                title: "Giai điệu nhập môn",
                subtitle: "Ode to Joy, Twinkle & Jingle Bells",
                handTitle: "Đặt tay giai điệu đơn giản phím 0–3",
                chords: ["C", "G"],
                handLessonID: "song-ode-to-joy",
                itemIDs: ["song-ode-to-joy", "song-twinkle", "song-jingle-bells"],
                reviewIDs: ["notes-s1", "notes-s2"]
            ),
            Blueprint(
                tier: .elementary,
                title: "Ca khúc lễ hội & Vũ khúc Xuân",
                subtitle: "The First Noel, Happy Birthday & Valse Strauss",
                handTitle: "Vị trí ngón tay thế bấm đầu & nhịp 3/4",
                chords: ["G", "C", "D"],
                handLessonID: "song-first-noel",
                itemIDs: ["song-first-noel", "song-happy-birthday", "song-strauss-spring-waltz"],
                reviewIDs: ["song-auld-lang-syne", "song-ode-to-joy"]
            ),
            Blueprint(
                tier: .elementary,
                title: "Ballad dịu êm & Thánh ca",
                subtitle: "Brahms' Lullaby, Amazing Grace & Silent Night",
                handTitle: "Đệm & rải hợp âm G – C – D – A7",
                chords: ["G", "C", "D", "A7"],
                handLessonID: "song-amazing-grace",
                itemIDs: ["song-brahms-lullaby", "song-amazing-grace", "song-silent-night"],
                reviewIDs: ["song-first-noel", "q-chords-2"]
            ),
            Blueprint(
                tier: .intermediate,
                title: "Canon & Dân ca Folk Mỹ",
                subtitle: "Canon in D & House of the Rising Sun",
                handTitle: "Arpeggio Canon & Am–C–D–F",
                chords: ["Am", "C", "D", "F"],
                handLessonID: "song-rising-sun",
                itemIDs: ["song-pachelbel-canon", "song-rising-sun"],
                reviewIDs: ["song-silent-night", "fs-arpeggio-c-am-g-em"]
            ),
            Blueprint(
                tier: .intermediate,
                title: "Dân ca Anh & Ireland",
                subtitle: "Greensleeves, Scarborough Fair & Londonderry Air",
                handTitle: "Thế tay dân ca cổ điển",
                chords: ["Am", "G", "C", "Em"],
                handLessonID: "song-greensleeves",
                itemIDs: ["song-greensleeves", "song-scarborough-fair", "song-londonderry-air"],
                reviewIDs: ["song-pachelbel-canon", "song-rising-sun"]
            ),
            Blueprint(
                tier: .advanced,
                title: "Kiệt tác Vivaldi, Bach & Beethoven",
                subtitle: "Mùa Xuân Vivaldi, Minuet in G & Für Elise",
                handTitle: "Thế bấm Vivaldi, Minuet in G & Für Elise",
                chords: ["G", "D", "Am", "E7"],
                handLessonID: "song-fur-elise",
                itemIDs: ["song-vivaldi-spring", "song-minuet-in-g", "song-fur-elise"],
                reviewIDs: ["song-greensleeves", "song-londonderry-air"]
            ),
            Blueprint(
                tier: .advanced,
                title: "Guitar cổ điển Tây Ban Nha",
                subtitle: "Lágrima, Adelita & Romance",
                handTitle: "Thế tay cổ điển Tây Ban Nha",
                chords: ["Em", "B7", "G"],
                handLessonID: "song-lagrima",
                itemIDs: ["song-lagrima", "song-adelita", "song-romance-intro"],
                reviewIDs: ["song-minuet-in-g", "song-fur-elise"]
            ),
        ],
        "lead-barre": [
            Blueprint(
                tier: .advanced,
                title: "Chinh phục F chặn",
                subtitle: "Vòng Pop F·chặn – C – Am – G chắc tiếng",
                handTitle: "Đặt ngón chặn phím 1 với F·chặn",
                chords: ["F·chặn", "C", "Am", "G"],
                handLessonID: "barre-f-c-am-g",
                itemIDs: ["th-barre-power", "barre-f-c-am-g"],
                reviewIDs: ["strum-f-barre", "q-chords-3"]
            ),
            Blueprint(
                tier: .advanced,
                title: "Bm phím 2 & Hợp âm mở rộng",
                subtitle: "Làm chủ Bm, F#m, B7 & Cadd9",
                handTitle: "Thế bấm Bm, F#m, B7 & Cadd9",
                chords: ["Bm", "F#m", "B7", "Cadd9"],
                handLessonID: "barre-bm-g-d-a",
                itemIDs: ["barre-bm-g-d-a", "q-barre-lead"],
                reviewIDs: ["barre-f-c-am-g", "strum-f-barre"]
            ),
            Blueprint(
                tier: .advanced,
                title: "Âm giai C Trưởng & Am Pentatonic",
                subtitle: "Di chuyển ngón linh hoạt ở hộp phím 5",
                handTitle: "Đặt tay hộp phím 5 Am Pentatonic",
                chords: ["Am", "C"],
                handLessonID: "scale-am-pentatonic",
                itemIDs: ["th-pentatonic-box", "scale-am-pentatonic", "scale-c-major-open"],
                reviewIDs: ["fret-1234", "q-barre-lead"]
            ),
            Blueprint(
                tier: .advanced,
                title: "Riff Blues & Solo Pentatonic",
                subtitle: "Câu solo kết hợp nốt blue & bass A",
                handTitle: "Thế tay Solo Blues phím 5–8",
                chords: ["Am", "D", "E7"],
                handLessonID: "lead-blues-riff",
                itemIDs: ["lead-blues-riff"],
                reviewIDs: ["scale-am-pentatonic", "scale-c-major-open", "barre-bm-g-d-a"]
            ),
        ],
    ]

    static func subLessons(for unit: CourseUnit, in curriculum: Curriculum) -> [SubLesson] {
        if let blueprints = blueprintsByUnit[unit.id] {
            var result: [SubLesson] = []
            var covered = Set<String>()
            for (offset, bp) in blueprints.enumerated() {
                let resolvedItems = bp.itemIDs.filter { curriculum.item($0) != nil }
                guard !resolvedItems.isEmpty else { continue }
                resolvedItems.forEach { covered.insert($0) }
                let reviewItems = bp.reviewIDs.filter { curriculum.item($0) != nil }
                let exercises = buildExercises(
                    handTitle: bp.handTitle,
                    chords: bp.chords,
                    handLessonID: bp.handLessonID,
                    itemIDs: resolvedItems,
                    reviewIDs: reviewItems,
                    in: curriculum
                )
                let coverItem = resolvedItems.last.flatMap { curriculum.item($0) }
                let coverSpec = coverItem.map { LessonArtwork.coverSpec(forItem: $0) }
                    ?? LessonArtwork.coverSpec(forUnit: unit.id)
                result.append(SubLesson(
                    id: "sub-\(unit.id)-\(offset + 1)",
                    unitID: unit.id,
                    indexInUnit: offset + 1,
                    tier: bp.tier,
                    title: bp.title,
                    subtitle: bp.subtitle,
                    coverSpec: coverSpec,
                    primaryItemIDs: resolvedItems,
                    exercises: exercises
                ))
            }
            let leftover = unit.items.filter { curriculum.item($0) != nil && !covered.contains($0) }
            if !leftover.isEmpty {
                let extra = buildFallbackSubLesson(
                    unitID: unit.id,
                    index: result.count + 1,
                    tier: DifficultyTier.tier(forUnitID: unit.id),
                    itemIDs: leftover,
                    priorReview: Array(covered.prefix(2)),
                    in: curriculum
                )
                result.append(extra)
            }
            return result
        }

        // Generic fallback grouping into 4+ SubLessons for any future unit
        let chunks = chunkItems(unit.items.filter { curriculum.item($0) != nil }, targetCount: 4)
        var built: [SubLesson] = []
        var earlier: [String] = []
        for (idx, chunk) in chunks.enumerated() {
            let sub = buildFallbackSubLesson(
                unitID: unit.id,
                index: idx + 1,
                tier: DifficultyTier.tier(forUnitID: unit.id),
                itemIDs: chunk,
                priorReview: earlier.isEmpty ? ["open-strings-01", "q-string-names"] : Array(earlier.suffix(2)),
                in: curriculum
            )
            built.append(sub)
            earlier.append(contentsOf: chunk)
        }
        return built
    }

    static func allSubLessons(in curriculum: Curriculum) -> [SubLesson] {
        curriculum.units.flatMap { subLessons(for: $0, in: curriculum) }
    }

    static func subLesson(id: String, in curriculum: Curriculum) -> SubLesson? {
        allSubLessons(in: curriculum).first { $0.id == id }
    }

    private static func buildExercises(
        handTitle: String,
        chords: [String],
        handLessonID: String?,
        itemIDs: [String],
        reviewIDs: [String],
        in curriculum: Curriculum
    ) -> [SubExercise] {
        var list: [SubExercise] = [
            .hand3D(title: handTitle, chordNames: chords, lessonID: handLessonID),
        ]
        for id in itemIDs {
            guard let item = curriculum.item(id) else { continue }
            switch item {
            case .theory:
                list.append(.theory(cardID: id))
            case .drill:
                list.append(.drill(drillID: id))
            case .lesson:
                list.append(.practice(lessonID: id))
            }
        }
        // Keep spacedReview at the end and cap total steps at 5 (trimming trailing extras only if needed so lead item is preserved)
        while list.count >= 5 {
            if let extraIdx = list.dropFirst().lastIndex(where: {
                if case .theory = $0 { return true }
                return false
            }) {
                list.remove(at: extraIdx)
            } else {
                list.removeLast()
            }
        }
        let fallbackReviews = reviewIDs.isEmpty ? ["open-strings-01", "q-string-names"].filter { curriculum.item($0) != nil } : reviewIDs
        list.append(.spacedReview(reviewItemIDs: fallbackReviews, currentItemIDs: itemIDs))
        return list
    }

    private static func buildFallbackSubLesson(
        unitID: String,
        index: Int,
        tier: DifficultyTier,
        itemIDs: [String],
        priorReview: [String],
        in curriculum: Curriculum
    ) -> SubLesson {
        let firstTitle = itemIDs.first.flatMap { curriculum.item($0)?.title } ?? "Bài \(index)"
        let chords = itemIDs.compactMap { curriculum.lesson($0) }
            .flatMap { $0.events.compactMap(\.chord) }
        var uniqueChords: [String] = []
        for c in chords where !uniqueChords.contains(c) {
            uniqueChords.append(c)
        }
        let handLesson = itemIDs.first { curriculum.lesson($0) != nil }
        let exercises = buildExercises(
            handTitle: "Thế tay 3D: \(firstTitle)",
            chords: Array(uniqueChords.prefix(4)),
            handLessonID: handLesson,
            itemIDs: itemIDs,
            reviewIDs: priorReview.filter { curriculum.item($0) != nil },
            in: curriculum
        )
        let coverSpec = itemIDs.first.flatMap { curriculum.item($0) }.map { LessonArtwork.coverSpec(forItem: $0) }
            ?? LessonArtwork.coverSpec(forUnit: unitID)
        return SubLesson(
            id: "sub-\(unitID)-\(index)",
            unitID: unitID,
            indexInUnit: index,
            tier: tier,
            title: firstTitle,
            subtitle: "\(exercises.count) bước học & ôn tập",
            coverSpec: coverSpec,
            primaryItemIDs: itemIDs,
            exercises: exercises
        )
    }

    private static func chunkItems(_ items: [String], targetCount: Int) -> [[String]] {
        guard !items.isEmpty else { return [] }
        let groups = max(1, min(targetCount, items.count))
        let base = items.count / groups
        let rem = items.count % groups
        var out: [[String]] = []
        var cursor = 0
        for g in 0..<groups {
            let size = base + (g < rem ? 1 : 0)
            out.append(Array(items[cursor..<(cursor + size)]))
            cursor += size
        }
        return out
    }
}
