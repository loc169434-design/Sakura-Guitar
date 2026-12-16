import SwiftUI

struct UnitView: View {
    let unit: CourseUnit
    let curriculum: Curriculum
    let completed: Set<String>
    var starStore: StarProgressStore = StarProgressStore()
    var heartsState: HeartsState = HeartsState()
    let onOpen: (GuitarRoute) -> Void

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @AppStorage(GuitarUIMode.storageKey) private var uiMode: GuitarUIMode = .easy

    private enum LevelState {
        case mastered, started, current, upcoming
    }

    private var unitCoverTint: Color {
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
        let subLessons = CourseProgression.subLessons(for: unit, in: curriculum)
        let nextSub = subLessons.first { starStore.stars(for: $0.id) == 0 }
            ?? subLessons.first { starStore.stars(for: $0.id) < 3 }
            ?? subLessons.first
        let unitStars = starStore.unitStars(for: unit, in: curriculum)
        let progress = Double(unitStars.earned) / Double(max(1, unitStars.max))

        GeometryReader { geo in
            let isCompactHeight = verticalSizeClass == .compact || geo.size.height < 520

            VStack(spacing: 0) {
                topBar(
                    nextSub: nextSub,
                    unitStars: unitStars,
                    progress: progress,
                    isCompactHeight: isCompactHeight
                )

                if uiMode == .easy {
                    easyLevelMap(
                        subLessons: subLessons,
                        nextID: nextSub?.id,
                        isCompactHeight: isCompactHeight,
                        viewportSize: geo.size
                    )
                } else {
                    proLevelGrid(
                        subLessons: subLessons,
                        nextID: nextSub?.id,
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
        nextSub: SubLesson?,
        unitStars: (earned: Int, max: Int),
        progress: Double,
        isCompactHeight: Bool
    ) -> some View {
        HStack(spacing: 12) {
            GuitarBackButton()

            HStack(spacing: 10) {
                SakuraIcon(
                    LearnGuitarView.unitSakuraIcon(for: unit.id),
                    size: isCompactHeight ? 15 : 17,
                    color: GuitarTheme.ink
                )
                .frame(width: isCompactHeight ? 32 : 36, height: isCompactHeight ? 32 : 36)
                .background(GuitarTheme.surfaceMuted, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(GuitarTheme.border, lineWidth: 1)
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(unit.title)
                        .font(.system(isCompactHeight ? .headline : .title3, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        ProgressView(value: progress)
                            .tint(GuitarTheme.primary)
                            .frame(width: isCompactHeight ? 84 : 132)
                        SakuraIcon(.starFilled, size: 12, color: GuitarTheme.starGold)
                        Text("\(unitStars.earned)/\(max(1, unitStars.max))")
                            .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.inkSecondary)
                    }
                }
            }

            Spacer(minLength: 8)

            unitHeartsPill(isCompactHeight: isCompactHeight)

            EasyModeToggleButton()

            if let nextSub {
                Button {
                    openSubLesson(nextSub)
                } label: {
                    HStack(spacing: 6) {
                        Text("Tiếp tục")
                            .font(.system(isCompactHeight ? .caption : .subheadline, design: .rounded, weight: .bold))
                        SakuraIcon(.play, size: 12, color: .white)
                    }
                    .foregroundStyle(GuitarTheme.onMint)
                    .padding(.horizontal, 15)
                    .frame(height: 38)
                    .background {
                        ZStack {
                            Capsule().fill(GuitarTheme.primaryDeep).offset(y: 2.5)
                            Capsule().fill(GuitarTheme.primary)
                        }
                    }
                    .padding(.bottom, 2.5)
                    .frame(minHeight: 44)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, isCompactHeight ? 16 : 24)
        .padding(.vertical, isCompactHeight ? 8 : 11)
        .background(GuitarTheme.surface)
        .overlay(alignment: .bottom) {
            Rectangle().fill(GuitarTheme.border).frame(height: 1)
        }
    }

    private func unitHeartsPill(isCompactHeight: Bool) -> some View {
        HStack(spacing: 5) {
            SakuraIcon(
                heartsState.isSubscriber ? .crown : (heartsState.hearts > 0 ? .heartFilled : .heart),
                size: 14,
                color: heartsState.isSubscriber ? GuitarTheme.starGold : GuitarTheme.pink
            )
            if heartsState.isSubscriber {
                Text("PRO")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
            } else {
                Text("\(heartsState.hearts)/\(HeartsState.maxFreeHearts)")
                    .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(heartsState.hearts <= 1 ? GuitarTheme.pink : GuitarTheme.ink)
            }
        }
        .padding(.horizontal, isCompactHeight ? 10 : 12)
        .frame(height: 36)
        .guitarHairlinePill(
            border: heartsState.hearts <= 1 && !heartsState.isSubscriber
                ? GuitarTheme.pink.opacity(0.6)
                : GuitarTheme.border
        )
        .frame(minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(heartsState.isSubscriber ? "Sakura Pro không giới hạn mạng" : "Còn \(heartsState.hearts) mạng")
    }

    // MARK: - Easy Mode: Horizontal Level Map

    private func easyLevelMap(
        subLessons: [SubLesson],
        nextID: String?,
        isCompactHeight: Bool,
        viewportSize: CGSize
    ) -> some View {
        let itemWidth: CGFloat = isCompactHeight ? 198 : 244
        let itemSpacing: CGFloat = isCompactHeight ? 16 : 24
        let stepPitch = itemWidth + itemSpacing
        let leadingPad: CGFloat = isCompactHeight ? 28 : 48
        let trailingPad: CGFloat = isCompactHeight ? 28 : 48
        let artHeight: CGFloat = isCompactHeight ? 88 : 126
        let approxCardHeight: CGFloat = artHeight + (isCompactHeight ? 80 : 94)
        let amplitude: CGFloat = isCompactHeight ? 12 : 36
        let availableHeight = max(isCompactHeight ? 240 : 400, viewportSize.height - (isCompactHeight ? 56 : 76))
        let baseTop = max(isCompactHeight ? 30 : 44, (availableHeight - approxCardHeight) * 0.42)
        let cardCenterOffset = approxCardHeight * 0.5
        let totalWidth = max(
            viewportSize.width,
            leadingPad + CGFloat(subLessons.count) * itemWidth + CGFloat(max(0, subLessons.count - 1)) * itemSpacing + trailingPad
        )

        return ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                ZStack(alignment: .topLeading) {
                    Canvas { ctx, _ in
                        for index in 0..<max(0, subLessons.count - 1) {
                            let x1 = leadingPad + CGFloat(index) * stepPitch + itemWidth * 0.5
                            let y1 = baseTop + stoneYOffset(index: index, amplitude: amplitude) + cardCenterOffset
                            let x2 = leadingPad + CGFloat(index + 1) * stepPitch + itemWidth * 0.5
                            let y2 = baseTop + stoneYOffset(index: index + 1, amplitude: amplitude) + cardCenterOffset

                            var road = Path()
                            road.move(to: CGPoint(x: x1, y: y1))
                            let midX = (x1 + x2) * 0.5
                            road.addCurve(
                                to: CGPoint(x: x2, y: y2),
                                control1: CGPoint(x: midX, y: y1),
                                control2: CGPoint(x: midX, y: y2)
                            )

                            let lit = starStore.stars(for: subLessons[index].id) > 0
                            if lit {
                                ctx.stroke(
                                    road,
                                    with: .color(GuitarTheme.primary),
                                    style: StrokeStyle(lineWidth: isCompactHeight ? 4 : 5, lineCap: .round)
                                )
                            } else {
                                ctx.stroke(
                                    road,
                                    with: .color(GuitarTheme.border),
                                    style: StrokeStyle(
                                        lineWidth: isCompactHeight ? 3.5 : 4.5,
                                        lineCap: .round,
                                        dash: [10, 8]
                                    )
                                )
                            }
                        }
                    }
                    .frame(width: totalWidth, height: availableHeight)

                    HStack(alignment: .top, spacing: itemSpacing) {
                        ForEach(Array(subLessons.enumerated()), id: \.element.id) { index, sub in
                            let stars = starStore.stars(for: sub.id)
                            let state: LevelState = stars >= 3
                                ? .mastered
                                : (sub.id == nextID ? .current : (stars > 0 ? .started : .upcoming))
                            let dy = stoneYOffset(index: index, amplitude: amplitude)

                            levelMapCard(
                                subLesson: sub,
                                stars: stars,
                                state: state,
                                artHeight: artHeight,
                                itemWidth: itemWidth,
                                isCompactHeight: isCompactHeight
                            )
                            .id(sub.id)
                            .padding(.top, max(28, baseTop + dy))
                        }
                    }
                    .padding(.leading, leadingPad)
                    .padding(.trailing, trailingPad)
                    .frame(minHeight: availableHeight, alignment: .topLeading)
                }
                .frame(minWidth: totalWidth, minHeight: availableHeight, alignment: .topLeading)
            }
            .onAppear {
                let anchorID = nextID ?? subLessons.first?.id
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

    private func levelMapCard(
        subLesson: SubLesson,
        stars: Int,
        state: LevelState,
        artHeight: CGFloat,
        itemWidth: CGFloat,
        isCompactHeight: Bool
    ) -> some View {
        let isCurrent = state == .current
        let border = isCurrent ? GuitarTheme.primary : GuitarTheme.border
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)

        return ZStack(alignment: .top) {
            Button {
                openSubLesson(subLesson)
            } label: {
                VStack(alignment: .leading, spacing: isCompactHeight ? 6 : 8) {
                    ZStack(alignment: .topTrailing) {
                        LessonArtView(
                            spec: subLesson.coverSpec,
                            height: artHeight,
                            cornerRadius: 13,
                            tint: unitCoverTint,
                            fallbackIcon: unit.icon
                        )

                        Group {
                            switch state {
                            case .mastered:
                                SakuraIcon(.check, size: isCompactHeight ? 12 : 14, color: .white)
                                    .frame(width: isCompactHeight ? 24 : 27, height: isCompactHeight ? 24 : 27)
                                    .background(GuitarTheme.primary, in: Circle())
                                    .overlay(Circle().stroke(.white, lineWidth: 2))
                            case .current:
                                SakuraIcon(.play, size: isCompactHeight ? 11 : 12, color: .white)
                                    .frame(width: isCompactHeight ? 25 : 28, height: isCompactHeight ? 25 : 28)
                                    .background(GuitarTheme.primary, in: Circle())
                                    .overlay(Circle().stroke(.white, lineWidth: 2))
                            case .started, .upcoming:
                                Text("\(subLesson.indexInUnit)")
                                    .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                                    .foregroundStyle(.white)
                                    .frame(width: 24, height: 24)
                                    .background(GuitarTheme.chipActive.opacity(0.75), in: Circle())
                            }
                        }
                        .padding(6)
                    }

                    Text(subLesson.title)
                        .font(.system(isCompactHeight ? .caption : .subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, minHeight: isCompactHeight ? 30 : 36, alignment: .topLeading)

                    HStack(spacing: 6) {
                        StarRow(filled: stars, size: isCompactHeight ? 13 : 15)
                        Spacer(minLength: 4)
                        Text(subLesson.tier.cleanName)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(GuitarTheme.inkSecondary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.subSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .padding(isCompactHeight ? 8 : 10)
                .frame(width: itemWidth)
                .background {
                    shape
                        .fill(GuitarTheme.surface)
                        .shadow(
                            color: isCurrent ? GuitarTheme.primary.opacity(0.14) : Color.black.opacity(0.045),
                            radius: isCurrent ? 14 : 12,
                            x: 0,
                            y: 4
                        )
                }
                .overlay {
                    shape.stroke(border, lineWidth: isCurrent ? 2 : 1)
                }
            }
            .buttonStyle(TactileCardButtonStyle(radius: 18))

            if isCurrent {
                TapHint("Bắt đầu!")
                    .offset(y: -25)
            }
        }
        .frame(width: itemWidth)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(subLesson.title), \(stars) trên 3 sao")
    }

    // MARK: - Pro Mode: 3-Column SubLesson Grid

    private func proLevelGrid(
        subLessons: [SubLesson],
        nextID: String?,
        isCompactHeight: Bool,
        width: CGFloat
    ) -> some View {
        let columnCount = width >= 720 ? 3 : 2
        let columns = Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: columnCount)

        return ScrollView {
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(subLessons) { sub in
                    let stars = starStore.stars(for: sub.id)
                    let isCurrent = sub.id == nextID
                    proSubLessonCard(subLesson: sub, stars: stars, isCurrent: isCurrent, isCompactHeight: isCompactHeight)
                }
            }
            .guitarWidePage(isRegular: true, maxWidth: 1240)
        }
    }

    private func proSubLessonCard(
        subLesson: SubLesson,
        stars: Int,
        isCurrent: Bool,
        isCompactHeight: Bool
    ) -> some View {
        let border = isCurrent ? GuitarTheme.primary : GuitarTheme.border

        return Button {
            openSubLesson(subLesson)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                LessonArtView(
                    spec: subLesson.coverSpec,
                    height: isCompactHeight ? 94 : 128,
                    cornerRadius: 14,
                    tint: unitCoverTint,
                    fallbackIcon: unit.icon
                )

                HStack(spacing: 6) {
                    Text("Bài \(subLesson.indexInUnit)")
                        .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(isCurrent || stars >= 3 ? .white : GuitarTheme.chipInactiveText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            stars >= 3 ? GuitarTheme.primary : (isCurrent ? GuitarTheme.chipActive : GuitarTheme.surfaceMuted),
                            in: Capsule()
                        )

                    Text(subLesson.tier.cleanName)
                        .font(.system(.caption2, design: .rounded, weight: .semibold))
                        .foregroundStyle(GuitarTheme.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(GuitarTheme.surfaceMuted, in: Capsule())

                    Spacer(minLength: 4)

                    StarRow(filled: stars, size: 14)
                }

                Text(subLesson.title)
                    .font(.system(isCompactHeight ? .subheadline : .headline, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .guitarCard(padding: isCompactHeight ? 11 : 14, radius: 18, border: border)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 18))
    }

    // MARK: - Navigation

    private func openSubLesson(_ sub: SubLesson) {
        onOpen(.subLesson(sub.id))
    }
}
