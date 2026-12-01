import SwiftUI

struct TunerView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @AppStorage("guitar.tuning") private var tuning: Tuning = .standard
    @AppStorage("guitar.referenceA4") private var reference = 440
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @AppStorage("guitar.tuner.auto") private var autoMode = true
    @State private var manualString = 6
    @State private var tunedStrings: Set<Int> = []
    @State private var inTuneStreak = 0
    @State private var micPaused = false
    @State private var showSettings = false
    @State private var containerWidth: CGFloat = 0
    let audio: GuitarAudio

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var isSideBySide: Bool {
        isWide && (containerWidth == 0 || containerWidth >= 560)
    }

    private var heardMIDI: Int? {
        audio.reading.map { Pitch.midi($0.frequency, reference: reference) }
    }

    private var targetString: Int? {
        autoMode
            ? audio.reading.flatMap { tuning.nearestString(to: $0.frequency, reference: reference) }
            : manualString
    }

    private var targetMIDI: Int? {
        targetString.map { tuning.midi(for: $0) }
    }

    private var offset: Double? {
        guard let reading = audio.reading, let targetMIDI else { return nil }
        let value = Pitch.cents(reading.frequency, from: Pitch.frequency(targetMIDI, reference: reference))
        return abs(value) <= 160 ? value : nil
    }

    private var isInTune: Bool {
        offset.map { abs($0) <= 5 } == true
    }

    private var status: (text: String, icon: String, color: Color) {
        if let offset {
            if abs(offset) <= 5 {
                return ("Chuẩn", "checkmark.circle.fill", GuitarTheme.mint)
            }
            if offset < 0 {
                return ("Căng lên", "arrow.up.circle.fill", GuitarTheme.gold)
            }
            return ("Nới ra", "arrow.down.circle.fill", GuitarTheme.gold)
        }
        if heardMIDI != nil, !autoMode, let targetMIDI {
            return ("Gảy dây \(Pitch.letter(targetMIDI))", "waveform", GuitarTheme.muted)
        }
        return ("Gảy một dây", "waveform", GuitarTheme.muted)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: isSideBySide ? 18 : 8) {
                topBar
                instrumentSwitch
                if isSideBySide {
                    HStack(alignment: .center, spacing: 24) {
                        HeadstockView(
                            instrument: instrument,
                            tuning: tuning,
                            selected: targetString,
                            tuned: tunedStrings,
                            onSelect: selectString
                        )
                        .frame(maxWidth: 360)
                        .frame(maxWidth: .infinity)

                        VStack(spacing: 18) {
                            TunerGauge(
                                heardMIDI: heardMIDI,
                                targetMIDI: targetMIDI,
                                offset: offset,
                                statusColor: status.color,
                                reduceMotion: reduceMotion
                            )
                            statusLine
                            bottomControls
                        }
                        .padding(22)
                        .frame(maxWidth: .infinity)
                        .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 28))
                        .overlay(
                            RoundedRectangle(cornerRadius: 28)
                                .stroke(.white.opacity(0.06), lineWidth: 1)
                        )
                    }
                    .padding(.top, 8)
                } else {
                    TunerGauge(
                        heardMIDI: heardMIDI,
                        targetMIDI: targetMIDI,
                        offset: offset,
                        statusColor: status.color,
                        reduceMotion: reduceMotion
                    )
                    statusLine
                    HeadstockView(
                        instrument: instrument,
                        tuning: tuning,
                        selected: targetString,
                        tuned: tunedStrings,
                        onSelect: selectString
                    )
                    bottomControls
                }
                if let error = audio.error {
                    GuitarNotice(message: error, icon: "exclamationmark.circle")
                    if audio.permissionDenied {
                        Button("Mở Cài đặt") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false))
                    }
                }
            }
            .background(
                GeometryReader { proxy in
                    Color.clear.preference(key: TunerWidthKey.self, value: proxy.size.width)
                }
            )
            .onPreferenceChange(TunerWidthKey.self) { width in
                if width > 0 { containerWidth = width }
            }
            .frame(maxWidth: isWide ? 960 : 680)
            .padding(.horizontal, 18)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .onAppear {
            if !instrument.tunings.contains(tuning) { tuning = .standard }
            if !micPaused && audio.mode == .idle { audio.listen() }
        }
        .onDisappear { audio.stop() }
        .onChange(of: scenePhase) { _, value in
            if value == .active && !micPaused && audio.mode == .idle && audio.error == nil {
                audio.listen()
            }
        }
        .onChange(of: instrument) { _, newValue in
            if !newValue.tunings.contains(tuning) { tuning = .standard }
            tunedStrings.removeAll()
            inTuneStreak = 0
            if audio.mode == .playing || audio.mode == .preparing { audio.stop() }
        }
        .onChange(of: tuning) { _, _ in
            tunedStrings.removeAll()
            inTuneStreak = 0
        }
        .onChange(of: audio.reading) { _, _ in
            if let targetString, let offset, abs(offset) <= 5 {
                inTuneStreak += 1
                if inTuneStreak >= 8 { tunedStrings.insert(targetString) }
            } else {
                inTuneStreak = 0
            }
        }
        .sensoryFeedback(.success, trigger: tunedStrings.count)
    }

    private var topBar: some View {
        HStack(spacing: 10) {
            Menu {
                Picker("Kiểu lên dây", selection: $tuning) {
                    ForEach(instrument.tunings) { item in
                        Text("\(item.rawValue) · \(item.noteLetters)").tag(item)
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(tuning.rawValue)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                }
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(GuitarTheme.surface, in: Capsule())
                .overlay(Capsule().stroke(.white.opacity(0.08), lineWidth: 1))
            }
            .accessibilityLabel("Kiểu lên dây")
            .accessibilityValue(tuning.rawValue)

            Spacer(minLength: 4)

            HStack(spacing: 8) {
                Text("AUTO")
                    .font(.system(.caption, design: .rounded, weight: .heavy))
                    .foregroundStyle(autoMode ? GuitarTheme.mint : GuitarTheme.muted)
                Toggle("AUTO", isOn: $autoMode)
                    .labelsHidden()
                    .tint(GuitarTheme.mint)
            }

            Button { showSettings = true } label: {
                Image(systemName: "gearshape.fill")
            }
            .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.surface, foreground: GuitarTheme.muted, size: 44))
            .accessibilityLabel("Cài đặt")
        }
    }

    private var instrumentSwitch: some View {
        HStack(spacing: 4) {
            ForEach(GuitarInstrument.allCases) { item in
                let selected = instrument == item
                Button { instrument = item } label: {
                    Text(item.title)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(selected ? GuitarTheme.primaryDeep : GuitarTheme.muted)
                        .background {
                            if selected { Capsule().fill(.white) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(GuitarTheme.raised, in: Capsule())
        .frame(maxWidth: 300)
        .frame(maxWidth: .infinity)
    }

    private var statusLine: some View {
        VStack(spacing: 3) {
            Label(status.text, systemImage: status.icon)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(status.color)
            if let reading = audio.reading {
                Text("\(reading.frequency, format: .number.precision(.fractionLength(1))) Hz")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(GuitarTheme.muted)
            }
        }
    }

    private var bottomControls: some View {
        let listening = !micPaused
        return HStack(spacing: 20) {
            Button {
                micPaused.toggle()
                if micPaused {
                    audio.stop()
                } else {
                    audio.listen()
                }
            } label: {
                Image(systemName: listening ? "mic.fill" : "mic.slash.fill")
            }
            .buttonStyle(CircleIconButtonStyle(
                fill: listening ? GuitarTheme.primary : GuitarTheme.raised,
                foreground: .white,
                size: 50
            ))
            .accessibilityLabel(listening ? "Tắt micro" : "Bật micro")

            Button {
                let string = targetString ?? manualString
                audio.reference(
                    midi: tuning.midi(for: string),
                    a4: reference,
                    instrument: instrument,
                    resumeListening: !micPaused
                )
            } label: {
                Image(systemName: "speaker.wave.2.fill")
            }
            .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.raised, foreground: .white, size: 50))
            .accessibilityLabel("Nghe âm mẫu")
        }
    }

    private func selectString(_ string: Int) {
        if audio.mode == .playing || audio.mode == .preparing { audio.stop() }
        manualString = string
        autoMode = false
        inTuneStreak = 0
        audio.reference(
            midi: tuning.midi(for: string),
            a4: reference,
            instrument: instrument,
            resumeListening: !micPaused
        )
    }
}

private struct TunerGauge: View {
    let heardMIDI: Int?
    let targetMIDI: Int?
    let offset: Double?
    let statusColor: Color
    let reduceMotion: Bool

    private var inTune: Bool { offset.map { abs($0) <= 5 } == true }
    private var displayedMIDI: Int? { heardMIDI ?? targetMIDI }
    private var needleAngle: Double {
        let clamped = min(50, max(-50, offset ?? 0))
        return -90 + clamped / 50 * 60
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height * 0.95)
                let radius = min(size.width * 0.46, size.height * 0.9)

                // Background arc band (-50 to +50 cents -> -150° to -30°)
                var track = Path()
                track.addArc(center: center, radius: radius,
                             startAngle: .degrees(-150), endAngle: .degrees(-30), clockwise: false)
                context.stroke(track, with: .color(GuitarTheme.raised),
                               style: StrokeStyle(lineWidth: 6, lineCap: .round))

                // In-tune band (-5 to +5 cents -> -96° to -84°)
                var sweetSpot = Path()
                sweetSpot.addArc(center: center, radius: radius,
                                 startAngle: .degrees(-96), endAngle: .degrees(-84), clockwise: false)
                context.stroke(sweetSpot, with: .color(GuitarTheme.mint),
                               style: StrokeStyle(lineWidth: 6, lineCap: .round))

                // Ticks every 5 cents
                for cents in stride(from: -50, through: 50, by: 5) {
                    let angle = (-90 + Double(cents) / 50 * 60) * .pi / 180
                    let isMajor = cents % 25 == 0
                    let inner = radius - (isMajor ? 22 : 13)
                    let outer = radius - 6
                    var tick = Path()
                    tick.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
                    tick.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
                    context.stroke(
                        tick,
                        with: .color(cents == 0 ? GuitarTheme.mint : GuitarTheme.muted.opacity(0.5)),
                        lineWidth: isMajor ? 2.5 : 1.5
                    )
                }

                // ♭ and ♯ labels
                let flatAngle = -158.0 * .pi / 180
                let sharpAngle = -22.0 * .pi / 180
                context.draw(Text("♭").font(.headline.bold()).foregroundStyle(GuitarTheme.muted),
                             at: CGPoint(x: center.x + cos(flatAngle) * (radius + 6),
                                         y: center.y + sin(flatAngle) * (radius + 6)))
                context.draw(Text("♯").font(.headline.bold()).foregroundStyle(GuitarTheme.muted),
                             at: CGPoint(x: center.x + cos(sharpAngle) * (radius + 6),
                                         y: center.y + sin(sharpAngle) * (radius + 6)))
            }
            .accessibilityHidden(true)

            GaugeNeedle(angle: needleAngle)
                .stroke(statusColor, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .overlay(GaugeNeedleDot(angle: needleAngle).fill(statusColor))
                .opacity(offset == nil ? 0 : 1)
                .animation(reduceMotion ? nil : .interpolatingSpring(stiffness: 140, damping: 15), value: needleAngle)
                .accessibilityHidden(true)

            VStack(spacing: 0) {
                ZStack {
                    if inTune {
                        Circle()
                            .fill(GuitarTheme.mint)
                            .frame(width: 72, height: 72)
                            .shadow(color: GuitarTheme.mint.opacity(0.55), radius: 14)
                    }
                    if let midi = displayedMIDI {
                        let octave = (midi - ((midi % 12 + 12) % 12)) / 12 - 1
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(Pitch.letter(midi))
                                .font(.system(size: 62, weight: .bold, design: .rounded))
                            Text("\(octave)")
                                .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                        }
                        .foregroundStyle(inTune ? GuitarTheme.onMint : .white)
                        .opacity(heardMIDI == nil ? 0.35 : 1)
                        .accessibilityLabel("Nốt \(Pitch.name(midi))")
                    } else {
                        Text("–")
                            .font(.system(size: 62, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.35))
                            .accessibilityLabel("Chưa đo được nốt")
                    }
                }
                .frame(height: 72)

                if let offset {
                    let rounded = Int(offset.rounded())
                    Text(rounded > 0 ? "+\(rounded)" : "\(rounded)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(inTune ? GuitarTheme.mint : GuitarTheme.muted)
                } else {
                    Text(" ")
                        .font(.caption)
                        .accessibilityHidden(true)
                }
            }
            .padding(.bottom, 2)
        }
        .frame(height: 128)
    }
}

private struct GaugeNeedle: Shape {
    var angle: Double
    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.width / 2, y: rect.height * 0.95)
        let radius = min(rect.width * 0.46, rect.height * 0.9)
        let rad = angle * .pi / 180
        var path = Path()
        path.move(to: CGPoint(x: center.x + cos(rad) * (radius - 34), y: center.y + sin(rad) * (radius - 34)))
        path.addLine(to: CGPoint(x: center.x + cos(rad) * (radius + 6), y: center.y + sin(rad) * (radius + 6)))
        return path
    }
}

private struct GaugeNeedleDot: Shape {
    var angle: Double
    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.width / 2, y: rect.height * 0.95)
        let radius = min(rect.width * 0.46, rect.height * 0.9)
        let rad = angle * .pi / 180
        let pt = CGPoint(x: center.x + cos(rad) * (radius + 6), y: center.y + sin(rad) * (radius + 6))
        return Path(ellipseIn: CGRect(x: pt.x - 4.5, y: pt.y - 4.5, width: 9, height: 9))
    }
}

private struct TunerWidthKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}
