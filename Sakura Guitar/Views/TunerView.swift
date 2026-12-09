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
    @State private var inTuneStartTime: Date?
    @State private var inTuneTargetString: Int?
    @State private var pitchTrace: [PitchTraceSample] = []
    @State private var micPaused = false
    @State private var showSettings = false
    @State private var containerWidth: CGFloat = 0
    @State private var suppressTuningReset = false
    let audio: GuitarAudio

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var isSideBySide: Bool {
        isWide && (containerWidth == 0 || containerWidth >= 600)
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

    private var status: (text: String, icon: String, color: Color) {
        if let offset {
            if abs(offset) <= 5 {
                return ("Chuẩn rồi! ✓", "checkmark.circle.fill", GuitarTheme.mint)
            }
            if offset < 0 {
                return ("Vặn căng thêm ↑", "arrow.up.circle.fill", GuitarTheme.gold)
            }
            return ("Nới lỏng xuống ↓", "arrow.down.circle.fill", GuitarTheme.pink)
        }
        if heardMIDI != nil, !autoMode, let targetMIDI {
            return ("Gảy dây \(Pitch.letter(targetMIDI))", "waveform", GuitarTheme.muted)
        }
        return ("Gảy một dây bất kỳ", "waveform", GuitarTheme.muted)
    }

    var body: some View {
        GeometryReader { proxy in
            let isCompactHeight = proxy.size.height < 540
            ScrollView(showsIndicators: false) {
                VStack(spacing: isCompactHeight ? 10 : 16) {
                    landscapeStudioGrid(isCompactHeight: isCompactHeight)

                    if !isCompactHeight {
                        HStack(alignment: .top, spacing: 16) {
                            pitchTraceCard
                            stringStatusCard
                        }
                    }

                    if let error = audio.error {
                        HStack(spacing: 12) {
                            GuitarNotice(message: error, icon: "exclamationmark.circle", tint: GuitarTheme.warning)
                            Spacer(minLength: 8)
                            if audio.permissionDenied {
                                Button("Mở Cài đặt") {
                                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                                }
                                .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 40))
                            }
                        }
                        .guitarCard(padding: 12)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, isCompactHeight ? 8 : 16)
                .frame(maxWidth: GuitarTheme.canvasMaxWidth)
                .frame(maxWidth: .infinity)
            }
        }
        .guitarReadWidth($containerWidth)
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .onAppear {
            if !isWide && !instrument.tunings.contains(tuning) { tuning = .standard }
            if !micPaused && audio.mode == .idle { audio.listen() }
        }
        .onDisappear { audio.stop() }
        .onChange(of: scenePhase) { _, value in
            if value == .active && !micPaused && audio.mode == .idle && audio.error == nil {
                audio.listen()
            }
        }
        .onChange(of: instrument) { _, newValue in
            if suppressTuningReset {
                suppressTuningReset = false
            } else if !isWide && !newValue.tunings.contains(tuning) {
                tuning = .standard
            }
            tunedStrings.removeAll()
            inTuneStartTime = nil
            inTuneTargetString = nil
            pitchTrace.removeAll()
            if audio.mode == .playing || audio.mode == .preparing { audio.stop() }
        }
        .onChange(of: tuning) { _, _ in
            tunedStrings.removeAll()
            inTuneStartTime = nil
            inTuneTargetString = nil
            pitchTrace.removeAll()
        }
        .onChange(of: audio.reading) { _, _ in
            handleReadingUpdate()
        }
        .sensoryFeedback(.success, trigger: tunedStrings.count)
    }

    // MARK: - Landscape Studio 2-Column Layout

    private func landscapeStudioGrid(isCompactHeight: Bool) -> some View {
        HStack(alignment: .top, spacing: isCompactHeight ? 14 : 18) {
            // Left: Handcrafted Wood Headstock + Instrument Switch
            VStack(spacing: isCompactHeight ? 8 : 14) {
                HStack(spacing: 8) {
                    instrumentSwitch
                    Spacer(minLength: 4)
                    Text(tuning.noteLetters)
                        .font(.caption.weight(.bold).monospaced())
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(1)
                }

                HeadstockView(
                    instrument: instrument,
                    tuning: tuning,
                    selected: targetString,
                    tuned: tunedStrings,
                    onSelect: selectString
                )
                .frame(maxHeight: isCompactHeight ? 210 : 320)
                .frame(maxWidth: .infinity)
            }
            .guitarCard(padding: isCompactHeight ? 12 : 18)
            .frame(maxWidth: .infinity)

            // Right: Tactile White Tuner Dial + Guidance + Presets
            VStack(spacing: isCompactHeight ? 8 : 14) {
                HStack(spacing: 8) {
                    Text(tuning.rawValue)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                    Text("· A4 \(reference) Hz")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                    Spacer(minLength: 4)
                    HStack(spacing: 6) {
                        Text("Tự động")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(autoMode ? GuitarTheme.mint : GuitarTheme.muted)
                        Toggle("Tự động", isOn: $autoMode)
                            .labelsHidden()
                            .tint(GuitarTheme.primary)
                    }
                }

                Spacer(minLength: 0)

                TunerGauge(
                    heardMIDI: heardMIDI,
                    targetMIDI: targetMIDI,
                    offset: offset,
                    statusColor: status.color,
                    reduceMotion: reduceMotion
                )

                statusLine

                bottomControls

                Spacer(minLength: 0)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Tuning.allCases) { preset in
                            let selected = tuning == preset
                            Button {
                                selectTuningPreset(preset)
                            } label: {
                                Text(preset.rawValue)
                                    .font(.system(.caption, design: .rounded, weight: .bold))
                                    .foregroundStyle(selected ? .white : GuitarTheme.ink)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(
                                        selected ? GuitarTheme.primary : GuitarTheme.raised,
                                        in: Capsule()
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .guitarCard(padding: isCompactHeight ? 12 : 18)
            .frame(maxWidth: .infinity)
        }
    }

    private var pitchTraceCard: some View {
        BentoCard("Cao độ 6 giây", icon: "waveform.path.ecg", tint: GuitarTheme.mint) {
            ZStack {
                PitchTraceView(samples: pitchTrace)
                    .frame(height: 112)

                if pitchTrace.isEmpty {
                    Text(audio.error == nil ? "Gảy dây để xem biểu đồ cao độ" : "Chưa có micro")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GuitarTheme.muted)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(GuitarTheme.surface.opacity(0.92), in: Capsule())
                        .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
                }
            }
        } trailing: {
            Text("±5 cent")
                .font(.caption2.weight(.bold))
                .foregroundStyle(GuitarTheme.mint)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(GuitarTheme.mintSoft, in: Capsule())
        }
    }

    private var stringStatusCard: some View {
        BentoCard("Trạng thái 6 dây", icon: "checkmark.circle.fill", tint: GuitarTheme.teal) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach((1...6).reversed(), id: \.self) { string in
                    let midi = tuning.midi(for: string)
                    let isTuned = tunedStrings.contains(string)
                    let isSelected = targetString == string

                    HStack(spacing: 6) {
                        Text("\(string)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(isTuned ? .white : GuitarTheme.ink)
                            .frame(width: 22, height: 22)
                            .background(isTuned ? GuitarTheme.primary : GuitarTheme.surface, in: Circle())

                        Text(Pitch.name(midi))
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(isTuned ? GuitarTheme.mint : GuitarTheme.ink)

                        Spacer(minLength: 2)

                        if isTuned {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(GuitarTheme.primary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        isTuned ? GuitarTheme.mintSoft : (isSelected ? GuitarTheme.sky.opacity(0.16) : GuitarTheme.raised),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isTuned ? GuitarTheme.primary : (isSelected ? GuitarTheme.teal : GuitarTheme.border), lineWidth: 1.2)
                    )
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Dây \(string), \(Pitch.name(midi)), \(isTuned ? "đã chuẩn" : "chưa chuẩn")")
                }
            }
        } trailing: {
            if !tunedStrings.isEmpty {
                Button("Đặt lại") {
                    tunedStrings.removeAll()
                }
                .font(.caption.weight(.bold))
                .foregroundStyle(GuitarTheme.teal)
            } else {
                Text("\(tunedStrings.count)/6")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.muted)
            }
        }
    }

    private var instrumentSwitch: some View {
        HStack(spacing: 4) {
            ForEach(GuitarInstrument.allCases) { item in
                let selected = instrument == item
                Button { instrument = item } label: {
                    Text(item.title)
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 34)
                        .foregroundStyle(selected ? .white : GuitarTheme.ink)
                        .background {
                            if selected { Capsule().fill(GuitarTheme.primary) }
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(GuitarTheme.raised, in: Capsule())
    }

    private var statusLine: some View {
        HStack(spacing: 8) {
            Label(status.text, systemImage: status.icon)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(status.color)
            if let reading = audio.reading {
                Text("· \(reading.frequency, format: .number.precision(.fractionLength(1))) Hz")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.muted)
            }
        }
    }

    private var bottomControls: some View {
        let listening = !micPaused
        return HStack(spacing: 16) {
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
                fill: listening ? GuitarTheme.primary : GuitarTheme.surface,
                foreground: listening ? .white : GuitarTheme.ink,
                size: 46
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
            .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.surface, foreground: GuitarTheme.ink, size: 46))
            .accessibilityLabel("Nghe âm mẫu")
        }
    }

    private func selectString(_ string: Int) {
        if audio.mode == .playing || audio.mode == .preparing { audio.stop() }
        manualString = string
        autoMode = false
        inTuneStartTime = nil
        inTuneTargetString = nil
        audio.reference(
            midi: tuning.midi(for: string),
            a4: reference,
            instrument: instrument,
            resumeListening: !micPaused
        )
    }

    private func selectTuningPreset(_ preset: Tuning) {
        if !instrument.tunings.contains(preset) {
            suppressTuningReset = true
            instrument = preset == .dropDG ? .classical : .acoustic
        }
        tuning = preset
    }

    private func handleReadingUpdate() {
        let now = Date.now
        pitchTrace.removeAll { now.timeIntervalSince($0.time) > 6.0 }
        if let offset {
            pitchTrace.append(PitchTraceSample(time: now, cents: min(50, max(-50, offset))))
        }

        if let targetString, let offset, abs(offset) <= 5 {
            if inTuneTargetString == targetString {
                if let start = inTuneStartTime, now.timeIntervalSince(start) >= 1.0 {
                    tunedStrings.insert(targetString)
                }
            } else {
                inTuneTargetString = targetString
                inTuneStartTime = now
            }
        } else {
            inTuneTargetString = nil
            inTuneStartTime = nil
        }
    }
}

private struct PitchTraceSample: Equatable {
    let time: Date
    let cents: Double
}

private struct PitchTraceView: View {
    let samples: [PitchTraceSample]

    var body: some View {
        Canvas { context, size in
            let leftPad: CGFloat = 34
            let rightPad: CGFloat = 8
            let topPad: CGFloat = 8
            let bottomPad: CGFloat = 8
            let plotW = max(1, size.width - leftPad - rightPad)
            let plotH = max(1, size.height - topPad - bottomPad)

            func yForCents(_ cents: Double) -> CGFloat {
                let norm = (50.0 - cents) / 100.0
                return topPad + CGFloat(norm) * plotH
            }

            let bandTop = yForCents(5)
            let bandBottom = yForCents(-5)
            let bandRect = CGRect(x: leftPad, y: bandTop, width: plotW, height: max(2, bandBottom - bandTop))
            context.fill(Path(roundedRect: bandRect, cornerRadius: 4), with: .color(GuitarTheme.mint.opacity(0.18)))

            for (cents, opacity) in [(50.0, 0.14), (0.0, 0.45), (-50.0, 0.14)] {
                let y = yForCents(cents)
                var line = Path()
                line.move(to: CGPoint(x: leftPad, y: y))
                line.addLine(to: CGPoint(x: leftPad + plotW, y: y))
                context.stroke(line, with: .color(cents == 0 ? GuitarTheme.mint : GuitarTheme.ink.opacity(opacity)), lineWidth: cents == 0 ? 1.5 : 1)
            }

            for (label, cents) in [("+50", 50.0), ("0", 0.0), ("-50", -50.0)] {
                context.draw(
                    Text(label)
                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(cents == 0 ? GuitarTheme.mint : GuitarTheme.muted),
                    at: CGPoint(x: 16, y: yForCents(cents))
                )
            }

            guard samples.count >= 2, let newest = samples.last?.time else { return }
            var trace = Path()
            var hasStarted = false
            var prevTime: Date?
            for sample in samples {
                let dt = newest.timeIntervalSince(sample.time)
                guard dt <= 6.0 else { continue }
                let x = leftPad + CGFloat(1.0 - dt / 6.0) * plotW
                let y = yForCents(sample.cents)
                if let pt = prevTime, sample.time.timeIntervalSince(pt) > 0.35 {
                    hasStarted = false
                }
                if !hasStarted {
                    trace.move(to: CGPoint(x: x, y: y))
                    hasStarted = true
                } else {
                    trace.addLine(to: CGPoint(x: x, y: y))
                }
                prevTime = sample.time
            }
            context.stroke(trace, with: .color(GuitarTheme.mint), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        }
        .background(GuitarTheme.raised.opacity(0.45), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Biểu đồ cao độ 6 giây")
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

                var track = Path()
                track.addArc(center: center, radius: radius,
                             startAngle: .degrees(-150), endAngle: .degrees(-30), clockwise: false)
                context.stroke(track, with: .color(GuitarTheme.raised),
                               style: StrokeStyle(lineWidth: 6, lineCap: .round))

                var sweetSpot = Path()
                sweetSpot.addArc(center: center, radius: radius,
                                 startAngle: .degrees(-96), endAngle: .degrees(-84), clockwise: false)
                context.stroke(sweetSpot, with: .color(GuitarTheme.mint),
                               style: StrokeStyle(lineWidth: 6, lineCap: .round))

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
                            .fill(GuitarTheme.primary)
                            .frame(width: 68, height: 68)
                    }
                    if let midi = displayedMIDI {
                        let octave = (midi - ((midi % 12 + 12) % 12)) / 12 - 1
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(Pitch.letter(midi))
                                .font(.system(size: 56, weight: .bold, design: .rounded))
                            Text("\(octave)")
                                .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                        }
                        .foregroundStyle(inTune ? .white : GuitarTheme.ink)
                        .opacity(heardMIDI == nil ? 0.38 : 1)
                        .accessibilityLabel("Nốt \(Pitch.name(midi))")
                    } else {
                        Text("–")
                            .font(.system(size: 56, weight: .bold, design: .rounded))
                            .foregroundStyle(GuitarTheme.muted.opacity(0.45))
                            .accessibilityLabel("Chưa đo được nốt")
                    }
                }
                .frame(height: 64)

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
        .frame(height: 114)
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
