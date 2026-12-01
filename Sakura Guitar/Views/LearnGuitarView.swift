import SwiftUI

struct LearnGuitarView: View {
    let curriculum: Curriculum?
    let completed: Set<String>
    var streakSummary: WarmupSummary? = nil
    var onOpenStreak: () -> Void = {}
    let open: (GuitarRoute) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var showSettings = false
    @State private var localWarmupSummary = WarmupStore.loadSummary()

    private var warmupSummary: WarmupSummary {
        streakSummary ?? localWarmupSummary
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
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 10) {
                    Text("Học")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    if !isWide {
                        streakChip
                    }
                    Button { showSettings = true } label: {
                        Image(systemName: "gearshape.fill")
                    }
                    .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.surface, foreground: GuitarTheme.muted, size: 44))
                    .accessibilityLabel("Cài đặt")
                }

                if isWide {
                    HStack(alignment: .center, spacing: 14) {
                        if let target = continueTarget {
                            heroCard(item: target.item, unitTitle: target.unitTitle)
                                .frame(maxHeight: .infinity)
                        }
                        warmupStatusCard
                            .frame(maxHeight: .infinity)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                } else if let target = continueTarget {
                    heroCard(item: target.item, unitTitle: target.unitTitle)
                }

                if let curriculum {
                    let units = curriculum.units
                    if isWide {
                        LazyVGrid(columns: GuitarTheme.adaptiveGridColumns(minimum: 175, spacing: 14), spacing: 14) {
                            ForEach(units) { unit in
                                unitCard(unit)
                            }
                        }
                    } else {
                        let pairCount = units.count - units.count % 2
                        LazyVGrid(columns: GuitarTheme.twoColumnGrid(spacing: 12), spacing: 12) {
                            ForEach(units.prefix(pairCount)) { unit in
                                unitCard(unit)
                            }
                        }
                        if units.count % 2 == 1, let last = units.last {
                            unitCard(last)
                        }
                    }

                    chordLibraryCard(curriculum.chords)
                }

                CatalogStatus(catalog: curriculum.map { LessonCatalog(lessons: $0.lessons, invalidIDs: $0.invalidLessonIDs) })
            }
            .guitarWidePage(isRegular: isWide)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .onAppear {
            localWarmupSummary = WarmupStore.loadSummary()
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "openSettings") {
                showSettings = true
            }
            #endif
        }
        .onChange(of: completed) { _, _ in localWarmupSummary = WarmupStore.loadSummary() }
        .onChange(of: scenePhase) { _, value in
            if value == .active {
                localWarmupSummary = WarmupStore.loadSummary()
            }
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
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: warmupSummary.passedToday ? "checkmark.seal.fill" : "flame.fill")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(warmupSummary.passedToday ? GuitarTheme.mint : GuitarTheme.gold)
                Text("Ôn bài cũ")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(1)
            }

            Text(warmupSummary.passedToday ? "Đã xong hôm nay" : "Cần \(warmupSummary.requiredToday) câu")
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(warmupSummary.passedToday ? GuitarTheme.mint : GuitarTheme.muted)
                .lineLimit(2)

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                Label("\(warmupSummary.streakDays) ngày", systemImage: "flame.fill")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(warmupSummary.streakDays > 0 ? GuitarTheme.gold : GuitarTheme.muted)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.raised, in: Capsule())

                Label("\(warmupSummary.points)", systemImage: "star.fill")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.mint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.raised, in: Capsule())
            }
        }
        .padding(18)
        .frame(minWidth: 190, idealWidth: 245, maxWidth: 280, alignment: .leading)
        .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 28))
        .overlay(
            RoundedRectangle(cornerRadius: 28)
                .stroke(.white.opacity(0.08), lineWidth: 1)
        )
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
