import AVFoundation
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
    @AppStorage("guitar.tuner.pegCoach") private var pegCoachEnabled = true
    @State private var manualString = 6
    @State private var tunedStrings: Set<Int> = []
    @State private var inTuneStartTime: Date?
    @State private var inTuneTargetString: Int?
    @State private var pitchTrace: [PitchTraceSample] = []
    @State private var micPaused = false
    @State private var showSettings = false
    @State private var containerWidth: CGFloat = 0
    @State private var suppressTuningReset = false
    @State private var isVisible = false
    let audio: GuitarAudio
    var isModalPresented: Bool = false

    private var isListening: Bool {
        audio.mode == .listening || audio.mode == .requesting
    }

    private var canAutoListen: Bool {
        isVisible && !micPaused && !showSettings && !isModalPresented && scenePhase == .active && audio.error == nil
    }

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

    private var activeCoachString: Int {
        targetString ?? manualString
    }

    private var activeTurnDirection: PegTurnDirection? {
        if let offset {
            if abs(offset) <= 5 { return .tuned }
            return offset < 0 ? .tighten : .loosen
        }
        if tunedStrings.contains(activeCoachString) {
            return .tuned
        }
        return nil
    }

    private var resolvedTargetMIDI: Int? {
        pegCoachEnabled ? tuning.midi(for: activeCoachString) : targetMIDI
    }

    private var offset: Double? {
        guard let reading = audio.reading, let midi = resolvedTargetMIDI else { return nil }
        let value = Pitch.cents(reading.frequency, from: Pitch.frequency(midi, reference: reference))
        if autoMode && !pegCoachEnabled {
            return abs(value) <= 160 ? value : nil
        }
        return value
    }

    private var status: (text: String, icon: SakuraIconName, color: Color) {
        if let offset {
            if abs(offset) <= 5 {
                return (String(localized: "Đã chuẩn"), .check, GuitarTheme.primary)
            }
            if offset < 0 {
                let ccw = PegTurnDirection.isCounterClockwise(string: activeCoachString, direction: .tighten)
                return (String(localized: "Vặn căng"), ccw ? .rotateCcw : .rotateCw, GuitarTheme.gold)
            }
            let ccw = PegTurnDirection.isCounterClockwise(string: activeCoachString, direction: .loosen)
            return (String(localized: "Nới dây"), ccw ? .rotateCcw : .rotateCw, GuitarTheme.pink)
        }
        if heardMIDI != nil, !autoMode, let targetMIDI {
            return (String(localized: "Gảy \(Pitch.letter(targetMIDI))"), .tuner, GuitarTheme.muted)
        }
        return (String(localized: "Gảy dây"), .tuner, GuitarTheme.muted)
    }

    var body: some View {
        GeometryReader { proxy in
            let isCompactHeight = proxy.size.height < 540
            ScrollView(showsIndicators: false) {
                VStack(spacing: isCompactHeight ? 8 : 14) {
                    coachHeaderBar(isCompactHeight: isCompactHeight)

                    landscapeStudioGrid(isCompactHeight: isCompactHeight)

                    if isSideBySide {
                        HStack(alignment: .top, spacing: isCompactHeight ? 12 : 16) {
                            pitchTraceCard(isCompactHeight: isCompactHeight)
                            stringStatusCard
                        }
                    } else {
                        VStack(spacing: 10) {
                            stringStatusCard
                            pitchTraceCard(isCompactHeight: isCompactHeight)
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
                                .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 44))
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
            isVisible = true
            if !instrument.tunings.contains(tuning) { tuning = .standard }
            if canAutoListen && audio.mode == .idle { audio.listen() }
        }
        .onDisappear {
            isVisible = false
            audio.stop()
        }
        .onChange(of: scenePhase) { _, value in
            if value == .active && canAutoListen && audio.mode == .idle {
                audio.listen()
            }
        }
        .onChange(of: isModalPresented) { _, presented in
            if !presented && canAutoListen && audio.mode == .idle {
                audio.listen()
            }
        }
        .onChange(of: showSettings) { _, presented in
            if presented {
                audio.stop()
            } else if canAutoListen && audio.mode == .idle {
                audio.listen()
            }
        }
        .onChange(of: audio.mode) { oldMode, newMode in
            if (oldMode == .playing || oldMode == .preparing) && newMode == .idle && canAutoListen {
                audio.listen()
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { notification in
            let typeValue = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if typeValue == AVAudioSession.InterruptionType.ended.rawValue,
               canAutoListen,
               audio.mode == .idle {
                audio.listen()
            }
        }
        .onChange(of: instrument) { _, newValue in
            if suppressTuningReset {
                suppressTuningReset = false
            } else if !newValue.tunings.contains(tuning) {
                tuning = .standard
            }
            tunedStrings.removeAll()
            inTuneStartTime = nil
            inTuneTargetString = nil
            pitchTrace.removeAll()
            if audio.mode == .playing || audio.mode == .preparing {
                audio.stop()
                if canAutoListen { audio.listen() }
            }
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

    // MARK: - Beginner Peg Coach Header

    private func coachHeaderBar(isCompactHeight: Bool) -> some View {
        HStack(spacing: 10) {
            Button {
                pegCoachEnabled.toggle()
            } label: {
                HStack(spacing: 6) {
                    SakuraIcon(.tuner, size: 14, color: pegCoachEnabled ? .white : GuitarTheme.ink)
                    Text("Chỉ khóa")
                        .font(.system(isCompactHeight ? .caption : .subheadline, design: .rounded, weight: pegCoachEnabled ? .bold : .semibold))
                    if pegCoachEnabled {
                        SakuraIcon(.check, size: 12, color: .white)
                    }
                }
                .foregroundStyle(pegCoachEnabled ? .white : GuitarTheme.ink)
                .padding(.horizontal, 12)
                .frame(height: isCompactHeight ? 32 : 36)
                .background(
                    pegCoachEnabled ? GuitarTheme.chipActive : GuitarTheme.surface,
                    in: Capsule()
                )
                .overlay {
                    if !pegCoachEnabled {
                        Capsule().stroke(GuitarTheme.border, lineWidth: 1)
                    }
                }
                .frame(minHeight: 44)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)

            if pegCoachEnabled {
                let s = activeCoachString
                let noteName = Pitch.name(tuning.midi(for: s))
                Text("D\(s) · \(noteName)")
                    .font(.system(.caption, design: .rounded, weight: .heavy).monospacedDigit())
                    .foregroundStyle(GuitarTheme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .guitarHairlinePill()
            }

            Spacer(minLength: 4)

            if !tunedStrings.isEmpty {
                Button {
                    tunedStrings.removeAll()
                } label: {
                    HStack(spacing: 4) {
                        SakuraIcon(.refresh, size: 12, color: GuitarTheme.ink)
                        Text("Đặt lại")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GuitarTheme.ink)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .guitarHairlinePill()
                    .frame(minHeight: 44)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 4) {
                SakuraIcon(
                    .check,
                    size: 13,
                    color: tunedStrings.count == 6 ? GuitarTheme.primary : GuitarTheme.inkSecondary
                )
                Text("\(tunedStrings.count)/6")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(tunedStrings.count == 6 ? GuitarTheme.primary : GuitarTheme.inkSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(tunedStrings.count == 6 ? GuitarTheme.mintSoft : GuitarTheme.surface, in: Capsule())
            .overlay(Capsule().stroke(tunedStrings.count == 6 ? GuitarTheme.primary.opacity(0.35) : GuitarTheme.border, lineWidth: 1))
        }
    }

    // MARK: - Landscape Studio 2-Column Layout

    private func landscapeStudioGrid(isCompactHeight: Bool) -> some View {
        HStack(alignment: .top, spacing: isCompactHeight ? 12 : 18) {
            // Left: Handcrafted Wood Headstock + Visual Pluck Strip
            VStack(spacing: isCompactHeight ? 8 : 12) {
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
                    selected: pegCoachEnabled ? activeCoachString : targetString,
                    tuned: tunedStrings,
                    turnDirection: activeTurnDirection,
                    showPegCoach: pegCoachEnabled,
                    onSelect: selectString
                )
                .frame(maxHeight: isCompactHeight ? (pegCoachEnabled ? 192 : 216) : 292)
                .frame(maxWidth: .infinity)

                if pegCoachEnabled {
                    guitarPluckStrip(isCompactHeight: isCompactHeight)
                }
            }
            .guitarCard(padding: isCompactHeight ? 10 : 16)
            .frame(maxWidth: .infinity)

            // Right: Tactile White Tuner Dial + Peg Coach + Controls + Presets
            VStack(spacing: isCompactHeight ? 8 : 12) {
                HStack(spacing: 8) {
                    Text(tuning == .standard ? String(localized: "Lên dây chuẩn") : NSLocalizedString(tuning.rawValue, comment: "Tuning"))
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                    Button {
                        audio.stop()
                        showSettings = true
                    } label: {
                        HStack(spacing: 4) {
                            Text("· A4 \(reference) Hz")
                                .font(.caption.weight(.semibold).monospacedDigit())
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 10, weight: .bold))
                        }
                        .foregroundStyle(GuitarTheme.teal)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Chuẩn A4 \(reference) Hz, chạm để chỉnh")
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

                TunerGauge(
                    heardMIDI: heardMIDI,
                    targetMIDI: pegCoachEnabled ? tuning.midi(for: activeCoachString) : targetMIDI,
                    offset: offset,
                    statusColor: status.color,
                    reduceMotion: reduceMotion
                )

                if pegCoachEnabled {
                    pegCoachPanel(isCompactHeight: isCompactHeight)
                } else {
                    statusLine
                    bottomControls
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Tuning.allCases) { preset in
                            SakuraFilterChip(
                                title: preset == .standard ? String(localized: "Lên dây chuẩn") : NSLocalizedString(preset.rawValue, comment: "Tuning"),
                                isSelected: tuning == preset,
                                compact: isCompactHeight
                            ) {
                                selectTuningPreset(preset)
                            }
                        }
                    }
                }
            }
            .guitarCard(padding: isCompactHeight ? 10 : 16)
            .frame(maxWidth: .infinity)
        }
    }

    private func guitarPluckStrip(isCompactHeight: Bool) -> some View {
        let s = activeCoachString
        let stringH: CGFloat = isCompactHeight ? 18 : 20

        return VStack(spacing: 0) {
            ForEach((1...6).reversed(), id: \.self) { string in
                let isActive = s == string
                let isTuned = tunedStrings.contains(string)
                let thickness = CGFloat(string) * 0.45 + 0.9
                let midi = tuning.midi(for: string)
                let baseColor: Color = isActive
                    ? GuitarTheme.primary
                    : (instrument == .acoustic && string >= 3 ? GuitarTheme.color(0xD9A55B) : GuitarTheme.color(0xCBD5E1))

                Button {
                    selectString(string)
                } label: {
                    HStack(spacing: 8) {
                        Text("D\(string)")
                            .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(isActive ? .white : (isTuned ? GuitarTheme.mint : GuitarTheme.muted))
                            .frame(width: 24, height: stringH)
                            .background(
                                isActive ? GuitarTheme.primary : (isTuned ? GuitarTheme.mintSoft : GuitarTheme.surface),
                                in: Capsule()
                            )

                        ZStack(alignment: .center) {
                            Rectangle()
                                .fill(GuitarTheme.rosewoodDeep.opacity(0.92))
                                .frame(height: stringH)
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))

                            Rectangle()
                                .fill(baseColor)
                                .frame(height: thickness)
                                .shadow(color: isActive ? GuitarTheme.primary.opacity(0.65) : .clear, radius: 3)

                            if isActive {
                                Text("D\(string) · \(Pitch.name(midi))")
                                    .font(.system(size: 9.5, weight: .heavy, design: .rounded).monospacedDigit())
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 1.5)
                                    .background(GuitarTheme.primaryDeep.opacity(0.95), in: Capsule())
                            }
                        }
                        .frame(maxWidth: .infinity)

                        Text(Pitch.letter(midi))
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(isActive ? GuitarTheme.primaryDeep : GuitarTheme.muted)
                            .frame(width: 18)
                    }
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Dây \(string), \(Pitch.name(midi))")
            }
        }
        .padding(6)
        .background(GuitarTheme.subSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(GuitarTheme.border, lineWidth: 1))
    }

    private func pegCoachPanel(isCompactHeight: Bool) -> some View {
        let s = activeCoachString
        let noteName = Pitch.name(tuning.midi(for: s))
        let ccwTighten = PegTurnDirection.isCounterClockwise(string: s, direction: .tighten)
        let ccwLoosen = PegTurnDirection.isCounterClockwise(string: s, direction: .loosen)
        let tightenIcon: SakuraIconName = ccwTighten ? .rotateCcw : .rotateCw
        let loosenIcon: SakuraIconName = ccwLoosen ? .rotateCcw : .rotateCw

        let nextUntuned = nextUntunedString(after: s)
        let turnStyle: (tint: Color, fill: Color, border: Color) = switch activeTurnDirection {
        case .tighten:
            (GuitarTheme.color(0xB45309), GuitarTheme.amberSoft.opacity(0.75), GuitarTheme.starGold.opacity(0.5))
        case .loosen:
            (GuitarTheme.pink, GuitarTheme.roseSoft, GuitarTheme.pink.opacity(0.4))
        case .tuned:
            (GuitarTheme.primary, GuitarTheme.mintSoft, GuitarTheme.primary.opacity(0.4))
        case nil:
            (GuitarTheme.ink, GuitarTheme.subSurface, GuitarTheme.border)
        }

        let listening = isListening

        return VStack(spacing: isCompactHeight ? 8 : 10) {
            HStack(spacing: 10) {
                Text("D\(s) · \(noteName)")
                    .font(.system(isCompactHeight ? .subheadline : .headline, design: .rounded, weight: .heavy).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.chipActive, in: Capsule())

                Group {
                    switch activeTurnDirection {
                    case .tighten:
                        HStack(spacing: 6) {
                            SakuraIcon(tightenIcon, size: isCompactHeight ? 16 : 18, color: turnStyle.tint)
                            Text("Vặn căng")
                        }
                    case .loosen:
                        HStack(spacing: 6) {
                            SakuraIcon(loosenIcon, size: isCompactHeight ? 16 : 18, color: turnStyle.tint)
                            Text("Nới dây")
                        }
                    case .tuned:
                        HStack(spacing: 6) {
                            SakuraIcon(.check, size: isCompactHeight ? 16 : 18, color: turnStyle.tint)
                            Text("Đã chuẩn")
                        }
                    case nil:
                        HStack(spacing: 5) {
                            SakuraIcon(tightenIcon, size: 15, color: GuitarTheme.inkSecondary)
                            Text("Căng ·")
                            SakuraIcon(loosenIcon, size: 15, color: GuitarTheme.inkSecondary)
                            Text("Nới")
                        }
                    }
                }
                .font(.system(isCompactHeight ? .subheadline : .headline, design: .rounded, weight: .bold))
                .foregroundStyle(turnStyle.tint)
                .lineLimit(1)
                .minimumScaleFactor(0.8)

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, isCompactHeight ? 8 : 10)
            .frame(maxWidth: .infinity)
            .background(turnStyle.fill, in: Capsule())
            .overlay(Capsule().stroke(turnStyle.border, lineWidth: 1))

            HStack(spacing: 8) {
                Button {
                    audio.reference(
                        midi: tuning.midi(for: s),
                        a4: reference,
                        instrument: instrument,
                        resumeListening: !micPaused
                    )
                } label: {
                    HStack(spacing: 6) {
                        SakuraIcon(.speaker, size: 14, color: .white)
                        Text("Nghe mẫu")
                    }
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .frame(height: isCompactHeight ? 34 : 38)
                    .background(GuitarTheme.primary, in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                if let next = nextUntuned {
                    Button {
                        selectString(next)
                    } label: {
                        HStack(spacing: 4) {
                            Text("D\(next)")
                            SakuraIcon(.back, size: 12, color: GuitarTheme.ink)
                                .scaleEffect(x: -1, y: 1)
                        }
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.ink)
                        .padding(.horizontal, 12)
                        .frame(height: isCompactHeight ? 34 : 38)
                        .guitarHairlinePill()
                        .frame(minHeight: 44)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Chuyển sang dây \(next)")
                }

                Spacer(minLength: 4)

                Button {
                    toggleMicrophone()
                } label: {
                    SakuraIcon(listening ? .mic : .micOff, size: 18, color: listening ? .white : GuitarTheme.ink)
                }
                .buttonStyle(CircleIconButtonStyle(
                    fill: listening ? GuitarTheme.primary : GuitarTheme.surface,
                    foreground: listening ? .white : GuitarTheme.ink,
                    size: 44
                ))
                .accessibilityLabel(listening ? "Tắt micro" : "Bật micro")
            }
        }
    }

    private func nextUntunedString(after current: Int) -> Int? {
        let order = [6, 5, 4, 3, 2, 1]
        if let idx = order.firstIndex(of: current) {
            let rotated = Array(order[(idx + 1)...]) + Array(order[..<idx])
            return rotated.first(where: { !tunedStrings.contains($0) })
        }
        return order.first(where: { !tunedStrings.contains($0) })
    }

    private func pitchTraceCard(isCompactHeight: Bool) -> some View {
        BentoCard(String(localized: "Cao độ 6 giây"), icon: "waveform.path.ecg", tint: GuitarTheme.mint) {
            ZStack {
                PitchTraceView(samples: pitchTrace)
                    .frame(height: isCompactHeight ? 88 : 112)

                if pitchTrace.isEmpty {
                    HStack(spacing: 6) {
                        SakuraIcon(audio.error == nil ? .mic : .micOff, size: 13, color: GuitarTheme.inkSecondary)
                        Text(audio.error == nil ? String(localized: "Gảy dây để đo cao độ") : String(localized: "Chưa có micro"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GuitarTheme.inkSecondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.surface.opacity(0.94), in: Capsule())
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
        BentoCard(String(localized: "Trạng thái 6 dây"), icon: "checkmark.circle.fill", tint: GuitarTheme.teal) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach((1...6).reversed(), id: \.self) { string in
                    let midi = tuning.midi(for: string)
                    let isTuned = tunedStrings.contains(string)
                    let isSelected = (pegCoachEnabled ? activeCoachString : targetString) == string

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
                            SakuraIcon(.check, size: 14, color: GuitarTheme.primary)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        isTuned ? GuitarTheme.mintSoft : (isSelected ? GuitarTheme.surface : GuitarTheme.subSurface),
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isTuned ? GuitarTheme.primary : (isSelected ? GuitarTheme.chipActive : GuitarTheme.border), lineWidth: isSelected || isTuned ? 1.5 : 1)
                    )
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Dây \(string), \(Pitch.name(midi)), \(isTuned ? "đã chuẩn" : "chưa chuẩn")")
                }
            }
        } trailing: {
            if !tunedStrings.isEmpty {
                Button {
                    tunedStrings.removeAll()
                } label: {
                    Text("Đặt lại")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GuitarTheme.teal)
                        .padding(.horizontal, 6)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                Text("\(tunedStrings.count)/6")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.muted)
            }
        }
    }

    private var instrumentSwitch: some View {
        SakuraSegmentedControl(
            selection: $instrument,
            options: GuitarInstrument.allCases.map {
                SakuraSegmentOption(value: $0, title: $0.title, icon: .guitar)
            },
            compact: true
        )
    }

    private var statusLine: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                SakuraIcon(status.icon, size: 16, color: status.color)
                Text(status.text)
            }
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
        let listening = isListening
        return HStack(spacing: 16) {
            Button {
                toggleMicrophone()
            } label: {
                SakuraIcon(listening ? .mic : .micOff, size: 19, color: listening ? .white : GuitarTheme.ink)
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
                SakuraIcon(.speaker, size: 19, color: GuitarTheme.ink)
            }
            .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.surface, foreground: GuitarTheme.ink, size: 46))
            .accessibilityLabel("Nghe âm mẫu")
        }
    }

    private func toggleMicrophone() {
        if isListening {
            micPaused = true
            audio.stop()
        } else {
            micPaused = false
            audio.listen()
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

        let currentString = pegCoachEnabled ? activeCoachString : targetString
        if let currentString, let offset, abs(offset) <= 5 {
            if inTuneTargetString == currentString {
                if let start = inTuneStartTime, now.timeIntervalSince(start) >= 1.0 {
                    tunedStrings.insert(currentString)
                }
            } else {
                inTuneTargetString = currentString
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
