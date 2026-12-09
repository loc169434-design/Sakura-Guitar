import SwiftUI

struct LearnGuitarView: View {
    let curriculum: Curriculum?
    let completed: Set<String>
    var streakSummary: WarmupSummary? = nil
    var onOpenStreak: () -> Void = {}
    let open: (GuitarRoute) -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @AppStorage(GuitarUIMode.storageKey) private var uiMode: GuitarUIMode = .easy

    private var continueTarget: (item: CurriculumItem, unitTitle: String)? {
        Self.continueTarget(in: curriculum, completed: completed)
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
            let vPad: CGFloat = isCompactHeight ? 8 : 18
            let contentWidth = max(320, min(GuitarTheme.canvasMaxWidth, geo.size.width - hPad * 2))
            let leftWidth = isCompactHeight
                ? min(295, max(240, contentWidth * 0.36))
                : min(410, max(320, contentWidth * 0.37))

            HStack(alignment: .top, spacing: isCompactHeight ? 14 : 22) {
                leftFocalColumn(isCompactHeight: isCompactHeight)
                    .frame(width: leftWidth)

                rightChaptersColumn(isCompactHeight: isCompactHeight)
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

    // MARK: - Left Zone: Illustrated "Bài tiếp theo" + Quick Pills

    private func leftFocalColumn(isCompactHeight: Bool) -> some View {
        VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 14) {
            focalContinueCard(isCompactHeight: isCompactHeight)

            HStack(spacing: 10) {
                quickShortcutPill(
                    title: "Ôn 30 giây",
                    icon: "bolt.fill",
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
            }

            if !isCompactHeight {
                todaySummaryCard
            }
        }
    }

    private func focalContinueCard(isCompactHeight: Bool) -> some View {
        let target = continueTarget

        return VStack(alignment: .leading, spacing: isCompactHeight ? 7 : 12) {
            if let target {
                let style = itemVisualStyle(target.item)

                ZStack(alignment: .topLeading) {
                    LessonArtView(
                        spec: LessonArtwork.coverSpec(forItem: target.item),
                        height: isCompactHeight ? 78 : 138,
                        cornerRadius: 15,
                        tint: style.tint,
                        fallbackIcon: style.icon
                    )

                    Text("BÀI TIẾP THEO")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.mint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(GuitarTheme.surface.opacity(0.94), in: Capsule())
                        .padding(8)
                }

                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(target.unitTitle)
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                .foregroundStyle(style.tint)
                                .lineLimit(1)
                            if let subtitle = itemSubtitle(target.item) {
                                Text("· \(subtitle)")
                                    .font(.system(.caption2, design: .rounded, weight: .medium))
                                    .foregroundStyle(GuitarTheme.muted)
                                    .lineLimit(1)
                            }
                        }

                        Text(target.item.title)
                            .font(.system(isCompactHeight ? .subheadline : .title3, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .lineLimit(isCompactHeight ? 1 : 2)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: 4)

                    if !isCompactHeight {
                        Image(systemName: style.icon)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(style.tint, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    }
                }

                if !isCompactHeight {
                    heroPreviewRow(for: target.item)
                }

                Button {
                    open(Self.route(for: target.item))
                } label: {
                    HStack(spacing: 8) {
                        Text("BẮT ĐẦU")
                            .font(.system(isCompactHeight ? .subheadline : .headline, design: .rounded, weight: .bold))
                        Image(systemName: "play.fill")
                            .font(.system(isCompactHeight ? .caption : .subheadline, weight: .bold))
                    }
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: isCompactHeight ? 42 : 54, radius: 14))
            } else {
                Text("Sẵn sàng chơi đàn")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
            }
        }
        .guitarCard(padding: isCompactHeight ? 10 : 14, radius: 22)
    }

    private var todaySummaryCard: some View {
        let summary = streakSummary ?? WarmupStore.loadSummary()
        return Button(action: onOpenStreak) {
            HStack(spacing: 12) {
                StreakFlame(size: 30, lit: summary.activeToday)

                VStack(alignment: .leading, spacing: 2) {
                    Text(summary.passedToday ? "Hôm nay đã khởi động ✓" : "Giữ chuỗi \(summary.streakDays) ngày")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                    Text(summary.passedToday ? "Tiếp tục bài mới hoặc ôn hợp âm" : "Ôn nhanh \(summary.requiredToday) câu để thắp lửa")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(GuitarTheme.muted)
                }

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.muted)
            }
            .guitarCard(padding: 14, radius: 18)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 18, lipDepth: 3.5))
    }

    @ViewBuilder
    private func heroPreviewRow(for item: CurriculumItem) -> some View {
        if case .lesson(let lesson) = item,
           let chords = curriculum?.chords,
           !chords.isEmpty {
            let names = orderedUniqueChordNames(in: lesson, known: Set(chords.map(\.name)))
            if !names.isEmpty {
                HStack(spacing: 8) {
                    ForEach(Array(names.prefix(4)), id: \.self) { name in
                        Text(name)
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(GuitarTheme.raised, in: Capsule())
                            .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
                    }
                    Spacer()
                }
            }
        }
    }

    private func quickShortcutPill(
        title: String,
        icon: String,
        tint: Color,
        isCompactHeight: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(isCompactHeight ? .caption : .subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: isCompactHeight ? 26 : 32, height: isCompactHeight ? 26 : 32)
                    .background(tint, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                Text(title)
                    .font(.system(isCompactHeight ? .caption : .subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, isCompactHeight ? 10 : 12)
            .frame(maxWidth: .infinity, minHeight: isCompactHeight ? 42 : 52)
            .background {
                let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
                ZStack {
                    shape.fill(GuitarTheme.lip).offset(y: 3)
                    shape.fill(GuitarTheme.surface)
                    shape.stroke(GuitarTheme.border, lineWidth: 1.5)
                }
            }
            .padding(.bottom, 3)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 16, lipDepth: 3))
    }

    // MARK: - Right Zone: Tactile Illustrated Story Chapter Cards

    private func rightChaptersColumn(isCompactHeight: Bool) -> some View {
        let units = curriculum?.units ?? []
        let totalItems = units.reduce(0) { $0 + $1.items.count }
        let totalDone = units.reduce(0) { acc, unit in
            acc + unit.items.filter { completed.contains($0) }.count
        }

        return VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 14) {
            HStack(spacing: 10) {
                Text("Chương học")
                    .font(.system(isCompactHeight ? .headline : .title2, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)

                Text("\(totalDone)/\(max(1, totalItems)) bài")
                    .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.mint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.mintSoft, in: Capsule())

                Spacer()

                EasyModeToggleButton()
            }

            if isCompactHeight {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(Array(units.enumerated()), id: \.element.id) { index, unit in
                            chapterCard(unit: unit, index: index, compact: true)
                                .frame(width: 224)
                        }
                        if let chords = curriculum?.chords, !chords.isEmpty {
                            chordLibraryChapterCard(chordsCount: chords.count, compact: true)
                                .frame(width: 210)
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.trailing, 8)
                }
            } else {
                ScrollView(showsIndicators: false) {
                    LazyVGrid(columns: chapterGridColumns, spacing: 14) {
                        ForEach(Array(units.enumerated()), id: \.element.id) { index, unit in
                            chapterCard(unit: unit, index: index, compact: false)
                        }
                        if let chords = curriculum?.chords, !chords.isEmpty {
                            chordLibraryChapterCard(chordsCount: chords.count, compact: false)
                        }
                    }
                    .padding(.bottom, 12)
                }
            }
        }
    }

    private var chapterGridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: 3)
    }

    private func chapterCard(unit: CourseUnit, index: Int, compact: Bool) -> some View {
        let color = unitColor(unit.color, index: index)
        let done = unit.items.filter { completed.contains($0) }.count
        let total = max(1, unit.items.count)
        let ratio = CGFloat(done) / CGFloat(total)
        let isCompletedAll = done >= total

        return Button {
            open(.unit(unit.id))
        } label: {
            VStack(alignment: .leading, spacing: compact ? 8 : 10) {
                ZStack(alignment: .top) {
                    LessonArtView(
                        spec: LessonArtwork.coverSpec(forUnit: unit.id),
                        height: compact ? 98 : 108,
                        cornerRadius: 15,
                        tint: color,
                        fallbackIcon: unit.icon
                    )

                    HStack {
                        Image(systemName: unit.icon)
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(color)
                            .frame(width: 28, height: 28)
                            .background(.white.opacity(0.95), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)

                        Spacer()

                        Text("\(done)/\(total)")
                            .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.black.opacity(0.58), in: Capsule())
                    }
                    .padding(7)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("CHƯƠNG \(index + 1)")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(color.opacity(0.13), in: Capsule())

                    Text(unit.title)
                        .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)

                    if uiMode == .pro,
                       let nextID = unit.items.first(where: { !completed.contains($0) }),
                       let nextItem = curriculum?.item(nextID) {
                        Text(nextItem.title)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(GuitarTheme.muted)
                            .lineLimit(1)
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    GeometryReader { bar in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(GuitarTheme.raised)
                            Capsule()
                                .fill(color)
                                .frame(width: max(done > 0 ? 10 : 0, bar.size.width * min(1, ratio)))
                        }
                    }
                    .frame(height: 7)

                    HStack {
                        Text(isCompletedAll ? "Hoàn thành ✓" : (done > 0 ? "Đang học" : "Bắt đầu"))
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.muted)
                        Spacer()
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(color)
                    }
                }
            }
            .guitarCard(padding: 10, radius: 20)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 20, lipDepth: 3.5))
        .accessibilityLabel("\(unit.title), \(done) trên \(total) bài")
    }

    private func chordLibraryChapterCard(chordsCount: Int, compact: Bool) -> some View {
        let color = GuitarTheme.lavender

        return Button {
            open(.chordLibrary)
        } label: {
            VStack(alignment: .leading, spacing: compact ? 8 : 10) {
                ZStack(alignment: .top) {
                    LessonArtView(
                        spec: LessonArtwork.coverSpec(forUnit: "chord-library"),
                        height: compact ? 98 : 108,
                        cornerRadius: 15,
                        tint: color,
                        fallbackIcon: "square.grid.3x3.fill"
                    )

                    HStack {
                        Image(systemName: "square.grid.3x3.fill")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(color)
                            .frame(width: 28, height: 28)
                            .background(.white.opacity(0.95), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)

                        Spacer()

                        Text("\(chordsCount)")
                            .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.black.opacity(0.58), in: Capsule())
                    }
                    .padding(7)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("TRA CỨU")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(color.opacity(0.13), in: Capsule())

                    Text("18 Hợp âm")
                        .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)
                }

                Spacer(minLength: 2)

                HStack {
                    Text("Nghe & xem tay bấm")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.muted)
                    Spacer()
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(color)
                }
            }
            .guitarCard(padding: 10, radius: 20)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 20, lipDepth: 3.5))
    }

    // MARK: - Helpers

    private func itemVisualStyle(_ item: CurriculumItem) -> (tint: Color, icon: String) {
        switch item {
        case .lesson(let lesson):
            return (GuitarTheme.track(lesson.track), lesson.track.icon)
        case .drill:
            return (GuitarTheme.tangerine, "questionmark.circle.fill")
        case .theory:
            return (GuitarTheme.lavender, "lightbulb.fill")
        }
    }

    private func itemSubtitle(_ item: CurriculumItem) -> String? {
        switch item {
        case .lesson(let lesson):
            return lesson.style?.capitalized ?? lesson.track.rawValue
        case .drill:
            return "Trắc nghiệm nhanh"
        case .theory:
            return "Kiến thức cốt lõi"
        }
    }

    private func orderedUniqueChordNames(in lesson: GuitarLesson, known: Set<String>) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for event in lesson.events {
            guard let chord = event.chord, known.contains(chord), !seen.contains(chord) else { continue }
            seen.insert(chord)
            result.append(chord)
        }
        return result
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
