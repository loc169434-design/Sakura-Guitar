import Observation
import QuartzCore
import SwiftUI

@Observable
final class PlayClock {
    let tempo: Int
    var speed: Double = 1.0
    var waitMode: Bool = false
    private(set) var isRunning = false
    @ObservationIgnored private var accumulatedBeats: Double = 0
    @ObservationIgnored private var lastAnchorTime: TimeInterval = 0

    init(tempo: Int, speed: Double = 1.0, waitMode: Bool = false) {
        self.tempo = tempo
        self.speed = speed
        self.waitMode = waitMode
    }

    func start(at now: TimeInterval) {
        accumulatedBeats = 0
        lastAnchorTime = now
        isRunning = true
    }

    func pause(at now: TimeInterval, pendingBeat: Double?) {
        guard isRunning else { return }
        accumulatedBeats = currentBeat(at: now, pendingBeat: pendingBeat)
        lastAnchorTime = now
        isRunning = false
    }

    func resume(at now: TimeInterval) {
        guard !isRunning else { return }
        lastAnchorTime = now
        isRunning = true
    }

    func reset() {
        accumulatedBeats = 0
        isRunning = false
    }

    func setSpeed(_ newSpeed: Double, at now: TimeInterval, pendingBeat: Double?) {
        accumulatedBeats = currentBeat(at: now, pendingBeat: pendingBeat)
        lastAnchorTime = now
        speed = newSpeed
    }

    func currentBeat(at now: TimeInterval, pendingBeat: Double?) -> Double {
        guard isRunning else { return accumulatedBeats }
        let raw = accumulatedBeats + (now - lastAnchorTime) * (Double(tempo) * speed / 60.0)
        if waitMode, let pendingBeat, raw >= pendingBeat {
            accumulatedBeats = pendingBeat
            lastAnchorTime = now
            return pendingBeat
        }
        return raw
    }

    func songTime(at now: TimeInterval, pendingBeat: Double?) -> Double {
        let beat = currentBeat(at: now, pendingBeat: pendingBeat)
        return beat * 60.0 / (Double(tempo) * max(0.25, speed))
    }
}

private struct HitParticle: Identifiable {
    let id = UUID()
    let origin: CGPoint
    let velocity: CGPoint
    let color: Color
    let createdAt: TimeInterval
}

private struct FloatingJudgement: Identifiable {
    let id = UUID()
    let text: String
    let color: Color
    let position: CGPoint
    let createdAt: TimeInterval
}

private enum LoopSlice: String, CaseIterable, Identifiable {
    case full
    case firstTwoBars
    case firstHalf
    case secondHalf

    var id: Self { self }

    var title: String {
        switch self {
        case .full: "Cả bài"
        case .firstTwoBars: "2 ô đầu"
        case .firstHalf: "Nửa đầu"
        case .secondHalf: "Nửa sau"
        }
    }

    var shortLabel: String {
        switch self {
        case .full: "Cả bài"
        case .firstTwoBars: "2 ô"
        case .firstHalf: "1/2 đầu"
        case .secondHalf: "1/2 sau"
        }
    }
}

struct PlayAlongView: View {
    let lesson: GuitarLesson
    let audio: GuitarAudio
    let chords: [ChordShape]
    let onFinish: (PlayAlongResult) -> Void
    var onClose: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(GuitarUIMode.storageKey) private var uiMode: GuitarUIMode = .easy

    private let fullTrack: PlayTrack
    private let bar1Strokes: [String]
    @State private var loopSlice: LoopSlice = .full
    @State private var autoSpeedUp: Bool = false
    @State private var activeTrack: PlayTrack
    @State private var highwayGroups: [HighwayGroup]
    @State private var sortedChords: [PlayChordGroup]
    @State private var minGap: Double
    @State private var clock: PlayClock
    @State private var scorer: PlayAlongScorer
    @State private var countdown: Int? = 3
    @State private var isPaused = false
    @State private var particles: [HitParticle] = []
    @State private var judgements: [FloatingJudgement] = []
    @State private var easyParticles: [PlayAlongParticle] = []
    @State private var easyJudgements: [PlayAlongJudgement] = []
    @State private var laneFlashes: [Int: TimeInterval] = [:]
    @State private var stringVibrations: [Int: TimeInterval] = [:]
    @State private var lastTimingOffsetMs: Double?
    @State private var speedToast: String?
    @State private var highwaySize: CGSize = .zero
    @State private var showResult = false
    @State private var reportedResult = false
    @State private var runToken = UUID()
    @State private var runSeed = 0
    @State private var demoMode: Bool

    private static let laneColors: [Color] = [
        GuitarTheme.pink,
        GuitarTheme.gold,
        GuitarTheme.mint,
        GuitarTheme.teal,
        GuitarTheme.lavender,
        GuitarTheme.primary,
    ]

    init(lesson: GuitarLesson, audio: GuitarAudio, chords: [ChordShape], onFinish: @escaping (PlayAlongResult) -> Void, onClose: (() -> Void)? = nil) {
        self.lesson = lesson
        self.audio = audio
        self.chords = chords
        self.onFinish = onFinish
        self.onClose = onClose
        let builtTrack = PlayTrack(lesson: lesson)
        self.fullTrack = builtTrack
        let bar1Ticks = lesson.ticks(in: 0)
        self.bar1Strokes = lesson.events
            .filter { bar1Ticks.contains($0.startTick) }
            .compactMap(\.stroke)
        _activeTrack = State(initialValue: builtTrack)
        _highwayGroups = State(initialValue: HighwayLayout.groups(from: builtTrack))
        _sortedChords = State(initialValue: builtTrack.chords.values.sorted { $0.beat < $1.beat })
        let distinctBeats = Array(Set(builtTrack.notes.map(\.beat))).sorted()
        let gap = zip(distinctBeats, distinctBeats.dropFirst()).map { $1 - $0 }.min() ?? 1.0
        _minGap = State(initialValue: max(0.25, gap))
        _clock = State(initialValue: PlayClock(tempo: lesson.tempo))
        _scorer = State(initialValue: PlayAlongScorer(track: builtTrack))
        #if DEBUG
        _demoMode = State(initialValue: UserDefaults.standard.bool(forKey: "demoHits"))
        #else
        _demoMode = State(initialValue: false)
        #endif
    }

    private var isViewOnly: Bool {
        audio.permissionDenied && !demoMode
    }

    var body: some View {
        GeometryReader { proxy in
            let isLandscape = proxy.size.width > proxy.size.height

            if uiMode == .easy {
                if isLandscape {
                    ZStack(alignment: .top) {
                        HStack(spacing: 12) {
                            highway3DView
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .ignoresSafeArea(edges: [.top, .leading])

                            easyHelperPanel(isLandscape: true)
                                .frame(width: min(280, proxy.size.width * 0.30))
                                .padding(.top, 64)
                                .padding(.trailing, 16)
                                .padding(.bottom, 10)
                        }

                        LinearGradient(
                            colors: [GuitarTheme.background.opacity(0.82), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(height: 82)
                        .ignoresSafeArea(edges: .top)
                        .allowsHitTesting(false)

                        VStack(alignment: .trailing, spacing: 8) {
                            easyTopBar(compactWidth: proxy.size.width < 460)
                            easyStatusBadges
                                .padding(.trailing, 16)
                        }
                        .frame(width: proxy.size.width, alignment: .topTrailing)
                    }
                } else {
                    VStack(spacing: 0) {
                        ZStack(alignment: .top) {
                            highway3DView
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .ignoresSafeArea(edges: [.top, .horizontal])

                            LinearGradient(
                                colors: [GuitarTheme.background.opacity(0.82), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 88)
                            .ignoresSafeArea(edges: .top)
                            .allowsHitTesting(false)

                            VStack(alignment: .trailing, spacing: 8) {
                                easyTopBar(compactWidth: proxy.size.width < 460)
                                easyStatusBadges
                                    .padding(.trailing, 16)
                            }
                            .frame(width: proxy.size.width, alignment: .topTrailing)
                        }

                        easyHelperPanel(isLandscape: false)
                            .frame(maxWidth: 1360)
                            .padding(.horizontal, 16)
                            .padding(.top, 8)
                            .padding(.bottom, 10)
                    }
                }
            } else {
                VStack(spacing: 10) {
                    topBar

                    if isLandscape {
                        HStack(spacing: 12) {
                            highwayView
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            bottomPanel
                                .frame(width: min(360, proxy.size.width * 0.40))
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 10)
                    } else {
                        highwayView
                            .frame(maxHeight: .infinity)
                            .padding(.horizontal, 16)
                        bottomPanel
                            .padding(.horizontal, 16)
                            .padding(.bottom, 8)
                    }
                }
            }
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(
            LinearGradient(
                colors: [GuitarTheme.background, GuitarTheme.color(0x1C1042)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        )
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            VoiceTutor.shared.bind(audio: audio)
            startRun()
        }
        .onDisappear {
            runToken = UUID()
            VoiceTutor.shared.stop()
            audio.stop()
        }
        .onChange(of: uiMode) { _, newMode in
            if newMode == .easy {
                clock.waitMode = true
                scorer.waitMode = true
            } else if isPaused {
                isPaused = false
                if countdown == nil {
                    clock.resume(at: CACurrentMediaTime())
                }
            }
        }
        .onChange(of: audio.reading) { _, reading in
            guard countdown == nil, !isPaused, !isViewOnly, !demoMode, let reading else { return }
            let now = CACurrentMediaTime() - 0.06
            let songTime = clock.songTime(at: now, pendingBeat: scorer.nextPendingBeat)
            let midi = Pitch.midi(reading.frequency)
            handleInput(time: songTime, midi: midi, isOnset: false, chroma: audio.chroma?.bins, now: CACurrentMediaTime())
        }
        .onChange(of: audio.onsets) { _, _ in
            guard countdown == nil, !isPaused, !isViewOnly, !demoMode else { return }
            let now = (audio.lastOnsetTime ?? CACurrentMediaTime()) - 0.06
            let songTime = clock.songTime(at: now, pendingBeat: scorer.nextPendingBeat)
            let midi = audio.reading.map { Pitch.midi($0.frequency) }
            handleInput(time: songTime, midi: midi, isOnset: true, chroma: audio.chroma?.bins, now: CACurrentMediaTime())
        }
        .sheet(isPresented: $showResult, onDismiss: {
            if countdown == nil {
                VoiceTutor.shared.stop()
            }
        }) {
            if uiMode == .easy {
                EasyPlayAlongResultSheet(
                    summary: scorer.summary,
                    reduceMotion: reduceMotion,
                    onReplay: {
                        VoiceTutor.shared.stop()
                        startRun()
                    },
                    onDone: {
                        showResult = false
                        closePlayAlong()
                    }
                )
                .presentationDetents([.medium])
            } else {
                resultSheet
                    .presentationDetents([.medium])
            }
        }
    }

    private func easyTopBar(compactWidth: Bool) -> some View {
        HStack(spacing: compactWidth ? 6 : 10) {
            GuitarBackButton {
                closePlayAlong()
            }

            Button {
                togglePause()
            } label: {
                Image(systemName: isPaused ? "play.fill" : "pause.fill")
            }
            .buttonStyle(CircleIconButtonStyle(
                fill: isPaused ? GuitarTheme.mint : GuitarTheme.primary,
                foreground: isPaused ? GuitarTheme.onMint : .white,
                size: compactWidth ? 44 : 48
            ))
            .disabled(countdown != nil)
            .opacity(countdown != nil ? 0.45 : 1)
            .accessibilityLabel(isPaused ? "Tiếp tục" : "Tạm dừng")

            Spacer(minLength: 2)

            if isViewOnly {
                Image(systemName: "mic.slash.fill")
                    .font(.system(size: compactWidth ? 14 : 16, weight: .bold))
                    .foregroundStyle(GuitarTheme.gold)
                    .frame(width: compactWidth ? 38 : 44, height: 44)
                    .background(GuitarTheme.surface, in: Circle())
                    .accessibilityLabel("Chưa có micro")
            }

            loopMenu(compact: compactWidth)

            Button {
                let nextSpeed: Double = clock.speed == 1.0 ? 0.5 : (clock.speed == 0.5 ? 0.75 : 1.0)
                clock.setSpeed(nextSpeed, at: CACurrentMediaTime(), pendingBeat: scorer.nextPendingBeat)
                scorer.speed = nextSpeed
            } label: {
                HStack(spacing: 4) {
                    if !compactWidth || !isViewOnly {
                        Image(systemName: "tortoise.fill")
                    }
                    Text("\(Int((clock.speed * 100).rounded()))%")
                        .monospacedDigit()
                }
                .font(.system(compactWidth ? .caption : .subheadline, design: .rounded, weight: .bold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(clock.speed < 1.0 ? GuitarTheme.gold : .white)
                .padding(.horizontal, compactWidth ? 10 : 12)
                .frame(minHeight: 44)
                .background(GuitarTheme.surface, in: Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("Tốc độ")

            EasyModeToggleButton()
        }
        .padding(.horizontal, compactWidth ? 12 : 16)
        .padding(.top, 6)
    }

    private var topBar: some View {
        HStack(spacing: 6) {
            GuitarBackButton {
                closePlayAlong()
            }

            Text(lesson.title)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(minWidth: 0, alignment: .leading)

            Spacer(minLength: 2)

            loopMenu(compact: true)

            Button {
                let nextSpeed: Double = clock.speed == 1.0 ? 0.5 : (clock.speed == 0.5 ? 0.75 : 1.0)
                clock.setSpeed(nextSpeed, at: CACurrentMediaTime(), pendingBeat: scorer.nextPendingBeat)
                scorer.speed = nextSpeed
            } label: {
                Text("\(Int((clock.speed * 100).rounded()))%")
                    .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 9)
                    .frame(minHeight: 44)
                    .background(GuitarTheme.surface, in: Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("Tốc độ")

            Button {
                let next = !clock.waitMode
                clock.waitMode = next
                scorer.waitMode = next
            } label: {
                Text(clock.waitMode ? "Chờ" : "Nhịp")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(clock.waitMode ? GuitarTheme.onMint : .white)
                    .padding(.horizontal, 9)
                    .frame(minHeight: 44)
                    .background(clock.waitMode ? GuitarTheme.mint : GuitarTheme.surface, in: Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("Chế độ")

            if isViewOnly {
                Text("Xem")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(GuitarTheme.gold)
                    .padding(.horizontal, 8)
                    .frame(minHeight: 44)
                    .background(GuitarTheme.surface, in: Capsule())
                    .fixedSize(horizontal: true, vertical: false)
            } else {
                Circle()
                    .fill((audio.mode == .listening || demoMode) ? GuitarTheme.mint : GuitarTheme.muted)
                    .frame(width: 10, height: 10)
                    .padding(.horizontal, 1)
                    .accessibilityLabel((audio.mode == .listening || demoMode) ? "Đang nghe" : "Micro tắt")
            }

            EasyModeToggleButton()
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }

    private func loopMenu(compact: Bool) -> some View {
        let isActive = loopSlice != .full || autoSpeedUp
        let barCount = lesson.barCount
        return Menu {
            Section("Lặp đoạn") {
                Button {
                    applySlice(.full)
                } label: {
                    Label("Cả bài", systemImage: loopSlice == .full ? "checkmark" : "music.note.list")
                }

                if barCount >= 3 {
                    Button {
                        applySlice(.firstTwoBars)
                    } label: {
                        Label("2 ô đầu", systemImage: loopSlice == .firstTwoBars ? "checkmark" : "repeat")
                    }
                }

                if barCount >= 4 {
                    Button {
                        applySlice(.firstHalf)
                    } label: {
                        Label("Nửa đầu", systemImage: loopSlice == .firstHalf ? "checkmark" : "repeat")
                    }
                    Button {
                        applySlice(.secondHalf)
                    } label: {
                        Label("Nửa sau", systemImage: loopSlice == .secondHalf ? "checkmark" : "repeat")
                    }
                }
            }

            Divider()

            Button {
                autoSpeedUp.toggle()
                if autoSpeedUp && clock.speed >= 0.99 {
                    clock.setSpeed(0.5, at: CACurrentMediaTime(), pendingBeat: scorer.nextPendingBeat)
                    scorer.speed = 0.5
                }
            } label: {
                Label(
                    "Tự tăng tốc (50% → 75% → 100%)",
                    systemImage: autoSpeedUp ? "checkmark.circle.fill" : "speedometer"
                )
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.2.squarepath")
                if !compact || loopSlice != .full {
                    Text(loopSlice == .full ? "Lặp" : loopSlice.shortLabel)
                }
            }
            .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: .bold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(isActive ? GuitarTheme.onMint : .white)
            .padding(.horizontal, compact ? 9 : 11)
            .frame(minHeight: 44)
            .background(isActive ? GuitarTheme.mint : GuitarTheme.surface, in: Capsule())
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Lặp đoạn")
    }

    @ViewBuilder
    private var easyStatusBadges: some View {
        VStack(alignment: .trailing, spacing: 6) {
            if let toast = speedToast {
                Label(toast, systemImage: "bolt.fill")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.onMint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.mint, in: Capsule())
                    .transition(.opacity)
            }

            if scorer.combo >= 5 && !showResult {
                comboPill
            }

            if let offsetMs = lastTimingOffsetMs, !showResult {
                TimingMeterPill(offsetMs: offsetMs)
            }
        }
    }

    private var comboPill: some View {
        let isFever20 = scorer.combo >= 20
        let isFever10 = scorer.combo >= 10
        let multiplier = isFever20 ? "×3" : (isFever10 ? "×2" : nil)
        let flameColor = isFever20 ? GuitarTheme.pink : GuitarTheme.gold

        return HStack(spacing: 4) {
            Image(systemName: "flame.fill")
                .foregroundStyle(flameColor)
            Text("\(scorer.combo)")
                .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(.white)
            if let multiplier {
                Text(multiplier)
                    .font(.system(.caption, design: .rounded, weight: .black))
                    .foregroundStyle(isFever20 ? .white : GuitarTheme.onMint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(flameColor, in: Capsule())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(GuitarTheme.primaryDeep.opacity(0.88), in: Capsule())
    }

    private var highway3DView: some View {
        let nextGroupIndex = highwayGroups.firstIndex { group in
            guard let id = group.noteIDs.first else { return false }
            return scorer.results[id] == nil
        }

        return ZStack {
            TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: showResult)) { timeline in
                let timelineNow = timeline.date.timeIntervalSinceReferenceDate
                let mediaNow = CACurrentMediaTime()
                let beat = countdown == nil
                    ? clock.currentBeat(at: mediaNow, pendingBeat: scorer.nextPendingBeat)
                    : 0.0
                let waiting = isPaused || (clock.waitMode && countdown == nil && !demoMode && (scorer.nextPendingBeat.map { beat >= $0 - 0.002 } ?? false))

                Highway3DCanvas(
                    groups: highwayGroups,
                    beatsPerBar: activeTrack.beatsPerBar,
                    totalBeats: activeTrack.totalBeats,
                    minGap: minGap,
                    currentBeat: beat,
                    now: mediaNow,
                    results: scorer.results,
                    nextPendingGroupIndex: nextGroupIndex,
                    laneFlashes: laneFlashes,
                    stringVibrations: stringVibrations,
                    combo: scorer.combo,
                    particles: easyParticles,
                    judgements: easyJudgements,
                    laneColors: Self.laneColors,
                    isPausedOrWaiting: waiting,
                    reduceMotion: reduceMotion
                )
                .id(timelineNow * 0)
            }

            if let count = countdown {
                Text("\(count)")
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 112, height: 112)
                    .background(GuitarTheme.primary.opacity(0.92), in: Circle())
                    .shadow(color: GuitarTheme.primary.opacity(0.6), radius: 20)
            }
        }
    }

    private func easyHelperPanel(isLandscape: Bool) -> some View {
        let pending = scorer.nextPendingNotes
        let neededFrets = pending.map(\.fret)
        let minFret = (neededFrets.min() ?? 0) <= 4 ? 0 : max(0, (neededFrets.min() ?? 0) - 1)
        let maxFret = max(minFret + 4, neededFrets.max() ?? 4)
        let highlights = pending.map { note in
            FretHighlight(
                string: note.string,
                fret: note.fret,
                label: note.finger.map(String.init) ?? "\(note.fret)",
                color: FingerColor.fill(for: note.finger),
                textColor: FingerColor.foreground(for: note.finger)
            )
        }
        let nextChordName = pending.first?.chordID.flatMap { activeTrack.chords[$0]?.name }.flatMap { $0.isEmpty ? nil : $0 }
        let nextChord = nextChordName.flatMap { name in chords.first(where: { $0.name == name }) }

        return Group {
            if let nextChord {
                if isLandscape {
                    VStack(spacing: 10) {
                        Spacer(minLength: 0)
                        HStack(spacing: 8) {
                            Text(nextChord.name)
                                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.mint)
                            if let stroke = pending.first?.stroke {
                                Image(systemName: stroke == "d" ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                                    .font(.title2.weight(.bold))
                                    .foregroundStyle(stroke == "d" ? GuitarTheme.mint : GuitarTheme.pink)
                            }
                        }
                        ChordDiagramView(shape: nextChord, size: 120)
                        FingerLegendRow()
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .guitarCard()
                } else {
                    VStack(spacing: 8) {
                        HStack(spacing: 18) {
                            ChordDiagramView(shape: nextChord, size: 112)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(nextChord.name)
                                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                                    .foregroundStyle(GuitarTheme.mint)
                                if let stroke = pending.first?.stroke {
                                    Label(
                                        stroke == "d" ? "Quạt xuống" : "Quạt lên",
                                        systemImage: stroke == "d" ? "arrow.down" : "arrow.up"
                                    )
                                    .font(.system(.headline, design: .rounded, weight: .bold))
                                    .foregroundStyle(stroke == "d" ? GuitarTheme.mint : GuitarTheme.pink)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        FingerLegendRow()
                    }
                    .guitarCard()
                }
            } else {
                VStack(spacing: 8) {
                    FretboardView(
                        frets: minFret...maxFret,
                        highlights: highlights,
                        rowHeight: isLandscape ? 34 : 28
                    )
                    .frame(maxWidth: .infinity)
                    FingerLegendRow()
                }
                .guitarCard()
            }
        }
    }

    private var highwayView: some View {
        ZStack {
            TimelineView(.animation(minimumInterval: nil, paused: showResult)) { timeline in
                let now = timeline.date.timeIntervalSinceReferenceDate
                let mediaNow = CACurrentMediaTime()
                let beat = countdown == nil
                    ? clock.currentBeat(at: mediaNow, pendingBeat: scorer.nextPendingBeat)
                    : 0.0

                Canvas { context, size in
                    drawHighway(&context, size: size, currentBeat: beat, now: mediaNow)
                }
                .onGeometryChange(for: CGSize.self) { $0.size } action: { highwaySize = $0 }
                .id(now * 0) // keep TimelineView active cleanly
            }
            .background(GuitarTheme.surface.opacity(0.65), in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(.white.opacity(0.08), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 24))

            if scorer.combo >= 5 && !showResult {
                comboPill
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(12)
            }

            if let toast = speedToast, !showResult {
                Label(toast, systemImage: "bolt.fill")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.onMint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.mint, in: Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, 12)
            }

            if let count = countdown {
                VStack(spacing: 12) {
                    Text("\(count)")
                        .font(.system(size: 72, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 112, height: 112)
                        .background(GuitarTheme.primary.opacity(0.92), in: Circle())
                        .shadow(color: GuitarTheme.primary.opacity(0.6), radius: 20)

                    if !bar1Strokes.isEmpty {
                        Label(
                            TutorScript.strumCount(strokes: bar1Strokes),
                            systemImage: VoiceTutor.shared.isSpeaking ? "speaker.wave.2.fill" : "music.quarternote.3"
                        )
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(GuitarTheme.background.opacity(0.88), in: Capsule())
                        .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 1))
                    } else if VoiceTutor.shared.isSpeaking {
                        Label("Gia sư đang hướng dẫn", systemImage: "speaker.wave.2.fill")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(GuitarTheme.background.opacity(0.88), in: Capsule())
                            .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 1))
                    }
                }
            }
        }
    }

    private var bottomPanel: some View {
        let pending = scorer.nextPendingNotes
        let neededFrets = pending.map(\.fret)
        let minFret = (neededFrets.min() ?? 0) <= 4 ? 0 : max(0, (neededFrets.min() ?? 0) - 1)
        let maxFret = max(minFret + 4, neededFrets.max() ?? 4)
        let highlights = pending.map { note in
            FretHighlight(
                string: note.string,
                fret: note.fret,
                label: note.finger.map(String.init) ?? "\(note.fret)",
                color: FingerColor.fill(for: note.finger),
                textColor: FingerColor.foreground(for: note.finger)
            )
        }
        let nextChordName = pending.first?.chordID.flatMap { activeTrack.chords[$0]?.name }
        let nextChord = nextChordName.flatMap { name in chords.first(where: { $0.name == name }) }

        let resolved = scorer.results.count
        let total = max(1, activeTrack.notes.count)

        return VStack(spacing: 10) {
            VStack(spacing: 8) {
                HStack(spacing: 12) {
                    FretboardView(frets: minFret...maxFret, highlights: highlights, rowHeight: 26)
                        .frame(maxWidth: .infinity)

                    if let nextChord {
                        VStack(spacing: 4) {
                            Text(nextChord.name)
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.mint)
                            ChordDiagramView(shape: nextChord, size: 78)
                        }
                        .padding(8)
                        .background(GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                FingerLegendRow()
            }
            .guitarCard()

            HStack(spacing: 10) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(GuitarTheme.raised)
                        Capsule()
                            .fill(GuitarTheme.mint)
                            .frame(width: proxy.size.width * CGFloat(resolved) / CGFloat(total))
                    }
                }
                .frame(height: 8)

                if let offsetMs = lastTimingOffsetMs {
                    TimingMeterPill(offsetMs: offsetMs)
                }

                Text("\(Int((scorer.summary.accuracy * 100).rounded()))%")
                    .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.mint)
            }
        }
    }

    private func drawHighway(_ context: inout GraphicsContext, size: CGSize, currentBeat: Double, now: TimeInterval) {
        let headerH: CGFloat = 26
        let laneAreaH = max(60, size.height - headerH)
        let laneH = laneAreaH / 6
        let capH = laneH * 0.72
        let capW = max(capH, min(32, capH * 1.05))
        let hitX = size.width * 0.22
        let pxPerBeat = min(size.width / 1.5, max(88, size.width / 4.6, capW * 1.15 / minGap))
        let visibleBeats = Double((size.width - hitX) / pxPerBeat) + 1.0

        // 6 horizontal lanes (string 1 at top, below headerH)
        for lane in 0..<6 {
            let color = Self.laneColors[lane]
            let rect = CGRect(x: 0, y: headerH + CGFloat(lane) * laneH, width: size.width, height: laneH)
            context.fill(Path(rect), with: .color(color.opacity(0.14)))

            if !reduceMotion, let flashAt = laneFlashes[lane + 1], now - flashAt < 0.25 {
                let alpha = 0.35 * (1 - (now - flashAt) / 0.25)
                context.fill(Path(rect), with: .color(Color.red.opacity(alpha)))
            }

            let y = headerH + (CGFloat(lane) + 0.5) * laneH
            var stringLine = Path()
            stringLine.move(to: CGPoint(x: 0, y: y))
            stringLine.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(stringLine, with: .color(color.opacity(0.60)), lineWidth: 1.0 + CGFloat(lane) * 0.35)
        }

        // Beat & bar lines
        let firstBeat = max(0, Int(floor(currentBeat - 1)))
        let lastBeat = Int(ceil(currentBeat + visibleBeats))
        let bpb = max(1, Int(activeTrack.beatsPerBar.rounded()))
        for beatIdx in firstBeat...max(firstBeat, lastBeat) {
            let x = hitX + CGFloat(Double(beatIdx) - currentBeat) * pxPerBeat
            guard x >= 0 && x <= size.width else { continue }
            let isBar = beatIdx % bpb == 0
            var line = Path()
            line.move(to: CGPoint(x: x, y: headerH))
            line.addLine(to: CGPoint(x: x, y: size.height))
            context.stroke(line, with: .color(.white.opacity(isBar ? 0.26 : 0.08)), lineWidth: isBar ? 1.5 : 1)
            if isBar {
                context.draw(
                    Text("\(beatIdx / bpb + 1)")
                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.55)),
                    at: CGPoint(x: x + 8, y: headerH * 0.5)
                )
            }
        }

        // Hit line with glow
        var hitPath = Path()
        hitPath.move(to: CGPoint(x: hitX, y: headerH))
        hitPath.addLine(to: CGPoint(x: hitX, y: size.height))
        var glow = context
        glow.addFilter(.blur(radius: 6))
        glow.stroke(hitPath, with: .color(GuitarTheme.mint.opacity(0.75)), lineWidth: 5)
        context.stroke(hitPath, with: .color(GuitarTheme.mint), lineWidth: 2.5)

        // Chord brackets and badges in visible window
        var previousChordName: String?
        for group in sortedChords {
            let showBadge = !group.name.isEmpty && group.name != previousChordName
            if !group.name.isEmpty { previousChordName = group.name }
            guard group.beat >= currentBeat - 1.5 && group.beat <= currentBeat + visibleBeats else { continue }

            let x = hitX + CGFloat(group.beat - currentBeat) * pxPerBeat
            let groupNotes = activeTrack.notes.filter { $0.chordID == group.id }
            guard let minS = groupNotes.map(\.string).min(), let maxS = groupNotes.map(\.string).max() else { continue }
            let y1 = headerH + (CGFloat(minS - 1) + 0.5) * laneH
            let y2 = headerH + (CGFloat(maxS - 1) + 0.5) * laneH
            var bracket = Path()
            bracket.move(to: CGPoint(x: x, y: y1))
            bracket.addLine(to: CGPoint(x: x, y: y2))
            context.stroke(bracket, with: .color(.white.opacity(0.35)), lineWidth: 3)

            if showBadge {
                let pill = CGRect(x: x - 16, y: 4, width: 32, height: 18)
                context.fill(Path(roundedRect: pill, cornerRadius: 9), with: .color(GuitarTheme.primary))
                context.draw(
                    Text(group.name)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white),
                    at: CGPoint(x: x, y: 13)
                )
            }

            if let stroke = group.stroke {
                let arrow = stroke == "d" ? "↓" : "↑"
                context.draw(
                    Text(arrow)
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(stroke == "d" ? GuitarTheme.mint : GuitarTheme.pink),
                    at: CGPoint(x: showBadge ? x + 24 : x, y: 13)
                )
            }
        }

        // Note capsules in visible window
        for note in activeTrack.notes where note.beat + note.beats >= currentBeat - 1.5 && note.beat <= currentBeat + visibleBeats {
            let x = hitX + CGFloat(note.beat - currentBeat) * pxPerBeat
            let lane = note.string - 1
            let y = headerH + (CGFloat(lane) + 0.5) * laneH
            let laneColor = Self.laneColors[lane]
            let grade = scorer.results[note.id]

            let capsuleColor: Color
            let alpha: Double
            switch grade {
            case .perfect, .good:
                capsuleColor = GuitarTheme.mint
                let past = max(0, currentBeat - note.beat)
                alpha = max(0.18, 1.0 - past * 0.9)
            case .miss:
                capsuleColor = .gray
                alpha = 0.40
            case nil:
                capsuleColor = laneColor
                alpha = 1.0
            }

            if note.beats > 1 {
                let tailW = CGFloat(note.beats) * pxPerBeat
                let tailRect = CGRect(x: x, y: y - capH * 0.28, width: tailW, height: capH * 0.56)
                context.fill(Path(roundedRect: tailRect, cornerRadius: capH * 0.28),
                             with: .color(capsuleColor.opacity(0.30 * alpha)))
            }

            let rect = CGRect(x: x - capW / 2, y: y - capH / 2, width: capW, height: capH)
            context.fill(Path(roundedRect: rect, cornerRadius: capH / 2), with: .color(capsuleColor.opacity(alpha)))
            context.draw(
                Text("\(note.fret)")
                    .font(.system(size: max(12, capH * 0.55), weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle((grade == .perfect || grade == .good ? GuitarTheme.onMint : Color.white).opacity(alpha)),
                at: CGPoint(x: x, y: y)
            )
        }

        // Particles & judgements
        if !reduceMotion {
            for p in particles {
                let dt = now - p.createdAt
                guard dt >= 0 && dt < 0.6 else { continue }
                let progress = dt / 0.6
                let px = p.origin.x + p.velocity.x * CGFloat(dt)
                let py = p.origin.y + p.velocity.y * CGFloat(dt) + CGFloat(120 * dt * dt)
                let r = CGFloat(4.5 * (1 - progress))
                context.fill(
                    Path(ellipseIn: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)),
                    with: .color(p.color.opacity(1 - progress))
                )
            }

            for j in judgements {
                let dt = now - j.createdAt
                guard dt >= 0 && dt < 0.7 else { continue }
                let alpha = 1 - dt / 0.7
                let y = j.position.y - CGFloat(dt * 28)
                let bg = CGRect(x: j.position.x - 36, y: y - 12, width: 72, height: 24)
                context.fill(Path(roundedRect: bg, cornerRadius: 12),
                             with: .color(GuitarTheme.background.opacity(0.82 * alpha)))
                context.draw(
                    Text(j.text)
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .foregroundStyle(j.color.opacity(alpha)),
                    at: CGPoint(x: j.position.x, y: y)
                )
            }
        }
    }

    private func togglePause() {
        guard countdown == nil else { return }
        if isPaused {
            isPaused = false
            clock.resume(at: CACurrentMediaTime())
            if !isViewOnly && !demoMode && audio.mode == .idle {
                audio.listen()
            }
        } else {
            isPaused = true
            clock.pause(at: CACurrentMediaTime(), pendingBeat: scorer.nextPendingBeat)
        }
    }

    private func applySlice(_ slice: LoopSlice) {
        loopSlice = slice
        let nextTrack: PlayTrack
        switch slice {
        case .full:
            nextTrack = fullTrack
        case .firstTwoBars:
            let upper = min(1, max(0, lesson.barCount - 1))
            let sliced = fullTrack.sliced(bars: 0...upper)
            nextTrack = sliced.notes.isEmpty ? fullTrack : sliced
        case .firstHalf:
            let upper = max(0, lesson.barCount / 2 - 1)
            let sliced = fullTrack.sliced(bars: 0...upper)
            nextTrack = sliced.notes.isEmpty ? fullTrack : sliced
        case .secondHalf:
            let lower = max(0, lesson.barCount / 2)
            let upper = max(lower, lesson.barCount - 1)
            let sliced = fullTrack.sliced(bars: lower...upper)
            nextTrack = sliced.notes.isEmpty ? fullTrack : sliced
        }

        activeTrack = nextTrack
        highwayGroups = HighwayLayout.groups(from: nextTrack)
        sortedChords = nextTrack.chords.values.sorted { $0.beat < $1.beat }
        let distinctBeats = Array(Set(nextTrack.notes.map(\.beat))).sorted()
        let gap = zip(distinctBeats, distinctBeats.dropFirst()).map { $1 - $0 }.min() ?? 1.0
        minGap = max(0.25, gap)
        startRun()
    }

    private func startRun() {
        let token = UUID()
        runToken = token
        runSeed += 1
        // Ensure mic is stopped before countdown voice guidance begins.
        audio.stop()
        showResult = false
        reportedResult = false
        isPaused = false
        countdown = 3
        let initialWaitMode = (uiMode == .easy) ? true : clock.waitMode
        clock.reset()
        clock.waitMode = initialWaitMode
        scorer = PlayAlongScorer(track: activeTrack, speed: clock.speed, waitMode: initialWaitMode)
        particles.removeAll()
        judgements.removeAll()
        easyParticles.removeAll()
        easyJudgements.removeAll()
        laneFlashes.removeAll()
        stringVibrations.removeAll()
        lastTimingOffsetMs = nil
        speedToast = nil

        let introSpeech = TutorScript.playAlongIntro(
            title: lesson.title,
            coaching: lesson.coaching,
            style: lesson.style,
            strokes: bar1Strokes,
            seed: runSeed
        )

        Task {
            VoiceTutor.shared.say(introSpeech, interrupt: true)

            let stepMs = demoMode ? 650 : 750
            for c in [3, 2, 1] {
                guard runToken == token else { return }
                countdown = c
                try? await Task.sleep(for: .milliseconds(stepMs))
            }

            var waitedMs = 0
            while runToken == token && VoiceTutor.shared.isSpeaking && waitedMs < 2_500 {
                try? await Task.sleep(for: .milliseconds(50))
                waitedMs += 50
            }

            guard runToken == token else { return }
            VoiceTutor.shared.stop()
            countdown = nil
            if !demoMode {
                audio.listen()
            }
            clock.start(at: CACurrentMediaTime())
            await runTickLoop(token: token)
        }
    }

    private func runTickLoop(token: UUID) async {
        var demoStep = 0
        let jitters = [-0.02, 0.03, 0.09, -0.01]

        while runToken == token && !showResult {
            let now = CACurrentMediaTime()
            let pendingBeat = scorer.nextPendingBeat
            let beat = clock.currentBeat(at: now, pendingBeat: pendingBeat)
            let songTime = clock.songTime(at: now, pendingBeat: pendingBeat)

            if !isViewOnly && !isPaused {
                let missed = scorer.advance(to: songTime)
                if !missed.isEmpty && !reduceMotion {
                    for note in missed {
                        laneFlashes[note.string] = now
                    }
                }
            }

            if demoMode && !isPaused, let nextNote = scorer.nextPendingNotes.first {
                let targetTime = scorer.songTime(forBeat: nextNote.beat)
                if songTime >= targetTime - 0.01 {
                    let jitter = jitters[demoStep % jitters.count]
                    demoStep += 1
                    handleInput(time: targetTime + jitter, midi: nextNote.midi, isOnset: true, chroma: nil, now: now)
                }
            }

            // Prune expired particles/judgements & string vibrations
            particles.removeAll { now - $0.createdAt >= 0.6 }
            judgements.removeAll { now - $0.createdAt >= 0.7 }
            easyParticles.removeAll { now - $0.createdAt >= 0.6 }
            easyJudgements.removeAll { now - $0.createdAt >= 0.7 }
            stringVibrations = stringVibrations.filter { now - $0.value < 0.35 }

            let ended = !isPaused && (scorer.isFinished || beat > activeTrack.totalBeats + 0.6)
            if ended {
                if autoSpeedUp && scorer.summary.accuracy >= 0.80 && clock.speed < 0.99 {
                    let nextSpeed = clock.speed < 0.65 ? 0.75 : 1.0
                    let toastText = nextSpeed < 0.99 ? "Tăng tốc 75%!" : "100%!"
                    seamlessRestart(speed: nextSpeed, toast: toastText)
                    demoStep = 0
                } else if loopSlice != .full || (autoSpeedUp && clock.speed < 0.99) {
                    seamlessRestart(speed: clock.speed, toast: nil)
                    demoStep = 0
                } else {
                    audio.stop()
                    if !reportedResult {
                        reportedResult = true
                        onFinish(scorer.summary)
                    }
                    showResult = true
                    let summarySpeech = TutorScript.playAlongSummary(
                        accuracy: scorer.summary.accuracy,
                        stars: scorer.summary.stars,
                        seed: runSeed
                    )
                    VoiceTutor.shared.say(summarySpeech, interrupt: true)
                    return
                }
            }

            try? await Task.sleep(for: .milliseconds(35))
        }
    }

    private func seamlessRestart(speed: Double, toast: String?) {
        let now = CACurrentMediaTime()
        clock.speed = speed
        scorer = PlayAlongScorer(track: activeTrack, speed: speed, waitMode: clock.waitMode)
        particles.removeAll()
        judgements.removeAll()
        easyParticles.removeAll()
        easyJudgements.removeAll()
        laneFlashes.removeAll()
        stringVibrations.removeAll()
        lastTimingOffsetMs = nil
        clock.start(at: now)

        if let toast {
            speedToast = toast
            let currentToken = runToken
            Task {
                try? await Task.sleep(for: .seconds(1.8))
                if runToken == currentToken && speedToast == toast {
                    speedToast = nil
                }
            }
        }
    }

    private func handleInput(time: Double, midi: Int?, isOnset: Bool, chroma: [Float]? = nil, now: TimeInterval) {
        guard !isPaused else { return }
        guard let hit = scorer.input(time: time, midi: midi, isOnset: isOnset, chroma: chroma) else { return }
        if let offset = scorer.lastTimingOffsetMs {
            lastTimingOffsetMs = offset
        }
        guard !reduceMotion else { return }

        let hitNotes = activeTrack.notes.filter { hit.hitNoteIDs.contains($0.id) }

        for note in hitNotes {
            stringVibrations[note.string] = now
            let lane = note.string - 1
            let color = Self.laneColors[lane]
            for i in 0..<14 {
                let angle = Double(i) / 14.0 * 2 * .pi + Double.random(in: -0.2...0.2)
                let speed = CGFloat.random(in: 50...150)
                let vx = cos(angle) * speed
                let vy = sin(angle) * speed
                easyParticles.append(PlayAlongParticle(
                    string: note.string,
                    velocity: CGPoint(x: vx, y: vy),
                    color: color,
                    createdAt: now
                ))
                if highwaySize.height > 0 {
                    let headerH: CGFloat = 26
                    let laneH = max(10, (highwaySize.height - headerH) / 6)
                    let hitX = highwaySize.width * 0.22
                    let y = headerH + (CGFloat(lane) + 0.5) * laneH
                    particles.append(HitParticle(
                        origin: CGPoint(x: hitX, y: y),
                        velocity: CGPoint(x: vx, y: vy),
                        color: color,
                        createdAt: now
                    ))
                }
            }
        }

        if let first = hitNotes.first {
            easyJudgements.append(PlayAlongJudgement(
                text: hit.grade == .perfect ? "Tuyệt!" : "Tốt",
                color: hit.grade == .perfect ? GuitarTheme.mint : GuitarTheme.gold,
                string: first.string,
                createdAt: now
            ))
            if highwaySize.height > 0 {
                let headerH: CGFloat = 26
                let laneH = max(10, (highwaySize.height - headerH) / 6)
                let hitX = highwaySize.width * 0.22
                let laneY = headerH + (CGFloat(first.string - 1) + 0.5) * laneH
                let y = first.string == 1 ? laneY + 24 : laneY - 20
                judgements.append(FloatingJudgement(
                    text: hit.grade == .perfect ? "Perfect" : "Tốt",
                    color: hit.grade == .perfect ? GuitarTheme.mint : GuitarTheme.gold,
                    position: CGPoint(x: hitX + 46, y: y),
                    createdAt: now
                ))
            }
        }
    }

    private var resultSheet: some View {
        let summary = scorer.summary
        return VStack(spacing: 18) {
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { i in
                    Image(systemName: i < summary.stars ? "star.fill" : "star")
                        .font(.system(size: 34))
                        .foregroundStyle(i < summary.stars ? GuitarTheme.gold : GuitarTheme.muted.opacity(0.4))
                }
            }

            Text("\(Int((summary.accuracy * 100).rounded()))%")
                .font(.system(size: 52, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(GuitarTheme.mint)

            if summary.perfect + summary.good > 0 {
                RhythmSummaryBadge(meanOffsetMs: summary.meanOffsetMs)
            }

            HStack(spacing: 16) {
                statPill("Perfect", value: summary.perfect, color: GuitarTheme.mint)
                statPill("Tốt", value: summary.good, color: GuitarTheme.gold)
                statPill("Lỡ", value: summary.miss, color: GuitarTheme.pink)
            }

            HStack(spacing: 12) {
                Button("Lại") {
                    VoiceTutor.shared.stop()
                    startRun()
                }
                .buttonStyle(GuitarButtonStyle(primary: false))

                Button("Xong") {
                    showResult = false
                    closePlayAlong()
                }
                .buttonStyle(GuitarButtonStyle(primary: true))
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func closePlayAlong() {
        runToken = UUID()
        VoiceTutor.shared.stop()
        audio.stop()
        if let onClose { onClose() } else { dismiss() }
    }

    private func statPill(_ label: String, value: Int, color: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(value)")
                .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.caption.weight(.bold))
                .foregroundStyle(GuitarTheme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct EasyPlayAlongResultSheet: View {
    let summary: PlayAlongResult
    let reduceMotion: Bool
    let onReplay: () -> Void
    let onDone: () -> Void

    @State private var revealedStars = 0

    var body: some View {
        VStack(spacing: 26) {
            HStack(spacing: 16) {
                ForEach(0..<3, id: \.self) { index in
                    let lit = index < summary.stars && index < revealedStars
                    Image(systemName: index < summary.stars ? "star.fill" : "star")
                        .font(.system(size: 52, weight: .bold))
                        .foregroundStyle(lit ? GuitarTheme.gold : GuitarTheme.muted.opacity(0.35))
                        .scaleEffect(lit ? 1.0 : (index < summary.stars ? 0.55 : 1.0))
                        .animation(
                            reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.58).delay(Double(index) * 0.14),
                            value: revealedStars
                        )
                }
            }

            Text("\(Int((summary.accuracy * 100).rounded()))%")
                .font(.system(size: 64, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(GuitarTheme.mint)

            if summary.perfect + summary.good > 0 {
                RhythmSummaryBadge(meanOffsetMs: summary.meanOffsetMs)
            }

            HStack(spacing: 14) {
                Button(action: onReplay) {
                    Label("Lại", systemImage: "arrow.counterclockwise")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(GuitarButtonStyle(primary: false))

                Button(action: onDone) {
                    Label("Xong", systemImage: "checkmark")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 52)
                }
                .buttonStyle(GuitarButtonStyle(primary: true))
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear {
            if reduceMotion {
                revealedStars = summary.stars
            } else {
                revealedStars = 0
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                    revealedStars = summary.stars
                }
            }
        }
    }
}

private struct TimingMeterPill: View {
    let offsetMs: Double

    private var clampedFraction: CGFloat {
        let clamped = max(-150, min(150, offsetMs))
        return CGFloat((clamped + 150) / 300)
    }

    private var dotColor: Color {
        let absMs = abs(offsetMs)
        if absMs < 45 { return GuitarTheme.mint }
        if absMs < 95 { return GuitarTheme.gold }
        return GuitarTheme.pink
    }

    var body: some View {
        HStack(spacing: 5) {
            Text("Sớm")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(GuitarTheme.muted)
            GeometryReader { proxy in
                let trackW = max(20, proxy.size.width)
                let midY = proxy.size.height * 0.5
                let dotX = clampedFraction * (trackW - 8) + 4
                ZStack {
                    Capsule()
                        .fill(Color.white.opacity(0.20))
                        .frame(width: trackW, height: 3)
                        .position(x: trackW * 0.5, y: midY)
                    Rectangle()
                        .fill(Color.white.opacity(0.45))
                        .frame(width: 1.5, height: 8)
                        .position(x: trackW * 0.5, y: midY)
                    Circle()
                        .fill(dotColor)
                        .frame(width: 8, height: 8)
                        .position(x: dotX, y: midY)
                }
            }
            .frame(width: 48, height: 12)
            Text("Trễ")
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(GuitarTheme.muted)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(GuitarTheme.surface.opacity(0.92), in: Capsule())
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
    }
}

private struct RhythmSummaryBadge: View {
    let meanOffsetMs: Double

    private var label: String {
        let rounded = Int(abs(meanOffsetMs).rounded())
        if abs(meanOffsetMs) < 35 {
            return "Nhịp chuẩn ±\(rounded) ms"
        } else if meanOffsetMs < 0 {
            return "Hơi sớm (-\(rounded) ms)"
        } else {
            return "Hơi trễ (+\(rounded) ms)"
        }
    }

    private var tint: Color {
        if abs(meanOffsetMs) < 35 { return GuitarTheme.mint }
        return meanOffsetMs < 0 ? GuitarTheme.gold : GuitarTheme.pink
    }

    private var icon: String {
        if abs(meanOffsetMs) < 35 { return "metronome.fill" }
        return meanOffsetMs < 0 ? "hare.fill" : "tortoise.fill"
    }

    var body: some View {
        Label(label, systemImage: icon)
            .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
            .foregroundStyle(tint)
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
            .background(tint.opacity(0.16), in: Capsule())
    }
}
