import SwiftUI

struct LearnGuitarView: View {
    let curriculum: Curriculum?
    let completed: Set<String>
    var streakSummary: WarmupSummary? = nil
    var starStore: StarProgressStore = StarProgressStore()
    var heartsState: HeartsState = HeartsState()
    var onOpenStreak: () -> Void = {}
    var onOpenSubscription: () -> Void = {}
    let open: (GuitarRoute) -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var selectedTier: DifficultyTier? = nil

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
                : min(410, max(320, contentWidth * 0.37))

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
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: - Left Zone: "BÀI HỌC TIẾP THEO" + 3 Quick Pills

    private func leftFocalColumn(isCompactHeight: Bool) -> some View {
        let overview = WarmupStore.dailyOverview(curriculum: curriculum, completed: completed)
        let summary = streakSummary ?? WarmupStore.loadSummary()
        let reviewTitle: String = if summary.passedToday {
            "Ôn thêm"
        } else if let due = overview?.dueCount {
            isCompactHeight ? "Ôn (\(due))" : "Ôn mỗi ngày (\(due))"
        } else {
            "Ôn mỗi ngày"
        }

        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: isCompactHeight ? 7 : 12) {
                focalSubLessonCard(isCompactHeight: isCompactHeight)

                HStack(spacing: 8) {
                    quickShortcutPill(
                        title: reviewTitle,
                        icon: "arrow.triangle.2.circlepath.circle.fill",
                        tint: GuitarTheme.tangerine,
                        isCompactHeight: isCompactHeight
                    ) {
                        open(.warmup)
                    }

                    quickShortcutPill(
                        title: "Lộ trình",
                        icon: "calendar",
                        tint: GuitarTheme.teal,
                        isCompactHeight: isCompactHeight
                    ) {
                        open(.program)
                    }

                    quickShortcutPill(
                        title: isCompactHeight ? "Trình độ" : "Kiểm tra",
                        icon: "target",
                        tint: GuitarTheme.lavender,
                        isCompactHeight: isCompactHeight
                    ) {
                        open(.placement)
                    }
                }

                todaySummaryCard(overview: overview, summary: summary, isCompactHeight: isCompactHeight)
            }
            .padding(.bottom, isCompactHeight ? 6 : 2)
        }
    }

    private func focalSubLessonCard(isCompactHeight: Bool) -> some View {
        let nextPair = Self.nextSubLesson(in: curriculum, starStore: starStore, tier: selectedTier)

        return VStack(alignment: .leading, spacing: isCompactHeight ? 6 : 11) {
            if let nextPair {
                let sub = nextPair.subLesson
                let stars = starStore.stars(for: sub.id)
                let tierColor = tierBadgeColor(sub.tier)
                let stepsText = sub.exercises.map(\.shortLabel).prefix(3).joined(separator: " · ")

                ZStack(alignment: .topLeading) {
                    LessonArtView(
                        spec: sub.coverSpec,
                        height: isCompactHeight ? 72 : 130,
                        cornerRadius: 15,
                        tint: tierColor,
                        fallbackIcon: "guitars.fill"
                    )

                    HStack {
                        Text("BÀI HỌC TIẾP THEO")
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.mint)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(GuitarTheme.surface.opacity(0.94), in: Capsule())

                        Spacer()

                        Text(sub.tier.title)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(tierColor.opacity(0.92), in: Capsule())
                    }
                    .padding(7)
                }

                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(nextPair.unitTitle)
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                .foregroundStyle(tierColor)
                                .lineLimit(1)
                            Text("· \(stepsText)")
                                .font(.system(.caption2, design: .rounded, weight: .medium))
                                .foregroundStyle(GuitarTheme.muted)
                                .lineLimit(1)
                        }

                        Text(sub.title)
                            .font(.system(isCompactHeight ? .subheadline : .title3, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .lineLimit(isCompactHeight ? 1 : 2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 4)

                    StarRow(filled: stars, size: isCompactHeight ? 13 : 16)
                }

                Button {
                    open(.subLesson(sub.id))
                } label: {
                    HStack(spacing: 8) {
                        Text("BẮT ĐẦU HỌC")
                            .font(.system(isCompactHeight ? .subheadline : .headline, design: .rounded, weight: .bold))
                        Image(systemName: "play.fill")
                            .font(.system(isCompactHeight ? .caption : .subheadline, weight: .bold))
                    }
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: isCompactHeight ? 44 : 52, radius: 14))
            } else {
                Text("Sẵn sàng chơi đàn")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
            }
        }
        .guitarCard(padding: isCompactHeight ? 10 : 14, radius: 22)
    }

    private func todaySummaryCard(overview: WarmupEngine.DailyReviewOverview?, summary: WarmupSummary, isCompactHeight: Bool = false) -> some View {
        let dueLine: String = if let titles = overview?.dueTitles, !titles.isEmpty {
            "Hôm nay ôn: " + titles.prefix(2).joined(separator: " · ")
        } else if summary.passedToday {
            "Tiếp tục bài mới hoặc lấy 3★ bài cũ"
        } else {
            "Ôn nhanh \(summary.requiredToday) câu để giữ trí nhớ dài hạn"
        }

        return VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 10) {
            Button(action: onOpenStreak) {
                HStack(spacing: isCompactHeight ? 8 : 10) {
                    StreakFlame(size: isCompactHeight ? 24 : 28, lit: summary.activeToday)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(summary.passedToday ? "Đã ôn bài hôm nay ✓" : "Ôn bài mỗi ngày · Chuỗi \(summary.streakDays) ngày")
                            .font(.system(isCompactHeight ? .caption : .subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .lineLimit(1)
                        Text(dueLine)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(GuitarTheme.muted)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)

                    Image(systemName: "flame.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(summary.activeToday ? GuitarTheme.tangerine : GuitarTheme.muted)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            HStack(spacing: 8) {
                if let weak = overview?.weakestSkillLabel {
                    Label("Trọng tâm: \(weak)", systemImage: "sparkles")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .foregroundStyle(GuitarTheme.teal)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(GuitarTheme.teal.opacity(0.11), in: Capsule())
                }

                Spacer(minLength: 4)

                Button {
                    open(.warmup)
                } label: {
                    HStack(spacing: 4) {
                        Text(summary.passedToday ? "Ôn thêm" : "Ôn ngay")
                        Image(systemName: "arrow.right")
                    }
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(summary.passedToday ? GuitarTheme.teal : GuitarTheme.tangerine, in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .guitarCard(padding: isCompactHeight ? 10 : 13, radius: 18)
    }

    private func quickShortcutPill(
        title: String,
        icon: String,
        tint: Color,
        isCompactHeight: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: isCompactHeight ? 11 : 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: isCompactHeight ? 24 : 28, height: isCompactHeight ? 24 : 28)
                    .background(tint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(title)
                    .font(.system(isCompactHeight ? .caption2 : .caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, isCompactHeight ? 7 : 9)
            .frame(maxWidth: .infinity, minHeight: isCompactHeight ? 44 : 48)
            .background {
                let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
                ZStack {
                    shape.fill(GuitarTheme.lip).offset(y: 3)
                    shape.fill(GuitarTheme.surface)
                    shape.stroke(GuitarTheme.border, lineWidth: 1.5)
                }
            }
            .padding(.bottom, 3)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 14, lipDepth: 3))
    }

    // MARK: - Right Zone: 4 Difficulty Tiers + Tactile Illustrated Story Chapters

    private func rightChaptersColumn(isCompactHeight: Bool, contentWidth: CGFloat) -> some View {
        let units = filteredUnits
        let totalStars = curriculum.map { starStore.totalStars(in: $0) } ?? (earned: 0, max: 0)

        return VStack(alignment: .leading, spacing: isCompactHeight ? 7 : 11) {
            HStack(spacing: 8) {
                Text("Chương học")
                    .font(.system(isCompactHeight ? .headline : .title2, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)

                HStack(spacing: 4) {
                    Image(systemName: "star.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GuitarTheme.starGold)
                    Text("\(totalStars.earned)/\(max(1, totalStars.max))★")
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.color(0x92400E))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(GuitarTheme.starGold.opacity(0.24), in: Capsule())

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
                tierChip(
                    title: "Tất cả",
                    tint: GuitarTheme.ink,
                    selected: selectedTier == nil,
                    compact: isCompactHeight
                ) {
                    selectedTier = nil
                }

                ForEach(DifficultyTier.allCases) { tier in
                    let color = tierBadgeColor(tier)
                    tierChip(
                        title: tier.title,
                        tint: color,
                        selected: selectedTier == tier,
                        compact: isCompactHeight
                    ) {
                        selectedTier = tier
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func tierChip(
        title: String,
        tint: Color,
        selected: Bool,
        compact: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            Text(title)
                .font(.system(compact ? .caption2 : .caption, design: .rounded, weight: .bold))
                .foregroundStyle(selected ? .white : GuitarTheme.ink)
                .padding(.horizontal, compact ? 10 : 12)
                .frame(height: compact ? 34 : 38)
                .background {
                    let shape = Capsule()
                    ZStack {
                        if selected {
                            shape.fill(GuitarTheme.lipColor(for: tint)).offset(y: 2)
                            shape.fill(tint)
                        } else {
                            shape.fill(GuitarTheme.lip).offset(y: 2)
                            shape.fill(GuitarTheme.surface)
                            shape.stroke(GuitarTheme.border, lineWidth: 1.2)
                        }
                    }
                }
                .padding(.bottom, 2)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
        let cols = contentWidth < 900 ? 2 : 3
        return Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: cols)
    }

    private func chapterCard(unit: CourseUnit, index: Int, compact: Bool) -> some View {
        let color = unitColor(unit.color, index: index)
        let tier = DifficultyTier.tier(forUnitID: unit.id)
        let tierColor = tierBadgeColor(tier)
        let subs = curriculum.map { CourseProgression.subLessons(for: unit, in: $0) } ?? []
        let stars = curriculum.map { starStore.unitStars(for: unit, in: $0) } ?? (earned: 0, max: max(1, subs.count * 3))
        let ratio = CGFloat(stars.earned) / CGFloat(max(1, stars.max))

        return Button {
            open(.unit(unit.id))
        } label: {
            VStack(alignment: .leading, spacing: compact ? 6 : 9) {
                ZStack(alignment: .top) {
                    LessonArtView(
                        spec: LessonArtwork.coverSpec(forUnit: unit.id),
                        height: compact ? 84 : 104,
                        cornerRadius: 15,
                        tint: color,
                        fallbackIcon: unit.icon
                    )

                    HStack {
                        Image(systemName: unit.icon)
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(color)
                            .frame(width: 26, height: 26)
                            .background(.white.opacity(0.95), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)

                        Spacer()

                        HStack(spacing: 3) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(GuitarTheme.starGold)
                            Text("\(stars.earned)/\(stars.max)")
                                .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Color.black.opacity(0.62), in: Capsule())
                    }
                    .padding(6)
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text("CHƯƠNG \(index + 1)")
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(color)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(color.opacity(0.13), in: Capsule())

                        Text(tier.shortTitle)
                            .font(.system(size: 9.5, weight: .bold, design: .rounded))
                            .foregroundStyle(tierColor)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(tierColor.opacity(0.14), in: Capsule())
                    }

                    Text(unit.title)
                        .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)
                }

                VStack(alignment: .leading, spacing: 4) {
                    GeometryReader { bar in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(GuitarTheme.raised)
                            Capsule()
                                .fill(color)
                                .frame(width: max(stars.earned > 0 ? 10 : 0, bar.size.width * min(1, ratio)))
                        }
                    }
                    .frame(height: 6)

                    HStack {
                        Text("\(subs.count) bài · \(unit.items.count) phần")
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.muted)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(color)
                    }
                }
            }
            .guitarCard(padding: compact ? 9 : 10, radius: 20)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 20, lipDepth: 3.5))
        .accessibilityLabel("\(unit.title), \(stars.earned) trên \(stars.max) sao")
    }

    private func chordLibraryChapterCard(chordsCount: Int, compact: Bool) -> some View {
        let color = GuitarTheme.lavender

        return Button {
            open(.chordLibrary)
        } label: {
            VStack(alignment: .leading, spacing: compact ? 6 : 9) {
                ZStack(alignment: .top) {
                    LessonArtView(
                        spec: LessonArtwork.coverSpec(forUnit: "chord-library"),
                        height: compact ? 84 : 104,
                        cornerRadius: 15,
                        tint: color,
                        fallbackIcon: "square.grid.3x3.fill"
                    )

                    HStack {
                        Image(systemName: "square.grid.3x3.fill")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(color)
                            .frame(width: 26, height: 26)
                            .background(.white.opacity(0.95), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)

                        Spacer()

                        Text("3D")
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Color.black.opacity(0.62), in: Capsule())
                    }
                    .padding(6)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("TRA CỨU 3D")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(color)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(color.opacity(0.13), in: Capsule())

                    Text("\(chordsCount) Hợp âm")
                        .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)
                }

                Spacer(minLength: 2)

                HStack {
                    Text("Bàn tay 3D & nghe thử")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(1)
                    Spacer()
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(color)
                }
            }
            .guitarCard(padding: compact ? 9 : 10, radius: 20)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 20, lipDepth: 3.5))
    }

    // MARK: - Helpers

    private func tierBadgeColor(_ tier: DifficultyTier) -> Color {
        switch tier {
        case .beginner: return GuitarTheme.primary
        case .elementary: return GuitarTheme.teal
        case .intermediate: return GuitarTheme.tangerine
        case .advanced: return GuitarTheme.lavender
        }
    }

    private func unitColor(_ key: String, index: Int) -> Color {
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
