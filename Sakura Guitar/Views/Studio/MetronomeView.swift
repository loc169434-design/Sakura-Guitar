import SwiftUI
import UIKit

struct MetronomeView: View {
    let audio: GuitarAudio

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var tempo: Int = 92
    @State private var meter: MeterOption = .fourFour
    @State private var subdivision: SubdivisionOption = .quarter
    @State private var accentFirst: Bool = true
    @State private var speedStep: SpeedStepOption = .off

    @State private var isRunning: Bool = false
    @State private var playbackStartDate: Date?
    @State private var lastProcessedStepBar: Int = 0
    @State private var tapTimestamps: [TimeInterval] = []
    @State private var speedBumpNotice: String?

    init(audio: GuitarAudio) {
        self.audio = audio
    }

    private enum MeterOption: String, CaseIterable, Identifiable {
        case fourFour = "4/4"
        case threeFour = "3/4"
        case twoFour = "2/4"
        case sixEight = "6/8"

        var id: Self { self }

        var beatsPerBar: Int {
            switch self {
            case .fourFour: 4
            case .threeFour: 3
            case .twoFour: 2
            case .sixEight: 6
            }
        }
    }

    private enum SubdivisionOption: Int, CaseIterable, Identifiable {
        case quarter = 1
        case eighth = 2
        case triplet = 3
        case sixteenth = 4

        var id: Self { self }

        var glyph: String {
            switch self {
            case .quarter: "♩"
            case .eighth: "♪"
            case .triplet: "3"
            case .sixteenth: "♬"
            }
        }

        var label: String {
            switch self {
            case .quarter: "Đơn"
            case .eighth: "Đôi"
            case .triplet: "Liên ba"
            case .sixteenth: "Chùm bốn"
            }
        }
    }

    private enum SpeedStepOption: Int, CaseIterable, Identifiable {
        case off = 0
        case plusTwo = 2
        case plusFive = 5

        var id: Self { self }

        var label: String {
            switch self {
            case .off: "Tắt"
            case .plusTwo: "+2 BPM / 4 ô"
            case .plusFive: "+5 BPM / 4 ô"
            }
        }
    }

    private var isRegularWidth: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var barDuration: TimeInterval {
        Double(meter.beatsPerBar) * 60.0 / Double(max(40, tempo))
    }

    private var tempoMarking: String {
        switch tempo {
        case ..<60: "Largo"
        case 60..<80: "Andante"
        case 80..<112: "Moderato"
        case 112..<156: "Allegro"
        default: "Presto"
        }
    }

    private var sliderTempo: Binding<Double> {
        Binding(
            get: { Double(tempo) },
            set: { newValue in
                let clamped = min(220, max(40, Int(newValue.rounded())))
                if clamped != tempo {
                    tempo = clamped
                }
            }
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                topBar

                if isRegularWidth {
                    HStack(alignment: .top, spacing: 24) {
                        stageCard
                            .frame(maxWidth: .infinity)
                        controlsColumn
                            .frame(maxWidth: .infinity)
                    }
                } else {
                    stageCard
                    controlsColumn
                }
            }
            .frame(maxWidth: isRegularWidth ? 1360 : GuitarTheme.readableMaxWidth)
            .padding(.horizontal, isRegularWidth ? 28 : 18)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: audio.mode) { _, mode in
            if isRunning, mode == .playing, playbackStartDate == nil {
                playbackStartDate = .now
                lastProcessedStepBar = 0
            }
        }
        .onDisappear {
            stopMetronome()
        }
    }

    private var topBar: some View {
        HStack {
            GuitarBackButton {
                stopMetronome()
                dismiss()
            }
            Spacer()
        }
        .overlay {
            Text("Máy đếm nhịp")
                .font(.system(.headline, design: .rounded, weight: .bold))
        }
    }

    private var stageCard: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isRunning)) { timeline in
            let metrics = phaseMetrics(at: timeline.date)
            VStack(spacing: 18) {
                beatOrbsRow(activeBeat: metrics.activeBeat, isPlayingActive: isRunning && playbackStartDate != nil)

                pendulumArc(swingAngle: metrics.swingAngle, accentPulse: metrics.activeBeat == 0 && isRunning)
                    .frame(height: isRegularWidth ? 180 : 148)

                VStack(spacing: 6) {
                    Text("\(tempo)")
                        .font(.system(size: isRegularWidth ? 78 : 64, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())

                    HStack(spacing: 8) {
                        Text("BPM")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GuitarTheme.muted)
                        Text(tempoMarking)
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.onMint)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(GuitarTheme.mint, in: Capsule())
                    }
                }

                if speedStep != .off {
                    let barsLeft = max(1, 4 - (metrics.completedBars % 4))
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GuitarTheme.gold)
                        Text(
                            isRunning
                                ? "Tăng +\(speedStep.rawValue) BPM sau \(barsLeft) ô"
                                : "Tự tăng +\(speedStep.rawValue) BPM mỗi 4 ô"
                        )
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GuitarTheme.gold)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.gold.opacity(0.14), in: Capsule())
                }

                if let speedBumpNotice {
                    Text(speedBumpNotice)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GuitarTheme.onMint)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(GuitarTheme.mint, in: Capsule())
                }

                playStopControl
            }
            .padding(22)
            .frame(maxWidth: .infinity)
            .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .stroke(.white.opacity(0.06), lineWidth: 1)
            )
            .onChange(of: metrics.completedBars) { _, newBars in
                handleCompletedBars(newBars)
            }
        }
    }

    private func beatOrbsRow(activeBeat: Int, isPlayingActive: Bool) -> some View {
        HStack(spacing: meter.beatsPerBar > 4 ? 10 : 14) {
            ForEach(0..<meter.beatsPerBar, id: \.self) { idx in
                let lit = isPlayingActive && activeBeat == idx
                let accent = idx == 0 && accentFirst
                let fillColor: Color = lit ? (accent ? GuitarTheme.gold : GuitarTheme.mint) : GuitarTheme.raised
                let size: CGFloat = meter.beatsPerBar > 4 ? 36 : 44

                ZStack {
                    if lit {
                        Circle()
                            .fill(fillColor.opacity(0.28))
                            .frame(width: size + 12, height: size + 12)
                    }
                    Circle()
                        .fill(fillColor)
                        .frame(width: size, height: size)
                        .overlay(
                            Circle()
                                .stroke(accent ? GuitarTheme.gold.opacity(0.55) : .white.opacity(0.08), lineWidth: 1.5)
                        )
                    Text("\(idx + 1)")
                        .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(lit ? GuitarTheme.onMint : GuitarTheme.muted)
                }
                .animation(.easeOut(duration: 0.12), value: lit)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(meter.beatsPerBar) phách mỗi ô nhịp")
    }

    private func pendulumArc(swingAngle: Double, accentPulse: Bool) -> some View {
        Canvas { context, size in
            let pivot = CGPoint(x: size.width * 0.5, y: size.height - 16)
            let radius = max(70, min(size.width * 0.42, size.height - 32))
            let maxDegrees = 34.0

            var track = Path()
            track.addArc(
                center: pivot,
                radius: radius,
                startAngle: .degrees(-90 - maxDegrees),
                endAngle: .degrees(-90 + maxDegrees),
                clockwise: false
            )
            context.stroke(track, with: .color(.white.opacity(0.12)), style: StrokeStyle(lineWidth: 4, lineCap: .round))

            // Tick marks at left, center, right extremes
            for deg in [-maxDegrees, 0.0, maxDegrees] {
                let rad = (-90.0 + deg) * .pi / 180.0
                let p = CGPoint(x: pivot.x + cos(rad) * radius, y: pivot.y + sin(rad) * radius)
                let dotRect = CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)
                context.fill(Path(ellipseIn: dotRect), with: .color(deg == 0 ? GuitarTheme.mint.opacity(0.6) : .white.opacity(0.25)))
            }

            let effectiveAngle = reduceMotion ? 0.0 : swingAngle
            let bobRadians = (-90.0 + effectiveAngle) * .pi / 180.0
            let bobPoint = CGPoint(
                x: pivot.x + cos(bobRadians) * radius,
                y: pivot.y + sin(bobRadians) * radius
            )

            var arm = Path()
            arm.move(to: pivot)
            arm.addLine(to: bobPoint)
            let armColor = isRunning ? GuitarTheme.mint.opacity(0.85) : GuitarTheme.muted.opacity(0.45)
            context.stroke(arm, with: .color(armColor), style: StrokeStyle(lineWidth: 5, lineCap: .round))

            let pivotRect = CGRect(x: pivot.x - 7, y: pivot.y - 7, width: 14, height: 14)
            context.fill(Path(ellipseIn: pivotRect), with: .color(GuitarTheme.lavender))

            let bobColor = isRunning ? (accentPulse ? GuitarTheme.gold : GuitarTheme.mint) : GuitarTheme.primary
            let glowRect = CGRect(x: bobPoint.x - 20, y: bobPoint.y - 20, width: 40, height: 40)
            context.fill(Path(ellipseIn: glowRect), with: .color(bobColor.opacity(isRunning ? 0.25 : 0.14)))

            let bobRect = CGRect(x: bobPoint.x - 13, y: bobPoint.y - 13, width: 26, height: 26)
            context.fill(Path(ellipseIn: bobRect), with: .color(bobColor))
        }
        .accessibilityHidden(true)
    }

    private var playStopControl: some View {
        HStack(spacing: 16) {
            if isRunning {
                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    stopMetronome()
                } label: {
                    Label("Dừng", systemImage: "stop.fill")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .frame(maxWidth: 240, minHeight: 60)
                        .foregroundStyle(.white)
                        .background(Capsule().fill(GuitarTheme.pink))
                }
                .buttonStyle(.plain)
            } else {
                PulsingPlayButton(
                    size: 76,
                    systemImage: "play.fill",
                    tint: GuitarTheme.primary,
                    accessibilityLabel: "Bắt đầu máy đếm nhịp"
                ) {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    startMetronome()
                }
            }
        }
    }

    private var controlsColumn: some View {
        VStack(spacing: 14) {
            tempoControlCard
            meterAndSubdivisionCard
            speedTrainerCard

            if let error = audio.error {
                GuitarNotice(message: error, icon: "exclamationmark.circle")
            }
        }
    }

    private var tempoControlCard: some View {
        BentoCard("Tốc độ", icon: "metronome.fill", tint: GuitarTheme.primary) {
            VStack(spacing: 14) {
                HStack(spacing: 8) {
                    tempoStepButton(delta: -5, label: "-5")
                    tempoStepButton(delta: -1, label: "-1")
                    tempoStepButton(delta: 1, label: "+1")
                    tempoStepButton(delta: 5, label: "+5")
                }

                Slider(value: sliderTempo, in: 40...220, step: 1) { editing in
                    if !editing {
                        refreshAudioIfRunning()
                    }
                }
                .tint(GuitarTheme.mint)

                Button {
                    recordTapTempo()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "hand.tap.fill")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(GuitarTheme.mint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Chạm theo nhịp")
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(.white)
                            Text("Gõ 4 nhịp liên tiếp để đặt BPM")
                                .font(.caption)
                                .foregroundStyle(GuitarTheme.muted)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(.white.opacity(0.08), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func tempoStepButton(delta: Int, label: String) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            updateTempo(tempo + delta)
        } label: {
            Text(label)
                .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var meterAndSubdivisionCard: some View {
        BentoCard("Nhịp & Chia phách", icon: "music.note.list", tint: GuitarTheme.mint) {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Loại nhịp")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GuitarTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(MeterOption.allCases) { option in
                            let selected = option == meter
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                meter = option
                                refreshAudioIfRunning()
                            } label: {
                                Text(option.rawValue)
                                    .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                                    .foregroundStyle(selected ? GuitarTheme.onMint : .white)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(selected ? GuitarTheme.mint : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Chia phách")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GuitarTheme.muted)
                    HStack(spacing: 8) {
                        ForEach(SubdivisionOption.allCases) { option in
                            let selected = option == subdivision
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                subdivision = option
                                refreshAudioIfRunning()
                            } label: {
                                VStack(spacing: 2) {
                                    Text(option.glyph)
                                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    Text(option.label)
                                        .font(.caption2.weight(.semibold))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(selected ? GuitarTheme.onMint : .white)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(selected ? GuitarTheme.mint : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Toggle(isOn: $accentFirst) {
                    Text("Nhấn phách đầu")
                        .font(.subheadline.weight(.semibold))
                }
                .tint(GuitarTheme.mint)
                .onChange(of: accentFirst) { _, _ in
                    refreshAudioIfRunning()
                }
            }
        }
    }

    private var speedTrainerCard: some View {
        BentoCard("Tự tăng tốc", icon: "gauge.with.dots.needle.67percent", tint: GuitarTheme.gold) {
            HStack(spacing: 8) {
                ForEach(SpeedStepOption.allCases) { option in
                    let selected = option == speedStep
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        speedStep = option
                        lastProcessedStepBar = 0
                        if isRunning {
                            playbackStartDate = .now
                        }
                    } label: {
                        Text(option.label)
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                            .foregroundStyle(selected ? GuitarTheme.onMint : .white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .padding(.horizontal, 6)
                            .background(selected ? GuitarTheme.gold : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Timing & Audio

    private func phaseMetrics(at date: Date) -> (activeBeat: Int, swingAngle: Double, completedBars: Int) {
        guard isRunning, let start = playbackStartDate else {
            return (0, 0, 0)
        }
        let elapsed = max(0, date.timeIntervalSince(start))
        let beatSeconds = 60.0 / Double(max(40, tempo))
        let totalBeats = elapsed / beatSeconds
        let activeBeat = Int(floor(totalBeats)) % max(1, meter.beatsPerBar)
        // Alternate pendulum left/right on every consecutive beat
        let swingAngle = 34.0 * cos(.pi * totalBeats)
        let completedBars = Int(floor(elapsed / max(0.25, barDuration)))
        return (activeBeat, swingAngle, completedBars)
    }

    private func handleCompletedBars(_ bars: Int) {
        guard isRunning, speedStep != .off, bars >= 4, bars / 4 > lastProcessedStepBar else { return }
        lastProcessedStepBar = bars / 4
        guard tempo < 220 else { return }
        let nextTempo = min(220, tempo + speedStep.rawValue)
        tempo = nextTempo
        speedBumpNotice = "Tăng lên \(nextTempo) BPM!"
        refreshAudioIfRunning()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if speedBumpNotice == "Tăng lên \(nextTempo) BPM!" {
                speedBumpNotice = nil
            }
        }
    }

    private func updateTempo(_ target: Int) {
        let clamped = min(220, max(40, target))
        guard clamped != tempo else { return }
        tempo = clamped
        refreshAudioIfRunning()
    }

    private func recordTapTempo() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        let now = Date.timeIntervalSinceReferenceDate
        if let last = tapTimestamps.last, now - last > 2.5 {
            tapTimestamps.removeAll()
        }
        tapTimestamps.append(now)
        if tapTimestamps.count > 4 {
            tapTimestamps.removeFirst(tapTimestamps.count - 4)
        }
        guard tapTimestamps.count >= 2 else { return }
        var intervals: [TimeInterval] = []
        for idx in 1..<tapTimestamps.count {
            let delta = tapTimestamps[idx] - tapTimestamps[idx - 1]
            if delta > 0.18 && delta < 2.0 {
                intervals.append(delta)
            }
        }
        guard !intervals.isEmpty else { return }
        let avg = intervals.reduce(0, +) / Double(intervals.count)
        let bpm = Int((60.0 / avg).rounded())
        updateTempo(bpm)
    }

    private func startMetronome() {
        isRunning = true
        lastProcessedStepBar = 0
        playbackStartDate = nil
        let samples = PracticeSound.metronomeLoop(
            tempo: tempo,
            beatsPerBar: meter.beatsPerBar,
            subdivision: subdivision.rawValue,
            accentFirst: accentFirst
        )
        audio.playSamples(samples, loop: true)
    }

    private func refreshAudioIfRunning() {
        guard isRunning else { return }
        playbackStartDate = nil
        lastProcessedStepBar = 0
        let samples = PracticeSound.metronomeLoop(
            tempo: tempo,
            beatsPerBar: meter.beatsPerBar,
            subdivision: subdivision.rawValue,
            accentFirst: accentFirst
        )
        audio.playSamples(samples, loop: true)
    }

    private func stopMetronome() {
        isRunning = false
        playbackStartDate = nil
        lastProcessedStepBar = 0
        speedBumpNotice = nil
        audio.stop()
    }
}
