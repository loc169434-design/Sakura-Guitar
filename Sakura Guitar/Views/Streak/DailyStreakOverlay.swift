import SwiftUI

struct DailyStreakOverlay: View {
    let summary: WarmupSummary
    let onPractice: () -> Void
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var displayLit: Bool
    @State private var displayStreak: Int
    @State private var igniteTrigger = 0
    @State private var burstProgress: CGFloat = 0
    @State private var showBurst = false

    init(summary: WarmupSummary, onPractice: @escaping () -> Void, onDismiss: @escaping () -> Void) {
        self.summary = summary
        self.onPractice = onPractice
        self.onDismiss = onDismiss
        _displayLit = State(initialValue: summary.ignitePending ? false : summary.activeToday)
        _displayStreak = State(initialValue: summary.ignitePending ? max(0, summary.streakDays - 1) : summary.streakDays)
    }

    private var sevenDayEntries: [(label: String, lit: Bool, isToday: Bool)] {
        let calendar = Calendar.current
        let today = Date.now
        let flags = summary.last7Days.count == 7 ? summary.last7Days : Array(repeating: false, count: 7)
        return (0..<7).map { idx in
            let offset = idx - 6
            let date = calendar.date(byAdding: .day, value: offset, to: today) ?? today
            let weekday = calendar.component(.weekday, from: date)
            let label = weekdayLabel(weekday)
            let isToday = idx == 6
            let lit = isToday ? displayLit : flags[idx]
            return (label, lit, isToday)
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { onDismiss() }

            GeometryReader { proxy in
                let compactHeight = proxy.size.height < 480
                HStack(alignment: .center, spacing: compactHeight ? 20 : 28) {
                    VStack(spacing: compactHeight ? 8 : 14) {
                        heroFlameSection(compactHeight: compactHeight)

                        if let milestone = summary.milestone, displayLit {
                            Label("Cột mốc \(milestone) ngày", systemImage: "sparkles")
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 6)
                                .background(
                                    LinearGradient(
                                        colors: [GuitarTheme.tangerine, GuitarTheme.primary],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    ),
                                    in: Capsule()
                                )
                                .transition(.scale.combined(with: .opacity))
                        }

                        VStack(spacing: 2) {
                            Text("\(displayStreak)")
                                .font(.system(size: compactHeight ? 44 : 56, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(displayLit ? GuitarTheme.tangerine : GuitarTheme.muted)
                                .contentTransition(.numericText())

                            Text(displayLit ? "Giữ lửa thành công!" : "Ôn bài để giữ lửa")
                                .font(.system(compactHeight ? .headline : .title3, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.ink)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    VStack(spacing: compactHeight ? 12 : 18) {
                        weekFlameRow

                        if summary.longestStreak > 0 {
                            Text("Kỷ lục: \(summary.longestStreak) ngày")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.muted)
                        }

                        actionButtons(compactHeight: compactHeight)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(compactHeight ? 20 : 28)
                .frame(maxWidth: compactHeight ? 680 : 760)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
                    ZStack {
                        shape.fill(GuitarTheme.lip).offset(y: 4)
                        shape.fill(GuitarTheme.surface)
                        shape.stroke(GuitarTheme.border, lineWidth: 1.5)
                    }
                }
                .padding(.bottom, 4)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .foregroundStyle(GuitarTheme.ink)
        .sensoryFeedback(.success, trigger: igniteTrigger)
        .onAppear {
            triggerIgniteIfNeeded()
        }
    }

    private func heroFlameSection(compactHeight: Bool) -> some View {
        let flameSize: CGFloat = compactHeight ? 104 : 140
        return ZStack {
            if showBurst && !reduceMotion {
                sparkBurstRing
            }

            if summary.milestone != nil && displayLit {
                Circle()
                    .stroke(GuitarTheme.tangerine.opacity(0.35), lineWidth: 2)
                    .frame(width: flameSize + 24, height: flameSize + 24)
            }

            StreakFlame(size: flameSize, lit: displayLit)
                .scaleEffect(displayLit && showBurst && !reduceMotion ? 1.08 : 1.0)
        }
        .frame(height: flameSize + 16)
    }

    private var sparkBurstRing: some View {
        ZStack {
            Circle()
                .stroke(GuitarTheme.tangerine.opacity(Double(max(0, 1 - burstProgress)) * 0.75), lineWidth: 4)
                .frame(width: 96 + burstProgress * 82, height: 96 + burstProgress * 82)

            ForEach(0..<10, id: \.self) { idx in
                let angle = Double(idx) * (.pi * 2.0 / 10.0)
                let dist = 42 + burstProgress * 58
                Circle()
                    .fill(idx.isMultiple(of: 2) ? GuitarTheme.tangerine : GuitarTheme.primary)
                    .frame(width: 7, height: 7)
                    .offset(x: cos(angle) * dist, y: sin(angle) * dist)
                    .opacity(Double(max(0, 1 - burstProgress)))
            }
        }
        .allowsHitTesting(false)
    }

    private var weekFlameRow: some View {
        HStack(spacing: 6) {
            ForEach(Array(sevenDayEntries.enumerated()), id: \.offset) { _, entry in
                VStack(spacing: 5) {
                    StreakFlame(size: 26, lit: entry.lit)
                    Text(entry.label)
                        .font(.system(.caption2, design: .rounded, weight: entry.isToday ? .bold : .semibold))
                        .foregroundStyle(entry.isToday ? GuitarTheme.ink : GuitarTheme.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    entry.isToday ? GuitarTheme.mintSoft : GuitarTheme.raised.opacity(0.6),
                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(entry.isToday ? (entry.lit ? GuitarTheme.tangerine : GuitarTheme.primary) : GuitarTheme.border, lineWidth: entry.isToday ? 1.5 : 1)
                )
            }
        }
    }

    @ViewBuilder
    private func actionButtons(compactHeight: Bool) -> some View {
        let minH: CGFloat = compactHeight ? 48 : 56
        if displayLit {
            Button("Bắt đầu tập!") {
                onDismiss()
            }
            .buttonStyle(GuitarButtonStyle(primary: true, minHeight: minH))
        } else {
            VStack(spacing: 10) {
                Button("Ôn ngay") {
                    onPractice()
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: minH))

                Button("Để sau") {
                    onDismiss()
                }
                .buttonStyle(GuitarButtonStyle(primary: false, minHeight: compactHeight ? 44 : 50))
            }
        }
    }

    private func triggerIgniteIfNeeded() {
        if summary.ignitePending {
            if reduceMotion {
                displayLit = true
                displayStreak = summary.streakDays
                igniteTrigger += 1
            } else {
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(280))
                    showBurst = true
                    burstProgress = 0
                    withAnimation(.spring(response: 0.48, dampingFraction: 0.68)) {
                        displayLit = true
                        displayStreak = summary.streakDays
                    }
                    withAnimation(.easeOut(duration: 0.75)) {
                        burstProgress = 1
                    }
                    igniteTrigger += 1
                    try? await Task.sleep(for: .milliseconds(800))
                    showBurst = false
                }
            }
        }
    }

    private func weekdayLabel(_ weekday: Int) -> String {
        switch weekday {
        case 1: "CN"
        case 2: "T2"
        case 3: "T3"
        case 4: "T4"
        case 5: "T5"
        case 6: "T6"
        default: "T7"
        }
    }
}
