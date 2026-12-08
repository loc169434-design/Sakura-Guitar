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
            let maxW = isWide ? GuitarTheme.canvasMaxWidth : 680
            let effectiveWidth = min(maxW, max(0, proxy.size.width - 36))

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Phòng tập")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .accessibilityAddTraits(.isHeader)

                    toolsGrid(width: effectiveWidth)

                    achievementsCard(width: effectiveWidth)
                }
                .guitarWidePage(isRegular: isWide)
            }
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
    }

    @ViewBuilder
    private func toolsGrid(width: CGFloat) -> some View {
        let cols: [GridItem] = if isWide {
            width >= 940 ? Array(repeating: GridItem(.flexible(), spacing: 14), count: 4) : GuitarTheme.twoColumnGrid(spacing: 14)
        } else {
            GuitarTheme.twoColumnGrid(spacing: 12)
        }

        LazyVGrid(columns: cols, spacing: isWide ? 14 : 12) {
            toolCard(
                title: "Chuyển hợp âm 60s",
                subtitle: bestChordCPM > 0 ? "Kỷ lục: \(bestChordCPM)/phút" : "Thử thách 60s",
                icon: "arrow.left.arrow.right.circle.fill",
                tint: GuitarTheme.mint,
                badge: bestChordCPM > 0 ? "\(bestChordCPM) CPM" : nil
            ) {
                open(.chordTrainer)
            }

            toolCard(
                title: "Âm giai & Jam",
                subtitle: "6 âm giai · 5 nhịp jam",
                icon: "guitars.fill",
                tint: GuitarTheme.gold,
                badge: "12 phím"
            ) {
                open(.scaleJam)
            }

            toolCard(
                title: "Máy đếm nhịp",
                subtitle: "40–220 BPM · Tự tăng tốc",
                icon: "metronome.fill",
                tint: GuitarTheme.teal,
                badge: nil
            ) {
                open(.metronome)
            }

            toolCard(
                title: "Luyện tai nghe",
                subtitle: bestEarPercent > 0 ? "Kỷ lục: \(bestEarPercent)%" : "3 chế độ nghe",
                icon: "ear.fill",
                tint: GuitarTheme.pink,
                badge: bestEarPercent > 0 ? "\(bestEarPercent)%" : nil
            ) {
                open(.earTrainer)
            }
        }
    }

    private func toolCard(
        title: String,
        subtitle: String,
        icon: String,
        tint: Color,
        badge: String?,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    Image(systemName: icon)
                        .font(.system(size: 32, weight: .bold))
                        .foregroundStyle(tint)
                        .frame(width: 52, height: 52)
                        .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    Spacer(minLength: 4)

                    if let badge {
                        Text(badge)
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.onMint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(tint, in: Capsule())
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    Text(subtitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(1)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: isWide ? 164 : 152, alignment: .topLeading)
            .background(
                LinearGradient(
                    colors: [tint.opacity(0.24), GuitarTheme.surface],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 24, style: .continuous)
            )
            .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(.white.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func achievementsCard(width: CGFloat) -> some View {
        let cols: [GridItem] = isWide
            ? GuitarTheme.bentoColumns(for: width, spacing: 12)
            : GuitarTheme.twoColumnGrid(spacing: 12)
        return AchievementsShelfCard(badges: badges, columns: cols)
    }
}

struct AchievementsShelfCard: View {
    let badges: [AchievementBadge]
    let columns: [GridItem]

    var body: some View {
        let unlockedCount = badges.filter(\.unlocked).count
        return BentoCard("Thành tích", icon: "trophy.fill", tint: GuitarTheme.gold) {
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(badges) { badge in
                    let tint = badgeColor(badge.tintName)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: badge.icon)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(badge.unlocked ? tint : GuitarTheme.muted)
                                .frame(width: 36, height: 36)
                                .background((badge.unlocked ? tint : GuitarTheme.raised).opacity(badge.unlocked ? 0.20 : 1), in: Circle())
                            Spacer()
                            Text(badge.unlocked ? "Đã mở" : badge.progressText)
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(badge.unlocked ? GuitarTheme.onMint : GuitarTheme.muted)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(badge.unlocked ? GuitarTheme.mint : GuitarTheme.raised, in: Capsule())
                                .lineLimit(1)
                        }

                        Text(badge.title)
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(badge.unlocked ? .white : GuitarTheme.muted)
                            .lineLimit(1)

                        Text(badge.subtitle)
                            .font(.caption2)
                            .foregroundStyle(GuitarTheme.muted)
                            .lineLimit(2)

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(GuitarTheme.raised)
                                Capsule().fill(badge.unlocked ? GuitarTheme.mint : tint).frame(width: geo.size.width * badge.progress)
                            }
                        }
                        .frame(height: 5)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(GuitarTheme.raised.opacity(badge.unlocked ? 0.72 : 0.42), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(badge.unlocked ? tint.opacity(0.45) : .white.opacity(0.05), lineWidth: 1)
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
