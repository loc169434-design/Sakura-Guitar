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
            VStack(spacing: isWide ? 16 : 8) {
                topBar
                instrumentSwitch
                if isWide {
                    wideBody
                } else {
                    compactBody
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
            .guitarWidePage(isRegular: isWide)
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

    // MARK: - Compact (iPhone) Body

    @ViewBuilder
    private var compactBody: some View {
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

    // MARK: - Regular (iPad) Bento Body

    @ViewBuilder
    private var wideBody: some View {
        if isSideBySide {
            HStack(alignment: .center, spacing: 18) {
                BentoCard("Cần đàn", icon: "guitars.fill", tint: GuitarTheme.lavender) {
                    HeadstockView(
                        instrument: instrument,
                        tuning: tuning,
                        selected: targetString,
                        tuned: tunedStrings,
                        onSelect: selectString
                    )
                    .frame(maxWidth: 310)
                    .frame(maxWidth: .infinity)
                } trailing: {
                    Text(tuning.noteLetters)
                        .font(.caption.weight(.bold).monospaced())
                        .foregroundStyle(GuitarTheme.muted)
                }

                BentoCard("Đo cao độ", icon: "tuningfork", tint: GuitarTheme.mint) {
                    VStack(spacing: 16) {
                        Spacer(minLength: 8)
                        TunerGauge(
                            heardMIDI: heardMIDI,
                            targetMIDI: targetMIDI,
                            offset: offset,
                            statusColor: status.color,
                            reduceMotion: reduceMotion
                        )
                        statusLine
                        bottomControls
                        Spacer(minLength: 8)
                    }
                    .frame(maxWidth: .infinity, minHeight: 254)
                } trailing: {
                    Text("A4 · \(reference) Hz")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                }
            }
        } else {
            compactBody
        }

        pitchTraceCard

        stringStatusCard

        referenceToneCard

        tuningPresetsCard
    }

    private var pitchTraceCard: some View {
        BentoCard("Cao độ", icon: "waveform.path.ecg", tint: GuitarTheme.mint) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    PitchTraceView(samples: pitchTrace)
                        .frame(height: 130)

                    if pitchTrace.isEmpty {
                        Text(audio.error == nil ? "Gảy dây để xem biểu đồ cao độ 6 giây" : "Chưa có micro")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GuitarTheme.muted)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(GuitarTheme.background.opacity(0.75), in: Capsule())
                    }
                }
            }
        } trailing: {
            Text("±5 cent")
                .font(.caption2.weight(.bold))
                .foregroundStyle(GuitarTheme.mint)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(GuitarTheme.mint.opacity(0.14), in: Capsule())
        }
    }

    private var stringStatusCard: some View {
        BentoCard("Trạng thái 6 dây", icon: "checkmark.circle.fill", tint: GuitarTheme.teal) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: (containerWidth == 0 || containerWidth >= 600) ? 6 : 3), spacing: 10) {
                ForEach((1...6).reversed(), id: \.self) { string in
                    let midi = tuning.midi(for: string)
                    let isTuned = tunedStrings.contains(string)
                    let isSelected = targetString == string

                    HStack(spacing: 6) {
                        Text("\(string)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(isTuned ? GuitarTheme.onMint : GuitarTheme.muted)
                            .frame(width: 22, height: 22)
                            .background(isTuned ? GuitarTheme.mint : GuitarTheme.surface, in: Circle())

                        Text(Pitch.name(midi))
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(isTuned ? GuitarTheme.mint : .white)

                        Spacer(minLength: 2)

                        if isTuned {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(GuitarTheme.mint)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(
                        isSelected ? GuitarTheme.primary.opacity(0.24) : GuitarTheme.raised.opacity(0.75),
                        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(isTuned ? GuitarTheme.mint.opacity(0.7) : (isSelected ? GuitarTheme.primary : .clear), lineWidth: 1.5)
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
                .foregroundStyle(GuitarTheme.muted)
            } else {
                Text("\(tunedStrings.count)/6")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.muted)
            }
        }
    }

    private var referenceToneCard: some View {
        BentoCard("Âm mẫu", icon: "speaker.wave.2.fill", tint: GuitarTheme.pink) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: (containerWidth == 0 || containerWidth >= 600) ? 6 : 3), spacing: 10) {
                ForEach((1...6).reversed(), id: \.self) { string in
                    let midi = tuning.midi(for: string)
                    let isSelected = !autoMode && manualString == string
                    Button {
                        selectString(string)
                    } label: {
                        VStack(spacing: 4) {
                            HStack(spacing: 4) {
                                Image(systemName: "speaker.wave.2.fill")
                                    .font(.caption2.weight(.bold))
                                Text("Dây \(string)")
                                    .font(.caption2.weight(.bold))
                            }
                            .foregroundStyle(isSelected ? GuitarTheme.onMint : GuitarTheme.muted)

                            Text(Pitch.name(midi))
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(isSelected ? GuitarTheme.onMint : .white)
                        }
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(isSelected ? GuitarTheme.mint : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Nghe âm mẫu dây \(string), \(Pitch.name(midi))")
                }
            }
        }
    }

    private var tuningPresetsCard: some View {
        BentoCard("Kiểu lên dây", icon: "slider.horizontal.3", tint: GuitarTheme.lavender) {
            LazyVGrid(columns: GuitarTheme.adaptiveGridColumns(minimum: 155, spacing: 10), spacing: 10) {
                ForEach(Tuning.allCases) { preset in
                    let isSelected = tuning == preset
                    Button {
                        selectTuningPreset(preset)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(preset.rawValue)
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(isSelected ? GuitarTheme.onMint : .white)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(GuitarTheme.onMint)
                                }
                            }
                            Text(preset.noteLetters)
                                .font(.caption2.weight(.semibold).monospaced())
                                .foregroundStyle(isSelected ? GuitarTheme.onMint.opacity(0.8) : GuitarTheme.muted)
                                .lineLimit(1)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(isSelected ? GuitarTheme.mint : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        } trailing: {
            Text("\(Tuning.allCases.count) kiểu")
                .font(.caption.weight(.bold))
                .foregroundStyle(GuitarTheme.muted)
        }
    }

    // MARK: - Shared Controls

    private var topBar: some View {
        HStack(spacing: 10) {
            if isWide {
                Text("Lên dây")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)
            } else {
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
            }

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

            for (cents, opacity) in [(50.0, 0.14), (0.0, 0.35), (-50.0, 0.14)] {
                let y = yForCents(cents)
                var line = Path()
                line.move(to: CGPoint(x: leftPad, y: y))
                line.addLine(to: CGPoint(x: leftPad + plotW, y: y))
                context.stroke(line, with: .color(cents == 0 ? GuitarTheme.mint.opacity(0.5) : .white.opacity(opacity)), lineWidth: cents == 0 ? 1.5 : 1)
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
