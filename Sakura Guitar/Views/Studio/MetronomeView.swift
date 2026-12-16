import SwiftUI
import UIKit

struct MetronomeView: View {
    let audio: GuitarAudio

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage("studio.metronome.tempo.v1") private var tempo: Int = 92
    @AppStorage("studio.metronome.meter.v1") private var meterRaw: String = MeterOption.fourFour.rawValue
    @AppStorage("studio.metronome.subdivision.v1") private var subdivisionRaw: Int = SubdivisionOption.quarter.rawValue
    @AppStorage("studio.metronome.accentFirst.v1") private var accentFirst: Bool = true
    @AppStorage("studio.metronome.speedStep.v1") private var speedStepRaw: Int = SpeedStepOption.off.rawValue

    @State private var isRunning: Bool = false
    @State private var isReloadingAudio: Bool = false
    @State private var sliderDraftTempo: Double?
    @State private var isDraggingSlider: Bool = false
    @State private var playbackStartDate: Date?
    @State private var lastProcessedStepBar: Int = 0
    @State private var tapTimestamps: [TimeInterval] = []
    @State private var speedBumpNotice: String?

    private var meter: MeterOption {
        get { MeterOption(rawValue: meterRaw) ?? .fourFour }
        nonmutating set { meterRaw = newValue.rawValue }
    }

    private var subdivision: SubdivisionOption {
        get { SubdivisionOption(rawValue: subdivisionRaw) ?? .quarter }
        nonmutating set { subdivisionRaw = newValue.rawValue }
    }

    private var speedStep: SpeedStepOption {
        get { SpeedStepOption(rawValue: speedStepRaw) ?? .off }
        nonmutating set { speedStepRaw = newValue.rawValue }
    }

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
            case .sixteenth: "Chùm 4"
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

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var displayedTempo: Int {
        sliderDraftTempo.map { min(220, max(40, Int($0.rounded()))) } ?? tempo
    }

    private var pulseDuration: TimeInterval {
        (meter == .sixEight ? 30.0 : 60.0) / Double(max(40, tempo))
    }

    private var barDuration: TimeInterval {
        Double(meter.beatsPerBar) * pulseDuration
    }

    private var tempoMarking: String {
        switch displayedTempo {
        case ..<60: "Largo"
        case 60..<80: "Andante"
        case 80..<112: "Moderato"
        case 112..<156: "Allegro"
        default: "Presto"
        }
    }

    private var sliderTempo: Binding<Double> {
        Binding(
            get: { sliderDraftTempo ?? Double(tempo) },
            set: { newValue in
                let clamped = min(220.0, max(40.0, newValue.rounded()))
                if isDraggingSlider {
                    sliderDraftTempo = clamped
                } else {
                    sliderDraftTempo = nil
                    updateTempo(Int(clamped))
                }
            }
        )
    }

    var body: some View {
        GeometryReader { proxy in
            let isCompactHeight = proxy.size.height < 500
            let maxW: CGFloat = isWide ? 1240 : .infinity
            let horizPad: CGFloat = isWide ? 24 : 14

            VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 14) {
                topBar

                HStack(alignment: .center, spacing: isCompactHeight ? 14 : 22) {
                    stageCard(isCompactHeight: isCompactHeight)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    controlsCard(isCompactHeight: isCompactHeight)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .frame(maxHeight: .infinity)
            }
            .frame(maxWidth: maxW, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, horizPad)
            .padding(.vertical, isCompactHeight ? 8 : 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: audio.mode) { _, mode in
            if isRunning, mode == .playing, playbackStartDate == nil {
                playbackStartDate = .now
                lastProcessedStepBar = 0
            } else if isRunning, !isReloadingAudio, mode == .idle {
                isRunning = false
                playbackStartDate = nil
                lastProcessedStepBar = 0
                speedBumpNotice = nil
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background && isRunning {
                stopMetronome()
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
            if let speedBumpNotice {
                Text(speedBumpNotice)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.primary, in: Capsule())
            }
        }
        .overlay {
            Text("Máy đếm nhịp")
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
        }
    }

    private func stageCard(isCompactHeight: Bool) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isRunning)) { timeline in
            let metrics = phaseMetrics(at: timeline.date)
            VStack(spacing: isCompactHeight ? 8 : 16) {
                beatOrbsRow(
                    activeBeat: metrics.activeBeat,
                    isPlayingActive: isRunning && playbackStartDate != nil,
                    isCompactHeight: isCompactHeight
                )

                pendulumArc(swingAngle: metrics.swingAngle, accentPulse: metrics.activeBeat == 0 && isRunning)
                    .frame(height: isCompactHeight ? 92 : 168)

                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(displayedTempo)")
                            .font(.system(size: isCompactHeight ? 46 : 72, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(GuitarTheme.ink)
                            .contentTransition(.numericText())

                        HStack(spacing: 6) {
                            Text("BPM")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(GuitarTheme.muted)
                            Text(tempoMarking)
                                .font(.system(.caption, design: .rounded, weight: .bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3)
                                .background(GuitarTheme.teal, in: Capsule())
                        }
                    }

                    Spacer(minLength: 8)

                    playStopControl(isCompactHeight: isCompactHeight)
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
                    .padding(.vertical, 5)
                    .background(GuitarTheme.starGold.opacity(0.18), in: Capsule())
                }
            }
            .guitarCard(padding: isCompactHeight ? 14 : 22, radius: 24)
            .onChange(of: metrics.completedBars) { _, newBars in
                handleCompletedBars(newBars)
            }
        }
    }

    private func beatOrbsRow(activeBeat: Int, isPlayingActive: Bool, isCompactHeight: Bool) -> some View {
        HStack(spacing: meter.beatsPerBar > 4 ? 8 : 12) {
            ForEach(0..<meter.beatsPerBar, id: \.self) { idx in
                let lit = isPlayingActive && activeBeat == idx
                let primaryAccent = idx == 0 && accentFirst
                let secondaryAccent = meter == .sixEight && idx == 3
                let fillColor: Color = lit
                    ? (primaryAccent ? GuitarTheme.tangerine : (secondaryAccent ? GuitarTheme.teal : GuitarTheme.primary))
                    : GuitarTheme.raised
                let size: CGFloat = isCompactHeight ? (meter.beatsPerBar > 4 ? 30 : 36) : (meter.beatsPerBar > 4 ? 38 : 46)

                ZStack {
                    if lit {
                        Circle()
                            .fill(fillColor.opacity(0.24))
                            .frame(width: size + 10, height: size + 10)
                    }
                    Circle()
                        .fill(fillColor)
                        .frame(width: size, height: size)
                        .overlay(
                            Circle()
                                .stroke(
                                    primaryAccent
                                        ? GuitarTheme.tangerine.opacity(0.65)
                                        : (secondaryAccent ? GuitarTheme.teal.opacity(0.55) : GuitarTheme.border),
                                    lineWidth: 1.5
                                )
                        )
                    Text("\(idx + 1)")
                        .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(lit ? .white : GuitarTheme.ink)
                }
                .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: lit)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(meter.beatsPerBar) phách mỗi ô nhịp")
    }

    private func pendulumArc(swingAngle: Double, accentPulse: Bool) -> some View {
        Canvas { context, size in
            let pivot = CGPoint(x: size.width * 0.5, y: size.height - 12)
            let radius = max(54, min(size.width * 0.42, size.height - 24))
            let maxDegrees = 34.0

            var track = Path()
            track.addArc(
                center: pivot,
                radius: radius,
                startAngle: .degrees(-90 - maxDegrees),
                endAngle: .degrees(-90 + maxDegrees),
                clockwise: false
            )
            context.stroke(track, with: .color(GuitarTheme.border), style: StrokeStyle(lineWidth: 4, lineCap: .round))

            for deg in [-maxDegrees, 0.0, maxDegrees] {
                let rad = (-90.0 + deg) * .pi / 180.0
                let p = CGPoint(x: pivot.x + cos(rad) * radius, y: pivot.y + sin(rad) * radius)
                let dotRect = CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)
                context.fill(Path(ellipseIn: dotRect), with: .color(deg == 0 ? GuitarTheme.primary.opacity(0.7) : GuitarTheme.lip))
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
            let armColor = isRunning ? GuitarTheme.primary : GuitarTheme.muted.opacity(0.45)
            context.stroke(arm, with: .color(armColor), style: StrokeStyle(lineWidth: 5, lineCap: .round))

            let pivotRect = CGRect(x: pivot.x - 6, y: pivot.y - 6, width: 12, height: 12)
            context.fill(Path(ellipseIn: pivotRect), with: .color(GuitarTheme.ink))

            let bobColor = isRunning ? (accentPulse ? GuitarTheme.tangerine : GuitarTheme.primary) : GuitarTheme.primary
            let glowRect = CGRect(x: bobPoint.x - 18, y: bobPoint.y - 18, width: 36, height: 36)
            context.fill(Path(ellipseIn: glowRect), with: .color(bobColor.opacity(isRunning ? 0.24 : 0.14)))

            let bobRect = CGRect(x: bobPoint.x - 12, y: bobPoint.y - 12, width: 24, height: 24)
            context.fill(Path(ellipseIn: bobRect), with: .color(bobColor))
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func playStopControl(isCompactHeight: Bool) -> some View {
        let size: CGFloat = isCompactHeight ? 58 : 74
        if isRunning {
            Button {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                stopMetronome()
            } label: {
                Image(systemName: "stop.fill")
            }
            .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.pink, foreground: .white, size: size))
            .accessibilityLabel("Dừng máy đếm nhịp")
        } else {
            PulsingPlayButton(
                size: size,
                systemImage: "play.fill",
                tint: GuitarTheme.primary,
                accessibilityLabel: "Bắt đầu máy đếm nhịp"
            ) {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                startMetronome()
            }
        }
    }

    private func controlsCard(isCompactHeight: Bool) -> some View {
        VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 14) {
            // -5 / -1 / +1 / +5
            HStack(spacing: 8) {
                tempoStepButton(delta: -5, label: "-5", isCompactHeight: isCompactHeight)
                tempoStepButton(delta: -1, label: "-1", isCompactHeight: isCompactHeight)
                tempoStepButton(delta: 1, label: "+1", isCompactHeight: isCompactHeight)
                tempoStepButton(delta: 5, label: "+5", isCompactHeight: isCompactHeight)
            }

            // Slider + Tap Tempo
            HStack(spacing: 10) {
                Slider(value: sliderTempo, in: 40...220, step: 1) { editing in
                    isDraggingSlider = editing
                    if !editing {
                        if let draft = sliderDraftTempo {
                            sliderDraftTempo = nil
                            updateTempo(Int(draft.rounded()))
                        } else {
                            refreshAudioIfRunning()
                        }
                    }
                }
                .tint(GuitarTheme.primary)

                Button {
                    recordTapTempo()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "hand.tap.fill")
                            .foregroundStyle(GuitarTheme.teal)
                        Text("Chạm theo nhịp")
                            .lineLimit(1)
                    }
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(GuitarTheme.border, lineWidth: 1.5)
                    )
                }
                .buttonStyle(.plain)
            }

            // Meter + Accent toggle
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
                            .foregroundStyle(selected ? .white : GuitarTheme.ink)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(selected ? GuitarTheme.primary : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(selected ? GuitarTheme.primaryDeep : GuitarTheme.border, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    accentFirst.toggle()
                    refreshAudioIfRunning()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: accentFirst ? "checkmark.circle.fill" : "circle")
                            .font(.caption.weight(.bold))
                        Text("Nhấn 1")
                            .lineLimit(1)
                    }
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(accentFirst ? .white : GuitarTheme.ink)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 44)
                    .background(accentFirst ? GuitarTheme.tangerine : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(accentFirst ? .clear : GuitarTheme.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }

            // Subdivision
            HStack(spacing: 8) {
                ForEach(SubdivisionOption.allCases) { option in
                    let selected = option == subdivision
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        subdivision = option
                        refreshAudioIfRunning()
                    } label: {
                        HStack(spacing: 4) {
                            Text(option.glyph)
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                            Text(option.label)
                                .font(.caption2.weight(.bold))
                                .lineLimit(1)
                        }
                        .foregroundStyle(selected ? .white : GuitarTheme.ink)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(selected ? GuitarTheme.teal : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(selected ? .clear : GuitarTheme.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            // Speed Trainer
            VStack(alignment: .leading, spacing: 5) {
                Label("Tự tăng tốc", systemImage: "bolt.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.gold)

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
                                .foregroundStyle(selected ? .white : GuitarTheme.ink)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .padding(.horizontal, 6)
                                .background(selected ? GuitarTheme.tangerine : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(selected ? .clear : GuitarTheme.border, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if let error = audio.error {
                GuitarNotice(message: error, icon: "exclamationmark.circle", tint: GuitarTheme.warning)
            }
        }
        .guitarCard(padding: isCompactHeight ? 14 : 20, radius: 24)
    }

    private func tempoStepButton(delta: Int, label: String, isCompactHeight: Bool) -> some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            sliderDraftTempo = nil
            updateTempo(tempo + delta)
        } label: {
            Text(label)
                .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(GuitarTheme.ink)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(GuitarTheme.border, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Timing & Audio

    private func phaseMetrics(at date: Date) -> (activeBeat: Int, swingAngle: Double, completedBars: Int) {
        guard isRunning, let start = playbackStartDate else {
            return (0, 0, 0)
        }
        let elapsed = max(0, date.timeIntervalSince(start))
        let beatSeconds = pulseDuration
        let totalBeats = elapsed / beatSeconds
        let activeBeat = Int(floor(totalBeats)) % max(1, meter.beatsPerBar)
        let swingBeats = meter == .sixEight ? (totalBeats / 3.0) : totalBeats
        let swingAngle = 34.0 * cos(.pi * swingBeats)
        let completedBars = Int(floor(elapsed / max(0.25, barDuration)))
        return (activeBeat, swingAngle, completedBars)
    }

    private func handleCompletedBars(_ bars: Int) {
        guard isRunning, !isDraggingSlider, speedStep != .off, bars >= 4, bars / 4 > lastProcessedStepBar else { return }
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

    private func makeMetronomeSamples() -> [Float] {
        guard meter == .sixEight else {
            return PracticeSound.metronomeLoop(
                tempo: tempo,
                beatsPerBar: meter.beatsPerBar,
                subdivision: subdivision.rawValue,
                accentFirst: accentFirst
            )
        }
        let safeTempo = max(40, min(220, tempo))
        let safeBeats = 6
        let safeSub = max(1, min(6, subdivision.rawValue))
        let rate = PracticeSound.rate
        let barSeconds = Double(safeBeats) * 30.0 / Double(safeTempo)
        let totalFrames = max(1, Int((barSeconds * rate).rounded()))
        var buffer = [Float](repeating: 0, count: totalFrames)

        func woodblockClick(freq: Double, amp: Float) -> [Float] {
            let clickFrames = Int((0.036 * rate).rounded())
            return (0..<clickFrames).map { i -> Float in
                let t = Double(i) / rate
                let env = exp(-125.0 * t) * min(1.0, Double(i + 1) / 16.0)
                let tone = 0.75 * sin(2.0 * .pi * freq * t) + 0.25 * sin(2.0 * .pi * (freq * 1.52) * t)
                return Float(tone * env) * amp
            }
        }

        let primaryAccentClick = woodblockClick(freq: 1_560.0, amp: 0.85)
        let secondaryAccentClick = woodblockClick(freq: 1_280.0, amp: 0.74)
        let beatClick = woodblockClick(freq: 1_040.0, amp: 0.56)
        let subClick = woodblockClick(freq: 780.0, amp: 0.32)

        let totalTicks = safeBeats * safeSub
        let framesPerTick = Double(totalFrames) / Double(totalTicks)
        for tick in 0..<totalTicks {
            let start = Int((Double(tick) * framesPerTick).rounded())
            let isBeat = tick % safeSub == 0
            let pulseIdx = tick / safeSub
            let click: [Float]
            if tick == 0 && accentFirst {
                click = primaryAccentClick
            } else if isBeat && pulseIdx == 3 {
                click = secondaryAccentClick
            } else if isBeat {
                click = beatClick
            } else {
                click = subClick
            }
            let count = min(click.count, totalFrames - start)
            for i in 0..<count {
                buffer[start + i] += click[i]
            }
        }

        var peak: Float = 0
        for s in buffer where abs(s) > peak { peak = abs(s) }
        if peak > 0.90 {
            let scale = 0.90 / peak
            for i in buffer.indices { buffer[i] *= scale }
        }
        return buffer
    }

    private func startMetronome() {
        isReloadingAudio = true
        isRunning = true
        lastProcessedStepBar = 0
        playbackStartDate = nil
        let samples = makeMetronomeSamples()
        audio.playSamples(samples, loop: true)
        isReloadingAudio = false
    }

    private func refreshAudioIfRunning() {
        guard isRunning else { return }
        isReloadingAudio = true
        playbackStartDate = nil
        lastProcessedStepBar = 0
        let samples = makeMetronomeSamples()
        audio.playSamples(samples, loop: true)
        isReloadingAudio = false
    }

    private func stopMetronome() {
        isRunning = false
        playbackStartDate = nil
        lastProcessedStepBar = 0
        speedBumpNotice = nil
        audio.stop()
    }
}
