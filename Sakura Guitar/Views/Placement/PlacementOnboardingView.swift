import SwiftUI

struct PlacementOnboardingView: View {
    let curriculum: Curriculum
    let audio: GuitarAudio
    let onComplete: (_ level: Int, _ snapshot: PlacementSnapshot?, _ tracker: SkillTracker?) -> Void
    let onSkip: () -> Void

    @State private var showingTest = false

    var body: some View {
        ZStack {
            GuitarTheme.background.ignoresSafeArea()

            if showingTest {
                PlacementTestView(
                    curriculum: curriculum,
                    audio: audio,
                    finishButtonTitle: { lvl in "Bắt đầu ở Cấp \(lvl + 1) ▶" },
                    onBackAction: {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            showingTest = false
                        }
                    },
                    onSkipToSetup: {
                        completeBeginner()
                    },
                    onFinish: { level, features, probs, tracker in
                        let snapshot = PlacementSnapshot(
                            features: features,
                            level: level,
                            probabilities: probs,
                            date: .now
                        )
                        onComplete(level, snapshot, tracker)
                    }
                )
            } else {
                welcomeLayout
            }
        }
        .preferredColorScheme(.light)
    }

    private var welcomeLayout: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 520
            let hPad: CGFloat = compact ? 18 : 32
            let vPad: CGFloat = compact ? 12 : 24
            let maxW: CGFloat = 1280
            let resolvedWidth = max(320, min(maxW, proxy.size.width) - hPad * 2)
            let gap: CGFloat = compact ? 16 : 24
            let rightWidth = min(compact ? 330 : 460, max(270, (resolvedWidth - gap) * 0.43))

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: compact ? 10 : 18) {
                    topBar(compact: compact)

                    HStack(alignment: .center, spacing: gap) {
                        tiersOverviewColumn(compact: compact)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        actionColumn(compact: compact)
                            .frame(width: rightWidth)
                            .frame(maxHeight: .infinity)
                    }
                    .frame(width: resolvedWidth)
                    .frame(maxHeight: .infinity)
                }
                .frame(width: resolvedWidth)
                .padding(.horizontal, hPad)
                .padding(.vertical, vPad)
                .frame(width: proxy.size.width)
                .frame(minHeight: proxy.size.height, alignment: .center)
            }
        }
    }

    private func topBar(compact: Bool) -> some View {
        HStack(spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "guitars.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(GuitarTheme.primary, in: Circle())
                Text("Sakura Guitar")
                    .font(.system(compact ? .headline : .title3, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
            }

            Spacer(minLength: 8)

            Button("Để sau") {
                onSkip()
            }
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .foregroundStyle(GuitarTheme.muted)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(GuitarTheme.surface, in: Capsule())
            .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1.5))
        }
    }

    private func tiersOverviewColumn(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 16) {
            VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                Text("LỘ TRÌNH 4 CẤP ĐỘ")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.mint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(GuitarTheme.mintSoft, in: Capsule())

                Text("Bắt đầu đúng trình độ của bạn")
                    .font(.system(compact ? .title3 : .title, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(2)

                Text("Học từ cách cầm đàn & đặt ngón tay 3D, hoặc kiểm tra nhanh để vào đúng cấp độ của bạn.")
                    .font(compact ? .caption : .subheadline)
                    .foregroundStyle(GuitarTheme.muted)
                    .lineLimit(compact ? 2 : 3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            let columns = [
                GridItem(.flexible(), spacing: compact ? 8 : 12),
                GridItem(.flexible(), spacing: compact ? 8 : 12),
            ]
            LazyVGrid(columns: columns, spacing: compact ? 8 : 12) {
                ForEach(DifficultyTier.allCases) { tier in
                    tierCard(tier, compact: compact)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .guitarCard(padding: compact ? 14 : 22, radius: 22)
    }

    private func tierCard(_ tier: DifficultyTier, compact: Bool) -> some View {
        let tint = tierTint(tier)
        return VStack(alignment: .leading, spacing: compact ? 4 : 6) {
            HStack(spacing: 6) {
                Text(tier.shortTitle.uppercased())
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(tint, in: Capsule())
                Spacer(minLength: 0)
                Image(systemName: tierIcon(tier))
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
            }

            Text(tier.title.replacingOccurrences(of: "\(tier.shortTitle) · ", with: ""))
                .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
                .lineLimit(1)

            Text(tier.subtitle)
                .font(.caption2)
                .foregroundStyle(GuitarTheme.muted)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(compact ? 10 : 12)
        .background(GuitarTheme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(GuitarTheme.border, lineWidth: 1.5)
        )
    }

    private func actionColumn(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: compact ? 10 : 16) {
            HStack(spacing: 10) {
                Image(systemName: "hand.wave.fill")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(GuitarTheme.primary)
                    .frame(width: 40, height: 40)
                    .background(GuitarTheme.mintSoft, in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text("Bạn đang ở mức nào?")
                        .font(.system(compact ? .headline : .title3, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                    Text("Có thể đổi cấp độ bất cứ lúc nào")
                        .font(.caption)
                        .foregroundStyle(GuitarTheme.muted)
                }
            }

            Spacer(minLength: 0)

            VStack(spacing: compact ? 8 : 12) {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    completeBeginner()
                } label: {
                    VStack(spacing: 2) {
                        Text("🌱 Tôi mới bắt đầu")
                            .font(.system(compact ? .headline : .title3, design: .rounded, weight: .bold))
                        Text("Chưa biết bấm đàn · Học từ Cấp 1 Bài 1")
                            .font(.caption2.weight(.semibold))
                            .opacity(0.92)
                    }
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 56 : 70, radius: 18))

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    withAnimation(.easeInOut(duration: 0.22)) {
                        showingTest = true
                    }
                } label: {
                    VStack(spacing: 2) {
                        Text("🎯 Kiểm tra trình độ (2 phút)")
                            .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Text("Trắc nghiệm nhanh + nghe đàn xếp Cấp 1–4")
                            .font(.caption2)
                            .foregroundStyle(GuitarTheme.muted)
                    }
                }
                .buttonStyle(GuitarButtonStyle(primary: false, minHeight: compact ? 50 : 62, radius: 18))
            }

            Spacer(minLength: 0)

            HStack(spacing: 12) {
                Label("Tay 3D 360°", systemImage: "hand.raised.fill")
                Label("Chấm sao ★★★", systemImage: "star.fill")
                Label("Ôn bài cũ", systemImage: "arrow.triangle.2.circlepath")
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(GuitarTheme.muted)
            .frame(maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .guitarCard(padding: compact ? 14 : 22, radius: 22)
    }

    private func completeBeginner() {
        let features = PlacementFeatures(
            experience: 0,
            chordsKnown: 0,
            readsTab: 0,
            quizFret: 0,
            quizTab: 0,
            quizStaff: 0,
            quizChord: 0,
            quizRhythm: 0,
            responseTime: 0.4,
            micOpenStrings: 0,
            micFretted: 0,
            micMelody: 0,
            micStrum: 0,
            micTaken: 0
        )
        let probs = [1.0, 0.0, 0.0, 0.0]
        let tracker = PlacementModel.initialMastery(features: features, level: 0)
        let snapshot = PlacementSnapshot(features: features, level: 0, probabilities: probs, date: .now)
        onComplete(0, snapshot, tracker)
    }

    private func tierTint(_ tier: DifficultyTier) -> Color {
        switch tier {
        case .beginner: GuitarTheme.primary
        case .elementary: GuitarTheme.teal
        case .intermediate: GuitarTheme.tangerine
        case .advanced: GuitarTheme.lavender
        }
    }

    private func tierIcon(_ tier: DifficultyTier) -> String {
        switch tier {
        case .beginner: "leaf.fill"
        case .elementary: "square.grid.2x2.fill"
        case .intermediate: "waveform"
        case .advanced: "bolt.fill"
        }
    }
}
