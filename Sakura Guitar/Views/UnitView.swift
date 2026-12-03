import SwiftUI

enum PathNodeState {
    case done, next, upcoming
}

struct PathNodeRow: View {
    let icon: String
    let color: Color
    let title: String
    var subtitle: String?
    let state: PathNodeState
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                ZStack {
                    Rectangle()
                        .fill(GuitarTheme.raised)
                        .frame(width: 3)
                        .frame(maxHeight: .infinity)
                        .accessibilityHidden(true)

                    node
                        .padding(.vertical, 8)
                }
                .frame(width: 48)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.muted)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(state == .done ? "Đã hoàn thành" : "")
    }

    @ViewBuilder
    private var node: some View {
        switch state {
        case .done:
            Image(systemName: "checkmark")
                .font(.body.weight(.bold))
                .foregroundStyle(GuitarTheme.onMint)
                .frame(width: 48, height: 48)
                .background(GuitarTheme.mint, in: Circle())
        case .next:
            Image(systemName: icon)
                .font(.body.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(GuitarTheme.primary, in: Circle())
        case .upcoming:
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 48, height: 48)
                .background(GuitarTheme.raised, in: Circle())
        }
    }
}

struct UnitView: View {
    let unit: CourseUnit
    let curriculum: Curriculum
    let completed: Set<String>
    let onOpen: (GuitarRoute) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage(GuitarUIMode.storageKey) private var uiMode: GuitarUIMode = .easy

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var unitColor: Color {
        switch unit.color {
        case "teal": GuitarTheme.teal
        case "mint": GuitarTheme.mint
        case "pink": GuitarTheme.pink
        case "lavender": GuitarTheme.lavender
        case "gold": GuitarTheme.gold
        default: GuitarTheme.primary
        }
    }

    var body: some View {
        let nextID = unit.items.first { !completed.contains($0) }
        let items = unit.items.compactMap { curriculum.item($0) }
        let doneCount = unit.items.filter { completed.contains($0) }.count
        let progress = Double(doneCount) / Double(max(1, unit.items.count))

        Group {
            if uiMode == .easy {
                easyUnitBody(items: items, nextID: nextID, doneCount: doneCount)
            } else {
                proUnitBody(items: items, nextID: nextID, doneCount: doneCount, progress: progress)
            }
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func proUnitBody(items: [CurriculumItem], nextID: String?, doneCount: Int, progress: Double) -> some View {
        GeometryReader { geo in
            let wideCols = geo.size.width >= 1060 ? 3 : 2
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 12) {
                        GuitarBackButton()
                        Spacer(minLength: 8)
                        EasyModeToggleButton()
                    }

                    HStack(spacing: 12) {
                        Image(systemName: unit.icon)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(unitColor)
                            .frame(width: 48, height: 48)
                            .background(unitColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(unit.title)
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .accessibilityAddTraits(.isHeader)
                            if isWide {
                                Text("\(doneCount)/\(unit.items.count) hoàn thành")
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(GuitarTheme.muted)
                            }
                        }

                        if isWide {
                            Spacer()

                            ZStack {
                                Circle()
                                    .stroke(GuitarTheme.raised, lineWidth: 5)
                                Circle()
                                    .trim(from: 0, to: progress)
                                    .stroke(GuitarTheme.mint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                                    .rotationEffect(.degrees(-90))
                                Text("\(Int((progress * 100).rounded()))%")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                            }
                            .frame(width: 48, height: 48)

                            if let nextID, let nextItem = curriculum.item(nextID) {
                                Button {
                                    open(nextItem)
                                } label: {
                                    Label("Tiếp tục", systemImage: "play.fill")
                                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                                        .foregroundStyle(GuitarTheme.onMint)
                                        .padding(.horizontal, 16)
                                        .frame(minHeight: 44)
                                        .background(GuitarTheme.mint, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if isWide {
                        let gridCols = Array(repeating: GridItem(.flexible(), spacing: 14), count: wideCols)
                        LazyVGrid(columns: gridCols, spacing: 14) {
                            ForEach(items, id: \.id) { item in
                                let isDone = completed.contains(item.id)
                                let state: PathNodeState = isDone ? .done : (item.id == nextID ? .next : .upcoming)
                                wideItemCard(item: item, state: state)
                            }
                        }
                    } else {
                        VStack(spacing: 0) {
                            ForEach(items, id: \.id) { item in
                                let isDone = completed.contains(item.id)
                                let state: PathNodeState = isDone ? .done : (item.id == nextID ? .next : .upcoming)
                                PathNodeRow(
                                    icon: icon(for: item),
                                    color: unitColor,
                                    title: item.title,
                                    subtitle: subtitle(for: item),
                                    state: state
                                ) {
                                    open(item)
                                }
                            }
                        }
                    }
                }
                .guitarWidePage(isRegular: isWide, maxWidth: isWide ? 1400 : GuitarTheme.readableMaxWidth)
            }
        }
    }

    private func easyUnitBody(items: [CurriculumItem], nextID: String?, doneCount: Int) -> some View {
        let zigZagOffsets: [CGFloat] = isWide
            ? [0, -84, -105, -48, 48, 105, 84, 0]
            : [0, -52, -64, -30, 30, 64, 52, 0]

        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 12) {
                        GuitarBackButton()
                        Spacer(minLength: 8)
                        EasyModeToggleButton()
                    }

                    HStack(spacing: 12) {
                        Image(systemName: unit.icon)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(unitColor)
                            .frame(width: 48, height: 48)
                            .background(unitColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(unit.title)
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .accessibilityAddTraits(.isHeader)
                            StarRow(filled: EasyStars.count(done: doneCount, total: unit.items.count), size: 20)
                        }

                        Spacer(minLength: 8)
                    }

                    VStack(spacing: 14) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                            let isDone = completed.contains(item.id)
                            let state: PathNodeState = isDone ? .done : (item.id == nextID ? .next : .upcoming)
                            let xOffset = zigZagOffsets[idx % zigZagOffsets.count]
                            easyPathNode(item: item, state: state)
                                .offset(x: xOffset)
                                .id(item.id)

                            if idx < items.count - 1 {
                                let nextOffset = zigZagOffsets[(idx + 1) % zigZagOffsets.count]
                                easyPathConnector(from: xOffset, to: nextOffset, lit: isDone)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                }
                .guitarWidePage(isRegular: isWide, maxWidth: isWide ? 1360 : 680)
            }
            .onAppear {
                if let focusID = nextID ?? items.first?.id {
                    DispatchQueue.main.async {
                        withAnimation(.easeInOut(duration: 0.3)) {
                            proxy.scrollTo(focusID, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func easyPathConnector(from startX: CGFloat, to endX: CGFloat, lit: Bool) -> some View {
        VStack(spacing: 7) {
            ForEach(0..<3, id: \.self) { step in
                let t = CGFloat(step + 1) / 4.0
                Circle()
                    .fill((lit ? GuitarTheme.mint : GuitarTheme.raised).opacity(lit ? 0.55 : 0.8))
                    .frame(width: 6, height: 6)
                    .offset(x: startX + (endX - startX) * t)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func easyPathNode(item: CurriculumItem, state: PathNodeState) -> some View {
        let regularSize: CGFloat = isWide ? 94 : 84
        let nextSize: CGFloat = isWide ? 116 : 104

        VStack(spacing: 8) {
            ZStack {
                switch state {
                case .done:
                    Button { open(item) } label: {
                        Image(systemName: "star.fill")
                            .font(.system(size: isWide ? 36 : 32, weight: .bold))
                            .foregroundStyle(GuitarTheme.onMint)
                            .frame(width: regularSize, height: regularSize)
                            .background(GuitarTheme.mint, in: Circle())
                            .shadow(color: GuitarTheme.mint.opacity(0.32), radius: 10, y: 4)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(item.title), đã xong")

                case .next:
                    VStack(spacing: 6) {
                        TapHint("Bấm")
                        PulsingPlayButton(size: nextSize, systemImage: "play.fill", tint: GuitarTheme.primary, accessibilityLabel: item.title) {
                            open(item)
                        }
                    }

                case .upcoming:
                    Button { open(item) } label: {
                        Image(systemName: icon(for: item))
                            .font(.system(size: isWide ? 34 : 30, weight: .bold))
                            .foregroundStyle(unitColor.opacity(0.9))
                            .frame(width: regularSize, height: regularSize)
                            .background(GuitarTheme.raised, in: Circle())
                            .overlay(Circle().stroke(.white.opacity(0.08), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(item.title)
                }
            }

            Text(item.title)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(state == .upcoming ? GuitarTheme.muted : GuitarTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: isWide ? 240 : 210)
        }
    }

    private func wideItemCard(item: CurriculumItem, state: PathNodeState) -> some View {
        Button {
            open(item)
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    wideStateBadge(state: state, icon: icon(for: item))

                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.title)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            if let sub = subtitle(for: item) {
                                Text(sub)
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(GuitarTheme.muted)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.72)
                            }
                            if case .lesson(let lesson) = item, let style = lesson.style, !style.isEmpty {
                                Text(style.capitalized)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(unitColor)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(unitColor.opacity(0.16), in: Capsule())
                            }
                        }
                    }

                    Spacer(minLength: 2)

                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GuitarTheme.muted)
                }

                wideItemPreview(item: item)
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(GuitarTheme.raised.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(state == .next ? GuitarTheme.primary : .white.opacity(0.06), lineWidth: state == .next ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityValue(state == .done ? "Đã hoàn thành" : "")
    }

    @ViewBuilder
    private func wideStateBadge(state: PathNodeState, icon: String) -> some View {
        switch state {
        case .done:
            Image(systemName: "checkmark")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(GuitarTheme.onMint)
                .frame(width: 38, height: 38)
                .background(GuitarTheme.mint, in: Circle())
        case .next:
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(GuitarTheme.primary, in: Circle())
        case .upcoming:
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(unitColor)
                .frame(width: 38, height: 38)
                .background(GuitarTheme.raised, in: Circle())
        }
    }

    @ViewBuilder
    private func wideItemPreview(item: CurriculumItem) -> some View {
        switch item {
        case .lesson(let lesson):
            let chordNames = orderedChordNames(in: lesson)
            let shapes = chordNames.prefix(2).compactMap { curriculum.chord($0) }
            if lesson.track == .chords, !shapes.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 12) {
                        ForEach(shapes) { shape in
                            VStack(spacing: 4) {
                                ChordDiagramView(shape: shape, size: 72)
                                Text(shape.name)
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(GuitarTheme.mint)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    Text("\(lesson.barCount) ô nhịp")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(1)
                }
            } else {
                let events = Array(lesson.events.prefix(4)).map { $0.notes.map { ($0.string, $0.fret) } }
                TabSnippetView(events: events.isEmpty ? [[(6, 0)], [(3, 2)], [(2, 1)], [(1, 0)]] : events)
            }

        case .drill(let drill):
            let shapes = (drill.params.chords ?? []).prefix(2).compactMap { curriculum.chord($0) }
            if !shapes.isEmpty {
                HStack(spacing: 12) {
                    ForEach(shapes) { shape in
                        VStack(spacing: 4) {
                            ChordDiagramView(shape: shape, size: 72)
                            Text(shape.name)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(GuitarTheme.mint)
                        }
                    }
                    Spacer(minLength: 0)
                }
            } else {
                let strings = (drill.params.strings ?? [6, 5, 4, 3]).prefix(4)
                let maxFret = min(4, drill.params.maxFret ?? 3)
                let events = strings.enumerated().map { idx, str in [(str, idx % (maxFret + 1))] }
                TabSnippetView(events: events.isEmpty ? [[(6, 0)], [(5, 2)], [(4, 2)], [(3, 0)]] : events)
            }

        case .theory(let card):
            HStack(spacing: 10) {
                Image(systemName: "book.pages.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(unitColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(card.slides.count) thẻ")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.ink)
                    if let caption = card.slides.first?.caption {
                        Text(caption)
                            .font(.caption2)
                            .foregroundStyle(GuitarTheme.muted)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(minHeight: 60)
        }
    }

    private func orderedChordNames(in lesson: GuitarLesson) -> [String] {
        var seen: Set<String> = []
        var names: [String] = []
        for event in lesson.events {
            if let chord = event.chord, seen.insert(chord).inserted {
                names.append(chord)
            }
        }
        return names
    }

    private func icon(for item: CurriculumItem) -> String {
        switch item {
        case .lesson: "play.fill"
        case .drill: "questionmark"
        case .theory: "book.fill"
        }
    }

    private func subtitle(for item: CurriculumItem) -> String? {
        switch item {
        case .lesson(let lesson): "\(lesson.tempo) BPM"
        case .drill: "Trắc nghiệm"
        case .theory: "Lý thuyết"
        }
    }

    private func open(_ item: CurriculumItem) {
        switch item {
        case .lesson(let lesson): onOpen(.lesson(lesson.id))
        case .drill(let drill): onOpen(.drill(drill.id))
        case .theory(let card): onOpen(.theory(card.id))
        }
    }
}
