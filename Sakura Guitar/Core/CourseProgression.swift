import Foundation

private func localizedCourseProgressionText(_ vietnamese: String, _ english: String) -> String {
    Locale.preferredLanguages.first?.lowercased().hasPrefix("vi") == true
        ? vietnamese
        : english
}

enum DifficultyTier: Int, CaseIterable, Codable, Hashable, Identifiable {
    case beginner = 0
    case elementary = 1
    case intermediate = 2
    case advanced = 3

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .beginner: localizedCourseProgressionText("Cấp 1 · Nhập môn", "Level 1 · First steps")
        case .elementary: localizedCourseProgressionText("Cấp 2 · Cơ bản", "Level 2 · Basics")
        case .intermediate: localizedCourseProgressionText("Cấp 3 · Trung cấp", "Level 3 · Intermediate")
        case .advanced: localizedCourseProgressionText("Cấp 4 · Nâng cao", "Level 4 · Advanced")
        }
    }

    var shortTitle: String {
        localizedCourseProgressionText("Cấp \(rawValue + 1)", "Level \(rawValue + 1)")
    }

    var subtitle: String {
        switch self {
        case .beginner: localizedCourseProgressionText("Làm quen đàn, chỉnh dây & hợp âm 2 ngón", "Get to know your guitar, tune it and try two-finger chords")
        case .elementary: localizedCourseProgressionText("Hợp âm mở C–G–D & nhịp quạt đầu tiên", "Open C, G and D chords and your first strum")
        case .intermediate: localizedCourseProgressionText("Fingerstyle p–i–m–a, điệu quạt & bài hát", "Fingerpicking, strumming and songs")
        case .advanced: localizedCourseProgressionText("Hợp âm chặn F/Bm, Đọc Tab/Sheet & Solo Lead", "F and Bm barre chords, TAB, notation and lead guitar")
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
        case .hand3D: localizedCourseProgressionText("Tay 3D", "3D hand")
        case .theory: localizedCourseProgressionText("Ghi nhớ", "Remember")
        case .drill: localizedCourseProgressionText("Kiểm tra", "Quiz")
        case .practice: localizedCourseProgressionText("Chơi đàn", "Play guitar")
        case .spacedReview: localizedCourseProgressionText("Ôn bài cũ", "Review")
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

enum SakuraProCatalog {
    static let monthlyID = "sakura_guitar_pro_monthly"
    static let yearlyID = "sakura_guitar_pro_yearly"
    static let allProductIDs: [String] = [monthlyID, yearlyID]

    static let referenceMonthlyVND = 29_000.0
    static let referenceYearlyVND = 290_000.0
    static let referenceMonthlyPriceText = "29.000₫ / tháng"
    static let referenceYearlyPriceText = "290.000₫ / năm"

    static let manageSubscriptionsURLString = "https://apps.apple.com/account/subscriptions"
    static let privacyPolicyURLString = "https://loc169434-design.github.io/piano-for-free-privacy/"

    static func productID(forPlanKey key: String) -> String {
        switch key {
        case "month", "monthly", monthlyID:
            return monthlyID
        default:
            return yearlyID
        }
    }

    static func planKey(forProductID id: String) -> String {
        switch id {
        case monthlyID:
            return "month"
        default:
            return "year"
        }
    }

    static func computeYearlySavingsPercent(
        monthlyAmount: Double = referenceMonthlyVND,
        yearlyAmount: Double = referenceYearlyVND
    ) -> Int {
        let fullAnnual = monthlyAmount * 12.0
        guard fullAnnual > 0, yearlyAmount > 0, yearlyAmount < fullAnnual else { return 17 }
        let pct = Int((((fullAnnual - yearlyAmount) / fullAnnual) * 100.0).rounded())
        return max(1, min(90, pct))
    }
}

struct HeartsState: Codable, Equatable {
    static let maxFreeHearts = 5
    static let regenInterval: TimeInterval = 30 * 60
    static let regenIntervalSeconds: TimeInterval = regenInterval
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
        if now < anchor {
            // Clamp regeneration anchor if device clock rolled backwards.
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

    /// Awards +1 heart (up to `maxFreeHearts = 5`) when a free learner completes a drill or theory item.
    /// Preserves ongoing refill timer progress when still below 5 hearts, and clears anchor at 5/5.
    @discardableResult
    mutating func earnHeart(now: TimeInterval = Date().timeIntervalSince1970) -> Bool {
        if isSubscriber { return false }
        refreshRegeneration(now: now)
        guard hearts < Self.maxFreeHearts else { return false }
        hearts = min(Self.maxFreeHearts, hearts + 1)
        if hearts >= Self.maxFreeHearts {
            lastRegenAnchor = nil
        } else if lastRegenAnchor == nil {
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
        if h > 0 {
            return String(format: "%02d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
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

/// Tracks daily free OMR photo/PDF TAB scan usage (`freeDailyLimit = 3` per calendar day).
/// Clock-rollback safe (resets only when calendar date advances forward) and unlimited for Pro subscribers.
/// Usage is recorded ONLY after a successful scan so errors or cancellations never consume allowance.
final class TabScanQuotaStore {
    static let freeDailyLimit = 3
    static let dateKey = "guitar.tabScanQuota.date.v1"
    static let countKey = "guitar.tabScanQuota.count.v1"

    private let defaults: UserDefaults
    private let timeZone: TimeZone
    private let nowProvider: () -> Date

    init(
        defaults: UserDefaults = .standard,
        timeZone: TimeZone = .current,
        nowProvider: @escaping () -> Date = { Date() }
    ) {
        self.defaults = defaults
        self.timeZone = timeZone
        self.nowProvider = nowProvider
    }

    func dayStamp(for date: Date) -> String {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        let comps = gregorian.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 1970
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        return String(format: "%04d-%02d-%02d", y, m, d)
    }

    func usedToday(now: Date? = nil) -> Int {
        let today = dayStamp(for: now ?? nowProvider())
        guard let storedDate = defaults.string(forKey: Self.dateKey),
              Self.isValidDayStamp(storedDate) else {
            return 0
        }
        let storedCount = max(0, defaults.integer(forKey: Self.countKey))
        // Reset only when calendar advances strictly forward; clock rollback preserves count.
        return today > storedDate ? 0 : storedCount
    }

    func remaining(isPro: Bool, now: Date? = nil) -> Int {
        if isPro { return Int.max }
        return max(0, Self.freeDailyLimit - usedToday(now: now))
    }

    func canScan(isPro: Bool, now: Date? = nil) -> Bool {
        isPro || remaining(isPro: false, now: now) > 0
    }

    @discardableResult
    func recordSuccessfulScan(isPro: Bool = false, now: Date? = nil) -> Int {
        if isPro { return usedToday(now: now) }
        let currentNow = now ?? nowProvider()
        let today = dayStamp(for: currentNow)
        let next = usedToday(now: currentNow) + 1
        let existingDate = defaults.string(forKey: Self.dateKey)
        let dateToSave: String
        if let existingDate, Self.isValidDayStamp(existingDate), today < existingDate {
            dateToSave = existingDate
        } else {
            dateToSave = today
        }
        defaults.set(dateToSave, forKey: Self.dateKey)
        defaults.set(next, forKey: Self.countKey)
        return next
    }

    func resetForTesting() {
        defaults.removeObject(forKey: Self.dateKey)
        defaults.removeObject(forKey: Self.countKey)
    }

    private static func isValidDayStamp(_ text: String) -> Bool {
        let bytes = Array(text.utf8)
        guard bytes.count == 10, bytes[4] == 45, bytes[7] == 45 else { return false }
        for (i, b) in bytes.enumerated() where i != 4 && i != 7 {
            if b < 48 || b > 57 { return false }
        }
        return true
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

    private static var blueprintsByUnit: [String: [Blueprint]] { [
        "notes": [
            Blueprint(
                tier: .beginner,
                title: localizedCourseProgressionText("Làm quen 6 dây buông", "Meet the six open strings"),
                subtitle: localizedCourseProgressionText("Tên dây E–A–D–G–B–e & gảy đều tay phải", "Learn E–A–D–G–B–e and pick evenly"),
                handTitle: localizedCourseProgressionText("Tư thế ôm đàn & 6 dây buông", "Posture and open strings"),
                chords: [],
                handLessonID: "open-strings-01",
                itemIDs: ["th-strings", "q-string-names", "open-strings-01"],
                reviewIDs: ["q-string-names", "open-strings-01"]
            ),
            Blueprint(
                tier: .beginner,
                title: localizedCourseProgressionText("Chuyển 6 dây nhịp đều", "Switch strings in time"),
                subtitle: localizedCourseProgressionText("Giữ phách ổn định khi đổi dây liên tiếp", "Keep a steady beat across all six strings"),
                handTitle: localizedCourseProgressionText("Giữ tay trái thả lỏng & đổi dây", "Relax your fretting hand"),
                chords: [],
                handLessonID: "open-strings-02",
                itemIDs: ["th-thumb-neck", "open-strings-02"],
                reviewIDs: ["open-strings-01", "q-string-names"]
            ),
            Blueprint(
                tier: .beginner,
                title: localizedCourseProgressionText("Luyện 4 ngón 1–2–3–4", "Four-finger exercise"),
                subtitle: localizedCourseProgressionText("Đặt đầu ngón vuông góc sát thanh phím", "Press with your fingertips just behind the fret"),
                handTitle: localizedCourseProgressionText("Mô phỏng 4 ngón phím 1–2–3–4", "Fingers 1–2–3–4 in 3D"),
                chords: [],
                handLessonID: "fret-1234",
                itemIDs: ["th-arch-no-mute", "th-frets", "fret-1234"],
                reviewIDs: ["open-strings-01", "open-strings-02"]
            ),
            Blueprint(
                tier: .beginner,
                title: localizedCourseProgressionText("Nốt trên dây 1 & 2", "Notes on strings 1 and 2"),
                subtitle: localizedCourseProgressionText("Đọc & bấm các nốt tự nhiên phím 0–3", "Play natural notes on frets 0–3"),
                handTitle: localizedCourseProgressionText("Đặt ngón trên dây 1 & dây 2", "Finger placement on strings 1 and 2"),
                chords: [],
                handLessonID: "notes-s1",
                itemIDs: ["q-notes-s12", "notes-s1", "notes-s2"],
                reviewIDs: ["fret-1234", "q-string-names"]
            ),
            Blueprint(
                tier: .elementary,
                title: localizedCourseProgressionText("Bản đồ nốt phím 1–3", "Fret map · 1–3"),
                subtitle: localizedCourseProgressionText("Phản xạ nhanh nốt dây 3–4 & cần đàn", "Find notes on strings 3 and 4"),
                handTitle: localizedCourseProgressionText("Ôn vị trí nốt trên 4 dây đầu", "Review the first four strings"),
                chords: ["Am", "C"],
                handLessonID: "notes-s2",
                itemIDs: ["q-notes-s34", "q-find-notes"],
                reviewIDs: ["q-notes-s12", "notes-s1", "fret-1234"]
            ),
        ],
        "chords": [
            Blueprint(
                tier: .beginner,
                title: localizedCourseProgressionText("Hợp âm 2 ngón Em & Am", "Em and Am chords"),
                subtitle: localizedCourseProgressionText("Đọc sơ đồ & đặt ngón tay 3D chính xác", "Read a chord diagram and follow the 3D hand"),
                handTitle: localizedCourseProgressionText("Mô phỏng 3D hợp âm Em & Am", "Em and Am in 3D"),
                chords: ["Em", "Am"],
                handLessonID: "chords-em-am",
                itemIDs: ["th-chord-diagram", "q-chords-1", "chords-em-am"],
                reviewIDs: ["open-strings-01", "q-string-names"]
            ),
            Blueprint(
                tier: .beginner,
                title: localizedCourseProgressionText("Quạt nhịp 4/4 với Em – Am", "Strum Em and Am in 4/4"),
                subtitle: localizedCourseProgressionText("Chuyển tay đúng phách 1 không bị trễ", "Land the change on beat one"),
                handTitle: localizedCourseProgressionText("Chuyển nhanh Em ↔ Am", "Quick changes · Em ↔ Am"),
                chords: ["Em", "Am"],
                handLessonID: "strum-em-am-quarters",
                itemIDs: ["th-strum-wrist", "strum-em-am-quarters"],
                reviewIDs: ["chords-em-am", "q-chords-1"]
            ),
            Blueprint(
                tier: .elementary,
                title: localizedCourseProgressionText("Bộ hợp âm mở C – G – D", "Open chords · C, G and D"),
                subtitle: localizedCourseProgressionText("3 hợp âm phổ biến nhất cho đệm hát", "Three chords for accompanying songs"),
                handTitle: localizedCourseProgressionText("Mô phỏng 3D hợp âm C, G & D", "C, G and D in 3D"),
                chords: ["C", "G", "D"],
                handLessonID: "strum-g-d-em-c",
                itemIDs: ["q-chords-2", "strum-c-g", "strum-g-d-em-c"],
                reviewIDs: ["chords-em-am", "strum-em-am-quarters"]
            ),
            Blueprint(
                tier: .elementary,
                title: localizedCourseProgressionText("Bí quyết Ngón trụ C–Am–Dm–G7", "Anchor fingers · C–Am–Dm–G7"),
                subtitle: localizedCourseProgressionText("Giữ ngón trỏ làm trụ đổi hợp âm nhanh gấp đôi", "Keep your index finger down when possible"),
                handTitle: localizedCourseProgressionText("Ngón trụ giữ nguyên khi đổi C ↔ Am ↔ G7", "Find the common finger in C, Am and G7"),
                chords: ["C", "Am", "Dm", "G7"],
                handLessonID: "chords-anchor-c-am-dm-g7",
                itemIDs: ["th-anchor-fingers", "chords-anchor-c-am-dm-g7", "q-capo-anchor"],
                reviewIDs: ["strum-c-g", "q-chords-2"]
            ),
            Blueprint(
                tier: .elementary,
                title: localizedCourseProgressionText("Vòng hợp âm Am – Dm – E", "Am–Dm–E progression"),
                subtitle: localizedCourseProgressionText("Mở rộng sang thế tay Am, Dm, E & A", "Try Am, Dm, E and A shapes"),
                handTitle: localizedCourseProgressionText("Thế tay hợp âm Am, Dm & E", "Am, Dm and E fingerings"),
                chords: ["Am", "Dm", "E"],
                handLessonID: "strum-am-dm-e",
                itemIDs: ["q-chords-3", "q-chords-4", "strum-am-dm-e"],
                reviewIDs: ["q-chords-2", "strum-g-d-em-c"]
            ),
            Blueprint(
                tier: .advanced,
                title: localizedCourseProgressionText("Bước đầu Hợp âm chặn F", "Your first F barre"),
                subtitle: localizedCourseProgressionText("Xoay nhẹ ngón trỏ chặn đều 6 dây", "Roll the index finger slightly across six strings"),
                handTitle: localizedCourseProgressionText("Kỹ thuật chặn ngón trỏ hợp âm F", "Index placement for F"),
                chords: ["F·chặn", "F"],
                handLessonID: "strum-f-barre",
                itemIDs: ["th-barre", "strum-f-barre"],
                reviewIDs: ["q-chords-3", "strum-am-dm-e"]
            ),
        ],
        "strum-styles": [
            Blueprint(
                tier: .elementary,
                title: localizedCourseProgressionText("Điệu Pop & Ballad 4/4", "Pop and ballad in 4/4"),
                subtitle: localizedCourseProgressionText("Quạt D–DU–UDU đều tay cho bài hát hiện đại", "Play a steady D–DU–UDU strum"),
                handTitle: localizedCourseProgressionText("Thế tay vòng G – D – Em – C", "G–D–Em–C shapes"),
                chords: ["G", "D", "Em", "C"],
                handLessonID: "strum-style-pop",
                itemIDs: ["th-strum-pop-ballad", "strum-style-pop", "strum-style-ballad"],
                reviewIDs: ["strum-g-d-em-c", "q-chords-2"]
            ),
            Blueprint(
                tier: .elementary,
                title: localizedCourseProgressionText("Điệu Quạt Countdown Tết Tây", "New Year countdown strum"),
                subtitle: localizedCourseProgressionText("Quạt Pop G–D–Em–C sôi động đêm đếm ngược Năm Mới", "A lively G–D–Em–C pop pattern"),
                handTitle: localizedCourseProgressionText("Vòng hợp âm Countdown G – D – Em – C", "Countdown chords · G–D–Em–C"),
                chords: ["G", "D", "Em", "C"],
                handLessonID: "strum-newyear-countdown",
                itemIDs: ["strum-newyear-countdown"],
                reviewIDs: ["strum-style-pop", "strum-g-d-em-c"]
            ),
            Blueprint(
                tier: .elementary,
                title: localizedCourseProgressionText("Kẹp Capo & Quạt Nhạc Tết", "Capo and spring songs"),
                subtitle: localizedCourseProgressionText("Nâng tông theo giọng hát & quạt hội xuân rộn ràng", "Match the key to your voice"),
                handTitle: localizedCourseProgressionText("Kẹp Capo & vòng C – G – Am – F đón Xuân", "Capo shapes · C–G–Am–F"),
                chords: ["C", "G", "Am", "F"],
                handLessonID: "strum-tet-festival",
                itemIDs: ["th-capo-transpose", "strum-tet-festival"],
                reviewIDs: ["strum-newyear-countdown", "chords-anchor-c-am-dm-g7"]
            ),
            Blueprint(
                tier: .elementary,
                title: "Slow Rock 6/8 & Valse 3/4",
                subtitle: localizedCourseProgressionText("Nhấn phách bass đầu ô nhịp 3/4 và 6/8", "Accent the bass in 3/4 and 6/8"),
                handTitle: localizedCourseProgressionText("Chuyển hợp âm C – Am – F – G", "Changes · C–Am–F–G"),
                chords: ["C", "Am", "F", "G"],
                handLessonID: "strum-style-valse",
                itemIDs: ["strum-style-slow-rock", "th-strum-valse-bolero", "strum-style-valse"],
                reviewIDs: ["strum-style-pop", "strum-style-ballad"]
            ),
            Blueprint(
                tier: .intermediate,
                title: localizedCourseProgressionText("Điệu Bolero Trữ Tình", "Bolero"),
                subtitle: localizedCourseProgressionText("Bass dẫn kết hợp luyến xuống-lên đặc trưng", "Lead with the bass, then brush down and up"),
                handTitle: localizedCourseProgressionText("Thế tay vòng Am – Dm – E7", "Am–Dm–E7 shapes"),
                chords: ["Am", "Dm", "E7"],
                handLessonID: "strum-style-bolero",
                itemIDs: ["strum-style-bolero"],
                reviewIDs: ["strum-style-valse", "strum-am-dm-e"]
            ),
            Blueprint(
                tier: .intermediate,
                title: "Reggae & Bossa Nova",
                subtitle: localizedCourseProgressionText("Quạt phách nghịch & móc dây p+ima", "Syncopation and p+ima picking"),
                handTitle: localizedCourseProgressionText("Hợp âm ngắt tiếng Reggae & Bossa", "Muted reggae and bossa chords"),
                chords: ["Am", "Dm", "G", "C"],
                handLessonID: "strum-style-reggae",
                itemIDs: ["th-strum-reggae-bossa", "strum-style-reggae", "strum-style-bossa-nova"],
                reviewIDs: ["strum-style-bolero", "strum-style-pop"]
            ),
            Blueprint(
                tier: .intermediate,
                title: "Rumba & Flamenco Rasgueado",
                subtitle: localizedCourseProgressionText("Tiết tấu 16 Tây Ban Nha & bung ngón nhanh", "Spanish sixteenths and quick finger rolls"),
                handTitle: localizedCourseProgressionText("Vòng hợp âm Tây Ban Nha Am–G–F–E", "Spanish chords · Am–G–F–E"),
                chords: ["Am", "G", "F", "E"],
                handLessonID: "strum-style-rumba",
                itemIDs: ["th-strum-latin-flamenco", "strum-style-rumba", "strum-style-flamenco"],
                reviewIDs: ["strum-style-bossa-nova", "strum-style-bolero"]
            ),
        ],
        "fingerstyle": [
            Blueprint(
                tier: .intermediate,
                title: localizedCourseProgressionText("Rải dây p–i–m–a căn bản", "P–i–m–a basics"),
                subtitle: localizedCourseProgressionText("Kỹ thuật móc dây tirando & ép dây apoyando", "Free strokes and rest strokes"),
                handTitle: localizedCourseProgressionText("Thế tay rải dây p–i–m–a", "P–i–m–a finger placement"),
                chords: ["Em", "C", "G"],
                handLessonID: "fingerstyle-pima",
                itemIDs: ["th-pima", "fingerstyle-pima", "th-classical-stroke"],
                reviewIDs: ["chords-em-am", "open-strings-02"]
            ),
            Blueprint(
                tier: .intermediate,
                title: "Arpeggio C–Am–G–Em & Canon",
                subtitle: localizedCourseProgressionText("Chuyển hợp âm mượt trong tiếng đàn rải", "Smooth arpeggio changes"),
                handTitle: localizedCourseProgressionText("Đặt ngón rải C, Am, G, Em", "C, Am, G and Em fingerpicking"),
                chords: ["C", "Am", "G", "Em"],
                handLessonID: "fs-arpeggio-c-am-g-em",
                itemIDs: ["fs-arpeggio-c-am-g-em", "song-pachelbel-canon"],
                reviewIDs: ["fingerstyle-pima", "strum-c-g"]
            ),
            Blueprint(
                tier: .intermediate,
                title: localizedCourseProgressionText("Ngũ cung & Dân ca Quan họ", "Pentatonic folk melodies"),
                subtitle: localizedCourseProgressionText("Gảy mềm mại Bèo Dạt Mây Trôi & Cây Trúc Xinh", "Play Bèo Dạt Mây Trôi and Cây Trúc Xinh softly"),
                handTitle: localizedCourseProgressionText("Thế tay ngũ cung C–Am–F–G dân ca Việt", "Vietnamese folk shapes · C–Am–F–G"),
                chords: ["C", "Am", "F", "G"],
                handLessonID: "song-beo-dat-may-troi",
                itemIDs: ["fs-vn-pentatonic", "song-beo-dat-may-troi", "song-cay-truc-xinh"],
                reviewIDs: ["fs-arpeggio-c-am-g-em", "fingerstyle-pima"]
            ),
            Blueprint(
                tier: .intermediate,
                title: localizedCourseProgressionText("Bass giai điệu & Travis Picking", "Melody bass and Travis picking"),
                subtitle: localizedCourseProgressionText("Ngón cái p giữ bass luân phiên đều đặn", "Keep an alternating thumb bass"),
                handTitle: localizedCourseProgressionText("Hợp âm Travis Picking C & G", "C and G for Travis picking"),
                chords: ["C", "G"],
                handLessonID: "fs-travis-c-g",
                itemIDs: ["fingerstyle-bass-melody", "th-travis", "fs-travis-c-g"],
                reviewIDs: ["fs-arpeggio-c-am-g-em", "song-pachelbel-canon"]
            ),
            Blueprint(
                tier: .intermediate,
                title: localizedCourseProgressionText("Folk & Ballad cổ điển", "Folk and classic ballads"),
                subtitle: "House of the Rising Sun, Greensleeves & Scarborough Fair",
                handTitle: localizedCourseProgressionText("Thế tay rải Am–C–D–F", "Am–C–D–F arpeggios"),
                chords: ["Am", "C", "D", "F"],
                handLessonID: "song-rising-sun",
                itemIDs: ["song-rising-sun", "song-greensleeves", "song-scarborough-fair"],
                reviewIDs: ["fs-travis-c-g", "q-chords-3"]
            ),
            Blueprint(
                tier: .advanced,
                title: localizedCourseProgressionText("Bach & Beethoven kinh điển", "Bach and Beethoven"),
                subtitle: "Londonderry Air, Minuet in G & Für Elise",
                handTitle: localizedCourseProgressionText("Thế tay giai điệu cổ điển", "Classical melody shapes"),
                chords: ["Am", "G", "C", "E7"],
                handLessonID: "song-fur-elise",
                itemIDs: ["song-londonderry-air", "song-minuet-in-g", "song-fur-elise"],
                reviewIDs: ["song-greensleeves", "song-scarborough-fair"]
            ),
            Blueprint(
                tier: .advanced,
                title: localizedCourseProgressionText("Tárrega & Romance Tây Ban Nha", "Tárrega and Spanish Romance"),
                subtitle: localizedCourseProgressionText("Lágrima, Adelita & khúc Romance bất hủ", "Lágrima, Adelita and Romance"),
                handTitle: localizedCourseProgressionText("Thế tay Lágrima & Adelita", "Lágrima and Adelita shapes"),
                chords: ["G", "Em", "B7"],
                handLessonID: "song-lagrima",
                itemIDs: ["song-lagrima", "song-adelita", "song-romance-intro"],
                reviewIDs: ["song-minuet-in-g", "song-fur-elise"]
            ),
        ],
        "reading": [
            Blueprint(
                tier: .intermediate,
                title: localizedCourseProgressionText("Đọc Tab 6 dây Guitar", "Read six-string TAB"),
                subtitle: localizedCourseProgressionText("Hiểu 6 dòng dây & vị trí phím trên cần đàn", "Match the lines to strings and frets"),
                handTitle: localizedCourseProgressionText("Đối chiếu Tab trên bàn tay 3D", "Match TAB to the 3D hand"),
                chords: [],
                handLessonID: "fret-1234",
                itemIDs: ["th-tab", "q-tab-1"],
                reviewIDs: ["q-string-names", "q-notes-s12"]
            ),
            Blueprint(
                tier: .intermediate,
                title: localizedCourseProgressionText("Trường độ & Đếm nhịp", "Note duration and counting"),
                subtitle: localizedCourseProgressionText("Nốt tròn, trắng, đen, đơn & giữ nhịp đều", "Whole, half, quarter and eighth notes"),
                handTitle: localizedCourseProgressionText("Giữ nhịp quạt 4 phách", "Strum four steady beats"),
                chords: ["Em", "Am"],
                handLessonID: "strum-em-am-quarters",
                itemIDs: ["th-rhythm", "q-rhythm-1"],
                reviewIDs: ["q-tab-1", "strum-em-am-quarters"]
            ),
            Blueprint(
                tier: .advanced,
                title: localizedCourseProgressionText("Khuông nhạc & Khóa Sol", "Staff and treble clef"),
                subtitle: localizedCourseProgressionText("Đọc nốt trên 5 dòng kẻ & chuyển sang Tab", "Read staff notes and find them on TAB"),
                handTitle: localizedCourseProgressionText("Vị trí nốt khuông nhạc phím 0–3", "Staff notes on frets 0–3"),
                chords: [],
                handLessonID: "notes-s1",
                itemIDs: ["th-staff", "q-staff-1", "q-staff-tab"],
                reviewIDs: ["q-notes-s34", "q-rhythm-1"]
            ),
            Blueprint(
                tier: .advanced,
                title: localizedCourseProgressionText("Tổng hợp Đọc nhạc nâng cao", "Advanced sight-reading"),
                subtitle: localizedCourseProgressionText("Phối hợp Tab, cao độ, nhịp & hợp âm", "Combine TAB, pitch, rhythm and chords"),
                handTitle: localizedCourseProgressionText("Ôn lại nốt & hợp âm tổng hợp", "Review notes and chords"),
                chords: ["C", "G", "D", "Am"],
                handLessonID: "song-ode-to-joy",
                itemIDs: ["q-final-mix"],
                reviewIDs: ["q-staff-1", "q-staff-tab", "q-rhythm-1"]
            ),
        ],
        "songs": [
            Blueprint(
                tier: .elementary,
                title: localizedCourseProgressionText("Đêm Giao Thừa Tết Tây & Năm Mới", "New Year melodies"),
                subtitle: localizedCourseProgressionText("Auld Lang Syne, Hành Khúc Năm Mới Radetzky & Pháo Hoa Giao Thừa", "Auld Lang Syne, Radetzky March and New Year fireworks"),
                handTitle: localizedCourseProgressionText("Thế tay giai điệu Giao Thừa Tết Tây", "New Year melody positions"),
                chords: ["C", "G", "D", "Am"],
                handLessonID: "song-radetzky-new-year",
                itemIDs: ["song-auld-lang-syne", "song-radetzky-new-year", "song-handel-fireworks"],
                reviewIDs: ["strum-newyear-countdown", "notes-s1"]
            ),
            Blueprint(
                tier: .elementary,
                title: localizedCourseProgressionText("Dân ca Quan họ & Bắc Bộ", "Folk songs from northern Vietnam"),
                subtitle: "Bèo Dạt Mây Trôi, Trống Cơm & Cây Trúc Xinh",
                handTitle: localizedCourseProgressionText("Thế tay ngũ cung Dân ca Bắc Bộ", "Northern pentatonic patterns"),
                chords: ["C", "Am", "Dm", "G"],
                handLessonID: "song-beo-dat-may-troi",
                itemIDs: ["song-beo-dat-may-troi", "song-trong-com", "song-cay-truc-xinh"],
                reviewIDs: ["fs-vn-pentatonic", "chords-anchor-c-am-dm-g7"]
            ),
            Blueprint(
                tier: .elementary,
                title: localizedCourseProgressionText("Dân ca Nam Bộ & Hội Xuân", "Southern folk and spring festivals"),
                subtitle: "Lý Cây Bông, Lý Ngựa Ô & Khúc Hội Xuân",
                handTitle: localizedCourseProgressionText("Thế tay rộn ràng Dân ca & Khúc Hội Xuân", "Festival folk fingerings"),
                chords: ["C", "G", "Am", "F"],
                handLessonID: "song-tet-hoi-xuan",
                itemIDs: ["song-ly-cay-bong", "song-ly-ngua-o", "song-tet-hoi-xuan"],
                reviewIDs: ["strum-tet-festival", "song-beo-dat-may-troi"]
            ),
            Blueprint(
                tier: .elementary,
                title: localizedCourseProgressionText("Giai điệu nhập môn", "First melodies"),
                subtitle: "Ode to Joy, Twinkle & Jingle Bells",
                handTitle: localizedCourseProgressionText("Đặt tay giai điệu đơn giản phím 0–3", "Simple tunes on frets 0–3"),
                chords: ["C", "G"],
                handLessonID: "song-ode-to-joy",
                itemIDs: ["song-ode-to-joy", "song-twinkle", "song-jingle-bells"],
                reviewIDs: ["notes-s1", "notes-s2"]
            ),
            Blueprint(
                tier: .elementary,
                title: localizedCourseProgressionText("Ca khúc lễ hội & Vũ khúc Xuân", "Festive songs and spring dances"),
                subtitle: "The First Noel, Happy Birthday & Valse Strauss",
                handTitle: localizedCourseProgressionText("Vị trí ngón tay thế bấm đầu & nhịp 3/4", "First position and 3/4 time"),
                chords: ["G", "C", "D"],
                handLessonID: "song-first-noel",
                itemIDs: ["song-first-noel", "song-happy-birthday", "song-strauss-spring-waltz"],
                reviewIDs: ["song-auld-lang-syne", "song-ode-to-joy"]
            ),
            Blueprint(
                tier: .elementary,
                title: localizedCourseProgressionText("Ballad dịu êm & Thánh ca", "Ballads and hymns"),
                subtitle: "Brahms' Lullaby, Amazing Grace & Silent Night",
                handTitle: localizedCourseProgressionText("Đệm & rải hợp âm G – C – D – A7", "Strum and pick G, C, D and A7"),
                chords: ["G", "C", "D", "A7"],
                handLessonID: "song-amazing-grace",
                itemIDs: ["song-brahms-lullaby", "song-amazing-grace", "song-silent-night"],
                reviewIDs: ["song-first-noel", "q-chords-2"]
            ),
            Blueprint(
                tier: .intermediate,
                title: localizedCourseProgressionText("Canon & Dân ca Folk Mỹ", "Canon and American folk"),
                subtitle: "Canon in D & House of the Rising Sun",
                handTitle: "Arpeggio Canon & Am–C–D–F",
                chords: ["Am", "C", "D", "F"],
                handLessonID: "song-rising-sun",
                itemIDs: ["song-pachelbel-canon", "song-rising-sun"],
                reviewIDs: ["song-silent-night", "fs-arpeggio-c-am-g-em"]
            ),
            Blueprint(
                tier: .intermediate,
                title: localizedCourseProgressionText("Dân ca Anh & Ireland", "English and Irish folk"),
                subtitle: "Greensleeves, Scarborough Fair & Londonderry Air",
                handTitle: localizedCourseProgressionText("Thế tay dân ca cổ điển", "Classic folk fingerings"),
                chords: ["Am", "G", "C", "Em"],
                handLessonID: "song-greensleeves",
                itemIDs: ["song-greensleeves", "song-scarborough-fair", "song-londonderry-air"],
                reviewIDs: ["song-pachelbel-canon", "song-rising-sun"]
            ),
            Blueprint(
                tier: .advanced,
                title: localizedCourseProgressionText("Kiệt tác Vivaldi, Bach & Beethoven", "Vivaldi, Bach and Beethoven"),
                subtitle: localizedCourseProgressionText("Mùa Xuân Vivaldi, Minuet in G & Für Elise", "Spring, Minuet in G and Für Elise"),
                handTitle: localizedCourseProgressionText("Thế bấm Vivaldi, Minuet in G & Für Elise", "Classical fingerings for three pieces"),
                chords: ["G", "D", "Am", "E7"],
                handLessonID: "song-fur-elise",
                itemIDs: ["song-vivaldi-spring", "song-minuet-in-g", "song-fur-elise"],
                reviewIDs: ["song-greensleeves", "song-londonderry-air"]
            ),
            Blueprint(
                tier: .advanced,
                title: localizedCourseProgressionText("Guitar cổ điển Tây Ban Nha", "Spanish classical guitar"),
                subtitle: "Lágrima, Adelita & Romance",
                handTitle: localizedCourseProgressionText("Thế tay cổ điển Tây Ban Nha", "Spanish guitar fingerings"),
                chords: ["Em", "B7", "G"],
                handLessonID: "song-lagrima",
                itemIDs: ["song-lagrima", "song-adelita", "song-romance-intro"],
                reviewIDs: ["song-minuet-in-g", "song-fur-elise"]
            ),
        ],
        "lead-barre": [
            Blueprint(
                tier: .advanced,
                title: localizedCourseProgressionText("Chinh phục F chặn", "Master the F barre"),
                subtitle: localizedCourseProgressionText("Vòng Pop F·chặn – C – Am – G chắc tiếng", "Clean changes · F–C–Am–G"),
                handTitle: localizedCourseProgressionText("Đặt ngón chặn phím 1 với F·chặn", "Barre across fret one"),
                chords: ["F·chặn", "C", "Am", "G"],
                handLessonID: "barre-f-c-am-g",
                itemIDs: ["th-barre-power", "barre-f-c-am-g"],
                reviewIDs: ["strum-f-barre", "q-chords-3"]
            ),
            Blueprint(
                tier: .advanced,
                title: localizedCourseProgressionText("Bm phím 2 & Hợp âm mở rộng", "Bm and extended chords"),
                subtitle: localizedCourseProgressionText("Làm chủ Bm, F#m, B7 & Cadd9", "Master Bm, F#m, B7 and Cadd9"),
                handTitle: localizedCourseProgressionText("Thế bấm Bm, F#m, B7 & Cadd9", "Bm, F#m, B7 and Cadd9 shapes"),
                chords: ["Bm", "F#m", "B7", "Cadd9"],
                handLessonID: "barre-bm-g-d-a",
                itemIDs: ["barre-bm-g-d-a", "q-barre-lead"],
                reviewIDs: ["barre-f-c-am-g", "strum-f-barre"]
            ),
            Blueprint(
                tier: .advanced,
                title: localizedCourseProgressionText("Âm giai C Trưởng & Am Pentatonic", "C major and Am pentatonic"),
                subtitle: localizedCourseProgressionText("Di chuyển ngón linh hoạt ở hộp phím 5", "Move freely around fifth position"),
                handTitle: localizedCourseProgressionText("Đặt tay hộp phím 5 Am Pentatonic", "Am pentatonic in fifth position"),
                chords: ["Am", "C"],
                handLessonID: "scale-am-pentatonic",
                itemIDs: ["th-pentatonic-box", "scale-am-pentatonic", "scale-c-major-open"],
                reviewIDs: ["fret-1234", "q-barre-lead"]
            ),
            Blueprint(
                tier: .advanced,
                title: "Riff Blues & Solo Pentatonic",
                subtitle: localizedCourseProgressionText("Câu solo kết hợp nốt blue & bass A", "Blue notes over an A bass"),
                handTitle: localizedCourseProgressionText("Thế tay Solo Blues phím 5–8", "Blues solo on frets 5–8"),
                chords: ["Am", "D", "E7"],
                handLessonID: "lead-blues-riff",
                itemIDs: ["lead-blues-riff"],
                reviewIDs: ["scale-am-pentatonic", "scale-c-major-open", "barre-bm-g-d-a"]
            ),
        ],
    ] }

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
