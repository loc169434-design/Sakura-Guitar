import SwiftUI

struct UnitView: View {
    let unit: CourseUnit
    let curriculum: Curriculum
    let completed: Set<String>
    let onOpen: (GuitarRoute) -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @AppStorage(GuitarUIMode.storageKey) private var uiMode: GuitarUIMode = .easy

    private enum PathNodeState {
        case done, current, upcoming
    }

    private var unitColor: Color {
        switch unit.color {
        case "teal": return GuitarTheme.teal
        case "mint": return GuitarTheme.primary
        case "pink": return GuitarTheme.pink
        case "lavender": return GuitarTheme.lavender
        case "gold": return GuitarTheme.tangerine
        default: return GuitarTheme.primary
        }
    }

    var body: some View {
        let nextID = unit.items.first { !completed.contains($0) }
        let items = unit.items.compactMap { curriculum.item($0) }
        let doneCount = unit.items.filter { completed.contains($0) }.count
        let progress = Double(doneCount) / Double(max(1, unit.items.count))

        GeometryReader { geo in
            let isCompactHeight = verticalSizeClass == .compact || geo.size.height < 520

            VStack(spacing: 0) {
                topBar(
                    nextID: nextID,
                    items: items,
                    doneCount: doneCount,
                    progress: progress,
                    isCompactHeight: isCompactHeight
                )

                if uiMode == .easy {
                    easyHorizontalJourney(
                        items: items,
                        nextID: nextID,
                        isCompactHeight: isCompactHeight,
                        viewportSize: geo.size
                    )
                } else {
                    proLandscapeGrid(
                        items: items,
                        nextID: nextID,
                        isCompactHeight: isCompactHeight,
                        width: geo.size.width
                    )
                }
            }
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: - Top Header Bar

    private func topBar(
        nextID: String?,
        items: [CurriculumItem],
        doneCount: Int,
        progress: Double,
        isCompactHeight: Bool
    ) -> some View {
        HStack(spacing: 12) {
            GuitarBackButton()

            HStack(spacing: 8) {
                Image(systemName: unit.icon)
                    .font(.system(isCompactHeight ? .caption : .subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: isCompactHeight ? 30 : 36, height: isCompactHeight ? 30 : 36)
                    .background(unitColor, in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(unit.title)
                        .font(.system(isCompactHeight ? .headline : .title3, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        ProgressView(value: progress)
                            .tint(unitColor)
                            .frame(width: isCompactHeight ? 90 : 140)
                        Text("\(doneCount)/\(max(1, unit.items.count))")
                            .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                    }
                }
            }

            Spacer(minLength: 8)

            EasyModeToggleButton()

            if let nextID, let nextItem = items.first(where: { $0.id == nextID }) {
                Button {
                    openItem(nextItem)
                } label: {
                    HStack(spacing: 6) {
                        Text("Tiếp tục")
                            .font(.system(isCompactHeight ? .caption : .subheadline, design: .rounded, weight: .bold))
                        Image(systemName: "play.fill")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(GuitarTheme.onMint)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 38)
                    .background {
                        ZStack {
                            Capsule().fill(GuitarTheme.primaryDeep).offset(y: 2.5)
                            Capsule().fill(GuitarTheme.primary)
                        }
                    }
                    .padding(.bottom, 2.5)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, isCompactHeight ? 16 : 24)
        .padding(.vertical, isCompactHeight ? 8 : 12)
        .background(GuitarTheme.background)
        .overlay(alignment: .bottom) {
            Rectangle().fill(GuitarTheme.border).frame(height: 1)
        }
    }

    // MARK: - Easy Mode: Left-to-Right Winding Stepping-Stone Trail

    private func easyHorizontalJourney(
        items: [CurriculumItem],
        nextID: String?,
        isCompactHeight: Bool,
        viewportSize: CGSize
    ) -> some View {
        let itemWidth: CGFloat = isCompactHeight ? 148 : 184
        let itemSpacing: CGFloat = isCompactHeight ? 16 : 24
        let stepPitch = itemWidth + itemSpacing
        let leadingPad: CGFloat = isCompactHeight ? 36 : 52
        let trailingPad: CGFloat = isCompactHeight ? 36 : 52
        let stoneSize: CGFloat = isCompactHeight ? 72 : 92
        let amplitude: CGFloat = isCompactHeight ? 28 : 56
        let availableHeight = max(isCompactHeight ? 236 : 380, viewportSize.height - (isCompactHeight ? 58 : 76))
        let totalWidth = max(
            viewportSize.width,
            leadingPad + CGFloat(items.count) * itemWidth + CGFloat(max(0, items.count - 1)) * itemSpacing + trailingPad
        )
        let stoneAnchorY = availableHeight * 0.44

        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    // Winding road connectors between exact stone centers
                    Canvas { ctx, _ in
                        for index in 0..<max(0, items.count - 1) {
                            let x1 = leadingPad + CGFloat(index) * stepPitch + itemWidth * 0.5
                            let y1 = stoneAnchorY + stoneYOffset(index: index, amplitude: amplitude)
                            let x2 = leadingPad + CGFloat(index + 1) * stepPitch + itemWidth * 0.5
                            let y2 = stoneAnchorY + stoneYOffset(index: index + 1, amplitude: amplitude)

                            var road = Path()
                            road.move(to: CGPoint(x: x1, y: y1))
                            let midX = (x1 + x2) * 0.5
                            road.addCurve(
                                to: CGPoint(x: x2, y: y2),
                                control1: CGPoint(x: midX, y: y1),
                                control2: CGPoint(x: midX, y: y2)
                            )

                            let lit = completed.contains(items[index].id)
                            if lit {
                                ctx.stroke(
                                    road,
                                    with: .color(unitColor),
                                    style: StrokeStyle(lineWidth: isCompactHeight ? 7 : 9, lineCap: .round)
                                )
                            } else {
                                ctx.stroke(
                                    road,
                                    with: .color(GuitarTheme.lip),
                                    style: StrokeStyle(
                                        lineWidth: isCompactHeight ? 6 : 8,
                                        lineCap: .round,
                                        dash: [12, 10]
                                    )
                                )
                            }
                        }
                    }
                    .frame(width: totalWidth, height: availableHeight)

                    // Stepping stones laid out in HStack so ScrollViewReader scrolls to exact node
                    HStack(alignment: .top, spacing: itemSpacing) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            let isDone = completed.contains(item.id)
                            let state: PathNodeState = isDone ? .done : (item.id == nextID ? .current : .upcoming)
                            let dy = stoneYOffset(index: index, amplitude: amplitude)

                            steppingStoneNode(
                                item: item,
                                index: index,
                                state: state,
                                stoneSize: stoneSize,
                                itemWidth: itemWidth,
                                isCompactHeight: isCompactHeight
                            )
                            .id(item.id)
                            .padding(.top, max(8, stoneAnchorY - stoneSize * 0.5 + dy))
                        }
                    }
                    .padding(.leading, leadingPad)
                    .padding(.trailing, trailingPad)
                    .frame(minHeight: availableHeight, alignment: .topLeading)
                }
                .frame(minWidth: totalWidth, minHeight: availableHeight, alignment: .topLeading)
            }
            .onAppear {
                let anchorID = nextID ?? items.first?.id
                guard let anchorID else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                    withAnimation(.easeOut(duration: 0.25)) {
                        proxy.scrollTo(anchorID, anchor: .center)
                    }
                }
            }
        }
    }

    private func stoneYOffset(index: Int, amplitude: CGFloat) -> CGFloat {
        CGFloat(sin(Double(index) * 1.35)) * amplitude
    }

    private func steppingStoneNode(
        item: CurriculumItem,
        index: Int,
        state: PathNodeState,
        stoneSize: CGFloat,
        itemWidth: CGFloat,
        isCompactHeight: Bool
    ) -> some View {
        let fill: Color
        let lip: Color
        let fg: Color
        let icon: String

        switch state {
        case .done:
            fill = unitColor
            lip = GuitarTheme.lipColor(for: unitColor)
            fg = .white
            icon = "checkmark"
        case .current:
            fill = GuitarTheme.primary
            lip = GuitarTheme.primaryDeep
            fg = .white
            icon = "play.fill"
        case .upcoming:
            fill = GuitarTheme.surface
            lip = GuitarTheme.lip
            fg = unitColor
            icon = itemIcon(for: item)
        }

        return VStack(spacing: isCompactHeight ? 6 : 8) {
            ZStack(alignment: .top) {
                Button {
                    openItem(item)
                } label: {
                    ZStack {
                        if state == .current {
                            Circle()
                                .stroke(GuitarTheme.primary.opacity(0.32), lineWidth: 5)
                                .frame(width: stoneSize + 16, height: stoneSize + 16)
                        }
                        Circle()
                            .fill(lip)
                            .frame(width: stoneSize, height: stoneSize)
                            .offset(y: 5)
                        Circle()
                            .fill(fill)
                            .frame(width: stoneSize, height: stoneSize)
                        if state == .upcoming {
                            Circle()
                                .stroke(GuitarTheme.border, lineWidth: 2)
                                .frame(width: stoneSize, height: stoneSize)
                        }
                        Image(systemName: icon)
                            .font(.system(size: stoneSize * 0.34, weight: .bold))
                            .foregroundStyle(fg)
                            .offset(x: state == .current ? 2 : 0)
                    }
                    .padding(.bottom, 5)
                }
                .buttonStyle(TactileCardButtonStyle(radius: stoneSize / 2, lipDepth: 4))

                if state == .current {
                    TapHint("Bắt đầu!")
                        .offset(y: -26)
                }
            }

            if state == .done {
                StarRow(filled: 3, size: isCompactHeight ? 13 : 16)
            } else {
                Text("BƯỚC \(index + 1)")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(state == .current ? GuitarTheme.mint : GuitarTheme.muted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(
                        state == .current ? GuitarTheme.mintSoft : GuitarTheme.raised,
                        in: Capsule()
                    )
            }

            Text(item.title)
                .font(.system(isCompactHeight ? .caption : .subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(width: itemWidth - 12)
        }
        .frame(width: itemWidth)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.title), bước \(index + 1)")
    }

    // MARK: - Pro Mode: 3-Column Tactile Landscape Card Grid

    private func proLandscapeGrid(
        items: [CurriculumItem],
        nextID: String?,
        isCompactHeight: Bool,
        width: CGFloat
    ) -> some View {
        let columnCount = width >= 720 ? 3 : 2
        let columns = Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: columnCount)

        return ScrollView {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    let isDone = completed.contains(item.id)
                    let state: PathNodeState = isDone ? .done : (item.id == nextID ? .current : .upcoming)
                    proItemCard(item: item, index: index, state: state, isCompactHeight: isCompactHeight)
                }
            }
            .guitarWidePage(isRegular: true, maxWidth: 1240)
        }
    }

    private func proItemCard(
        item: CurriculumItem,
        index: Int,
        state: PathNodeState,
        isCompactHeight: Bool
    ) -> some View {
        let isCurrent = state == .current
        let border = isCurrent ? GuitarTheme.primary : GuitarTheme.border
        let lip = isCurrent ? GuitarTheme.primaryDeep : GuitarTheme.lip

        return Button {
            openItem(item)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Text("\(index + 1)")
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 28)
                        .background(
                            state == .done ? unitColor : (isCurrent ? GuitarTheme.primary : GuitarTheme.muted),
                            in: Circle()
                        )

                    Text(kindBadgeTitle(item))
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(isCurrent ? GuitarTheme.mint : GuitarTheme.muted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            isCurrent ? GuitarTheme.mintSoft : GuitarTheme.raised,
                            in: Capsule()
                        )

                    Spacer(minLength: 4)

                    if state == .done {
                        StarRow(filled: 3, size: 13)
                    } else if isCurrent {
                        Text("Tiếp theo")
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(GuitarTheme.primary, in: Capsule())
                    }
                }

                Text(item.title)
                    .font(.system(isCompactHeight ? .subheadline : .headline, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if let sub = subtitle(for: item) {
                    Text(sub)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(1)
                }
            }
            .guitarCard(padding: isCompactHeight ? 12 : 16, radius: 18, border: border, lip: lip)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 18, lipDepth: 3.5))
    }

    // MARK: - Helpers

    private func itemIcon(for item: CurriculumItem) -> String {
        switch item {
        case .lesson(let lesson): return lesson.track.icon
        case .drill: return "questionmark"
        case .theory: return "lightbulb.fill"
        }
    }

    private func kindBadgeTitle(_ item: CurriculumItem) -> String {
        switch item {
        case .lesson(let lesson): return lesson.style?.capitalized ?? lesson.track.rawValue
        case .drill: return "Trắc nghiệm"
        case .theory: return "Ghi nhớ"
        }
    }

    private func subtitle(for item: CurriculumItem) -> String? {
        switch item {
        case .lesson(let lesson):
            return "\(lesson.tempo) BPM · \(lesson.barCount) ô nhịp"
        case .drill:
            return "Trắc nghiệm nhanh"
        case .theory:
            return "Thẻ lý thuyết"
        }
    }

    private func openItem(_ item: CurriculumItem) {
        onOpen(LearnGuitarView.route(for: item))
    }
}
