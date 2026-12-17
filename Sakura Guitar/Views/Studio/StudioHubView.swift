import SwiftUI

struct StudioHubView: View {
    let curriculum: Curriculum?
    let completed: Set<String>
    let warmupSummary: WarmupSummary
    let open: (GuitarRoute) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("studio.bestChordCPM.v1") private var bestChordCPM = 0
    @AppStorage("studio.earBest.v1") private var bestEarPercent = 0

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var badges: [AchievementBadge] {
        AchievementEngine.evaluate(
            completed: completed,
            curriculum: curriculum,
            streakDays: warmupSummary.streakDays,
            longestStreak: warmupSummary.longestStreak,
            bestChordCPM: bestChordCPM,
            bestEarPercent: bestEarPercent
        )
    }

    var body: some View {
        GeometryReader { proxy in
            let isCompactHeight = proxy.size.height < 500
            let maxW: CGFloat = isWide ? GuitarTheme.widePageMaxWidth : .infinity
            let horizPad: CGFloat = isWide ? 24 : 16

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 16) {
                    toolsGrid(isCompactHeight: isCompactHeight)

                    chordLibraryQuickAccess(isCompactHeight: isCompactHeight)

                    dailyRadarAndWeeklyCard(isCompactHeight: isCompactHeight)

                    achievementsStrip(isCompactHeight: isCompactHeight)
                }
                .frame(maxWidth: maxW, alignment: .leading)
                .padding(.horizontal, horizPad)
                .padding(.vertical, isCompactHeight ? 8 : 16)
                .frame(maxWidth: .infinity)
            }
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
    }

    private func toolsGrid(isCompactHeight: Bool) -> some View {
        let spacing: CGFloat = isCompactHeight ? 12 : 16
        let cols = GuitarTheme.twoColumnGrid(spacing: spacing)

        return LazyVGrid(columns: cols, spacing: spacing) {
            toolCard(
                toolID: "chordTrainer",
                title: String(localized: "Đổi hợp âm 60s"),
                subtitle: String(localized: "60s · Tay 3D"),
                sakuraIcon: .chordGrid,
                fallbackIcon: "arrow.left.arrow.right.circle.fill",
                tint: GuitarTheme.primary,
                badge: bestChordCPM > 0 ? "\(bestChordCPM) CPM" : nil,
                isCompactHeight: isCompactHeight
            ) {
                open(.chordTrainer)
            }

            toolCard(
                toolID: "metronome",
                title: String(localized: "Máy đếm nhịp"),
                subtitle: "30–220 BPM",
                sakuraIcon: .metronome,
                fallbackIcon: "metronome.fill",
                tint: GuitarTheme.teal,
                badge: nil,
                isCompactHeight: isCompactHeight
            ) {
                open(.metronome)
            }

            toolCard(
                toolID: "scaleJam",
                title: String(localized: "Âm giai"),
                subtitle: String(localized: "Nhạc đệm"),
                sakuraIcon: .guitar,
                fallbackIcon: "guitars.fill",
                tint: GuitarTheme.tangerine,
                badge: String(localized: "12 phím"),
                isCompactHeight: isCompactHeight
            ) {
                open(.scaleJam)
            }

            toolCard(
                toolID: "earTrainer",
                title: String(localized: "Luyện tai nghe"),
                subtitle: String(localized: "Nghe & Đoán"),
                sakuraIcon: .ear,
                fallbackIcon: "ear.fill",
                tint: GuitarTheme.pink,
                badge: bestEarPercent > 0 ? "\(bestEarPercent)%" : nil,
                isCompactHeight: isCompactHeight
            ) {
                open(.earTrainer)
            }
            toolCard(toolID: "rhythm", title: String(localized: "Nhịp & ngón"), subtitle: String(localized: "6 điệu"),
                     sakuraIcon: .metronome, fallbackIcon: "metronome.fill", tint: GuitarTheme.primary,
                     badge: nil, isCompactHeight: isCompactHeight) { open(.rhythmPractice) }
        }
    }

    private func toolCard(
        toolID: String,
        title: String,
        subtitle: String,
        sakuraIcon: SakuraIconName,
        fallbackIcon: String,
        tint: Color,
        badge: String?,
        isCompactHeight: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: isCompactHeight ? 10 : 16) {
                VStack(alignment: .leading, spacing: isCompactHeight ? 5 : 9) {
                    HStack(spacing: 8) {
                        SakuraIcon(sakuraIcon, size: isCompactHeight ? 16 : 20, color: GuitarTheme.ink)
                            .frame(width: isCompactHeight ? 30 : 38, height: isCompactHeight ? 30 : 38)
                            .background(GuitarTheme.surfaceMuted, in: RoundedRectangle(cornerRadius: isCompactHeight ? 9 : 11, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: isCompactHeight ? 9 : 11, style: .continuous)
                                    .stroke(GuitarTheme.border, lineWidth: 1)
                            )

                        if let badge {
                            Text(badge)
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.primary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(GuitarTheme.mintSoft, in: Capsule())
                                .fixedSize()
                        }
                    }

                    Text(title)
                        .font(.system(isCompactHeight ? .subheadline : .title3, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)

                    Text(subtitle)
                        .font(.system(isCompactHeight ? .caption2 : .caption, design: .rounded, weight: .semibold))
                        .foregroundStyle(GuitarTheme.chipInactiveText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(GuitarTheme.surfaceMuted, in: Capsule())
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                LessonArtView(
                    spec: LessonArtwork.coverSpec(forStudioTool: toolID),
                    height: isCompactHeight ? 62 : 110,
                    cornerRadius: isCompactHeight ? 12 : 16,
                    tint: tint,
                    fallbackIcon: fallbackIcon
                )
                .frame(width: isCompactHeight ? 120 : 180)
            }
            .frame(maxWidth: .infinity, minHeight: isCompactHeight ? 68 : 136, alignment: .leading)
            .guitarCard(padding: isCompactHeight ? 10 : 18, radius: 22)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 22))
    }

    private func chordLibraryQuickAccess(isCompactHeight: Bool) -> some View {
        Button {
            open(.chordLibrary)
        } label: {
            HStack(spacing: isCompactHeight ? 10 : 14) {
                SakuraIcon(.hand3d, size: isCompactHeight ? 18 : 22, color: GuitarTheme.ink)
                    .frame(width: isCompactHeight ? 36 : 44, height: isCompactHeight ? 36 : 44)
                    .background(GuitarTheme.surfaceMuted, in: RoundedRectangle(cornerRadius: isCompactHeight ? 10 : 13, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: isCompactHeight ? 10 : 13, style: .continuous)
                            .stroke(GuitarTheme.border, lineWidth: 1)
                    )

                HStack(spacing: 8) {
                    Text("18 Hợp âm 3D")
                        .font(.system(isCompactHeight ? .subheadline : .headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)

                    Text("360°")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(GuitarTheme.chipInactiveText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(GuitarTheme.surfaceMuted, in: Capsule())
                        .fixedSize()
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 5) {
                    Text("Mở 3D")
                    SakuraIcon(.back, size: 13, color: .white)
                        .scaleEffect(x: -1, y: 1)
                }
                .font(.system(isCompactHeight ? .caption : .subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, isCompactHeight ? 12 : 16)
                .padding(.vertical, isCompactHeight ? 7 : 9)
                .background(GuitarTheme.chipActive, in: Capsule())
                .fixedSize()
            }
            .guitarCard(padding: isCompactHeight ? 10 : 14, radius: 18)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 18))
        .accessibilityLabel("Cẩm nang 18 Hợp âm 3D")
    }

    private func dailyRadarAndWeeklyCard(isCompactHeight: Bool) -> some View {
        let history = WarmupStore.dailyHistory(days: 7)
        let spots = WarmupStore.weakSpots(curriculum: curriculum, limit: 3)
        let activeDaysCount = history.filter(\.active).count
        let maxPts = max(60, history.map(\.points).max() ?? 60)

        return BentoCard(String(localized: "7 ngày & Điểm cần ôn"), icon: "sparkles", tint: GuitarTheme.teal, padding: isCompactHeight ? 12 : 16) {
            HStack(alignment: .top, spacing: isCompactHeight ? 12 : 18) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("\(activeDaysCount)/7 ngày")
                            .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.ink)
                        Spacer()
                        Text("\(warmupSummary.points) đ")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.tangerine)
                    }

                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(Array(history.enumerated()), id: \.offset) { _, day in
                            let hRatio = day.active ? max(0.24, Double(day.points) / Double(maxPts)) : 0.14
                            VStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(day.passed ? GuitarTheme.primary : (day.active ? GuitarTheme.tangerine : GuitarTheme.raised))
                                    .frame(height: CGFloat(hRatio) * (isCompactHeight ? 38 : 54))
                                Text(shortWeekday(for: day.date))
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(day.active ? GuitarTheme.ink : GuitarTheme.muted)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: isCompactHeight ? 58 : 74, alignment: .bottom)

                    Button {
                        open(.warmup)
                    } label: {
                        HStack(spacing: 6) {
                            SakuraIcon(.refresh, size: 14, color: .white)
                            Text(warmupSummary.passedToday ? String(localized: "Ôn thêm") : String(localized: "Ôn hôm nay"))
                            SakuraIcon(.back, size: 12, color: .white)
                                .scaleEffect(x: -1, y: 1)
                        }
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(GuitarTheme.primary, in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 7) {
                    ForEach(spots) { spot in
                        HStack(spacing: 8) {
                            Text(NSLocalizedString(spot.title, comment: "Review"))
                                .font(.system(.caption, design: .rounded, weight: .semibold))
                                .foregroundStyle(GuitarTheme.ink)
                                .lineLimit(1)

                            Spacer(minLength: 4)

                            Button {
                                if let itemID = spot.itemID, let item = curriculum?.item(itemID) {
                                    switch item {
                                    case .lesson(let lesson):
                                        open(.lesson(lesson.id))
                                    case .drill(let drill):
                                        open(.drill(drill.id))
                                    case .theory(let card):
                                        open(.theory(card.id))
                                    }
                                } else if spot.skill == "chordChanges" {
                                    open(.chordTrainer)
                                } else {
                                    open(.warmup)
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text("Tập")
                                    SakuraIcon(.back, size: 11, color: GuitarTheme.ink)
                                        .scaleEffect(x: -1, y: 1)
                                }
                                .font(.system(size: 11, weight: .bold, design: .rounded))
                                .foregroundStyle(GuitarTheme.ink)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5.5)
                                .guitarHairlinePill()
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(GuitarTheme.subSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(GuitarTheme.border, lineWidth: 1)
                        )
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func shortWeekday(for date: Date) -> String {
        let wd = Calendar.current.component(.weekday, from: date)
        if Locale.preferredLanguages.first?.hasPrefix("vi") != true { return ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][wd - 1] }
        switch wd {
        case 1: return "CN"
        case 2: return "T2"
        case 3: return "T3"
        case 4: return "T4"
        case 5: return "T5"
        case 6: return "T6"
        default: return "T7"
        }
    }

    private func achievementsStrip(isCompactHeight: Bool) -> some View {
        let unlockedCount = badges.filter(\.unlocked).count
        return BentoCard(String(localized: "Thành tích"), icon: "trophy.fill", tint: GuitarTheme.starGold, padding: isCompactHeight ? 12 : 16) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(badges) { badge in
                        let tint = badgeColor(badge.tintName)
                        HStack(spacing: 10) {
                            Image(systemName: badge.icon)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(badge.unlocked ? .white : GuitarTheme.muted)
                                .frame(width: 34, height: 34)
                                .background(badge.unlocked ? tint : GuitarTheme.surface, in: Circle())
                                .overlay(Circle().stroke(badge.unlocked ? .clear : GuitarTheme.border, lineWidth: 1))

                            VStack(alignment: .leading, spacing: 2) {
                                Text(NSLocalizedString(badge.title, comment: "Badge"))
                                    .font(.system(.caption, design: .rounded, weight: .bold))
                                    .foregroundStyle(badge.unlocked ? GuitarTheme.ink : GuitarTheme.muted)
                                    .lineLimit(1)
                                Text(badge.unlocked ? String(localized: "Đã mở") : badge.progressText)
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundStyle(badge.unlocked ? GuitarTheme.mint : GuitarTheme.muted)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(badge.unlocked ? GuitarTheme.mintSoft : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(badge.unlocked ? GuitarTheme.primary.opacity(0.35) : GuitarTheme.border, lineWidth: 1)
                        )
                    }
                }
            }
        } trailing: {
            Text("\(unlockedCount)/\(badges.count)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(GuitarTheme.gold)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(GuitarTheme.raised, in: Capsule())
        }
    }

    private func badgeColor(_ name: String) -> Color {
        switch name {
        case "mint": GuitarTheme.mint
        case "gold": GuitarTheme.gold
        case "teal": GuitarTheme.teal
        case "pink": GuitarTheme.pink
        case "lavender": GuitarTheme.lavender
        default: GuitarTheme.primary
        }
    }
}

struct AchievementsShelfCard: View {
    let badges: [AchievementBadge]
    let columns: [GridItem]

    var body: some View {
        let unlockedCount = badges.filter(\.unlocked).count
        return BentoCard(String(localized: "Thành tích"), icon: "trophy.fill", tint: GuitarTheme.starGold) {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(badges) { badge in
                    let tint = badgeColor(badge.tintName)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: badge.icon)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(badge.unlocked ? .white : GuitarTheme.muted)
                                .frame(width: 34, height: 34)
                                .background(badge.unlocked ? tint : GuitarTheme.surface, in: Circle())
                                .overlay(Circle().stroke(badge.unlocked ? .clear : GuitarTheme.border, lineWidth: 1))
                            Spacer()
                            Text(badge.unlocked ? String(localized: "Đã mở") : badge.progressText)
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(badge.unlocked ? .white : GuitarTheme.muted)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(badge.unlocked ? GuitarTheme.primary : GuitarTheme.surface, in: Capsule())
                                .lineLimit(1)
                        }

                        Text(NSLocalizedString(badge.title, comment: "Badge"))
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(badge.unlocked ? GuitarTheme.ink : GuitarTheme.muted)
                            .lineLimit(1)

                        Text(NSLocalizedString(badge.subtitle, comment: "Badge subtitle"))
                            .font(.caption2)
                            .foregroundStyle(GuitarTheme.muted)
                            .lineLimit(2)

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(GuitarTheme.border.opacity(0.6))
                                Capsule().fill(badge.unlocked ? GuitarTheme.primary : tint).frame(width: geo.size.width * badge.progress)
                            }
                        }
                        .frame(height: 5)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(badge.unlocked ? GuitarTheme.mintSoft.opacity(0.55) : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(badge.unlocked ? GuitarTheme.primary.opacity(0.45) : GuitarTheme.border, lineWidth: 1)
                    )
                }
            }
        } trailing: {
            Text("\(unlockedCount)/\(badges.count)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(GuitarTheme.gold)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(GuitarTheme.raised, in: Capsule())
        }
    }

    private func badgeColor(_ name: String) -> Color {
        switch name {
        case "mint": GuitarTheme.mint
        case "gold": GuitarTheme.gold
        case "teal": GuitarTheme.teal
        case "pink": GuitarTheme.pink
        case "lavender": GuitarTheme.lavender
        default: GuitarTheme.primary
        }
    }
}
