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
            GuitarTheme.background.opacity(0.88)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { onDismiss() }

            VStack(spacing: 20) {
                heroFlameSection

                if let milestone = summary.milestone, displayLit {
                    Label("Cột mốc \(milestone) ngày", systemImage: "sparkles")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.onMint)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(
                            LinearGradient(
                                colors: [GuitarTheme.gold, GuitarTheme.mint],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            in: Capsule()
                        )
                        .transition(.scale.combined(with: .opacity))
                }

                VStack(spacing: 4) {
                    Text("\(displayStreak)")
                        .font(.system(size: 56, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(displayLit ? GuitarTheme.gold : GuitarTheme.muted)
                        .contentTransition(.numericText())

                    Text(displayLit ? "Giữ lửa thành công" : "Ôn bài để giữ lửa")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                }

                weekFlameRow

                if summary.longestStreak > 0 {
                    Text("Kỷ lục: \(summary.longestStreak) ngày")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                }

                actionButtons
            }
            .padding(24)
            .frame(maxWidth: 520)
            .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 30))
            .overlay(
                RoundedRectangle(cornerRadius: 30)
                    .stroke(.white.opacity(0.08), lineWidth: 1)
            )
            .padding(.horizontal, 20)
        }
        .foregroundStyle(GuitarTheme.ink)
        .sensoryFeedback(.success, trigger: igniteTrigger)
        .onAppear {
            triggerIgniteIfNeeded()
        }
    }

    private var heroFlameSection: some View {
        ZStack {
            if showBurst && !reduceMotion {
                sparkBurstRing
            }

            if summary.milestone != nil && displayLit {
                Circle()
                    .stroke(GuitarTheme.gold.opacity(0.32), lineWidth: 2)
                    .frame(width: 176, height: 176)
            }

            StreakFlame(size: 148, lit: displayLit)
                .scaleEffect(displayLit && showBurst && !reduceMotion ? 1.08 : 1.0)
        }
        .frame(height: 170)
    }

    private var sparkBurstRing: some View {
        ZStack {
            Circle()
                .stroke(GuitarTheme.gold.opacity(Double(max(0, 1 - burstProgress)) * 0.75), lineWidth: 4)
                .frame(width: 110 + burstProgress * 95, height: 110 + burstProgress * 95)

            ForEach(0..<10, id: \.self) { idx in
                let angle = Double(idx) * (.pi * 2.0 / 10.0)
                let dist = 48 + burstProgress * 66
                Circle()
                    .fill(idx.isMultiple(of: 2) ? GuitarTheme.gold : GuitarTheme.mint)
                    .frame(width: 7, height: 7)
                    .offset(x: cos(angle) * dist, y: sin(angle) * dist)
                    .opacity(Double(max(0, 1 - burstProgress)))
            }
        }
        .allowsHitTesting(false)
    }

    private var weekFlameRow: some View {
        HStack(spacing: 8) {
            ForEach(Array(sevenDayEntries.enumerated()), id: \.offset) { _, entry in
                VStack(spacing: 6) {
                    StreakFlame(size: 28, lit: entry.lit)
                    Text(entry.label)
                        .font(.system(.caption2, design: .rounded, weight: entry.isToday ? .bold : .semibold))
                        .foregroundStyle(entry.isToday ? .white : GuitarTheme.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    entry.isToday ? GuitarTheme.raised : GuitarTheme.background.opacity(0.45),
                    in: RoundedRectangle(cornerRadius: 14)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(entry.isToday ? (entry.lit ? GuitarTheme.gold.opacity(0.6) : GuitarTheme.primary.opacity(0.55)) : .clear, lineWidth: 1)
                )
            }
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        if displayLit {
            Button("Tiếp tục") {
                onDismiss()
            }
            .buttonStyle(GuitarButtonStyle(primary: true))
        } else {
            VStack(spacing: 10) {
                Button("Ôn ngay") {
                    onPractice()
                }
                .buttonStyle(GuitarButtonStyle(primary: true))

                Button("Để sau") {
                    onDismiss()
                }
                .buttonStyle(GuitarButtonStyle(primary: false))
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
                }
            }
        } else if summary.milestone != nil && summary.activeToday && !reduceMotion {
            showBurst = true
            burstProgress = 0
            withAnimation(.easeOut(duration: 0.85)) {
                burstProgress = 1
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
