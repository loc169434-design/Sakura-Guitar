import Charts
import SwiftUI

struct LearnGuitarView: View {
    let curriculum: Curriculum?
    let completed: Set<String>
    var streakSummary: WarmupSummary? = nil
    var onOpenStreak: () -> Void = {}
    let open: (GuitarRoute) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(GuitarUIMode.storageKey) private var uiMode: GuitarUIMode = .easy
    @AppStorage("guitar.skills.v1") private var storedSkills = Data()
    @State private var showSettings = false
    @State private var localWarmupSummary = WarmupStore.loadSummary()
    @State private var dailyHistory = WarmupStore.dailyHistory(days: 7)

    private var warmupSummary: WarmupSummary {
        streakSummary ?? localWarmupSummary
    }

    private var tracker: SkillTracker {
        SkillStore.load(from: storedSkills)
    }

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var continueTarget: (item: CurriculumItem, unitTitle: String)? {
        Self.continueTarget(in: curriculum, completed: completed)
    }

    static func continueTarget(in curriculum: Curriculum?, completed: Set<String>) -> (item: CurriculumItem, unitTitle: String)? {
        guard let curriculum else { return nil }
        // First unit that has partial progress -> its first incomplete item
        for unit in curriculum.units {
            let hasAnyDone = unit.items.contains { completed.contains($0) }
            if hasAnyDone, let nextID = unit.items.first(where: { !completed.contains($0) }),
               let item = curriculum.item(nextID) {
                return (item, unit.title)
            }
        }
        // Else first incomplete item across units
        for unit in curriculum.units {
            if let nextID = unit.items.first(where: { !completed.contains($0) }),
               let item = curriculum.item(nextID) {
                if completed.isEmpty, let intro = curriculum.item("th-strings") {
                    return (intro, "Nốt nhạc")
                }
                return (item, unit.title)
            }
        }
        // Fallback when everything is done or empty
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
        GeometryReader { proxy in
            let maxW = isWide ? GuitarTheme.canvasMaxWidth : 680
            let effectiveWidth = min(maxW, max(0, proxy.size.width - 36))

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 10) {
                        Text("Học")
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                        if uiMode == .easy || !isWide {
                            streakChip
                        }
                        if uiMode == .easy {
                            EasyModeToggleButton()
                        }
                        Button { showSettings = true } label: {
                            Image(systemName: "gearshape.fill")
                        }
                        .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.surface, foreground: GuitarTheme.muted, size: 44))
                        .accessibilityLabel("Cài đặt")
                    }

                    if uiMode == .easy {
                        easyLearnContent(width: effectiveWidth)
                    } else if isWide {
                        iPadBentoContent(width: effectiveWidth)
                    } else {
                        if let target = continueTarget {
                            heroCard(item: target.item, unitTitle: target.unitTitle)
                        }

                        if let curriculum {
                            let units = curriculum.units
                            let pairCount = units.count - units.count % 2
                            LazyVGrid(columns: GuitarTheme.twoColumnGrid(spacing: 12), spacing: 12) {
                                ForEach(units.prefix(pairCount)) { unit in
                                    unitCard(unit)
                                }
                            }
                            if units.count % 2 == 1, let last = units.last {
                                unitCard(last)
                            }

                            chordLibraryCard(curriculum.chords)
                        }
                    }

                    if uiMode == .pro {
                        CatalogStatus(catalog: curriculum.map { LessonCatalog(lessons: $0.lessons, invalidIDs: $0.invalidLessonIDs) })
                    } else if curriculum == nil {
                        CatalogStatus(catalog: nil)
                    }
                }
                .guitarWidePage(isRegular: isWide)
            }
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .onAppear {
            refreshData()
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "openSettings") {
                showSettings = true
            }
            #endif
        }
        .onChange(of: completed) { _, _ in refreshData() }
        .onChange(of: scenePhase) { _, value in
            if value == .active {
                refreshData()
            }
        }
    }

    private func refreshData() {
        localWarmupSummary = WarmupStore.loadSummary()
        dailyHistory = WarmupStore.dailyHistory(days: 7)
    }

    @ViewBuilder
    private func iPadBentoContent(width effectiveWidth: CGFloat) -> some View {
        let twoColHero = effectiveWidth >= 640

        // Row A: Continue Hero + Streak + Warm-up status
        if twoColHero {
            HStack(alignment: .top, spacing: 14) {
                if let target = continueTarget {
                    iPadHeroCard(item: target.item, unitTitle: target.unitTitle)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                VStack(spacing: 14) {
                    streakBentoCard
                    warmupStatusCard
                }
                .frame(minWidth: 250, idealWidth: 300, maxWidth: 340)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            if let target = continueTarget {
                iPadHeroCard(item: target.item, unitTitle: target.unitTitle)
            }
            HStack(alignment: .top, spacing: 14) {
                streakBentoCard
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                warmupStatusCard
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .fixedSize(horizontal: false, vertical: true)
        }

        if let curriculum {
            // Row B: Adaptive 3-4 column unit grid (2 cols on narrow iPad mini portrait)
            SectionHeader("Giáo trình", icon: "books.vertical.fill", tint: GuitarTheme.lavender)
            LazyVGrid(columns: GuitarTheme.bentoColumns(for: effectiveWidth, spacing: 14), spacing: 14) {
                ForEach(curriculum.units) { unit in
                    unitCard(unit)
                }
            }

            // Row C: Weekly Swift Charts bar chart + Skills & Weakest Drill recommendations
            if effectiveWidth >= 640 {
                HStack(alignment: .top, spacing: 14) {
                    weeklyChartCard
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    skillsBentoCard(curriculum: curriculum)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                weeklyChartCard
                skillsBentoCard(curriculum: curriculum)
            }

            // Row D: Chord strip (8 diagrams) + Featured songs (4 credited songs)
            chordStripCard(chords: curriculum.chords, width: effectiveWidth)
            featuredSongsCard(lessons: curriculum.lessons, width: effectiveWidth)
        }
    }

    @ViewBuilder
    private func easyLearnContent(width effectiveWidth: CGFloat) -> some View {
        let twoColHero = isWide && effectiveWidth >= 640

        if twoColHero {
            HStack(alignment: .top, spacing: 14) {
                if let target = continueTarget {
                    easyHeroCard(item: target.item)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }

                VStack(spacing: 14) {
                    streakBentoCard
                    if !warmupSummary.passedToday {
                        easyWarmupButton
                    }
                }
                .frame(minWidth: 250, idealWidth: max(260, effectiveWidth * 0.38), maxWidth: 400)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            if let target = continueTarget {
                easyHeroCard(item: target.item)
            }
            if !warmupSummary.passedToday {
                easyWarmupButton
            }
        }

        if let curriculum {
            let columns = isWide
                ? GuitarTheme.bentoColumns(for: effectiveWidth, spacing: 14)
                : GuitarTheme.twoColumnGrid(spacing: 12)
            LazyVGrid(columns: columns, spacing: isWide ? 14 : 12) {
                ForEach(curriculum.units) { unit in
                    easyUnitTile(unit)
                }
                easyChordLibraryTile(chordsCount: curriculum.chords.count)
            }
        }
    }

    private func easyHeroCard(item: CurriculumItem) -> some View {
        let playButton = PulsingPlayButton(
            size: 100,
            tint: GuitarTheme.mint,
            accessibilityLabel: "Chơi \(item.title)"
        ) {
            open(Self.route(for: item))
        }

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Chơi tiếp")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.18), in: Capsule())

                Text(item.title)
                    .font(.system(isWide ? .title : .title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.85)
            }

            Spacer(minLength: 0)

            HStack(alignment: .center, spacing: 12) {
                easyHeroPreview(for: item)
                Spacer(minLength: 4)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        TapHint()
                        playButton
                    }
                    VStack(spacing: 6) {
                        playButton
                        TapHint()
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: isWide ? 240 : 220, alignment: .leading)
        .background(GuitarTheme.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(.white.opacity(0.12), lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .onTapGesture { open(Self.route(for: item)) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Chơi tiếp \(item.title)")
    }

    @ViewBuilder
    private func easyHeroPreview(for item: CurriculumItem) -> some View {
        let shape: ChordShape? = switch item {
        case .lesson(let lesson):
            orderedUniqueChordNames(in: lesson).first.flatMap { curriculum?.chord($0) }
        case .drill(let drill):
            (drill.params.chords ?? []).first.flatMap { curriculum?.chord($0) }
        case .theory(let card):
            if card.slides.first?.visual == "barre" {
                curriculum?.chord("F·chặn") ?? curriculum?.chords.first
            } else {
                curriculum?.chord("Em") ?? curriculum?.chords.first
            }
        }

        if let shape, isChordVisualItem(item) {
            VStack(spacing: 4) {
                ChordDiagramView(shape: shape, size: 96)
                Text(shape.name)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.mint)
            }
            .padding(10)
            .background(.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        } else {
            Image(systemName: "music.note.list")
                .font(.system(size: 46, weight: .bold))
                .foregroundStyle(GuitarTheme.mint)
                .frame(width: 96, height: 96)
                .background(.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .accessibilityHidden(true)
        }
    }

    private func isChordVisualItem(_ item: CurriculumItem) -> Bool {
        switch item {
        case .lesson(let lesson):
            return lesson.track == .chords && !orderedUniqueChordNames(in: lesson).isEmpty
        case .drill(let drill):
            return !(drill.params.chords ?? []).isEmpty
        case .theory(let card):
            let visual = card.slides.first?.visual ?? ""
            return visual == "chordDiagramAnatomy" || visual == "barre"
        }
    }

    private var easyWarmupButton: some View {
        Button {
            open(.warmup)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "flame.fill")
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(GuitarTheme.gold)
                    .frame(width: 48, height: 48)
                    .background(GuitarTheme.gold.opacity(0.18), in: Circle())

                Text("Ôn bài")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(GuitarTheme.gold)
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, minHeight: 68)
            .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(GuitarTheme.gold.opacity(0.45), lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ôn bài")
    }

    private func easyUnitTile(_ unit: CourseUnit) -> some View {
        let color = unitColor(unit.color)
        let done = unit.items.filter { completed.contains($0) }.count
        let stars = EasyStars.count(done: done, total: unit.items.count)

        return Button {
            open(.unit(unit.id))
        } label: {
            VStack(spacing: 10) {
                Image(systemName: unit.icon)
                    .font(.system(size: 46, weight: .bold))
                    .foregroundStyle(color)
                    .frame(height: 54)
                    .accessibilityHidden(true)

                Text(easyShortTitle(unit))
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                StarRow(filled: stars, size: 17)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 162)
            .background(
                LinearGradient(
                    colors: [color.opacity(0.42), GuitarTheme.surface],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 26, style: .continuous)
            )
            .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(.white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(unit.title), \(stars) trên 3 sao")
    }

    private func easyChordLibraryTile(chordsCount: Int) -> some View {
        Button {
            open(.chordLibrary)
        } label: {
            VStack(spacing: 10) {
                Image(systemName: "hand.point.up.left.fill")
                    .font(.system(size: 46, weight: .bold))
                    .foregroundStyle(GuitarTheme.teal)
                    .frame(height: 54)
                    .accessibilityHidden(true)

                Text("Hợp âm")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text("\(chordsCount) thế")
                    .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.mint)
                    .frame(height: 18)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 162)
            .background(
                LinearGradient(
                    colors: [GuitarTheme.teal.opacity(0.36), GuitarTheme.surface],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 26, style: .continuous)
            )
            .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .stroke(.white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Thư viện hợp âm")
    }

    private func easyShortTitle(_ unit: CourseUnit) -> String {
        switch unit.id {
        case "reading": "Đọc Tab"
        default: unit.title
        }
    }

    private func iPadHeroCard(item: CurriculumItem, unitTitle: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text("Tiếp tục")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(.white.opacity(0.18), in: Capsule())

                        Text(unitTitle)
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(.white.opacity(0.85))
                            .lineLimit(1)
                    }

                    Text(item.title)
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                }

                Spacer(minLength: 8)

                Button { open(Self.route(for: item)) } label: {
                    Image(systemName: "play.fill")
                }
                .buttonStyle(CircleIconButtonStyle(fill: .white, foreground: GuitarTheme.primaryDeep, size: 60))
                .accessibilityLabel("Tiếp tục \(item.title)")
            }

            heroPreview(for: item)
                .padding(12)
                .frame(maxWidth: .infinity)
                .background(.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GuitarTheme.heroGradient, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(.white.opacity(0.12), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func heroPreview(for item: CurriculumItem) -> some View {
        switch item {
        case .lesson(let lesson):
            let chordNames = orderedUniqueChordNames(in: lesson)
            let shapes = chordNames.prefix(3).compactMap { curriculum?.chord($0) }
            if lesson.track == .chords, !shapes.isEmpty {
                HStack(spacing: 16) {
                    ForEach(shapes) { shape in
                        VStack(spacing: 4) {
                            ChordDiagramView(shape: shape, size: 96)
                            Text(shape.name)
                                .font(.system(.caption, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.mint)
                        }
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text("\(lesson.tempo) BPM")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                        Text("\(lesson.barCount) ô nhịp")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.75))
                    }
                }
            } else {
                let snippetEvents = Array(lesson.events.prefix(4)).map { $0.notes.map { ($0.string, $0.fret) } }
                TabSnippetView(events: snippetEvents.isEmpty ? [[(6, 0)], [(3, 2)], [(2, 1)], [(1, 0)]] : snippetEvents)
            }

        case .drill(let drill):
            let shapes = (drill.params.chords ?? []).prefix(2).compactMap { curriculum?.chord($0) }
            if !shapes.isEmpty {
                HStack(spacing: 18) {
                    ForEach(shapes) { shape in
                        VStack(spacing: 4) {
                            ChordDiagramView(shape: shape, size: 96)
                            Text(shape.name)
                                .font(.system(.caption, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.mint)
                        }
                    }
                    Spacer(minLength: 0)
                }
            } else {
                let maxFret = min(5, drill.params.maxFret ?? 3)
                let sampleStrings = (drill.params.strings ?? [6, 5, 4, 3]).prefix(4)
                let events = sampleStrings.enumerated().map { idx, str in [(str, idx % (maxFret + 1))] }
                TabSnippetView(events: events.isEmpty ? [[(6, 0)], [(5, 2)], [(4, 2)], [(3, 0)]] : events)
            }

        case .theory(let card):
            let visual = card.slides.first?.visual ?? ""
            if (visual == "chordDiagramAnatomy" || visual == "barre"),
               let shape = curriculum?.chord(visual == "barre" ? "F·chặn" : "Em") ?? curriculum?.chords.first {
                HStack(spacing: 16) {
                    ChordDiagramView(shape: shape, size: 96)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(shape.name)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                        Text(card.slides.first?.caption ?? "")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.8))
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
            } else {
                TabSnippetView(events: [[(6, 0)], [(5, 0)], [(4, 0)], [(3, 0)], [(2, 0)], [(1, 0)]])
            }
        }
    }

    private func orderedUniqueChordNames(in lesson: GuitarLesson) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for event in lesson.events {
            if let name = event.chord, seen.insert(name).inserted {
                result.append(name)
            }
        }
        return result
    }

    private var streakBentoCard: some View {
        let dayLabels = sevenDayLabels()
        let flags = warmupSummary.last7Days.count == 7 ? warmupSummary.last7Days : Array(repeating: false, count: 7)

        return Button(action: onOpenStreak) {
            BentoCard("Chuỗi ngày", icon: "flame.fill", tint: GuitarTheme.gold) {
                HStack(spacing: 14) {
                    StreakFlame(size: 72, lit: warmupSummary.activeToday)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text("\(warmupSummary.streakDays)")
                                .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(warmupSummary.activeToday ? GuitarTheme.gold : GuitarTheme.ink)
                            Text("ngày")
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.muted)
                        }
                        Text("Kỷ lục: \(warmupSummary.longestStreak) ngày")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    Spacer(minLength: 0)
                }

                HStack(spacing: 6) {
                    ForEach(0..<7, id: \.self) { idx in
                        let active = flags[idx]
                        VStack(spacing: 4) {
                            Circle()
                                .fill(active ? GuitarTheme.gold : GuitarTheme.raised)
                                .frame(width: 24, height: 24)
                                .overlay {
                                    if active {
                                        Image(systemName: "flame.fill")
                                            .font(.system(size: 11, weight: .bold))
                                            .foregroundStyle(GuitarTheme.onMint)
                                    }
                                }
                            Text(dayLabels[idx])
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(idx == 6 ? GuitarTheme.ink : GuitarTheme.muted)
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            } trailing: {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.muted)
            }
        }
        .buttonStyle(.plain)
    }

    private var weeklyChartCard: some View {
        let maxPts = dailyHistory.map(\.points).max() ?? 0
        let totalWeekPoints = dailyHistory.reduce(0) { $0 + $1.points }

        return BentoCard("Tuần này", icon: "chart.bar.fill", tint: GuitarTheme.mint) {
            Chart(Array(dailyHistory.enumerated()), id: \.offset) { idx, day in
                BarMark(
                    x: .value("Ngày", shortWeekday(day.date)),
                    y: .value("Điểm", day.points > 0 ? day.points : (day.active ? 8 : 0))
                )
                .foregroundStyle(day.points > 0 ? GuitarTheme.mint : (day.active ? GuitarTheme.primary : GuitarTheme.raised))
                .cornerRadius(6)
            }
            .chartYScale(domain: 0...max(40, maxPts + 15))
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel()
                        .foregroundStyle(GuitarTheme.muted)
                        .font(.caption2.weight(.bold))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) {
                    AxisGridLine().foregroundStyle(.white.opacity(0.08))
                    AxisValueLabel()
                        .foregroundStyle(GuitarTheme.muted)
                        .font(.caption2.monospacedDigit())
                }
            }
            .frame(height: 155)
        } trailing: {
            Text("\(totalWeekPoints) điểm")
                .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(GuitarTheme.mint)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(GuitarTheme.raised, in: Capsule())
        }
    }

    private func skillsBentoCard(curriculum: Curriculum) -> some View {
        let allSkillKeys = ["openStrings", "fretNotes", "tabReading", "sheetReading", "openChords", "chordChanges", "strumming", "fingerpicking", "melody", "rhythm"]
        let topSkills = allSkillKeys.sorted { tracker.level(for: $0) > tracker.level(for: $1) }.prefix(4)
        let weakest = tracker.weakest(from: allSkillKeys, limit: 3)

        return BentoCard("Kỹ năng", icon: "gauge.with.dots.needle.67percent", tint: GuitarTheme.teal) {
            VStack(spacing: 8) {
                ForEach(Array(topSkills), id: \.self) { key in
                    let val = tracker.level(for: key)
                    HStack(spacing: 8) {
                        Text(skillLabel(key))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GuitarTheme.muted)
                            .frame(width: 88, alignment: .leading)
                            .lineLimit(1)
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(GuitarTheme.raised)
                                Capsule().fill(GuitarTheme.teal).frame(width: proxy.size.width * val)
                            }
                        }
                        .frame(height: 8)
                        Text("\(Int((val * 100).rounded()))%")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.ink)
                            .frame(width: 34, alignment: .trailing)
                    }
                }
            }

            Divider().overlay(.white.opacity(0.08))

            VStack(alignment: .leading, spacing: 8) {
                Text("Ôn gợi ý")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.muted)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), spacing: 8)], spacing: 8) {
                    ForEach(weakest, id: \.self) { skill in
                        let drill = curriculum.drills.first(where: { $0.skill == skill }) ?? curriculum.drills.first
                        if let drill {
                            Button {
                                open(.drill(drill.id))
                            } label: {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(GuitarTheme.gold)
                                        .frame(width: 6, height: 6)
                                    Text(skillLabel(skill))
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.white)
                                        .lineLimit(1)
                                    Spacer(minLength: 2)
                                    Image(systemName: "play.fill")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundStyle(GuitarTheme.mint)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity)
                                .background(GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private func chordStripCard(chords: [ChordShape], width: CGFloat) -> some View {
        let previewChords = Array(chords.prefix(8))
        let colCount = width >= 920 ? 8 : 4
        let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: colCount)

        return BentoCard("Thư viện hợp âm", icon: "hand.point.up.left.fill", tint: GuitarTheme.teal) {
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(previewChords) { shape in
                    Button {
                        open(.chordLibrary)
                    } label: {
                        VStack(spacing: 6) {
                            ChordDiagramView(shape: shape, size: 66)
                            Text(shape.name)
                                .font(.system(.caption, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.mint)
                        }
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity)
                        .background(GuitarTheme.raised.opacity(0.65), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        } trailing: {
            Button {
                open(.chordLibrary)
            } label: {
                HStack(spacing: 4) {
                    Text("\(chords.count) thế bấm")
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.bold))
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(GuitarTheme.mint)
            }
            .buttonStyle(.plain)
        }
    }

    private func featuredSongsCard(lessons: [GuitarLesson], width: CGFloat) -> some View {
        let songs = Array(lessons.filter { $0.credit != nil }.prefix(4))
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12), count: width >= 920 ? 4 : 2)

        return BentoCard("Bài hát nổi bật", icon: "music.note.list", tint: GuitarTheme.gold) {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(songs) { song in
                    Button {
                        open(.lesson(song.id))
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text(songStyleLabel(song))
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(GuitarTheme.onMint)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(GuitarTheme.mint, in: Capsule())
                                Spacer(minLength: 4)
                                Text("\(song.tempo) BPM")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundStyle(GuitarTheme.muted)
                            }
                            Text(song.title)
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.ink)
                                .lineLimit(1)
                            if let credit = song.credit {
                                Text(credit.composer)
                                    .font(.caption)
                                    .foregroundStyle(GuitarTheme.muted)
                                    .lineLimit(1)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(GuitarTheme.raised.opacity(0.75), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func songStyleLabel(_ lesson: GuitarLesson) -> String {
        if let style = lesson.style, !style.isEmpty {
            return style.capitalized
        }
        return lesson.track.rawValue
    }

    private func sevenDayLabels() -> [String] {
        let calendar = Calendar.current
        let today = Date.now
        return (0..<7).map { idx in
            let date = calendar.date(byAdding: .day, value: idx - 6, to: today) ?? today
            return shortWeekday(date)
        }
    }

    private func shortWeekday(_ date: Date) -> String {
        switch Calendar.current.component(.weekday, from: date) {
        case 2: "T2"
        case 3: "T3"
        case 4: "T4"
        case 5: "T5"
        case 6: "T6"
        case 7: "T7"
        default: "CN"
        }
    }

    private func skillLabel(_ key: String) -> String {
        switch key {
        case "openStrings": "Dây buông"
        case "fretNotes": "Bấm nốt"
        case "tabReading": "Đọc Tab"
        case "sheetReading": "Đọc Sheet"
        case "openChords": "Hợp âm"
        case "chordChanges": "Đổi hợp âm"
        case "strumming": "Quạt dây"
        case "fingerpicking": "Fingerstyle"
        case "melody": "Giai điệu"
        case "rhythm": "Nhịp"
        case "barreChords": "Hợp âm chặn"
        default: key
        }
    }

    private var streakChip: some View {
        Button(action: onOpenStreak) {
            HStack(spacing: 5) {
                StreakFlame(size: 22, lit: warmupSummary.activeToday)
                Text("\(warmupSummary.streakDays)")
                    .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(warmupSummary.activeToday ? GuitarTheme.gold : GuitarTheme.muted)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(GuitarTheme.surface, in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.06), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Chuỗi \(warmupSummary.streakDays) ngày")
    }

    private var warmupStatusCard: some View {
        BentoCard("Ôn bài cũ", icon: warmupSummary.passedToday ? "checkmark.seal.fill" : "bolt.fill", tint: warmupSummary.passedToday ? GuitarTheme.mint : GuitarTheme.lavender) {
            Text(warmupSummary.passedToday ? "Đã xong hôm nay" : "Cần \(warmupSummary.requiredToday) câu")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(warmupSummary.passedToday ? GuitarTheme.mint : GuitarTheme.muted)
                .lineLimit(2)

            HStack(spacing: 8) {
                Label("\(warmupSummary.points) điểm", systemImage: "star.fill")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.mint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.raised, in: Capsule())
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func heroCard(item: CurriculumItem, unitTitle: String) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Tiếp tục")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.18), in: Capsule())

                Text(item.title)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)

                Text(unitTitle)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.78))
            }

            Spacer(minLength: 8)

            Button { open(Self.route(for: item)) } label: {
                Image(systemName: "play.fill")
            }
            .buttonStyle(CircleIconButtonStyle(fill: .white, foreground: GuitarTheme.primaryDeep, size: 64))
            .accessibilityLabel("Tiếp tục \(item.title)")
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GuitarTheme.heroGradient, in: RoundedRectangle(cornerRadius: 28))
    }

    private func unitCard(_ unit: CourseUnit) -> some View {
        let color = unitColor(unit.color)
        let total = max(1, unit.items.count)
        let done = unit.items.filter { completed.contains($0) }.count
        let progress = Double(done) / Double(total)

        return Button {
            open(.unit(unit.id))
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: unit.icon)
                    .font(.system(size: 56, weight: .bold))
                    .foregroundStyle(.white.opacity(0.20))
                    .padding(14)
                    .accessibilityHidden(true)

                VStack(alignment: .leading) {
                    Spacer()
                    HStack(alignment: .bottom) {
                        Text(unit.title)
                            .font(.system(.title3, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.85)
                            .multilineTextAlignment(.leading)

                        Spacer(minLength: 6)

                        ZStack {
                            Circle()
                                .stroke(.white.opacity(0.25), lineWidth: 4)
                            Circle()
                                .trim(from: 0, to: progress)
                                .stroke(GuitarTheme.mint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Text("\(done)/\(unit.items.count)")
                                .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.white)
                        }
                        .frame(width: 40, height: 40)
                    }
                }
                .padding(16)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 150)
            .background(
                LinearGradient(
                    colors: [color.opacity(0.55), GuitarTheme.surface],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 26)
            )
            .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 26))
            .overlay(
                RoundedRectangle(cornerRadius: 26)
                    .stroke(.white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(unit.title), \(done) trên \(unit.items.count)")
    }

    private func chordLibraryCard(_ chords: [ChordShape]) -> some View {
        let previews = ["Em", "C", "G"].compactMap { name in chords.first(where: { $0.name == name }) }
        return Button {
            open(.chordLibrary)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Thư viện hợp âm")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                    Text("\(chords.count) thế bấm")
                        .font(.subheadline)
                        .foregroundStyle(GuitarTheme.muted)
                }

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    ForEach(previews) { shape in
                        VStack(spacing: 2) {
                            ChordDiagramView(shape: shape, size: 40)
                            Text(shape.name)
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .foregroundStyle(GuitarTheme.mint)
                        }
                    }
                }

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.muted)
            }
            .guitarCard()
        }
        .buttonStyle(.plain)
    }

    private func unitColor(_ key: String) -> Color {
        switch key {
        case "teal": GuitarTheme.teal
        case "mint": GuitarTheme.mint
        case "pink": GuitarTheme.pink
        case "lavender": GuitarTheme.lavender
        case "gold": GuitarTheme.gold
        default: GuitarTheme.primary
        }
    }
}

struct CatalogStatus: View {
    let catalog: LessonCatalog?

    var body: some View {
        if let catalog, !catalog.invalidIDs.isEmpty {
            GuitarNotice(message: "Không đọc được bài \(catalog.invalidIDs.joined(separator: ", ")).", icon: "exclamationmark.circle")
        } else if catalog?.lessons.isEmpty != false {
            GuitarNotice(message: "Chưa tải được giáo trình.", icon: "exclamationmark.circle")
        }
    }
}
