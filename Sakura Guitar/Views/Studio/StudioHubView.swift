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
                title: "Đổi hợp âm 60s",
                subtitle: bestChordCPM > 0 ? "Kỷ lục: \(bestChordCPM) lần/phút" : "Tập chuyển hợp âm nhanh",
                icon: "arrow.left.arrow.right.circle.fill",
                tint: GuitarTheme.primary,
                badge: bestChordCPM > 0 ? "\(bestChordCPM) CPM" : nil,
                isCompactHeight: isCompactHeight
            ) {
                open(.chordTrainer)
            }

            toolCard(
                toolID: "metronome",
                title: "Máy đếm nhịp",
                subtitle: "40–220 BPM · Tự tăng tốc",
                icon: "metronome.fill",
                tint: GuitarTheme.teal,
                badge: nil,
                isCompactHeight: isCompactHeight
            ) {
                open(.metronome)
            }

            toolCard(
                toolID: "scaleJam",
                title: "Cần đàn & Nhạc đệm",
                subtitle: "6 âm giai · 5 điệu jam",
                icon: "guitars.fill",
                tint: GuitarTheme.tangerine,
                badge: "12 phím",
                isCompactHeight: isCompactHeight
            ) {
                open(.scaleJam)
            }

            toolCard(
                toolID: "earTrainer",
                title: "Luyện tai nghe",
                subtitle: bestEarPercent > 0 ? "Kỷ lục: \(bestEarPercent)%" : "Nghe hợp âm & quãng",
                icon: "ear.fill",
                tint: GuitarTheme.pink,
                badge: bestEarPercent > 0 ? "\(bestEarPercent)%" : nil,
                isCompactHeight: isCompactHeight
            ) {
                open(.earTrainer)
            }
        }
    }

    private func toolCard(
        toolID: String,
        title: String,
        subtitle: String,
        icon: String,
        tint: Color,
        badge: String?,
        isCompactHeight: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: isCompactHeight ? 10 : 16) {
                VStack(alignment: .leading, spacing: isCompactHeight ? 4 : 8) {
                    HStack(spacing: 6) {
                        Image(systemName: icon)
                            .font(.system(size: isCompactHeight ? 15 : 20, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: isCompactHeight ? 30 : 40, height: isCompactHeight ? 30 : 40)
                            .background(tint, in: RoundedRectangle(cornerRadius: isCompactHeight ? 9 : 12, style: .continuous))

                        if let badge {
                            Text(badge)
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.mint)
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
                        .font(.system(isCompactHeight ? .caption2 : .subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                LessonArtView(
                    spec: LessonArtwork.coverSpec(forStudioTool: toolID),
                    height: isCompactHeight ? 58 : 104,
                    cornerRadius: isCompactHeight ? 12 : 16,
                    tint: tint,
                    fallbackIcon: icon
                )
                .frame(width: isCompactHeight ? 114 : 168)
            }
            .frame(maxWidth: .infinity, minHeight: isCompactHeight ? 68 : 136, alignment: .leading)
            .guitarCard(padding: isCompactHeight ? 10 : 18, radius: 22)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 22, lipDepth: 3.5))
    }

    private func chordLibraryQuickAccess(isCompactHeight: Bool) -> some View {
        Button {
            open(.chordLibrary)
        } label: {
            HStack(spacing: isCompactHeight ? 10 : 14) {
                Text("🖐")
                    .font(.system(size: isCompactHeight ? 20 : 26))
                    .frame(width: isCompactHeight ? 36 : 46, height: isCompactHeight ? 36 : 46)
                    .background(GuitarTheme.sky.opacity(0.16), in: RoundedRectangle(cornerRadius: isCompactHeight ? 10 : 14, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text("Cẩm nang 18 Hợp âm 3D")
                            .font(.system(isCompactHeight ? .subheadline : .headline, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .lineLimit(1)

                        Text("Xoay 360°")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(GuitarTheme.sky)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2.5)
                            .background(GuitarTheme.sky.opacity(0.14), in: Capsule())
                            .fixedSize()
                    }

                    Text("Xem bàn tay 3D đặt từng ngón & bấm thử mọi hợp âm")
                        .font(.system(isCompactHeight ? .caption2 : .subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 5) {
                    Text("Mở 3D")
                    Image(systemName: "arrow.right")
                }
                .font(.system(isCompactHeight ? .caption : .subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, isCompactHeight ? 12 : 16)
                .padding(.vertical, isCompactHeight ? 7 : 9)
                .background(GuitarTheme.sky, in: Capsule())
                .fixedSize()
            }
            .guitarCard(padding: isCompactHeight ? 10 : 14, radius: 18)
        }
        .buttonStyle(TactileCardButtonStyle(radius: 18, lipDepth: 3.0))
        .accessibilityLabel("Cẩm nang 18 Hợp âm 3D")
    }

    private func dailyRadarAndWeeklyCard(isCompactHeight: Bool) -> some View {
        let history = WarmupStore.dailyHistory(days: 7)
        let spots = WarmupStore.weakSpots(curriculum: curriculum, limit: 3)
        let activeDaysCount = history.filter(\.active).count
        let maxPts = max(60, history.map(\.points).max() ?? 60)

        return BentoCard("Ôn bài mỗi ngày & Radar Điểm yếu AI", icon: "sparkles", tint: GuitarTheme.teal, padding: isCompactHeight ? 12 : 16) {
            HStack(alignment: .top, spacing: isCompactHeight ? 12 : 18) {
                // Left: 7-day activity chart & daily review trigger
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("7 ngày gần nhất (\(activeDaysCount)/7 ngày)")
                            .font(.system(.caption, design: .rounded, weight: .bold))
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
                        Label(
                            warmupSummary.passedToday ? "Ôn thêm bài cũ & mới" : "Vào Ôn bài mỗi ngày",
                            systemImage: "arrow.triangle.2.circlepath.circle.fill"
                        )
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

                // Right: Top 3 AI-detected weak spots
                VStack(alignment: .leading, spacing: 7) {
                    Text("Gợi ý củng cố hôm nay")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.muted)

                    ForEach(spots) { spot in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(spot.title)
                                    .font(.system(.caption, design: .rounded, weight: .bold))
                                    .foregroundStyle(GuitarTheme.ink)
                                    .lineLimit(1)
                                Text(spot.subtitle)
                                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                    .foregroundStyle(GuitarTheme.muted)
                                    .lineLimit(1)
                            }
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
                                Text("Tập ngay")
                                    .font(.system(size: 11, weight: .bold, design: .rounded))
                                    .foregroundStyle(GuitarTheme.teal)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(GuitarTheme.teal.opacity(0.13), in: Capsule())
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func shortWeekday(for date: Date) -> String {
        let wd = Calendar.current.component(.weekday, from: date)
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
        return BentoCard("Thành tích", icon: "trophy.fill", tint: GuitarTheme.starGold, padding: isCompactHeight ? 12 : 16) {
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
                                Text(badge.title)
                                    .font(.system(.caption, design: .rounded, weight: .bold))
                                    .foregroundStyle(badge.unlocked ? GuitarTheme.ink : GuitarTheme.muted)
                                    .lineLimit(1)
                                Text(badge.unlocked ? "Đã mở" : badge.progressText)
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
        return BentoCard("Thành tích", icon: "trophy.fill", tint: GuitarTheme.starGold) {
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
                            Text(badge.unlocked ? "Đã mở" : badge.progressText)
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(badge.unlocked ? .white : GuitarTheme.muted)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(badge.unlocked ? GuitarTheme.primary : GuitarTheme.surface, in: Capsule())
                                .lineLimit(1)
                        }

                        Text(badge.title)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(badge.unlocked ? GuitarTheme.ink : GuitarTheme.muted)
                            .lineLimit(1)

                        Text(badge.subtitle)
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
