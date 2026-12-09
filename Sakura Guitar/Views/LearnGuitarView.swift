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
            let vPad: CGFloat = isCompactHeight ? 10 : 18
            let contentWidth = max(320, min(GuitarTheme.canvasMaxWidth, geo.size.width - hPad * 2))
            let leftWidth = isCompactHeight
                ? min(295, max(236, contentWidth * 0.36))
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

    // MARK: - Left Zone: Focal "Bài tiếp theo" + Quick Pills

    private func leftFocalColumn(isCompactHeight: Bool) -> some View {
        VStack(alignment: .leading, spacing: isCompactHeight ? 10 : 14) {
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

    private func focalContinueCard(isCompactHeight: Bool) -> some View {
        let target = continueTarget

        return VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 14) {
            HStack(spacing: 8) {
                Text("BÀI TIẾP THEO")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.mint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.mintSoft, in: Capsule())

                if let target {
                    Text(target.unitTitle)
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)
            }

            if let target {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: isCompactHeight ? 4 : 6) {
                        Text(target.item.title)
                            .font(.system(isCompactHeight ? .headline : .title2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)

                        if let subtitle = itemSubtitle(target.item) {
                            Text(subtitle)
                                .font(.system(isCompactHeight ? .caption : .subheadline, design: .rounded, weight: .medium))
                                .foregroundStyle(GuitarTheme.muted)
                                .lineLimit(isCompactHeight ? 1 : 2)
                        }
                    }

                    Spacer(minLength: 4)

                    heroBadge(for: target.item, compact: isCompactHeight)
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
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: isCompactHeight ? 46 : 56, radius: 16))
            } else {
                Text("Sẵn sàng chơi đàn")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
            }
        }
        .guitarCard(padding: isCompactHeight ? 13 : 18, radius: 22)
    }

    private func heroBadge(for item: CurriculumItem, compact: Bool) -> some View {
        let size: CGFloat = compact ? 44 : 56
        let tint: Color
        let icon: String
        switch item {
        case .lesson(let lesson):
            tint = GuitarTheme.track(lesson.track)
            icon = lesson.track.icon
        case .drill:
            tint = GuitarTheme.tangerine
            icon = "questionmark.circle.fill"
        case .theory:
            tint = GuitarTheme.lavender
            icon = "lightbulb.fill"
        }

        return Image(systemName: icon)
            .font(.system(size: compact ? 19 : 24, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: compact ? 13 : 16, style: .continuous)
                        .fill(GuitarTheme.lipColor(for: tint))
                        .offset(y: 2.5)
                    RoundedRectangle(cornerRadius: compact ? 13 : 16, style: .continuous)
                        .fill(tint)
                }
            }
            .padding(.bottom, 2.5)
            .accessibilityHidden(true)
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
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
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
            .frame(maxWidth: .infinity, minHeight: isCompactHeight ? 44 : 52)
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

    // MARK: - Right Zone: Colorful Chapter Cards

    private func rightChaptersColumn(isCompactHeight: Bool) -> some View {
        let units = curriculum?.units ?? []
        let totalItems = units.reduce(0) { $0 + $1.items.count }
        let totalDone = units.reduce(0) { acc, unit in
            acc + unit.items.filter { completed.contains($0) }.count
        }

        return VStack(alignment: .leading, spacing: isCompactHeight ? 10 : 14) {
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
                // iPhone Landscape: crisp horizontal swipeable carousel of tall colorful chapters
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(Array(units.enumerated()), id: \.element.id) { index, unit in
                            chapterCard(unit: unit, index: index, compact: true)
                                .frame(width: 212)
                        }
                        if let chords = curriculum?.chords, !chords.isEmpty {
                            chordLibraryChapterCard(chordsCount: chords.count, compact: true)
                                .frame(width: 190)
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.trailing, 8)
                }
            } else {
                // iPad Landscape: clean 3-column grid with generous breathing room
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
        let lip = GuitarTheme.lipColor(for: color)
        let done = unit.items.filter { completed.contains($0) }.count
        let total = max(1, unit.items.count)
        let ratio = CGFloat(done) / CGFloat(total)
        let isCompletedAll = done >= total

        return Button {
            open(.unit(unit.id))
        } label: {
            VStack(alignment: .leading, spacing: compact ? 10 : 12) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: unit.icon)
                        .font(.system(compact ? .body : .title3, design: .rounded, weight: .bold))
                        .foregroundStyle(color)
                        .frame(width: compact ? 38 : 44, height: compact ? 38 : 44)
                        .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Spacer(minLength: 4)

                    Text("\(done)/\(total)")
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.24), in: Capsule())
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("CHƯƠNG \(index + 1)")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(.white.opacity(0.84))

                    Text(unit.title)
                        .font(.system(compact ? .headline : .title3, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if uiMode == .pro,
                       let nextID = unit.items.first(where: { !completed.contains($0) }),
                       let nextItem = curriculum?.item(nextID) {
                        Text(nextItem.title)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.88))
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: compact ? 6 : 10)

                VStack(alignment: .leading, spacing: 6) {
                    GeometryReader { bar in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(.white.opacity(0.28))
                            Capsule()
                                .fill(.white)
                                .frame(width: max(done > 0 ? 12 : 0, bar.size.width * min(1, ratio)))
                        }
                    }
                    .frame(height: 8)

                    HStack {
                        Text(isCompletedAll ? "Hoàn thành ✓" : (done > 0 ? "Đang học" : "Bắt đầu"))
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(.white.opacity(0.95))
                        Spacer()
                        Image(systemName: "arrow.right.circle.fill")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                    }
                }
            }
            .padding(compact ? 14 : 16)
            .frame(maxWidth: .infinity, minHeight: compact ? 188 : 186, alignment: .topLeading)
            .background {
                let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
                ZStack {
                    shape.fill(lip).offset(y: 4)
                    shape.fill(color)
                    shape.stroke(.white.opacity(0.22), lineWidth: 1)
                }
            }
            .padding(.bottom, 4)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 22, lipDepth: 4))
        .accessibilityLabel("\(unit.title), \(done) trên \(total) bài")
    }

    private func chordLibraryChapterCard(chordsCount: Int, compact: Bool) -> some View {
        let color = GuitarTheme.lavender
        let lip = GuitarTheme.lipColor(for: color)

        return Button {
            open(.chordLibrary)
        } label: {
            VStack(alignment: .leading, spacing: compact ? 10 : 12) {
                HStack {
                    Image(systemName: "square.grid.3x3.fill")
                        .font(.system(compact ? .body : .title3, design: .rounded, weight: .bold))
                        .foregroundStyle(color)
                        .frame(width: compact ? 38 : 44, height: compact ? 38 : 44)
                        .background(.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    Spacer()
                    Text("\(chordsCount)")
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(.white.opacity(0.24), in: Capsule())
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("TRA CỨU")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(.white.opacity(0.84))
                    Text("18 Hợp âm")
                        .font(.system(compact ? .headline : .title3, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                }

                Spacer(minLength: compact ? 6 : 10)

                HStack {
                    Text("Nghe & xem tay bấm")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(.white.opacity(0.95))
                    Spacer()
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                }
            }
            .padding(compact ? 14 : 16)
            .frame(maxWidth: .infinity, minHeight: compact ? 188 : 186, alignment: .topLeading)
            .background {
                let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
                ZStack {
                    shape.fill(lip).offset(y: 4)
                    shape.fill(color)
                    shape.stroke(.white.opacity(0.22), lineWidth: 1)
                }
            }
            .padding(.bottom, 4)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 22, lipDepth: 4))
    }

    // MARK: - Helpers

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
