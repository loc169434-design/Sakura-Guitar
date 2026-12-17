import SwiftUI
import UserNotifications

struct LearnGuitarView: View {
    let curriculum: Curriculum?
    let completed: Set<String>
    let audio: GuitarAudio
    var streakSummary: WarmupSummary? = nil
    var starStore: StarProgressStore = StarProgressStore()
    var heartsState: HeartsState = HeartsState()
    var onOpenStreak: () -> Void = {}
    var onOpenSubscription: () -> Void = {}
    let open: (GuitarRoute) -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var selectedTier: DifficultyTier? = nil

    static func unitSakuraIcon(for unitID: String) -> SakuraIconName {
        switch unitID {
        case "chords", "chord-library": .chordGrid
        case "notes": .guitar
        case "strum-styles": .guitar
        case "fingerstyle": .hand3d
        case "reading": .tabStaff
        case "songs": .songs
        case "lead-barre": .sparkles
        default: .learn
        }
    }

    static func continueTarget(in curriculum: Curriculum?, completed: Set<String>) -> (item: CurriculumItem, unitTitle: String)? {
        guard let curriculum else { return nil }
        for unit in curriculum.units {
            let hasAnyDone = unit.items.contains { completed.contains($0) }
            if hasAnyDone, let nextID = unit.items.first(where: { !completed.contains($0) }),
               let item = curriculum.item(nextID) {
                return (item, unit.title)
            }
        }
        for unit in curriculum.units {
            if let nextID = unit.items.first(where: { !completed.contains($0) }),
               let item = curriculum.item(nextID) {
                if completed.isEmpty, let intro = curriculum.item("th-strings") {
                    return (intro, "Nốt nhạc")
                }
                return (item, unit.title)
            }
        }
        if let intro = curriculum.item("th-strings") {
            return (intro, "Nốt nhạc")
        }
        return nil
    }

    static func nextSubLesson(
        in curriculum: Curriculum?,
        starStore: StarProgressStore,
        tier: DifficultyTier? = nil
    ) -> (subLesson: SubLesson, unitTitle: String)? {
        guard let curriculum else { return nil }
        let matchingUnits: [(unit: CourseUnit, subs: [SubLesson])] = curriculum.units.compactMap { unit in
            let subs = CourseProgression.subLessons(for: unit, in: curriculum)
                .filter { tier == nil || $0.tier == tier }
            return subs.isEmpty ? nil : (unit, subs)
        }
        // Prefer first unstarted (0-star) sub-lesson
        for pair in matchingUnits {
            if let unstarted = pair.subs.first(where: { starStore.stars(for: $0.id) == 0 }) {
                return (unstarted, pair.unit.title)
            }
        }
        // Otherwise first sub-lesson below 3 stars
        for pair in matchingUnits {
            if let improvable = pair.subs.first(where: { starStore.stars(for: $0.id) < 3 }) {
                return (improvable, pair.unit.title)
            }
        }
        if let first = matchingUnits.first, let sub = first.subs.first {
            return (sub, first.unit.title)
        }
        return nil
    }

    static func route(for item: CurriculumItem) -> GuitarRoute {
        switch item {
        case .lesson(let lesson): .lesson(lesson.id)
        case .drill(let drill): .drill(drill.id)
        case .theory(let card): .theory(card.id)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let isCompactHeight = verticalSizeClass == .compact || geo.size.height < 520
            let hPad: CGFloat = isCompactHeight ? 16 : 24
            let vPad: CGFloat = isCompactHeight ? 8 : 16
            let contentWidth = max(320, min(GuitarTheme.canvasMaxWidth, geo.size.width - hPad * 2))
            let leftWidth = isCompactHeight
                ? min(302, max(246, contentWidth * 0.36))
                : min(410, max(258, contentWidth * 0.37))

            if geo.size.width < 620 && !isCompactHeight {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        QuickTunerView(audio: audio)
                        focalSubLessonCard(isCompactHeight: false)
                        PracticePlanCard(summary: streakSummary ?? WarmupStore.loadSummary(), open: onOpenStreak)
                        shortcuts(isCompactHeight: true)
                        difficultyTierBar(isCompactHeight: false)
                        LazyVGrid(columns: chapterGridColumns(contentWidth: contentWidth), spacing: 12) {
                            ForEach(filteredUnits, id: \.id) { unit in
                                chapterCard(unit: unit, index: unitIndex(unit), compact: false)
                            }
                            if selectedTier == nil, let chords = curriculum?.chords, !chords.isEmpty {
                                chordLibraryChapterCard(chordsCount: chords.count, compact: false)
                            }
                        }
                    }
                    .padding(.horizontal, 16).padding(.vertical, 8)
                }
            } else {
            HStack(alignment: .top, spacing: isCompactHeight ? 14 : 22) {
                leftFocalColumn(isCompactHeight: isCompactHeight)
                    .frame(width: leftWidth)

                rightChaptersColumn(isCompactHeight: isCompactHeight, contentWidth: contentWidth)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .frame(maxWidth: GuitarTheme.canvasMaxWidth, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, hPad)
            .padding(.vertical, vPad)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: - Left Zone: Focal Lesson Card + 3 Clean Monochrome Pills + Daily Streak

    private func leftFocalColumn(isCompactHeight: Bool) -> some View {
        let summary = streakSummary ?? WarmupStore.loadSummary()
        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 12) {
                focalSubLessonCard(isCompactHeight: isCompactHeight)
                QuickTunerView(audio: audio)

                PracticePlanCard(summary: summary, open: onOpenStreak)
                shortcuts(isCompactHeight: isCompactHeight)
            }
            .padding(.bottom, isCompactHeight ? 6 : 2)
        }
    }

    private func focalSubLessonCard(isCompactHeight: Bool) -> some View {
        let nextPair = Self.nextSubLesson(in: curriculum, starStore: starStore, tier: selectedTier)

        return VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 13) {
            if let nextPair {
                let sub = nextPair.subLesson
                let stars = starStore.stars(for: sub.id)

                ZStack(alignment: .topTrailing) {
                    LessonArtView(
                        spec: sub.coverSpec,
                        height: isCompactHeight ? 90 : 172,
                        cornerRadius: 15,
                        tint: GuitarTheme.primary,
                        fallbackIcon: "guitars.fill"
                    )

                    Text(sub.tier.cleanName)
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(GuitarTheme.chipActive.opacity(0.84), in: Capsule())
                        .padding(8)
                }

                HStack(alignment: .center, spacing: 8) {
                    Text(sub.title)
                        .font(.system(isCompactHeight ? .subheadline : .title3, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(isCompactHeight ? 1 : 2)
                        .fixedSize(horizontal: false, vertical: true)

                    Spacer(minLength: 6)

                    StarRow(filled: stars, size: isCompactHeight ? 14 : 16)
                }

                Button {
                    open(.subLesson(sub.id))
                } label: {
                    HStack(spacing: 8) {
                        Text("HỌC NGAY")
                            .font(.system(isCompactHeight ? .subheadline : .headline, design: .rounded, weight: .bold))
                        SakuraIcon(.play, size: isCompactHeight ? 13 : 15, color: .white)
                    }
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: isCompactHeight ? 44 : 52, radius: 14))
            } else {
                Text("Sẵn sàng chơi đàn")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
            }
        }
        .guitarCard(padding: isCompactHeight ? 11 : 15, radius: 22)
    }

    private func shortcuts(isCompactHeight: Bool) -> some View {
        HStack(spacing: 8) {
            quickShortcutPill(title: String(localized: "Ôn tập"), icon: .refresh, isCompactHeight: isCompactHeight) { open(.warmup) }
            quickShortcutPill(title: String(localized: "Lộ trình"), icon: .calendarPlan, isCompactHeight: isCompactHeight) { open(.program) }
            quickShortcutPill(title: String(localized: "Trình độ"), icon: .targetFront, isCompactHeight: isCompactHeight) { open(.placement) }
        }
    }

    private func quickShortcutPill(
        title: String,
        icon: SakuraIconName,
        isCompactHeight: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                SakuraIcon(icon, size: isCompactHeight ? 13 : 15, color: GuitarTheme.ink)
                    .frame(width: isCompactHeight ? 24 : 28, height: isCompactHeight ? 24 : 28)
                    .background(GuitarTheme.surfaceMuted, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(title)
                    .font(.system(isCompactHeight ? .caption2 : .caption, design: .rounded, weight: .semibold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, isCompactHeight ? 7 : 9)
            .frame(maxWidth: .infinity, minHeight: isCompactHeight ? 42 : 46)
            .background {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(GuitarTheme.surface)
                    .shadow(color: Color.black.opacity(0.035), radius: 8, x: 0, y: 2)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(GuitarTheme.border, lineWidth: 1)
            }
        }
        .buttonStyle(TactileCardButtonStyle(radius: 14))
    }

    // MARK: - Right Zone: US Monochrome Tier Filters + Clean Chapter Cards

    private func rightChaptersColumn(isCompactHeight: Bool, contentWidth: CGFloat) -> some View {
        let units = filteredUnits
        let totalStars = curriculum.map { starStore.totalStars(in: $0) } ?? (earned: 0, max: 0)

        return VStack(alignment: .leading, spacing: isCompactHeight ? 7 : 11) {
            HStack(spacing: 10) {
                Text("Chương học")
                    .font(.system(isCompactHeight ? .headline : .title2, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)

                HStack(spacing: 5) {
                    SakuraIcon(.starFilled, size: 13, color: GuitarTheme.starGold)
                    Text("\(totalStars.earned)/\(max(1, totalStars.max))")
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.ink)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .guitarHairlinePill()

                Spacer()
            }

            difficultyTierBar(isCompactHeight: isCompactHeight)

            if isCompactHeight {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(Array(units.enumerated()), id: \.element.id) { _, unit in
                            chapterCard(unit: unit, index: unitIndex(unit), compact: true)
                                .frame(width: 226)
                        }
                        if selectedTier == nil, let chords = curriculum?.chords, !chords.isEmpty {
                            chordLibraryChapterCard(chordsCount: chords.count, compact: true)
                                .frame(width: 210)
                        }
                    }
                    .padding(.vertical, 3)
                    .padding(.trailing, 8)
                }
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: chapterGridColumns(contentWidth: contentWidth), spacing: 14) {
                        ForEach(Array(units.enumerated()), id: \.element.id) { _, unit in
                            chapterCard(unit: unit, index: unitIndex(unit), compact: false)
                        }
                        if selectedTier == nil, let chords = curriculum?.chords, !chords.isEmpty {
                            chordLibraryChapterCard(chordsCount: chords.count, compact: false)
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
    }

    private func difficultyTierBar(isCompactHeight: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                SakuraFilterChip(
                    title: String(localized: "Tất cả"),
                    isSelected: selectedTier == nil,
                    compact: isCompactHeight
                ) {
                    selectedTier = nil
                }

                ForEach(DifficultyTier.allCases) { tier in
                    SakuraFilterChip(
                        title: tier.cleanName,
                        isSelected: selectedTier == tier,
                        compact: isCompactHeight
                    ) {
                        selectedTier = tier
                    }
                }
            }
            .padding(.vertical, 1)
        }
    }

    private var filteredUnits: [CourseUnit] {
        let all = curriculum?.units ?? []
        guard let selectedTier, let curriculum else { return all }
        return all.filter { unit in
            if DifficultyTier.tier(forUnitID: unit.id) == selectedTier {
                return true
            }
            return CourseProgression.subLessons(for: unit, in: curriculum).contains { $0.tier == selectedTier }
        }
    }

    private func unitIndex(_ unit: CourseUnit) -> Int {
        curriculum?.units.firstIndex(where: { $0.id == unit.id }) ?? 0
    }

    private func chapterGridColumns(contentWidth: CGFloat) -> [GridItem] {
        let cols = contentWidth < 1100 ? 2 : 3
        return Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: cols)
    }

    private func chapterCard(unit: CourseUnit, index: Int, compact: Bool) -> some View {
        let coverTint = unitAccent(unit.color, index: index)
        let subs = curriculum.map { CourseProgression.subLessons(for: unit, in: $0) } ?? []
        let stars = curriculum.map { starStore.unitStars(for: unit, in: $0) } ?? (earned: 0, max: max(1, subs.count * 3))
        let ratio = CGFloat(stars.earned) / CGFloat(max(1, stars.max))

        return Button {
            open(.unit(unit.id))
        } label: {
            VStack(alignment: .leading, spacing: compact ? 8 : 10) {
                ZStack(alignment: .topLeading) {
                    LessonArtView(
                        spec: LessonArtwork.coverSpec(forUnit: unit.id),
                        height: compact ? 104 : (UIDevice.current.userInterfaceIdiom == .pad ? 176 : 124),
                        cornerRadius: 14,
                        tint: coverTint,
                        fallbackIcon: unit.icon
                    )

                    SakuraIcon(Self.unitSakuraIcon(for: unit.id), size: 14, color: GuitarTheme.ink)
                        .frame(width: 27, height: 27)
                        .background(.white.opacity(0.96), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(GuitarTheme.border.opacity(0.8), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.06), radius: 3, y: 1)
                        .padding(8)
                }

                HStack(alignment: .center, spacing: 6) {
                    Text(unit.title)
                        .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(2).minimumScaleFactor(0.86)

                    Spacer(minLength: 4)

                    HStack(spacing: 3.5) {
                        SakuraIcon(.starFilled, size: 12, color: GuitarTheme.starGold)
                        Text("\(stars.earned)/\(stars.max)")
                            .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.ink)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(GuitarTheme.surfaceMuted, in: Capsule())
                }

                GeometryReader { bar in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(GuitarTheme.surfaceMuted)
                        Capsule()
                            .fill(GuitarTheme.primary)
                            .frame(width: max(stars.earned > 0 ? 10 : 0, bar.size.width * min(1, ratio)))
                    }
                }
                .frame(height: 5)
            }
            .guitarCard(padding: compact ? 9 : 12, radius: 20)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 20))
        .accessibilityLabel("\(unit.title), \(stars.earned) trên \(stars.max) sao")
    }

    private func chordLibraryChapterCard(chordsCount: Int, compact: Bool) -> some View {
        Button {
            open(.chordLibrary)
        } label: {
            VStack(alignment: .leading, spacing: compact ? 8 : 10) {
                ZStack(alignment: .topLeading) {
                    LessonArtView(
                        spec: LessonArtwork.coverSpec(forUnit: "chord-library"),
                        height: compact ? 104 : (UIDevice.current.userInterfaceIdiom == .pad ? 176 : 124),
                        cornerRadius: 14,
                        tint: GuitarTheme.teal,
                        fallbackIcon: "square.grid.3x3.fill"
                    )

                    SakuraIcon(.chordGrid, size: 14, color: GuitarTheme.ink)
                        .frame(width: 27, height: 27)
                        .background(.white.opacity(0.96), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(GuitarTheme.border.opacity(0.8), lineWidth: 1)
                        )
                        .shadow(color: .black.opacity(0.06), radius: 3, y: 1)
                        .padding(8)
                }

                HStack(alignment: .center, spacing: 6) {
                    Text("\(chordsCount) Hợp âm")
                        .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text("3D")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.chipInactiveText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(GuitarTheme.surfaceMuted, in: Capsule())
                }

                Capsule()
                    .fill(GuitarTheme.surfaceMuted)
                    .frame(height: 5)
            }
            .guitarCard(padding: compact ? 9 : 12, radius: 20)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 20))
    }

    // MARK: - Helpers

    private func unitAccent(_ key: String, index: Int) -> Color {
        let palette: [Color] = [
            GuitarTheme.teal,
            GuitarTheme.primary,
            GuitarTheme.color(0x0D9488),
            GuitarTheme.pink,
            GuitarTheme.lavender,
            GuitarTheme.tangerine,
            GuitarTheme.gold
        ]
        if index < palette.count {
            return palette[index]
        }
        switch key {
        case "teal": return GuitarTheme.teal
        case "mint": return GuitarTheme.primary
        case "pink": return GuitarTheme.pink
        case "lavender": return GuitarTheme.lavender
        case "gold": return GuitarTheme.tangerine
        default: return GuitarTheme.primary
        }
    }
}

extension DifficultyTier {
    var cleanName: String {
        switch self {
        case .beginner: String(localized: "Nhập môn")
        case .elementary: String(localized: "Cơ bản")
        case .intermediate: String(localized: "Trung cấp")
        case .advanced: String(localized: "Nâng cao")
        }
    }
}

private struct PracticePlanCard: View {
    let summary: WarmupSummary
    let open: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("practice.dailyReminder.v1") private var minutes = -1
    @State private var editing = false
    @State private var failed = false
    @State private var chosen = Date.now
    @State private var lit = false
    private let identifier = "practice.dailyReminder.v1"
    private var vi: Bool { Locale.preferredLanguages.first?.hasPrefix("vi") == true }
    private var time: Date {
        let value = minutes < 0 ? 1140 : minutes
        return Calendar.current.date(bySettingHour: value / 60, minute: value % 60, second: 0, of: .now) ?? .now
    }

    var body: some View {
        HStack(spacing: 8) {
            Button(action: open) {
                HStack(spacing: 7) {
                    SakuraIcon(.flame, size: 21, color: summary.activeToday || summary.streakDays > 0 ? GuitarTheme.starGold : GuitarTheme.inkSecondary)
                        .scaleEffect(lit || reduceMotion || !summary.activeToday ? 1 : 0.72)
                    Text(vi ? "\(summary.streakDays) ngày" : (summary.streakDays == 1 ? "1 day" : "\(summary.streakDays) days"))
                        .contentTransition(.numericText())
                    if summary.activeToday { SakuraIcon(.check, size: 13, color: GuitarTheme.primary) }
                }.padding(.horizontal, 8).frame(minHeight: 44).contentShape(Rectangle())
            }
            Spacer(minLength: 0)
            Button {
                chosen = time
                editing = true
            } label: {
                HStack(spacing: 7) {
                    SakuraIcon(.calendarPlan, size: 17, color: GuitarTheme.primary)
                    Text(minutes < 0 ? (vi ? "Nhắc tập" : "Remind me") : time.formatted(date: .omitted, time: .shortened))
                }.foregroundStyle(GuitarTheme.primary).padding(.horizontal, 13).frame(minHeight: 46)
                    .background(GuitarTheme.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .font(.system(.subheadline, design: .rounded, weight: .bold)).buttonStyle(.plain)
        .guitarCard(padding: 6, radius: 17)
        .onAppear { withAnimation(reduceMotion ? nil : .spring(duration: 0.52, bounce: 0.42)) { lit = true } }
        .sheet(isPresented: $editing) {
            VStack(spacing: 10) {
                Text(vi ? "Nhắc tập mỗi ngày" : "Daily practice").font(.headline)
                DatePicker("", selection: $chosen, displayedComponents: .hourAndMinute)
                    .datePickerStyle(.wheel).labelsHidden()
                Button(vi ? "Lưu" : "Save") { Task { await schedule() } }
                    .buttonStyle(GuitarButtonStyle(primary: true, minHeight: 48, radius: 14))
                if minutes >= 0 {
                    Button(vi ? "Tắt nhắc tập" : "Turn off reminder", role: .destructive) {
                        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
                        minutes = -1
                        editing = false
                    }.frame(minHeight: 44)
                }
            }.padding(20).presentationDetents([.height(430), .large])
            .alert(vi ? "Không thể đặt nhắc tập. Hãy kiểm tra quyền thông báo." : "Couldn’t schedule practice. Check notification permissions.", isPresented: $failed) {
                Button("OK") { }
            }
        }
    }

    @MainActor private func schedule() async {
        let center = UNUserNotificationCenter.current()
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else { failed = true; return }
            let parts = Calendar.current.dateComponents([.hour, .minute], from: chosen)
            let content = UNMutableNotificationContent()
            content.title = "Sakura Guitar"
            content.body = vi ? "Đến giờ tập đàn rồi." : "Time to practise guitar."
            content.sound = .default
            try await center.add(UNNotificationRequest(identifier: identifier, content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: true)))
            minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            editing = false
        } catch { failed = true }
    }
}
