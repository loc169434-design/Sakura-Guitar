import QuartzCore
import SwiftUI

struct ChordTrainerView: View {
    let curriculum: Curriculum?
    let audio: GuitarAudio

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @AppStorage("guitar.capoFret") private var capoFret: Int = 0
    @AppStorage("guitar.tuning") private var tuning: Tuning = .standard
    @AppStorage("guitar.referenceA4") private var referenceA4: Int = 440
    @AppStorage("guitar.chordVisualMode") private var chordVisualMode: String = "3d"
    @AppStorage("studio.chordTrainer.hand3D") private var showHand3D = true
    @AppStorage("studio.bestChordCPM.v1") private var overallBestCPM = 0

    private struct Preset: Identifiable, Hashable {
        let id: String
        let title: String
        let chords: [String]
    }

    private let presets: [Preset] = [
        Preset(id: "c-am", title: "C ↔ Am", chords: ["C", "Am"]),
        Preset(id: "em-am", title: "Em ↔ Am", chords: ["Em", "Am"]),
        Preset(id: "c-g", title: "C ↔ G", chords: ["C", "G"]),
        Preset(id: "g-cadd9", title: "G ↔ Cadd9", chords: ["G", "Cadd9"]),
        Preset(id: "g-d", title: "G ↔ D", chords: ["G", "D"]),
        Preset(id: "am-dm", title: "Am ↔ Dm", chords: ["Am", "Dm"]),
        Preset(id: "c-g-am-f", title: "C → G → Am → F", chords: ["C", "G", "Am", "F"]),
        Preset(id: "custom", title: "Tuỳ chọn", chords: ["Em", "C"])
    ]

    @State private var selectedPresetID = "c-am"
    @State private var customChordA = "Em"
    @State private var customChordB = "C"
    @State private var useMic = true
    @State private var isRunning = false
    @State private var finishedCount: Int?
    @State private var remainingSeconds = 60.0
    @State private var switches = 0
    @State private var stepIndex = 0
    @State private var roundStartedAt: TimeInterval = 0
    @State private var isStartingMic = false
    @State private var transitionGate = TrainerTransitionGate()
    @State private var records: [String: Int] = Self.loadRecords()
    @State private var pollTask: Task<Void, Never>?

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var activePreset: Preset {
        presets.first(where: { $0.id == selectedPresetID }) ?? presets[0]
    }

    private func distinctPartner(for chordName: String) -> String {
        if let other = curriculum?.chords.first(where: { $0.name != chordName })?.name {
            return other
        }
        return chordName == "G" ? "C" : "G"
    }

    private var activeChordNames: [String] {
        if selectedPresetID == "custom" {
            let second = customChordB == customChordA ? distinctPartner(for: customChordA) : customChordB
            return [customChordA, second]
        }
        return activePreset.chords
    }

    private var currentTargetName: String {
        activeChordNames[stepIndex % max(1, activeChordNames.count)]
    }

    private var nextTargetName: String {
        activeChordNames[(stepIndex + 1) % max(1, activeChordNames.count)]
    }

    private var currentShape: ChordShape? {
        curriculum?.chord(currentTargetName)
    }

    private var nextShape: ChordShape? {
        curriculum?.chord(nextTargetName)
    }

    private var trainerPoses: [Hand3DPose] {
        activeChordNames.compactMap { name in
            curriculum?.chord(name).map { Hand3DPoseEngine.pose(for: $0) }
        }
    }

    private var anchorTips: [AnchorFingerTip] {
        guard let cur = currentShape, let nxt = nextShape else { return [] }
        return Hand3DPoseEngine.anchorFingers(from: cur, to: nxt)
    }

    private func circledFinger(_ finger: Int) -> String {
        switch finger {
        case 1: "①"
        case 2: "②"
        case 3: "③"
        case 4: "④"
        default: "\(finger)"
        }
    }

    @ViewBuilder
    private var anchorFingerBadge: some View {
        let fixed = anchorTips.filter { $0.kind == .fixed }
        if !fixed.isEmpty {
            HStack(spacing: 5) {
                SakuraIcon(.anchorPin, size: 14, color: GuitarTheme.ink)
                Text("Ngón trụ:")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                ForEach(fixed) { tip in
                    Text(circledFinger(tip.finger))
                        .font(.system(.caption, design: .rounded, weight: .heavy))
                        .foregroundStyle(FingerColor.foreground(for: tip.finger))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(FingerColor.fill(for: tip.finger), in: Capsule())
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(GuitarTheme.surfaceMuted, in: Capsule())
            .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
        } else if let guide = anchorTips.first {
            HStack(spacing: 5) {
                SakuraIcon(.anchorPin, size: 14, color: GuitarTheme.ink)
                Text("Trượt:")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                Text("\(circledFinger(guide.finger)) P\(guide.fromFret)→P\(guide.toFret)")
                    .font(.system(.caption, design: .rounded, weight: .heavy).monospacedDigit())
                    .foregroundStyle(FingerColor.foreground(for: guide.finger))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 1.5)
                    .background(FingerColor.fill(for: guide.finger), in: Capsule())
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(GuitarTheme.surfaceMuted, in: Capsule())
            .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
        }
    }

    private var liveCPM: Int {
        let elapsed = max(1.0, 60.0 - remainingSeconds)
        return isRunning ? Int((Double(switches) * 60.0 / elapsed).rounded()) : switches
    }

    var body: some View {
        GeometryReader { proxy in
            let isCompactHeight = proxy.size.height < 500
            let maxW: CGFloat = isWide ? 1260 : .infinity
            let horizPad: CGFloat = isWide ? 24 : 14

            VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 14) {
                topBar(isCompactHeight: isCompactHeight)

                if selectedPresetID == "custom", let chords = curriculum?.chords, !chords.isEmpty {
                    customChordBar(chords: chords)
                }

                if (!showHand3D || trainerPoses.isEmpty) && !anchorTips.isEmpty && finishedCount == nil {
                    HStack(spacing: 8) {
                        anchorFingerBadge
                        if capoFret > 0 {
                            Text("Capo \(capoFret)")
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.color(0x92400E))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(GuitarTheme.starGold.opacity(0.35), in: Capsule())
                        }
                        Spacer(minLength: 0)
                    }
                }

                if let doneCount = finishedCount {
                    Spacer(minLength: 0)
                    resultCard(count: doneCount, isCompactHeight: isCompactHeight)
                        .frame(maxWidth: isWide ? 760 : 680)
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                } else {
                    threeColumnWorkspace(isCompactHeight: isCompactHeight)
                        .frame(maxHeight: .infinity)
                }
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
            guard isRunning, useMic else { return }
            if mode == .listening && isStartingMic {
                beginClock()
            } else if mode == .idle && (audio.error != nil || !isStartingMic) {
                stopRound()
            }
        }
        .onChange(of: audio.analysisFrame) { _, frame in
            guard isRunning, useMic, !isStartingMic,
                  CACurrentMediaTime() < roundStartedAt + 60,
                  let frame, CACurrentMediaTime() - frame.captureTime <= AttemptGate.maximumEvidenceDelay,
                  let shape = currentShape else { return }
            let frets = Hand3DPoseEngine.transposedFrets(shape.frets, capoFret: capoFret)
            let target = ChordRecognizer.pitchClasses(frets: frets, tuning: tuning.pitches)
            if let transition = transitionGate.evaluate(
                sessionID: frame.sessionId, attackID: frame.attackId, attackTime: frame.attackTime,
                captureTime: frame.captureTime, discontinuity: frame.discontinuity,
                chroma: frame.chroma?.bins, target: target
            ) {
                advanceSwitch(playTone: false, count: transition == .switched)
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background && isRunning { stopRound() }
        }
        .onDisappear {
            stopRound()
        }
    }

    private func topBar(isCompactHeight: Bool) -> some View {
        HStack(spacing: 10) {
            GuitarBackButton {
                stopRound()
                dismiss()
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(String(localized: "Đổi hợp âm 60s"))
                    .font(.system(isCompactHeight ? .headline : .title3, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                if overallBestCPM > 0 {
                    HStack(spacing: 4) {
                        SakuraIcon(.trophy, size: 12, color: GuitarTheme.starGold)
                        Text("\(overallBestCPM) CPM")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.inkSecondary)
                            .lineLimit(1)
                    }
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(presets) { preset in
                        SakuraFilterChip(
                            title: preset.title,
                            badgeCount: record(for: preset),
                            isSelected: selectedPresetID == preset.id,
                            compact: isCompactHeight
                        ) {
                            guard !isRunning else { return }
                            selectedPresetID = preset.id
                            finishedCount = nil
                            stepIndex = 0
                            switches = 0
                        }
                        .disabled(isRunning)
                    }
                }
            }

            SakuraSegmentedControl(
                selection: $showHand3D,
                options: [
                    SakuraSegmentOption(value: true, title: "Tay 3D", icon: .hand3d),
                    SakuraSegmentOption(value: false, title: "Sơ đồ", icon: .chordGrid)
                ],
                compact: true
            )
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private func customChordBar(chords: [ChordShape]) -> some View {
        let partnerOptions = chords.filter { $0.name != customChordA }
        return HStack(spacing: 12) {
            Text("Tuỳ chọn:")
                .font(.caption.weight(.bold))
                .foregroundStyle(GuitarTheme.muted)
            Picker("Hợp âm 1", selection: $customChordA) {
                ForEach(chords) { chord in
                    Text(chord.name).tag(chord.name)
                }
            }
            .pickerStyle(.menu)
            .tint(GuitarTheme.mint)
            .disabled(isRunning)

            Image(systemName: "arrow.left.arrow.right")
                .foregroundStyle(GuitarTheme.muted)

            Picker("Hợp âm 2", selection: $customChordB) {
                ForEach(partnerOptions.isEmpty ? chords : partnerOptions) { chord in
                    Text(chord.name).tag(chord.name)
                }
            }
            .pickerStyle(.menu)
            .tint(GuitarTheme.teal)
            .disabled(isRunning)

            Spacer()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(GuitarTheme.border, lineWidth: 1.5))
        .onChange(of: customChordA) { _, newA in
            if customChordB == newA {
                customChordB = distinctPartner(for: newA)
            }
            if !isRunning {
                finishedCount = nil
                stepIndex = 0
                switches = 0
            }
        }
        .onChange(of: customChordB) { _, newB in
            if newB == customChordA {
                customChordB = distinctPartner(for: customChordA)
            }
            if !isRunning {
                finishedCount = nil
                stepIndex = 0
                switches = 0
            }
        }
    }

    private func threeColumnWorkspace(isCompactHeight: Bool) -> some View {
        let diagramSize: CGFloat = isCompactHeight ? 140 : 210
        let spacing: CGFloat = isCompactHeight ? 12 : 18

        return HStack(alignment: .center, spacing: spacing) {
            if showHand3D && !trainerPoses.isEmpty {
                VStack(spacing: isCompactHeight ? 6 : 10) {
                    HStack(spacing: 8) {
                        Text(currentTargetName)
                            .font(.system(isCompactHeight ? .title3 : .title2, design: .rounded, weight: .heavy))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 3)
                            .background(GuitarTheme.primary, in: Capsule())

                        anchorFingerBadge

                        Spacer(minLength: 4)

                        if capoFret > 0 {
                            Text("Capo \(capoFret)")
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.color(0x92400E))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(GuitarTheme.starGold.opacity(0.35), in: Capsule())
                        }
                    }

                    Hand3DCoachView(
                        poses: trainerPoses,
                        audio: audio,
                        compact: true,
                        minimalOverlay: isRunning,
                        externalPoseIndex: stepIndex % max(1, trainerPoses.count)
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .guitarCard(
                    padding: isCompactHeight ? 10 : 14,
                    radius: 22,
                    fill: GuitarTheme.surface,
                    border: GuitarTheme.primary,
                    lip: GuitarTheme.primaryDeep.opacity(0.45),
                    lipHeight: 3.5
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                targetCard(
                    title: "Tiếp",
                    name: nextTargetName,
                    shape: nextShape,
                    diagramSize: isCompactHeight ? 136 : 202,
                    highlight: false,
                    isCompactHeight: isCompactHeight
                )
                .frame(width: isCompactHeight ? 196 : 268)
                .frame(maxHeight: .infinity)
            } else {
                targetCard(
                    title: "Đang bấm",
                    name: currentTargetName,
                    shape: currentShape,
                    diagramSize: diagramSize,
                    highlight: true,
                    isCompactHeight: isCompactHeight
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                targetCard(
                    title: "Tiếp",
                    name: nextTargetName,
                    shape: nextShape,
                    diagramSize: diagramSize,
                    highlight: false,
                    isCompactHeight: isCompactHeight
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            // Right: 60s ring + Micro / Chạm tay switch + 3D Green action button
            VStack(spacing: isCompactHeight ? 10 : 16) {
                HStack(spacing: 12) {
                    ZStack {
                        Circle()
                            .stroke(GuitarTheme.raised, lineWidth: 7)
                        Circle()
                            .trim(from: 0, to: remainingSeconds / 60.0)
                            .stroke(remainingSeconds <= 10 ? GuitarTheme.pink : GuitarTheme.primary, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(Int(ceil(remainingSeconds)))s")
                            .font(.system(isCompactHeight ? .headline : .title3, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.ink)
                    }
                    .frame(width: isCompactHeight ? 62 : 76, height: isCompactHeight ? 62 : 76)

                    VStack(alignment: .leading, spacing: 3) {
                        Text("\(switches) lần")
                            .font(.system(isCompactHeight ? .title3 : .title2, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.ink)
                        Text("\(liveCPM)/phút")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                        StarRow(filled: stars(for: switches), size: isCompactHeight ? 14 : 16)
                    }
                    Spacer(minLength: 0)
                }

                SakuraSegmentedControl(
                    selection: $useMic,
                    options: [
                        SakuraSegmentOption(value: true, title: "Micro", icon: .mic),
                        SakuraSegmentOption(value: false, title: "Chạm tay", icon: .hand3d)
                    ],
                    compact: isCompactHeight,
                    expandEqually: true
                )
                .disabled(isRunning)
                .opacity(isRunning ? 0.55 : 1)

                if useMic && audio.permissionDenied {
                    GuitarNotice(message: "Bật micro hoặc chọn Chạm tay.", icon: "mic.slash.fill", tint: GuitarTheme.warning)
                }

                Spacer(minLength: 0)

                controlButtons(isCompactHeight: isCompactHeight)
            }
            .guitarCard(padding: isCompactHeight ? 14 : 20, radius: 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func targetCard(
        title: String,
        name: String,
        shape: ChordShape?,
        diagramSize: CGFloat,
        highlight: Bool,
        isCompactHeight: Bool
    ) -> some View {
        VStack(spacing: isCompactHeight ? 6 : 12) {
            HStack(spacing: 6) {
                Text(title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(highlight ? .white : GuitarTheme.muted)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(highlight ? GuitarTheme.primary : GuitarTheme.raised, in: Capsule())

                Spacer(minLength: 4)

                Text(name)
                    .font(.system(isCompactHeight ? .title2 : .largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(highlight ? GuitarTheme.ink : GuitarTheme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
            }

            Spacer(minLength: 0)

            if let shape {
                ChordDiagramView(shape: shape, size: diagramSize)
                    .opacity(highlight ? 1.0 : 0.92)
            }

            Spacer(minLength: 0)
        }
        .guitarCard(
            padding: isCompactHeight ? 12 : 18,
            radius: 22,
            fill: GuitarTheme.surface,
            border: highlight ? GuitarTheme.primary : GuitarTheme.border,
            lip: highlight ? GuitarTheme.primaryDeep.opacity(0.45) : GuitarTheme.lip,
            lipHeight: 3.5
        )
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    @ViewBuilder
    private func controlButtons(isCompactHeight: Bool) -> some View {
        let minH: CGFloat = isCompactHeight ? 50 : 58
        if isRunning {
            VStack(spacing: 8) {
                if !useMic {
                    Button {
                        advanceSwitch(playTone: true)
                    } label: {
                        HStack(spacing: 7) {
                            Text("Đổi sang \(nextTargetName)")
                            SakuraIcon(.back, size: 15, color: .white)
                                .scaleEffect(x: -1, y: 1)
                        }
                        .font(.system(isCompactHeight ? .subheadline : .headline, design: .rounded, weight: .bold))
                    }
                    .buttonStyle(GuitarButtonStyle(primary: true, minHeight: minH))
                }

                Button("Dừng") {
                    stopRound()
                }
                .buttonStyle(GuitarButtonStyle(primary: false, minHeight: isCompactHeight ? 44 : 48))
            }
        } else {
            Button {
                startRound()
            } label: {
                HStack(spacing: 8) {
                    SakuraIcon(.play, size: 15, color: .white)
                    Text("Bắt đầu 60s")
                }
            }
            .buttonStyle(GuitarButtonStyle(primary: true, minHeight: minH))
        }
    }

    private func resultCard(count: Int, isCompactHeight: Bool) -> some View {
        BentoCard("Kết quả 60s", icon: "trophy.fill", tint: GuitarTheme.starGold, padding: isCompactHeight ? 16 : 22) {
            HStack(spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    StarRow(filled: stars(for: count), size: isCompactHeight ? 28 : 34)
                    Text("\(count) lần/phút")
                        .font(.system(size: isCompactHeight ? 34 : 44, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(GuitarTheme.mint)
                    Text("Mục tiêu sao: 15 · 25 · 40")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                }

                Spacer(minLength: 8)

                Button("Chơi lại") {
                    startRound()
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: isCompactHeight ? 50 : 56))
                .frame(maxWidth: 220)
            }
        }
    }

    private func stars(for count: Int) -> Int {
        if count >= 40 { return 3 }
        if count >= 25 { return 2 }
        if count >= 15 { return 1 }
        return 0
    }

    private func startRound() {
        pollTask?.cancel()
        transitionGate.invalidate()
        if selectedPresetID == "custom" && customChordB == customChordA {
            customChordB = distinctPartner(for: customChordA)
        }
        finishedCount = nil
        switches = 0
        stepIndex = 0
        remainingSeconds = 60
        isRunning = true
        isStartingMic = useMic
        if useMic {
            audio.listen(checkOverlap: false)
            if audio.mode == .listening { beginClock() }
            else if audio.mode == .idle && audio.error != nil { stopRound() }
        } else {
            audio.stop()
            beginClock()
        }
    }

    private func beginClock() {
        guard isRunning else { return }
        isStartingMic = false
        roundStartedAt = CACurrentMediaTime()
        if useMic { transitionGate.begin(notBefore: roundStartedAt) }
        pollTask?.cancel()
        pollTask = Task { @MainActor in
            while !Task.isCancelled && isRunning {
                remainingSeconds = max(0, 60 - (CACurrentMediaTime() - roundStartedAt))
                if remainingSeconds <= 0 {
                    completeRound()
                    return
                }
                try? await Task.sleep(for: .milliseconds(80))
            }
        }
    }

    private func advanceSwitch(playTone: Bool, count: Bool = true) {
        let previousFrets = currentShape?.frets
        if isRunning && count { switches += 1 }
        stepIndex += 1
        if playTone, let shape = currentShape {
            let fromShifted = previousFrets.map { Hand3DPoseEngine.transposedFrets($0, capoFret: capoFret) }
            let toShifted = Hand3DPoseEngine.transposedFrets(shape.frets, capoFret: capoFret)
            let pcm = PracticeSound.chordWithSlide(
                fromFrets: fromShifted, toFrets: toShifted, tuning: tuning.pitches, stroke: "d",
                length: 0.75, instrument: instrument, seed: switches, reference: referenceA4
            )
            audio.playSamples(pcm)
        }
    }

    private func recordKey(for preset: Preset) -> String {
        TrainerTransitionGate.recordKey(chords: preset.id == "custom" ? activeChordNames : preset.chords)
    }

    private func record(for preset: Preset) -> Int? {
        records[recordKey(for: preset)] ?? (preset.id == "custom" ? nil : records[preset.id])
    }

    private func completeRound() {
        pollTask?.cancel()
        pollTask = nil
        isRunning = false
        isStartingMic = false
        transitionGate.invalidate()
        audio.stop()
        finishedCount = switches
        let key = recordKey(for: activePreset)
        if switches > (record(for: activePreset) ?? 0) {
            records[key] = switches
            Self.saveRecords(records)
        }
        if switches > overallBestCPM { overallBestCPM = switches }
    }

    private func stopRound() {
        pollTask?.cancel()
        pollTask = nil
        isRunning = false
        isStartingMic = false
        transitionGate.invalidate()
        audio.stop()
    }

    private static let recordsKey = "studio.chordRecords.v1"

    private static func loadRecords() -> [String: Int] {
        guard let data = UserDefaults.standard.data(forKey: recordsKey),
              let dict = try? JSONDecoder().decode([String: Int].self, from: data) else {
            return [:]
        }
        return dict
    }

    private static func saveRecords(_ records: [String: Int]) {
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: recordsKey)
        }
    }
}
