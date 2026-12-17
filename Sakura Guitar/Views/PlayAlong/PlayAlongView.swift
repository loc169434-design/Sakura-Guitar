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
    @ObservationIgnored private var clampedPendingBeat: Double?

    init(tempo: Int, speed: Double = 1.0, waitMode: Bool = false) {
        self.tempo = tempo
        self.speed = speed
        self.waitMode = waitMode
    }

    var isWaitingOnPendingBeat: Bool {
        waitMode && clampedPendingBeat != nil
    }

    func isWaiting(on pendingBeat: Double?) -> Bool {
        guard waitMode, let pendingBeat, let clamped = clampedPendingBeat else { return false }
        return abs(clamped - pendingBeat) <= 1e-6
    }

    func start(at now: TimeInterval) {
        accumulatedBeats = 0
        lastAnchorTime = now
        clampedPendingBeat = nil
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
        clampedPendingBeat = nil
        isRunning = false
    }

    func setSpeed(_ newSpeed: Double, at now: TimeInterval, pendingBeat: Double?) {
        accumulatedBeats = currentBeat(at: now, pendingBeat: pendingBeat)
        lastAnchorTime = now
        speed = newSpeed
    }

    func setWaitMode(_ enabled: Bool, at now: TimeInterval, pendingBeat: Double?) {
        let beat = currentBeat(at: now, pendingBeat: pendingBeat)
        accumulatedBeats = beat
        lastAnchorTime = now
        waitMode = enabled
        if !enabled {
            clampedPendingBeat = nil
        }
    }

    func currentBeat(at now: TimeInterval, pendingBeat: Double?) -> Double {
        guard isRunning else { return accumulatedBeats }
        if !waitMode || pendingBeat == nil {
            clampedPendingBeat = nil
        } else if let clamped = clampedPendingBeat, let pendingBeat, abs(clamped - pendingBeat) > 1e-6 {
            clampedPendingBeat = nil
        }

        if waitMode, let pendingBeat, let clamped = clampedPendingBeat, abs(clamped - pendingBeat) <= 1e-6 {
            accumulatedBeats = pendingBeat
            if now > lastAnchorTime {
                lastAnchorTime = now
            }
            return pendingBeat
        }

        let raw = accumulatedBeats + (now - lastAnchorTime) * (Double(tempo) * speed / 60.0)
        if waitMode, let pendingBeat, raw >= pendingBeat {
            accumulatedBeats = pendingBeat
            lastAnchorTime = max(lastAnchorTime, now)
            clampedPendingBeat = pendingBeat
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
        case .full: String(localized: "Cả bài")
        case .firstTwoBars: String(localized: "2 ô đầu")
        case .firstHalf: String(localized: "Nửa đầu")
        case .secondHalf: String(localized: "Nửa sau")
        }
    }

    var shortLabel: String {
        switch self {
        case .full: String(localized: "Cả bài")
        case .firstTwoBars: String(localized: "2 ô")
        case .firstHalf: String(localized: "1/2 đầu")
        case .secondHalf: String(localized: "1/2 sau")
        }
    }
}

private struct RecordedPlayMistake: Identifiable, Equatable {
    let barIndex: Int
    let chordName: String?
    let diagnosis: TutorDiagnosis
    var count: Int

    var id: String {
        "\(barIndex)-\(diagnosis.kind.rawValue)-\(diagnosis.problemString ?? 0)"
    }

    var chipTitle: String {
        let base = "Ô nhịp \(barIndex + 1) · \(diagnosis.badgeText)"
        if let chordName, !chordName.isEmpty, !diagnosis.badgeText.contains(chordName) {
            return "\(base) (\(chordName))"
        }
        return base
    }
}

struct PlayAlongView: View {
    let lesson: GuitarLesson
    let audio: GuitarAudio
    let chords: [ChordShape]
    let onFinish: (PlayAlongResult) -> Void
    var onClose: (() -> Void)? = nil

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(GuitarUIMode.storageKey) private var uiMode: GuitarUIMode = .easy

    private let fullTrack: PlayTrack
    private let bar1Strokes: [String]
    @State private var loopSlice: LoopSlice = .full
    @State private var isGuidedPhraseMode: Bool
    @State private var guidedPhraseIndex: Int = 0
    @State private var customLoopBars: ClosedRange<Int>? = nil
    @State private var activeSliceStartBar: Int = 0
    @State private var autoSpeedUp: Bool = false
    @State private var activeTrack: PlayTrack
    @State private var highwayGroups: [HighwayGroup]
    @State private var sortedChords: [PlayChordGroup]
    @State private var minGap: Double
    @State private var clock: PlayClock
    @State private var scorer: PlayAlongScorer
    @State private var countdown: Int? = 3
    @State private var isPaused = false
    @State private var interruptedCountdown = false
    @State private var attemptGate = AttemptGate()
    @State private var unclearUntil: TimeInterval = 0
    @State private var particles: [HitParticle] = []
    @State private var judgements: [FloatingJudgement] = []
    @State private var easyParticles: [PlayAlongParticle] = []
    @State private var easyJudgements: [PlayAlongJudgement] = []
    @State private var laneFlashes: [Int: TimeInterval] = [:]
    @State private var stringVibrations: [Int: TimeInterval] = [:]
    @State private var problemStringFlash: (string: Int, expiresAt: TimeInterval)? = nil
    @State private var activeDiagnosis: (diagnosis: TutorDiagnosis, expiresAt: TimeInterval)? = nil
    @State private var recordedMistakes: [RecordedPlayMistake] = []
    @State private var mistakeRepeatCounts: [String: Int] = [:]
    @State private var pendingVoiceCoachingHint: String? = nil
    @State private var lastVoiceHintAt: TimeInterval = 0
    @State private var lastDiagnosisEvalAt: TimeInterval = 0
    @State private var lastMistakeHapticAt: TimeInterval = 0
    @State private var waitingBeatStuckSince: (beat: Double, since: TimeInterval)? = nil
    @State private var customIntroOverride: String? = nil
    @State private var isDebugSimulatedDiagnosis: Bool = false
    @State private var lastTimingOffsetMs: Double?
    @State private var activeStrumFeedback: (matched: Bool, updatedAt: TimeInterval)?
    @State private var viewOnlyGroupIndex: Int = 0
    @State private var speedToast: String?
    @State private var highwaySize: CGSize = .zero
    @State private var showResult = false
    @State private var reportedResult = false
    @State private var runToken = UUID()
    @State private var runSeed = 0
    @State private var demoMode: Bool
    @AppStorage("playalong.showHand3D") private var showLiveHand3D: Bool = true
    @AppStorage("guitar.capoFret") private var capoFret: Int = 0
    @AppStorage("guitar.referenceA4") private var referenceA4: Int = 440

    private static let laneColors: [Color] = [
        GuitarTheme.color(0x66C242), // Green
        GuitarTheme.color(0x2294E6), // Sky Blue
        GuitarTheme.color(0xF59322), // Tangerine
        GuitarTheme.color(0x9B51E0), // Berry
        GuitarTheme.color(0xF24E6E), // Coral
        GuitarTheme.color(0xEAB308), // Gold
    ]

    init(
        lesson: GuitarLesson,
        audio: GuitarAudio,
        chords: [ChordShape],
        onFinish: @escaping (PlayAlongResult) -> Void,
        onClose: (() -> Void)? = nil
    ) {
        self.init(
            lesson: lesson,
            audio: audio,
            chords: chords,
            initialGuidedPhraseMode: nil,
            onFinish: onFinish,
            onClose: onClose
        )
    }

    init(
        lesson: GuitarLesson,
        audio: GuitarAudio,
        chords: [ChordShape],
        initialGuidedPhraseMode: Bool?,
        onFinish: @escaping (PlayAlongResult) -> Void,
        onClose: (() -> Void)? = nil
    ) {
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

        let launchGuidedOnce = UserDefaults.standard.bool(forKey: "playalong.launchGuidedOnce")
        if launchGuidedOnce {
            UserDefaults.standard.set(false, forKey: "playalong.launchGuidedOnce")
        }
        let startGuided = (initialGuidedPhraseMode ?? launchGuidedOnce) && lesson.barCount >= 2
        _isGuidedPhraseMode = State(initialValue: startGuided)

        let initialTrack: PlayTrack
        if startGuided {
            let upper = min(1, max(0, lesson.barCount - 1))
            let sliced = builtTrack.sliced(bars: 0...upper)
            initialTrack = sliced.notes.isEmpty ? builtTrack : sliced
        } else {
            initialTrack = builtTrack
        }

        _activeTrack = State(initialValue: initialTrack)
        _highwayGroups = State(initialValue: HighwayLayout.groups(from: initialTrack))
        _sortedChords = State(initialValue: initialTrack.chords.values.sorted { $0.beat < $1.beat })
        let distinctBeats = Array(Set(initialTrack.notes.map(\.beat))).sorted()
        let gap = zip(distinctBeats, distinctBeats.dropFirst()).map { $1 - $0 }.min() ?? 1.0
        _minGap = State(initialValue: max(0.25, gap))
        let initialSpeed = startGuided ? 0.75 : 1.0
        _clock = State(initialValue: PlayClock(tempo: lesson.tempo, speed: initialSpeed, waitMode: startGuided))
        _scorer = State(initialValue: PlayAlongScorer(track: initialTrack, speed: initialSpeed, waitMode: startGuided))
        #if DEBUG
        _demoMode = State(initialValue: UserDefaults.standard.bool(forKey: "demoHits"))
        #else
        _demoMode = State(initialValue: false)
        #endif
    }

    private var isViewOnly: Bool {
        !demoMode && !isDebugSimulatedDiagnosis && (audio.permissionDenied || (audio.mode == .idle && audio.error != nil))
    }

    private var guidedPhraseCount: Int {
        max(1, Int(ceil(Double(max(1, lesson.barCount)) / 2.0)))
    }

    private func phraseBarRange(for index: Int) -> ClosedRange<Int> {
        let maxBar = max(0, lesson.barCount - 1)
        let lower = min(maxBar, max(0, index * 2))
        let upper = min(maxBar, lower + 1)
        return lower...upper
    }

    private var topRecordedMistakes: [RecordedPlayMistake] {
        recordedMistakes
            .sorted { lhs, rhs in
                if lhs.count != rhs.count { return lhs.count > rhs.count }
                return lhs.barIndex < rhs.barIndex
            }
            .prefix(2)
            .map { $0 }
    }

    private var weakestMistakeBarRange: ClosedRange<Int>? {
        guard !recordedMistakes.isEmpty else { return nil }
        var countsByBar: [Int: Int] = [:]
        for item in recordedMistakes {
            countsByBar[item.barIndex, default: 0] += item.count
        }
        guard let worstBar = countsByBar.max(by: { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value < rhs.value }
            return lhs.key > rhs.key
        })?.key else {
            return nil
        }
        let maxBar = max(0, lesson.barCount - 1)
        let clamped = min(maxBar, max(0, worstBar))
        if maxBar <= 1 {
            return 0...maxBar
        }
        if clamped + 1 <= maxBar {
            return clamped...(clamped + 1)
        }
        return max(0, clamped - 1)...clamped
    }

    private var effectivePendingBeat: Double? {
        isViewOnly ? nil : scorer.nextPendingBeat
    }

    var body: some View {
        GeometryReader { proxy in
            let isLandscape = proxy.size.width > proxy.size.height
            let isCompactHeight = proxy.size.height < 520

            if uiMode == .easy {
                ZStack {
                    highway3DView
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .ignoresSafeArea()

                    if let active = activeDiagnosis, !showResult {
                        liveTutorFloatingPill(diagnosis: active.diagnosis, isCompactHeight: isCompactHeight)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .padding(.top, isCompactHeight ? 48 : 58)
                            .padding(.horizontal, 16)
                            .allowsHitTesting(false)
                    }

                    VStack(spacing: 0) {
                        VStack(alignment: .trailing, spacing: 6) {
                            easyTopBar(compactWidth: isCompactHeight || proxy.size.width < 680)
                            easyStatusBadges
                                .padding(.trailing, 14)
                        }
                        .frame(width: proxy.size.width, alignment: .topTrailing)

                        Spacer(minLength: 4)

                        if showLiveHand3D, !showResult {
                            HStack {
                                Spacer()
                                liveHand3DPiPCard(isCompactHeight: isCompactHeight, containerWidth: proxy.size.width)
                            }
                            .padding(.horizontal, 14)
                            .padding(.bottom, 6)
                        }

                        bottomSimplyDock(isCompactHeight: isCompactHeight)
                            .padding(.horizontal, 14)
                            .padding(.bottom, isCompactHeight ? 6 : 12)
                    }
                }
            } else {
                VStack(spacing: isCompactHeight ? 6 : 10) {
                    topBar

                    if isLandscape {
                        HStack(spacing: 12) {
                            highwayView(isCompactHeight: isCompactHeight)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            bottomPanel(isCompactHeight: isCompactHeight)
                                .frame(width: min(330, proxy.size.width * 0.34))
                        }
                        .padding(.horizontal, 14)
                        .padding(.bottom, isCompactHeight ? 6 : 12)
                    } else {
                        highwayView(isCompactHeight: isCompactHeight)
                            .frame(maxHeight: .infinity)
                            .padding(.horizontal, 16)
                        bottomPanel(isCompactHeight: isCompactHeight)
                            .padding(.horizontal, 16)
                            .padding(.bottom, 8)
                    }
                }
            }
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(
            (uiMode == .easy ? GuitarTheme.meadowBottom : GuitarTheme.background)
                .ignoresSafeArea()
        )
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            VoiceTutor.shared.bind(audio: audio)
            startRun()
        }
        .onDisappear {
            runToken = UUID()
            attemptGate.invalidate()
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
                    if !isViewOnly && !demoMode && audio.mode == .idle {
                        audio.listen()
                    }
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                suspendCapture()
            }
        }
        .onChange(of: audio.mode) { _, mode in
            if mode == .idle && attemptGate.isActive && !demoMode && !isPaused {
                suspendCapture()
            }
        }
        .onChange(of: audio.analysisFrame) { _, frame in
            guard countdown == nil, !isPaused, !isViewOnly, !demoMode,
                  let frame,
                  CACurrentMediaTime() - frame.captureTime <= AttemptGate.maximumEvidenceDelay,
                  attemptGate.canEvaluate(sessionID: frame.sessionId, attackID: frame.attackId,
                                          attackTime: frame.attackTime, captureTime: frame.captureTime,
                                          discontinuity: frame.discontinuity),
                  let attackTime = frame.attackTime, let attackID = frame.attackId else { return }
            let now = CACurrentMediaTime()
            let pendingBeat = effectivePendingBeat
            let songTime: Double
            if let pendingBeat, clock.isWaiting(on: pendingBeat) {
                songTime = scorer.songTime(forBeat: pendingBeat)
            } else {
                songTime = clock.songTime(at: attackTime, pendingBeat: pendingBeat)
            }
            let midi = frame.reading.map { Pitch.midi($0.frequency, reference: frame.referenceA4) }
            let priorCount = scorer.results.count
            handleInput(time: songTime, midi: midi, isOnset: true, chroma: frame.chroma?.bins,
                        strumDirection: StrumDirection.fromStroke(frame.chroma?.detectedStroke), now: now)
            if scorer.results.count > priorCount {
                attemptGate.consume(attackID: attackID)
                unclearUntil = 0
            } else if frame.captureTime - attackTime >= 0.18 {
                unclearUntil = now + 1.2
            }
        }
        .onChange(of: capoFret) { _, newValue in
            scorer.capoFret = newValue
        }
        .sheet(isPresented: $showResult, onDismiss: {
            if countdown == nil {
                VoiceTutor.shared.stop()
            }
        }) {
            if uiMode == .easy {
                EasyPlayAlongResultSheet(
                    summary: scorer.summary,
                    topMistakes: topRecordedMistakes,
                    weakestBarRange: weakestMistakeBarRange,
                    reduceMotion: reduceMotion,
                    onDrillMistakes: weakestMistakeBarRange.map { range in
                        { startMistakeDrill(bars: range) }
                    },
                    onReplay: {
                        VoiceTutor.shared.stop()
                        startRun()
                    },
                    onDone: {
                        showResult = false
                        closePlayAlong()
                    }
                )
                .presentationDetents([.medium, .large])
            } else {
                resultSheet
                    .presentationDetents([.medium, .large])
            }
        }
    }

    private func liveTutorFloatingPill(diagnosis: TutorDiagnosis, isCompactHeight: Bool) -> some View {
        HStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(GuitarTheme.roseSoft)
                    .frame(width: isCompactHeight ? 22 : 24, height: isCompactHeight ? 22 : 24)
                SakuraIcon(.targetFront, size: isCompactHeight ? 12.5 : 13.5, color: GuitarTheme.pink)
            }

            Text(diagnosis.badgeText)
                .font(.system(isCompactHeight ? .caption : .subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
                .lineLimit(1)
        }
        .padding(.leading, 7)
        .padding(.trailing, 13)
        .padding(.vertical, isCompactHeight ? 5 : 6.5)
        .background(GuitarTheme.surface.opacity(0.97), in: Capsule())
        .overlay(
            Capsule().stroke(GuitarTheme.pink.opacity(0.72), lineWidth: 1.5)
        )
        .shadow(color: Color.black.opacity(0.11), radius: 10, x: 0, y: 3)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Gia sư nhắc: \(diagnosis.badgeText)")
    }

    private func guidedModeSegmentedPill(compact: Bool) -> some View {
        let isGuided = isGuidedPhraseMode
        let isFull = !isGuidedPhraseMode && customLoopBars == nil && loopSlice == .full
        return HStack(spacing: 2) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                setGuidedPhraseMode(true)
            } label: {
                HStack(spacing: 4) {
                    if !compact {
                        SakuraIcon(
                            .targetFront,
                            size: 12.5,
                            color: isGuided ? .white : GuitarTheme.chipInactiveText
                        )
                    }
                Text(String(localized: "Từng câu"))
                        .font(.system(compact ? .caption2 : .caption, design: .rounded, weight: isGuided ? .bold : .semibold))
                        .foregroundStyle(isGuided ? .white : GuitarTheme.chipInactiveText)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, compact ? 8.5 : 11)
                .frame(height: 28)
                .background {
                    if isGuided {
                        Capsule()
                            .fill(GuitarTheme.chipActive)
                            .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                    }
                }
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hướng dẫn từng câu 2 ô nhịp")
            .accessibilityAddTraits(isGuided ? .isSelected : [])

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                setGuidedPhraseMode(false)
            } label: {
                Text(String(localized: "Cả bài"))
                    .font(.system(compact ? .caption2 : .caption, design: .rounded, weight: isFull ? .bold : .semibold))
                    .foregroundStyle(isFull ? .white : GuitarTheme.chipInactiveText)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, compact ? 8.5 : 11)
                    .frame(height: 28)
                    .background {
                        if isFull {
                            Capsule()
                                .fill(GuitarTheme.chipActive)
                                .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                        }
                    }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Chơi cả bài")
            .accessibilityAddTraits(isFull ? .isSelected : [])
        }
        .padding(3)
        .background(GuitarTheme.surface.opacity(0.96), in: Capsule())
        .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.035), radius: 6, x: 0, y: 2)
        .frame(minHeight: 44)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func easyTopBar(compactWidth: Bool) -> some View {
        HStack(spacing: compactWidth ? 5 : 8) {
            GuitarBackButton {
                closePlayAlong()
            }

            if lesson.barCount >= 2 {
                guidedModeSegmentedPill(compact: compactWidth)
            }

            Spacer(minLength: 4)

            if isViewOnly {
                Button {
                    toggleDemoMode()
                } label: {
                    SakuraIcon(.micOff, size: compactWidth ? 15 : 16, color: GuitarTheme.gold)
                        .frame(width: 38, height: 38)
                        .guitarHairlinePill()
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Chưa có micro — chạm để xem mẫu tự chơi")
            }

            loopMenu(compact: compactWidth)

            capoMenuButton(compact: compactWidth)

            hand3DToggleButton(compact: compactWidth)

            Button {
                let nextSpeed: Double = clock.speed == 1.0 ? 0.5 : (clock.speed == 0.5 ? 0.75 : 1.0)
                clock.setSpeed(nextSpeed, at: CACurrentMediaTime(), pendingBeat: effectivePendingBeat)
                scorer.speed = nextSpeed
            } label: {
                HStack(spacing: 5) {
                    SakuraIcon(.speed, size: 15, color: clock.speed < 1.0 ? GuitarTheme.gold : GuitarTheme.ink)
                    Text("\(Int((clock.speed * 100).rounded()))%")
                        .monospacedDigit()
                }
                .font(.system(compactWidth ? .caption : .subheadline, design: .rounded, weight: .semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(clock.speed < 1.0 ? GuitarTheme.gold : GuitarTheme.ink)
                .padding(.horizontal, compactWidth ? 10 : 12)
                .frame(height: 36)
                .guitarHairlinePill(
                    fill: clock.speed < 1.0 ? GuitarTheme.amberSoft : GuitarTheme.surface,
                    border: clock.speed < 1.0 ? GuitarTheme.starGold : GuitarTheme.border
                )
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("Tốc độ")

            Button {
                toggleWaitMode()
            } label: {
                let active = clock.waitMode && !isViewOnly
                Text(active ? String(localized: "Chờ") : String(localized: "Nhịp"))
                    .font(.system(compactWidth ? .caption : .subheadline, design: .rounded, weight: active ? .bold : .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(active ? .white : GuitarTheme.ink)
                    .padding(.horizontal, compactWidth ? 11 : 13)
                    .frame(height: 36)
                    .guitarHairlinePill(
                        fill: active ? GuitarTheme.chipActive : GuitarTheme.surface,
                        border: active ? GuitarTheme.chipActive : GuitarTheme.border
                    )
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel(clock.waitMode ? "Chế độ chờ nốt" : "Chế độ theo nhịp")

            EasyModeToggleButton()
        }
        .padding(.horizontal, 14)
        .padding(.top, compactWidth ? 4 : 8)
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            GuitarBackButton {
                closePlayAlong()
            }

            Text(lesson.title)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(minWidth: 0, alignment: .leading)

            if lesson.barCount >= 2 {
                guidedModeSegmentedPill(compact: true)
            }

            Spacer(minLength: 4)

            Button {
                togglePause()
            } label: {
                SakuraIcon(isPaused ? .play : .pause, size: 15, color: isPaused ? .white : GuitarTheme.ink)
                    .frame(width: 40, height: 36)
                    .guitarHairlinePill(
                        fill: isPaused ? GuitarTheme.primary : GuitarTheme.surface,
                        border: isPaused ? GuitarTheme.primary : GuitarTheme.border
                    )
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .disabled(countdown != nil)
            .opacity(countdown != nil ? 0.45 : 1)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel(isPaused ? "Tiếp tục" : "Tạm dừng")

            loopMenu(compact: true)

            capoMenuButton(compact: true)

            hand3DToggleButton(compact: true)

            Button {
                let nextSpeed: Double = clock.speed == 1.0 ? 0.5 : (clock.speed == 0.5 ? 0.75 : 1.0)
                clock.setSpeed(nextSpeed, at: CACurrentMediaTime(), pendingBeat: effectivePendingBeat)
                scorer.speed = nextSpeed
            } label: {
                HStack(spacing: 4) {
                    SakuraIcon(.speed, size: 14, color: clock.speed < 1.0 ? GuitarTheme.gold : GuitarTheme.ink)
                    Text("\(Int((clock.speed * 100).rounded()))%")
                        .monospacedDigit()
                }
                .font(.system(.caption, design: .rounded, weight: .semibold))
                .foregroundStyle(clock.speed < 1.0 ? GuitarTheme.gold : GuitarTheme.ink)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 10)
                .frame(height: 36)
                .guitarHairlinePill(
                    fill: clock.speed < 1.0 ? GuitarTheme.amberSoft : GuitarTheme.surface,
                    border: clock.speed < 1.0 ? GuitarTheme.starGold : GuitarTheme.border
                )
                .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("Tốc độ")

            Button {
                toggleWaitMode()
            } label: {
                let active = clock.waitMode && !isViewOnly
                Text(active ? String(localized: "Chờ") : String(localized: "Nhịp"))
                    .font(.system(.caption, design: .rounded, weight: active ? .bold : .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(active ? .white : GuitarTheme.ink)
                    .padding(.horizontal, 10)
                    .frame(height: 36)
                    .guitarHairlinePill(
                        fill: active ? GuitarTheme.chipActive : GuitarTheme.surface,
                        border: active ? GuitarTheme.chipActive : GuitarTheme.border
                    )
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("Chế độ")

            if isViewOnly {
                Button {
                    retryCapture()
                } label: {
                    Text("Thử lại micro")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                }
                .buttonStyle(.plain)
                Text("Xem")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundStyle(GuitarTheme.gold)
                    .padding(.horizontal, 8)
                    .frame(minHeight: 40)
                    .background(GuitarTheme.surface, in: Capsule())
                    .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1.5))
                    .fixedSize(horizontal: true, vertical: false)
            } else if unclearUntil > CACurrentMediaTime() {
                Text("Chưa nghe rõ")
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.gold)
            } else {
                Circle()
                    .fill((audio.mode == .listening || demoMode) ? GuitarTheme.primary : GuitarTheme.muted.opacity(0.45))
                    .frame(width: 10, height: 10)
                    .padding(.horizontal, 2)
                    .accessibilityLabel((audio.mode == .listening || demoMode) ? "Đang nghe" : "Micro tắt")
            }

            EasyModeToggleButton()
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }

    private func loopMenu(compact: Bool) -> some View {
        let isActive = loopSlice != .full || autoSpeedUp || demoMode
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

            Section("Chế độ tập") {
                Button {
                    toggleWaitMode()
                } label: {
                    Label(
                        "Chờ nốt (đợi gảy đúng)",
                        systemImage: clock.waitMode ? "checkmark.circle.fill" : "hourglass"
                    )
                }

                Button {
                    toggleDemoMode()
                } label: {
                    Label(
                        "Xem mẫu tự chơi",
                        systemImage: demoMode ? "checkmark.circle.fill" : "play.tv"
                    )
                }

                Button {
                    autoSpeedUp.toggle()
                    if autoSpeedUp && clock.speed >= 0.99 {
                        clock.setSpeed(0.5, at: CACurrentMediaTime(), pendingBeat: effectivePendingBeat)
                        scorer.speed = 0.5
                    }
                } label: {
                    Label(
                        "Tự tăng tốc (50% → 75% → 100%)",
                        systemImage: autoSpeedUp ? "checkmark.circle.fill" : "speedometer"
                    )
                }
            }
        } label: {
            HStack(spacing: 5) {
                SakuraIcon(demoMode ? .play : .refresh, size: 14, color: isActive ? .white : GuitarTheme.ink)
                if demoMode && loopSlice == .full {
                    Text("Mẫu")
                } else if !compact || loopSlice != .full {
                    Text(loopSlice == .full ? "Lặp" : loopSlice.shortLabel)
                }
            }
            .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: isActive ? .bold : .semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(isActive ? .white : GuitarTheme.ink)
            .padding(.horizontal, compact ? 10 : 12)
            .frame(height: 36)
            .guitarHairlinePill(
                fill: isActive ? GuitarTheme.chipActive : GuitarTheme.surface,
                border: isActive ? GuitarTheme.chipActive : GuitarTheme.border
            )
            .frame(minWidth: 44, minHeight: 44)
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Lặp đoạn")
    }

    @ViewBuilder
    private var easyStatusBadges: some View {
        VStack(alignment: .trailing, spacing: 6) {
            if isGuidedPhraseMode && guidedPhraseCount > 1 && !showResult {
                let range = phraseBarRange(for: guidedPhraseIndex)
                let barLabel = range.lowerBound == range.upperBound
                    ? "Ô \(range.lowerBound + 1)"
                    : "Ô \(range.lowerBound + 1)–\(range.upperBound + 1)"
                HStack(spacing: 5) {
                    SakuraIcon(.targetFront, size: 12, color: GuitarTheme.primary)
                    Text("Câu \(guidedPhraseIndex + 1)/\(guidedPhraseCount) · \(barLabel)")
                        .monospacedDigit()
                }
                .font(.system(.caption2, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(GuitarTheme.surface.opacity(0.96), in: Capsule())
                .overlay(Capsule().stroke(GuitarTheme.primary.opacity(0.55), lineWidth: 1))
            } else if let customBars = customLoopBars, !showResult {
                let barLabel = customBars.lowerBound == customBars.upperBound
                    ? "Ô \(customBars.lowerBound + 1)"
                    : "Ô \(customBars.lowerBound + 1)–\(customBars.upperBound + 1)"
                HStack(spacing: 5) {
                    SakuraIcon(.refresh, size: 12, color: GuitarTheme.pink)
                    Text("Sửa \(barLabel)")
                        .monospacedDigit()
                }
                .font(.system(.caption2, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(GuitarTheme.surface.opacity(0.96), in: Capsule())
                .overlay(Capsule().stroke(GuitarTheme.pink.opacity(0.55), lineWidth: 1))
            }

            if let toast = speedToast {
                HStack(spacing: 5) {
                    SakuraIcon(.speed, size: 13, color: .white)
                    Text(toast)
                }
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.onMint)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(GuitarTheme.primary, in: Capsule())
                .transition(.opacity)
            }

            if scorer.combo >= 5 && !showResult {
                comboPill
            }

            if let strumOk = activeStrumFeedback?.matched, !showResult {
                HStack(spacing: 5) {
                    if strumOk {
                        SakuraIcon(.check, size: 12, color: .white)
                    }
                Text(strumOk ? String(localized: "Đúng chiều quạt") : String(localized: "Ngược chiều quạt"))
                }
                .font(.system(.caption2, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(strumOk ? GuitarTheme.primary : GuitarTheme.warning, in: Capsule())
            }

            if let offsetMs = lastTimingOffsetMs, !showResult {
                TimingMeterPill(offsetMs: offsetMs)
            }
        }
    }

    private func capoMenuButton(compact: Bool) -> some View {
        Menu {
            Button {
                capoFret = 0
            } label: {
                Label("Không kẹp Capo (Phím 0)", systemImage: capoFret == 0 ? "checkmark" : "guitars")
            }
            ForEach(1...7, id: \.self) { fret in
                Button {
                    capoFret = fret
                } label: {
                    Label("Capo Phím \(fret) (+\(fret) bán âm)", systemImage: capoFret == fret ? "checkmark" : "paperclip")
                }
            }
        } label: {
            HStack(spacing: 5) {
                SakuraIcon(.capo, size: 14, color: capoFret > 0 ? GuitarTheme.gold : GuitarTheme.ink)
                if capoFret > 0 {
                    Text("C\(capoFret)")
                        .monospacedDigit()
                } else if !compact {
                    Text("Capo")
                }
            }
            .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: .semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(capoFret > 0 ? GuitarTheme.gold : GuitarTheme.ink)
            .padding(.horizontal, compact ? 9 : 11)
            .frame(height: 36)
            .guitarHairlinePill(
                fill: capoFret > 0 ? GuitarTheme.amberSoft : GuitarTheme.surface,
                border: capoFret > 0 ? GuitarTheme.starGold : GuitarTheme.border
            )
            .frame(minWidth: 44, minHeight: 44)
        }
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(capoFret > 0 ? "Capo phím \(capoFret)" : "Kẹp Capo")
    }

    private func hand3DToggleButton(compact: Bool) -> some View {
        Button {
            showLiveHand3D.toggle()
        } label: {
            HStack(spacing: 5) {
                SakuraIcon(.hand3d, size: 15, color: showLiveHand3D ? .white : GuitarTheme.ink)
                if !compact {
                    Text("Tay 3D")
                }
            }
            .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: showLiveHand3D ? .bold : .semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(showLiveHand3D ? .white : GuitarTheme.ink)
            .padding(.horizontal, compact ? 9 : 11)
            .frame(height: 36)
            .guitarHairlinePill(
                fill: showLiveHand3D ? GuitarTheme.chipActive : GuitarTheme.surface,
                border: showLiveHand3D ? GuitarTheme.chipActive : GuitarTheme.border
            )
            .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(showLiveHand3D ? "Ẩn tay 3D dẫn đường" : "Hiện tay 3D dẫn đường")
    }

    private var activeGuideNotes: [PlayNote] {
        if isViewOnly, !highwayGroups.isEmpty {
            let clamped = min(highwayGroups.count - 1, max(0, viewOnlyGroupIndex))
            let ids = Set(highwayGroups[clamped].noteIDs)
            return activeTrack.notes.filter { ids.contains($0.id) }
        }
        return scorer.nextPendingNotes
    }

    private var livePendingHandPose: Hand3DPose {
        let pending = activeGuideNotes
        if let chordName = pending.first?.chordID.flatMap({ activeTrack.chords[$0]?.name }),
           !chordName.isEmpty,
           let shape = chords.first(where: { $0.name == chordName }) {
            return Hand3DPoseEngine.pose(for: shape)
        }
        if !pending.isEmpty {
            let notes = pending.map { p in
                GuitarNote(string: p.string, fret: p.fret, finger: p.finger, pluck: nil)
            }
            let first = pending[0]
            return Hand3DPoseEngine.pose(for: notes, title: "D\(first.string) · P\(first.fret)")
        }
        return Hand3DPoseEngine.pose(for: [], title: lesson.title)
    }

    private func liveHand3DPiPCard(isCompactHeight: Bool, containerWidth: CGFloat) -> some View {
        let cardW: CGFloat = isCompactHeight
            ? min(222, max(176, containerWidth * 0.25))
            : min(308, max(240, containerWidth * 0.28))
        let cardH: CGFloat = isCompactHeight ? 108 : 150

        return Hand3DCoachView(
            poses: [livePendingHandPose],
            audio: nil,
            compact: true,
            minimalOverlay: true,
            externalProblemString: activeDiagnosis?.diagnosis.problemString,
            externalHighlightedFinger: activeDiagnosis?.diagnosis.problemFinger
        )
        .frame(width: cardW, height: cardH)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.18), radius: 10, y: 4)
        .allowsHitTesting(false)
    }

    private var comboPill: some View {
        let isFever20 = scorer.combo >= 20
        let isFever10 = scorer.combo >= 10
        let multiplier = isFever20 ? "×3" : (isFever10 ? "×2" : nil)
        let flameColor = isFever20 ? GuitarTheme.pink : GuitarTheme.tangerine

        return HStack(spacing: 5) {
            SakuraIcon(.flame, size: 17, color: flameColor)
            Text("\(scorer.combo)")
                .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(GuitarTheme.ink)
            if let multiplier {
                Text(multiplier)
                    .font(.system(.caption, design: .rounded, weight: .black))
                    .foregroundStyle(isFever20 ? .white : GuitarTheme.ink)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(isFever20 ? GuitarTheme.pink : GuitarTheme.starGold, in: Capsule())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(GuitarTheme.surface.opacity(0.96), in: Capsule())
        .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.06), radius: 6, y: 2)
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
                    ? clock.currentBeat(at: mediaNow, pendingBeat: effectivePendingBeat)
                    : 0.0
                let waiting = isPaused || (clock.waitMode && countdown == nil && !demoMode && !isViewOnly && (scorer.nextPendingBeat.map { beat >= $0 - 0.002 } ?? false))
                let highlightedGroupIndex = isViewOnly
                    ? (highwayGroups.firstIndex(where: { $0.beat >= beat - 0.12 }) ?? (highwayGroups.isEmpty ? nil : highwayGroups.count - 1))
                    : nextGroupIndex

                Highway3DCanvas(
                    groups: highwayGroups,
                    beatsPerBar: activeTrack.beatsPerBar,
                    totalBeats: activeTrack.totalBeats,
                    minGap: minGap,
                    currentBeat: beat,
                    now: mediaNow,
                    results: scorer.results,
                    nextPendingGroupIndex: highlightedGroupIndex,
                    laneFlashes: laneFlashes,
                    stringVibrations: stringVibrations,
                    problemStringFlash: problemStringFlash,
                    combo: scorer.combo,
                    particles: easyParticles,
                    judgements: easyJudgements,
                    laneColors: Self.laneColors,
                    isPaused: isPaused,
                    isPausedOrWaiting: waiting,
                    reduceMotion: reduceMotion,
                    showMinimap: false
                )
                .id(timelineNow * 0)
            }

            if let count = countdown {
                Text("\(count)")
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 112, height: 112)
                    .background(GuitarTheme.primary.opacity(0.95), in: Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 3))
                    .shadow(color: Color.black.opacity(0.22), radius: 14)
            }
        }
    }

    private func bottomSimplyDock(isCompactHeight: Bool) -> some View {
        let pending = activeGuideNotes
        let nextChordName = pending.first?.chordID.flatMap { activeTrack.chords[$0]?.name }.flatMap { $0.isEmpty ? nil : $0 }
        let nextChord = nextChordName.flatMap { name in chords.first(where: { $0.name == name }) }

        return HStack(spacing: isCompactHeight ? 10 : 14) {
            Button {
                togglePause()
            } label: {
                SakuraIcon(
                    isPaused ? .play : .pause,
                    size: isCompactHeight ? 18 : 22,
                    color: isPaused ? .white : GuitarTheme.ink
                )
            }
            .buttonStyle(CircleIconButtonStyle(
                fill: isPaused ? GuitarTheme.primary : GuitarTheme.surface,
                foreground: isPaused ? .white : GuitarTheme.ink,
                size: isCompactHeight ? 46 : 54
            ))
            .disabled(countdown != nil)
            .opacity(countdown != nil ? 0.45 : 1)
            .accessibilityLabel(isPaused ? "Tiếp tục" : "Tạm dừng")

            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: showResult)) { _ in
                let beat = countdown == nil
                    ? clock.currentBeat(at: CACurrentMediaTime(), pendingBeat: effectivePendingBeat)
                    : 0.0
                PlayAlongMiniMapPill(
                    groups: highwayGroups,
                    totalBeats: activeTrack.totalBeats,
                    currentBeat: beat,
                    results: scorer.results,
                    laneColors: Self.laneColors,
                    height: isCompactHeight ? 26 : 32
                )
            }
            .frame(maxWidth: .infinity)

            nextGuideDock(
                nextChord: nextChord,
                pending: pending,
                isCompactHeight: isCompactHeight
            )
        }
    }

    @ViewBuilder
    private func nextGuideDock(nextChord: ChordShape?, pending: [PlayNote], isCompactHeight: Bool) -> some View {
        let hasError = activeDiagnosis?.diagnosis.problemString != nil
        if let nextChord {
            HStack(spacing: 8) {
                ChordDiagramView(
                    shape: nextChord,
                    size: isCompactHeight ? 42 : 54,
                    problemString: activeDiagnosis?.diagnosis.problemString,
                    verifiedStrings: activeDiagnosis?.diagnosis.stringStatuses ?? [:]
                )
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(nextChord.name)
                            .font(.system(isCompactHeight ? .headline : .title3, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                        if let stroke = pending.first?.stroke {
                            Image(systemName: stroke == "d" ? "arrow.down.circle.fill" : "arrow.up.circle.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(stroke == "d" ? GuitarTheme.mint : GuitarTheme.pink)
                        }
                    }
                    compactFingerDotsRow
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(GuitarTheme.surface)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 3)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(hasError ? GuitarTheme.pink.opacity(0.75) : GuitarTheme.border, lineWidth: hasError ? 1.5 : 1)
            }
            .fixedSize(horizontal: true, vertical: false)
        } else if let first = pending.first {
            HStack(spacing: 8) {
                if let finger = first.finger, finger > 0 {
                    Text("\(finger)")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(FingerColor.foreground(for: finger))
                        .frame(width: 28, height: 28)
                        .background(FingerColor.fill(for: finger), in: Circle())
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Dây \(first.string) · Phím \(first.fret)")
                        .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.ink)
                    compactFingerDotsRow
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(GuitarTheme.surface)
                    .shadow(color: Color.black.opacity(0.08), radius: 8, x: 0, y: 3)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(GuitarTheme.border, lineWidth: 1)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    private var compactFingerDotsRow: some View {
        HStack(spacing: 5) {
            ForEach(1...4, id: \.self) { finger in
                HStack(spacing: 2) {
                    Circle()
                        .fill(FingerColor.fill(for: finger))
                        .frame(width: 7, height: 7)
                    Text("\(finger)")
                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Mã màu ngón 1 đến 4")
    }

    private var scrollingTab: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: showResult || isPaused || countdown != nil)) { _ in
            let beat = countdown == nil
                ? clock.currentBeat(at: CACurrentMediaTime(), pendingBeat: effectivePendingBeat) : 0
            let tick = activeSliceStartBar * lesson.ticksPerBar + Int(max(0, beat) * Double(lesson.ticksPerBeat))
            let bar = min(lesson.barCount - 1, max(0, tick / lesson.ticksPerBar))
            let event = lesson.event(atOrBefore: tick)
            let highlight = event.flatMap {
                $0.startTick / lesson.ticksPerBar == bar && tick < $0.startTick + $0.durationTick ? $0.startTick : nil
            }
            GuitarScoreView(lesson: lesson, bar: bar, notation: .tab, highlightedTick: highlight,
                            scrollThrough: true, selectable: false) { _ in }
        }
    }

    private func highwayView(isCompactHeight: Bool) -> some View {
        ZStack {
            GeometryReader { space in
                if isCompactHeight && space.size.width > 500 {
                    HStack(spacing: 10) {
                        scrollingTab.frame(maxWidth: .infinity)
                        if showLiveHand3D && !showResult {
                            liveHand3DPiPCard(isCompactHeight: true, containerWidth: space.size.width * 0.7)
                        }
                    }
                    .padding(10)
                    .frame(maxHeight: .infinity)
                } else {
                    VStack(spacing: 8) {
                        Spacer(minLength: 30)
                        scrollingTab
                        if showLiveHand3D && !showResult {
                            HStack {
                                Spacer()
                                liveHand3DPiPCard(isCompactHeight: isCompactHeight, containerWidth: space.size.width)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                }
            }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { highwaySize = $0 }
            .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(GuitarTheme.border, lineWidth: 1))

            if scorer.combo >= 5 && !showResult {
                VStack(alignment: .trailing, spacing: 6) {
                    comboPill
                    if let strumOk = activeStrumFeedback?.matched {
                        HStack(spacing: 5) {
                            if strumOk {
                                SakuraIcon(.check, size: 12, color: .white)
                            }
                            Text(strumOk ? "Đúng chiều quạt" : "Ngược chiều quạt")
                        }
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(strumOk ? GuitarTheme.primary : GuitarTheme.warning, in: Capsule())
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(12)
            } else if let strumOk = activeStrumFeedback?.matched, !showResult {
                HStack(spacing: 5) {
                    if strumOk {
                        SakuraIcon(.check, size: 12, color: .white)
                    }
                    Text(strumOk ? "Đúng chiều quạt" : "Ngược chiều quạt")
                }
                .font(.system(.caption2, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(strumOk ? GuitarTheme.primary : GuitarTheme.warning, in: Capsule())
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(12)
            }

            if let active = activeDiagnosis, !showResult {
                liveTutorFloatingPill(diagnosis: active.diagnosis, isCompactHeight: isCompactHeight)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .padding(.top, 10)
                    .allowsHitTesting(false)
            } else if let toast = speedToast, !showResult {
                HStack(spacing: 5) {
                    SakuraIcon(.speed, size: 13, color: .white)
                    Text(toast)
                }
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.onMint)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(GuitarTheme.primary, in: Capsule())
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.top, 12)
            }

            if let count = countdown {
                VStack(spacing: 12) {
                    Text("\(count)")
                        .font(.system(size: 72, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: 112, height: 112)
                        .background(GuitarTheme.primary.opacity(0.95), in: Circle())
                        .overlay(Circle().stroke(.white, lineWidth: 2.5))
                        .shadow(color: Color.black.opacity(0.25), radius: 14)

                    if !bar1Strokes.isEmpty {
                        Label(
                            TutorScript.strumCount(strokes: bar1Strokes),
                            systemImage: VoiceTutor.shared.isSpeaking ? "speaker.wave.2.fill" : "music.quarternote.3"
                        )
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(GuitarTheme.surface.opacity(0.95), in: Capsule())
                        .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1.5))
                    } else if VoiceTutor.shared.isSpeaking {
                        Label("Gia sư đang hướng dẫn", systemImage: "speaker.wave.2.fill")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(GuitarTheme.surface.opacity(0.95), in: Capsule())
                            .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1.5))
                    }
                }
            }
        }
    }

    private func bottomPanel(isCompactHeight: Bool) -> some View {
        let pending = activeGuideNotes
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

        let wrongNote: (string: Int, fret: Int)? = if let diag = activeDiagnosis?.diagnosis, let ps = diag.problemString {
            (string: ps, fret: diag.problemFret ?? diag.targetFret ?? 0)
        } else {
            nil
        }

        let resolved = scorer.results.count
        let total = max(1, activeTrack.notes.count)

        return VStack(spacing: isCompactHeight ? 8 : 12) {
            VStack(spacing: 8) {
                if let nextChord {
                    HStack(spacing: 10) {
                        ChordDiagramView(
                            shape: nextChord,
                            size: isCompactHeight ? 72 : 90,
                            problemString: activeDiagnosis?.diagnosis.problemString,
                            verifiedStrings: activeDiagnosis?.diagnosis.stringStatuses ?? [:]
                        )
                        VStack(alignment: .leading, spacing: 4) {
                            Text(nextChord.name)
                                .font(.system(.title2, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.ink)
                            if let stroke = pending.first?.stroke {
                                Label(
                                    stroke == "d" ? "Quạt xuống" : "Quạt lên",
                                    systemImage: stroke == "d" ? "arrow.down" : "arrow.up"
                                )
                                .font(.caption.weight(.bold))
                                .foregroundStyle(stroke == "d" ? GuitarTheme.mint : GuitarTheme.pink)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                }

                FretboardView(
                    frets: minFret...maxFret,
                    highlights: highlights,
                    rowHeight: isCompactHeight ? 22 : 26,
                    heardWrongNote: wrongNote
                )
                    .frame(maxWidth: .infinity)

                FingerLegendRow()
            }
            .guitarCard(padding: isCompactHeight ? 10 : 14)

            HStack(spacing: 8) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(GuitarTheme.raised)
                        Capsule()
                            .fill(GuitarTheme.primary)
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
            .padding(.horizontal, 4)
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

        let resolveContext = context
        var textCache: [String: GraphicsContext.ResolvedText] = [:]
        func resolved(_ key: String, _ text: Text) -> GraphicsContext.ResolvedText {
            if let cached = textCache[key] { return cached }
            let value = resolveContext.resolve(text)
            textCache[key] = value
            return value
        }

        // Warm maple header strip + dark rosewood neck lanes
        context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: headerH)), with: .color(GuitarTheme.rosewoodDeep))

        for lane in 0..<6 {
            let color = Self.laneColors[lane]
            let rect = CGRect(x: 0, y: headerH + CGFloat(lane) * laneH, width: size.width, height: laneH)
            context.fill(Path(rect), with: .color(color.opacity(0.08)))

            let isProblemLane = if let flash = problemStringFlash, flash.string == lane + 1, flash.expiresAt > now {
                true
            } else {
                false
            }
            if isProblemLane {
                context.fill(Path(rect), with: .color(GuitarTheme.pink.opacity(0.26)))
            } else if !reduceMotion, let flashAt = laneFlashes[lane + 1], now - flashAt < 0.25 {
                let alpha = 0.35 * (1 - (now - flashAt) / 0.25)
                context.fill(Path(rect), with: .color(GuitarTheme.pink.opacity(alpha)))
            }

            let y = headerH + (CGFloat(lane) + 0.5) * laneH
            let stringColor: Color = if isProblemLane {
                GuitarTheme.pink
            } else {
                lane >= 3 ? GuitarTheme.color(0xD9A55B).opacity(0.82) : Color(white: 0.90).opacity(0.80)
            }
            var stringLine = Path()
            stringLine.move(to: CGPoint(x: 0, y: y))
            stringLine.addLine(to: CGPoint(x: size.width, y: y))
            context.stroke(stringLine, with: .color(stringColor), lineWidth: isProblemLane ? (2.2 + CGFloat(lane) * 0.35) : (1.0 + CGFloat(lane) * 0.35))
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
            context.stroke(line, with: .color(.white.opacity(isBar ? 0.34 : 0.10)), lineWidth: isBar ? 1.5 : 1)
            if isBar {
                let barNum = beatIdx / bpb + 1
                let label = resolved(
                    "pro_bar_\(barNum)",
                    Text("\(barNum)")
                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(GuitarTheme.mapleEdge)
                )
                context.draw(label, at: CGPoint(x: x + 8, y: headerH * 0.5))
            }
        }

        // Hit line without software blur
        var hitPath = Path()
        hitPath.move(to: CGPoint(x: hitX, y: headerH))
        hitPath.addLine(to: CGPoint(x: hitX, y: size.height))
        context.stroke(hitPath, with: .color(GuitarTheme.primary.opacity(0.28)), lineWidth: 10)
        context.stroke(hitPath, with: .color(GuitarTheme.primary), lineWidth: 3)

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

            var badgeHalfW: CGFloat = 0
            if showBadge {
                let badgeText = resolved(
                    "pro_chord_\(group.name)",
                    Text(group.name)
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                )
                let badgeSize = badgeText.measure(in: CGSize(width: 240, height: headerH))
                let pillW = max(36, ceil(badgeSize.width) + 12)
                badgeHalfW = pillW * 0.5
                let pill = CGRect(x: x - badgeHalfW, y: 4, width: pillW, height: 18)
                context.fill(Path(roundedRect: pill, cornerRadius: 9), with: .color(GuitarTheme.primary))
                context.draw(badgeText, at: CGPoint(x: x, y: 13))
            }

            if let stroke = group.stroke {
                let arrow = stroke == "d" ? "↓" : "↑"
                let arrowText = resolved(
                    "pro_arrow_\(stroke)",
                    Text(arrow)
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(stroke == "d" ? GuitarTheme.mint : GuitarTheme.pink)
                )
                context.draw(arrowText, at: CGPoint(x: showBadge ? (x + badgeHalfW + 9) : x, y: 13))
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
            let isHit = grade == .perfect || grade == .good
            let fretFont = Int(max(12, capH * 0.55).rounded())
            let fretText = resolved(
                "pro_fret_\(note.fret)_\(fretFont)_\(isHit ? 1 : 0)_\(Int((alpha * 10).rounded()))",
                Text("\(note.fret)")
                    .font(.system(size: CGFloat(fretFont), weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle((isHit ? GuitarTheme.onMint : Color.white).opacity(alpha))
            )
            context.draw(fretText, at: CGPoint(x: x, y: y))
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

            if let j = judgements.last(where: { now - $0.createdAt >= 0 && now - $0.createdAt < 0.7 }) {
                let dt = now - j.createdAt
                let alpha = 1 - dt / 0.7
                let y = max(headerH + 16, j.position.y - CGFloat(dt * 24))
                let bg = CGRect(x: j.position.x - 39, y: y - 12, width: 78, height: 24)
                context.fill(Path(roundedRect: bg, cornerRadius: 12),
                             with: .color(GuitarTheme.background.opacity(0.90 * alpha)))
                let jText = resolved(
                    "pro_judge_\(j.text)_\(Int((alpha * 10).rounded()))",
                    Text(j.text)
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .foregroundStyle(j.color.opacity(alpha))
                )
                context.draw(jText, at: CGPoint(x: j.position.x, y: y))
            }
        }
    }

    private func suspendCapture() {
        guard !showResult else { return }
        if countdown != nil {
            runToken = UUID()
            countdown = nil
            interruptedCountdown = true
            isPaused = true
            attemptGate.invalidate()
            VoiceTutor.shared.stop()
            audio.stop()
            return
        }
        let now = CACurrentMediaTime()
        if !isPaused {
            clock.pause(at: now, pendingBeat: effectivePendingBeat)
            isPaused = true
        }
        attemptGate.invalidate()
        audio.stop(clearError: false)
    }

    private func retryCapture() {
        guard !demoMode, !isDebugSimulatedDiagnosis else { return }
        let now = CACurrentMediaTime()
        audio.stop()
        attemptGate.begin(notBefore: now)
        audio.listen(checkOverlap: activeTrack.chords.isEmpty)
        if isPaused {
            isPaused = false
            clock.resume(at: now)
        }
    }

    private func togglePause() {
        guard countdown == nil else { return }
        let now = CACurrentMediaTime()
        if isPaused {
            if interruptedCountdown {
                interruptedCountdown = false
                startRun()
                return
            }
            VoiceTutor.shared.stop()
            isPaused = false
            clock.resume(at: now)
            if !demoMode && !isDebugSimulatedDiagnosis && audio.mode == .idle {
                attemptGate.begin(notBefore: now)
                audio.listen(checkOverlap: activeTrack.chords.isEmpty)
            }
        } else {
            isPaused = true
            attemptGate.invalidate()
            clock.pause(at: now, pendingBeat: effectivePendingBeat)
            audio.stop()
            if let hint = pendingVoiceCoachingHint, VoiceTutor.shared.isEnabled, now - lastVoiceHintAt >= 5.0 {
                audio.stop()
                lastVoiceHintAt = now
                pendingVoiceCoachingHint = nil
                VoiceTutor.shared.say(hint, interrupt: true)
            }
        }
    }

    private func toggleWaitMode() {
        let next = !clock.waitMode
        let now = CACurrentMediaTime()
        clock.setWaitMode(next, at: now, pendingBeat: effectivePendingBeat)
        scorer.waitMode = next
    }

    private func toggleDemoMode() {
        demoMode.toggle()
        if demoMode {
            attemptGate.invalidate()
            audio.stop()
            isPaused = false
            if !isDebugSimulatedDiagnosis {
                activeDiagnosis = nil
                problemStringFlash = nil
            }
            if countdown == nil {
                seamlessRestart(speed: clock.speed, toast: "Xem mẫu tự chơi")
            }
        } else {
            if countdown == nil {
                isPaused = false
                if !audio.permissionDenied && !isDebugSimulatedDiagnosis {
                    audio.listen()
                }
                seamlessRestart(speed: clock.speed, toast: nil)
            }
        }
    }

    private func updateActiveTrack(_ nextTrack: PlayTrack, startBar: Int) {
        activeSliceStartBar = max(0, startBar)
        activeTrack = nextTrack
        highwayGroups = HighwayLayout.groups(from: nextTrack)
        sortedChords = nextTrack.chords.values.sorted { $0.beat < $1.beat }
        let distinctBeats = Array(Set(nextTrack.notes.map(\.beat))).sorted()
        let gap = zip(distinctBeats, distinctBeats.dropFirst()).map { $1 - $0 }.min() ?? 1.0
        minGap = max(0.25, gap)
    }

    private func setGuidedPhraseMode(_ enabled: Bool) {
        if enabled {
            isGuidedPhraseMode = true
            customLoopBars = nil
            loopSlice = .full
            guidedPhraseIndex = 0
            let range = phraseBarRange(for: 0)
            let sliced = fullTrack.sliced(bars: range)
            updateActiveTrack(sliced.notes.isEmpty ? fullTrack : sliced, startBar: range.lowerBound)
            clock.speed = 0.75
            clock.waitMode = true
            customIntroOverride = TutorScript.guidedPhraseIntro(
                phraseIndex: 0,
                totalPhrases: guidedPhraseCount,
                barRange: range,
                seed: runSeed + 1
            )
            startRun()
        } else {
            isGuidedPhraseMode = false
            customLoopBars = nil
            loopSlice = .full
            guidedPhraseIndex = 0
            updateActiveTrack(fullTrack, startBar: 0)
            clock.speed = 1.0
            customIntroOverride = nil
            startRun()
        }
    }

    private func startMistakeDrill(bars: ClosedRange<Int>) {
        showResult = false
        VoiceTutor.shared.stop()
        isGuidedPhraseMode = false
        loopSlice = .full
        customLoopBars = bars
        let sliced = fullTrack.sliced(bars: bars)
        updateActiveTrack(sliced.notes.isEmpty ? fullTrack : sliced, startBar: bars.lowerBound)
        clock.speed = 0.75
        clock.waitMode = true
        if let firstMistake = topRecordedMistakes.first {
            customIntroOverride = TutorScript.mistakeDrillIntro(
                barRange: bars,
                diagnosis: firstMistake.diagnosis,
                seed: runSeed + 1
            )
        } else {
            customIntroOverride = nil
        }
        startRun()
    }

    private func applySlice(_ slice: LoopSlice) {
        isGuidedPhraseMode = false
        customLoopBars = nil
        loopSlice = slice
        let nextTrack: PlayTrack
        let startBar: Int
        switch slice {
        case .full:
            nextTrack = fullTrack
            startBar = 0
        case .firstTwoBars:
            let upper = min(1, max(0, lesson.barCount - 1))
            let sliced = fullTrack.sliced(bars: 0...upper)
            nextTrack = sliced.notes.isEmpty ? fullTrack : sliced
            startBar = 0
        case .firstHalf:
            let upper = max(0, lesson.barCount / 2 - 1)
            let sliced = fullTrack.sliced(bars: 0...upper)
            nextTrack = sliced.notes.isEmpty ? fullTrack : sliced
            startBar = 0
        case .secondHalf:
            let lower = max(0, lesson.barCount / 2)
            let upper = max(lower, lesson.barCount - 1)
            let sliced = fullTrack.sliced(bars: lower...upper)
            nextTrack = sliced.notes.isEmpty ? fullTrack : sliced
            startBar = lower
        }

        updateActiveTrack(nextTrack, startBar: startBar)
        customIntroOverride = nil
        startRun()
    }

    private func startRun(preserveMistakes: Bool = false) {
        let token = UUID()
        runToken = token
        runSeed += 1
        // Ensure mic is stopped before countdown voice guidance begins.
        attemptGate.invalidate()
        interruptedCountdown = false
        unclearUntil = 0
        audio.stop()
        showResult = false
        reportedResult = false
        isPaused = false
        let initialWaitMode = (uiMode == .easy || isGuidedPhraseMode || customLoopBars != nil) ? true : clock.waitMode
        clock.reset()
        clock.waitMode = initialWaitMode
        scorer = PlayAlongScorer(track: activeTrack, speed: clock.speed, waitMode: initialWaitMode, capoFret: capoFret)
        particles.removeAll()
        judgements.removeAll()
        easyParticles.removeAll()
        easyJudgements.removeAll()
        laneFlashes.removeAll()
        stringVibrations.removeAll()
        lastTimingOffsetMs = nil
        activeStrumFeedback = nil
        viewOnlyGroupIndex = 0
        speedToast = nil
        waitingBeatStuckSince = nil
        pendingVoiceCoachingHint = nil
        if !preserveMistakes {
            recordedMistakes.removeAll()
            mistakeRepeatCounts.removeAll()
        }
        activeDiagnosis = nil
        problemStringFlash = nil
        isDebugSimulatedDiagnosis = false

        #if DEBUG
        if let rawDebugKind = UserDefaults.standard.string(forKey: "debugSimulateDiagnosis"),
           !rawDebugKind.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let pending = scorer.nextPendingNotes
            let chordName = pending.first?.chordID.flatMap { activeTrack.chords[$0]?.name }
            let sim = TutorDiagnosisDebugFactory.make(
                rawKind: rawDebugKind,
                pose: livePendingHandPose,
                chordName: chordName,
                pendingNotes: pending
            )
            isDebugSimulatedDiagnosis = true
            countdown = nil
            clock.waitMode = true
            scorer.waitMode = true
            let farFuture = CACurrentMediaTime() + 86_400
            activeDiagnosis = (sim, farFuture)
            if let ps = sim.problemString {
                problemStringFlash = (ps, farFuture)
            }
            let firstBar = activeSliceStartBar + Int(floor(max(0, pending.first?.beat ?? 0) / max(1, activeTrack.beatsPerBar)))
            recordedMistakes = [
                RecordedPlayMistake(barIndex: firstBar, chordName: chordName, diagnosis: sim, count: 2)
            ]
            clock.start(at: CACurrentMediaTime())
            Task {
                await runTickLoop(token: token)
            }
            return
        }
        #endif

        countdown = 3
        let introSpeech: String
        if let overrideSpeech = customIntroOverride {
            introSpeech = overrideSpeech
            customIntroOverride = nil
        } else if isGuidedPhraseMode {
            introSpeech = TutorScript.guidedPhraseIntro(
                phraseIndex: guidedPhraseIndex,
                totalPhrases: guidedPhraseCount,
                barRange: phraseBarRange(for: guidedPhraseIndex),
                seed: runSeed
            )
        } else {
            introSpeech = TutorScript.playAlongIntro(
                title: lesson.title,
                coaching: lesson.coaching,
                style: lesson.style,
                strokes: bar1Strokes,
                seed: runSeed
            )
        }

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
                let isSingleNoteLesson = activeTrack.chords.isEmpty
                audio.listen(checkOverlap: isSingleNoteLesson)
            }
            let now = CACurrentMediaTime()
            clock.start(at: now)
            if !demoMode { attemptGate.begin(notBefore: now) }
            await runTickLoop(token: token)
        }
    }

    private func runTickLoop(token: UUID) async {
        var demoStep = 0
        let jitters = [-0.02, 0.03, 0.09, -0.01]

        while runToken == token && !showResult {
            let now = CACurrentMediaTime()
            let pendingBeat = effectivePendingBeat
            let beat = clock.currentBeat(at: now, pendingBeat: pendingBeat)
            let songTime = clock.songTime(at: now, pendingBeat: pendingBeat)

            if isViewOnly, !highwayGroups.isEmpty {
                let idx = highwayGroups.firstIndex(where: { $0.beat >= beat - 0.12 }) ?? (highwayGroups.count - 1)
                if idx != viewOnlyGroupIndex {
                    viewOnlyGroupIndex = idx
                }
            }

            // Track if learner is stuck on a waitMode beat > 3.0s after a wrong attempt
            if !isPaused, !demoMode, !isViewOnly, let pendingBeat, clock.isWaiting(on: pendingBeat) {
                if let stuck = waitingBeatStuckSince, abs(stuck.beat - pendingBeat) < 1e-5 {
                    if now - stuck.since >= 3.0, let active = activeDiagnosis {
                        pendingVoiceCoachingHint = active.diagnosis.spokenHint
                    }
                } else if activeDiagnosis != nil {
                    waitingBeatStuckSince = (pendingBeat, now)
                }
            } else if waitingBeatStuckSince != nil {
                waitingBeatStuckSince = nil
            }

            if !isViewOnly && !isPaused {
                let missed = scorer.advance(to: songTime - (demoMode || isViewOnly ? 0 : AttemptGate.maximumEvidenceDelay))
                if !missed.isEmpty && !reduceMotion {
                    for note in missed {
                        laneFlashes[note.string] = now
                    }
                    if let minS = missed.map(\.string).min(), let maxS = missed.map(\.string).max() {
                        let midString = (minS + maxS) / 2
                        easyJudgements.append(PlayAlongJudgement(
                            text: "Trượt",
                            color: GuitarTheme.pink,
                            string: midString,
                            createdAt: now
                        ))
                        if highwaySize.height > 0 {
                            let headerH: CGFloat = 26
                            let laneH = max(10, (highwaySize.height - headerH) / 6)
                            let hitX = highwaySize.width * 0.22
                            let laneY = headerH + (CGFloat(midString - 1) + 0.5) * laneH
                            let y = midString == 1 ? laneY + 24 : laneY - 20
                            judgements.append(FloatingJudgement(
                                text: "Trượt",
                                color: GuitarTheme.pink,
                                position: CGPoint(x: hitX + 46, y: y),
                                createdAt: now
                            ))
                        }
                    }
                }
            }

            if demoMode && !isPaused, let nextNote = scorer.nextPendingNotes.first {
                let targetTime = scorer.songTime(forBeat: nextNote.beat)
                if songTime >= targetTime - 0.01 {
                    let jitter = jitters[demoStep % jitters.count]
                    demoStep += 1
                    handleInput(
                        time: targetTime + jitter,
                        midi: nextNote.midi + max(0, capoFret),
                        isOnset: true,
                        chroma: nil,
                        strumDirection: nil,
                        now: now,
                        demoNote: nextNote
                    )
                }
            }

            // Prune expired particles/judgements, string vibrations & live tutor pill without dirtying @State when idle
            if particles.contains(where: { now - $0.createdAt >= 0.6 }) {
                particles.removeAll { now - $0.createdAt >= 0.6 }
            }
            if judgements.contains(where: { now - $0.createdAt >= 0.7 }) {
                judgements.removeAll { now - $0.createdAt >= 0.7 }
            }
            if easyParticles.contains(where: { now - $0.createdAt >= 0.6 }) {
                easyParticles.removeAll { now - $0.createdAt >= 0.6 }
            }
            if easyJudgements.contains(where: { now - $0.createdAt >= 0.7 }) {
                easyJudgements.removeAll { now - $0.createdAt >= 0.7 }
            }
            if stringVibrations.values.contains(where: { now - $0 >= 0.35 }) {
                for (s, t) in stringVibrations where now - t >= 0.35 {
                    stringVibrations.removeValue(forKey: s)
                }
            }
            if laneFlashes.values.contains(where: { now - $0 >= 0.30 }) {
                for (s, t) in laneFlashes where now - t >= 0.30 {
                    laneFlashes.removeValue(forKey: s)
                }
            }
            if let feedback = activeStrumFeedback, now - feedback.updatedAt >= 1.5 {
                activeStrumFeedback = nil
            }
            if !isDebugSimulatedDiagnosis {
                if let active = activeDiagnosis, now >= active.expiresAt {
                    activeDiagnosis = nil
                }
                if let flash = problemStringFlash, now >= flash.expiresAt {
                    problemStringFlash = nil
                }
            }

            let ended = !isPaused && (scorer.isFinished || beat > activeTrack.totalBeats + 0.6)
            if ended {
                if isGuidedPhraseMode {
                    if scorer.summary.accuracy >= 0.70 {
                        if guidedPhraseIndex + 1 < guidedPhraseCount {
                            let completedPhrase = guidedPhraseIndex
                            let nextPhrase = completedPhrase + 1
                            guidedPhraseIndex = nextPhrase
                            let range = phraseBarRange(for: nextPhrase)
                            let sliced = fullTrack.sliced(bars: range)
                            updateActiveTrack(sliced.notes.isEmpty ? fullTrack : sliced, startBar: range.lowerBound)
                            let passedLine = TutorScript.guidedPhrasePassed(
                                phraseIndex: completedPhrase,
                                totalPhrases: guidedPhraseCount,
                                seed: runSeed
                            )
                            let nextLine = TutorScript.guidedPhraseIntro(
                                phraseIndex: nextPhrase,
                                totalPhrases: guidedPhraseCount,
                                barRange: range,
                                seed: runSeed
                            )
                            customIntroOverride = "\(passedLine) \(nextLine)"
                            startRun(preserveMistakes: true)
                            return
                        } else {
                            // Completed all guided phrases!
                            audio.stop()
                            if !reportedResult {
                                reportedResult = true
                                onFinish(scorer.summary)
                            }
                            showResult = true
                            var summarySpeech = TutorScript.guidedPhrasePassed(
                                phraseIndex: guidedPhraseIndex,
                                totalPhrases: guidedPhraseCount,
                                seed: runSeed
                            )
                            if let topMistake = topRecordedMistakes.first {
                                summarySpeech += " \(TutorScript.diagnosisLine(topMistake.diagnosis, seed: runSeed))"
                            }
                            VoiceTutor.shared.say(summarySpeech, interrupt: true)
                            return
                        }
                    } else {
                        seamlessRestart(speed: clock.speed, toast: "Lặp lại câu \(guidedPhraseIndex + 1)/\(guidedPhraseCount)")
                        demoStep = 0
                    }
                } else if autoSpeedUp && scorer.summary.accuracy >= 0.80 && clock.speed < 0.99 {
                    let nextSpeed = clock.speed < 0.65 ? 0.75 : 1.0
                    let toastText = nextSpeed < 0.99 ? "Tăng tốc 75%!" : "100%!"
                    seamlessRestart(speed: nextSpeed, toast: toastText)
                    demoStep = 0
                } else if loopSlice != .full || customLoopBars != nil || (autoSpeedUp && clock.speed < 0.99) {
                    if customLoopBars != nil && scorer.summary.accuracy >= 0.85 {
                        // Mastered the weak bar drill! Show result summary cleanly.
                        self.customLoopBars = nil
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
                    let toastText = customLoopBars.map { "Lặp ô \($0.lowerBound + 1)–\($0.upperBound + 1)" }
                    seamlessRestart(speed: clock.speed, toast: toastText)
                    demoStep = 0
                } else {
                    audio.stop()
                    if !reportedResult {
                        reportedResult = true
                        onFinish(scorer.summary)
                    }
                    showResult = true
                    var summarySpeech = TutorScript.playAlongSummary(
                        accuracy: scorer.summary.accuracy,
                        stars: scorer.summary.stars,
                        seed: runSeed
                    )
                    if let topMistake = topRecordedMistakes.first {
                        summarySpeech += " \(TutorScript.diagnosisLine(topMistake.diagnosis, seed: runSeed))"
                    }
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
        scorer = PlayAlongScorer(track: activeTrack, speed: speed, waitMode: clock.waitMode, capoFret: capoFret)
        particles.removeAll()
        judgements.removeAll()
        easyParticles.removeAll()
        easyJudgements.removeAll()
        laneFlashes.removeAll()
        stringVibrations.removeAll()
        if !isDebugSimulatedDiagnosis {
            activeDiagnosis = nil
            problemStringFlash = nil
        }
        waitingBeatStuckSince = nil
        lastTimingOffsetMs = nil
        activeStrumFeedback = nil
        viewOnlyGroupIndex = 0
        clock.start(at: now)
        if !demoMode && !isPaused { attemptGate.begin(notBefore: now) }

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

    private func recordAndShowDiagnosis(_ diagnosis: TutorDiagnosis, notes: [PlayNote], now: TimeInterval) {
        let expiry = now + 2.2
        activeDiagnosis = (diagnosis, expiry)
        if let pString = diagnosis.problemString, (1...6).contains(pString) {
            problemStringFlash = (pString, expiry)
        } else if !isDebugSimulatedDiagnosis {
            problemStringFlash = nil
        }

        if now - lastMistakeHapticAt >= 0.70 {
            lastMistakeHapticAt = now
            UIImpactFeedbackGenerator(style: .rigid).impactOccurred(intensity: 0.65)
        }

        let beat = notes.first?.beat ?? clock.currentBeat(at: now, pendingBeat: effectivePendingBeat)
        let localBar = Int(floor(max(0, beat) / max(1.0, activeTrack.beatsPerBar)))
        let fullBarIndex = min(max(0, lesson.barCount - 1), activeSliceStartBar + localBar)
        let chordName = notes.first?.chordID.flatMap { activeTrack.chords[$0]?.name }.flatMap { $0.isEmpty ? nil : $0 }

        let repeatKey = "\(diagnosis.kind.rawValue)-\(diagnosis.problemString ?? 0)"
        let nextRepeat = (mistakeRepeatCounts[repeatKey] ?? 0) + 1
        mistakeRepeatCounts[repeatKey] = nextRepeat
        if nextRepeat >= 2 {
            pendingVoiceCoachingHint = diagnosis.spokenHint
        }

        if let existingIdx = recordedMistakes.firstIndex(where: {
            $0.barIndex == fullBarIndex
                && $0.diagnosis.kind == diagnosis.kind
                && $0.diagnosis.problemString == diagnosis.problemString
        }) {
            recordedMistakes[existingIdx].count += 1
        } else {
            recordedMistakes.append(RecordedPlayMistake(
                barIndex: fullBarIndex,
                chordName: chordName,
                diagnosis: diagnosis,
                count: 1
            ))
        }
    }

    private func evaluateMissedAttemptDiagnosis(songTime: Double, isOnset: Bool, now: TimeInterval) {
        guard !demoMode, !isViewOnly, !isPaused else { return }
        guard now - lastDiagnosisEvalAt >= 0.16 else { return }
        guard isOnset || audio.level > 0.010 else { return }
        let pending = scorer.nextPendingNotes
        guard !pending.isEmpty else { return }

        if !clock.isWaitingOnPendingBeat, let nextBeat = scorer.nextPendingBeat {
            let targetSongTime = scorer.songTime(forBeat: nextBeat)
            guard abs(songTime - targetSongTime) <= 0.55 else { return }
        }

        lastDiagnosisEvalAt = now
        let overlapProb = audio.lastOverlapProbability ?? (audio.hearsOverlap ? 0.85 : 0.0)
        if let diagnosis = LiveTutorEngine.diagnosePlayAlongAttempt(
            track: activeTrack,
            pendingNotes: pending,
            capoFret: capoFret,
            timingOffsetMs: nil,
            reading: audio.reading,
            chroma: audio.chroma,
            samples: audio.recentSamples,
            sampleRate: audio.recentSampleRate,
            overlapProbability: overlapProb,
            allChords: chords,
            referenceA4: referenceA4
        ) {
            recordAndShowDiagnosis(diagnosis, notes: pending, now: now)
            if let nextBeat = scorer.nextPendingBeat, clock.isWaiting(on: nextBeat), waitingBeatStuckSince == nil {
                waitingBeatStuckSince = (nextBeat, now)
            }
        }
    }

    private func handleInput(
        time: Double,
        midi: Int?,
        isOnset: Bool,
        chroma: [Float]? = nil,
        strumDirection: StrumDirection? = nil,
        now: TimeInterval,
        demoNote: PlayNote? = nil
    ) {
        guard !isPaused else { return }
        let prevCheckedStrums = scorer.checkedStrumDirections
        let outcome: (hitNoteIDs: [Int], grade: HitGrade)?
        if let demoNote {
            outcome = scorer.demoInput(for: demoNote, time: time)
        } else {
            outcome = scorer.input(time: time, midi: midi, isOnset: isOnset,
                                   chroma: chroma, strumDirection: strumDirection)
        }
        guard let hit = outcome else {
            evaluateMissedAttemptDiagnosis(songTime: time, isOnset: isOnset, now: now)
            return
        }
        if let offset = scorer.lastTimingOffsetMs {
            lastTimingOffsetMs = offset
        }
        let hitNotes = activeTrack.notes.filter { hit.hitNoteIDs.contains($0.id) }
        var strumFailed = false
        if scorer.checkedStrumDirections > prevCheckedStrums, let strumOk = scorer.lastStrumDirectionMatched {
            activeStrumFeedback = (strumOk, now)
            strumFailed = !strumOk
        } else {
            let hasExpectedStroke = hitNotes.contains { note in
                if let s = note.stroke, !s.isEmpty { return true }
                if let cid = note.chordID, let cs = activeTrack.chords[cid]?.stroke, !cs.isEmpty { return true }
                return false
            }
            if !hasExpectedStroke {
                activeStrumFeedback = nil
            }
        }

        let offsetVal = scorer.lastTimingOffsetMs ?? 0
        let timingDrifted = LiveTutorEngine.hasTimingDrift(offsetVal)
        if !demoMode && (strumFailed || timingDrifted) {
            let overlapProb = audio.lastOverlapProbability ?? (audio.hearsOverlap ? 0.85 : 0.0)
            if let diag = LiveTutorEngine.diagnosePlayAlongAttempt(
                track: activeTrack,
                pendingNotes: hitNotes,
                capoFret: capoFret,
                timingOffsetMs: offsetVal,
                reading: audio.reading,
                chroma: audio.chroma,
                samples: audio.recentSamples,
                sampleRate: audio.recentSampleRate,
                overlapProbability: overlapProb,
                allChords: chords,
                referenceA4: referenceA4
            ) {
                recordAndShowDiagnosis(diag, notes: hitNotes, now: now)
            } else if strumFailed {
                let expectedStroke = hitNotes.first?.chordID.flatMap { activeTrack.chords[$0]?.stroke } ?? hitNotes.first?.stroke
                let isDown = expectedStroke?.lowercased() != "u"
                let fallback = TutorDiagnosis(
                    kind: .wrongStrumStroke,
                    badgeText: isDown ? "Ngược chiều · Quạt Xuống ↓" : "Ngược chiều · Quạt Lên ↑",
                    spokenHint: isDown ? "Hợp âm đúng rồi, quạt xuống ở phách này nhé." : "Hợp âm đúng rồi, quạt lên ở phách này nhé.",
                    targetString: hitNotes.first?.string
                )
                recordAndShowDiagnosis(fallback, notes: hitNotes, now: now)
            }
        } else {
            // Clean hit ("Tuyệt!" or clean "Tốt!") immediately clears any active tutor error pill
            waitingBeatStuckSince = nil
            if !isDebugSimulatedDiagnosis {
                activeDiagnosis = nil
                problemStringFlash = nil
            }
        }

        if clock.isWaitingOnPendingBeat {
            _ = clock.currentBeat(at: now, pendingBeat: effectivePendingBeat)
        }
        guard !reduceMotion else { return }

        let particlesPerNote = hitNotes.count >= 4 ? 6 : (hitNotes.count >= 2 ? 9 : 14)

        for note in hitNotes {
            stringVibrations[note.string] = now
            let lane = note.string - 1
            let color = Self.laneColors[lane]
            for i in 0..<particlesPerNote {
                let angle = Double(i) / Double(particlesPerNote) * 2 * .pi + Double.random(in: -0.2...0.2)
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
            let verdictText = hit.grade == .perfect ? String(localized: "Tuyệt!") : String(localized: "Tốt!")
            let verdictColor = hit.grade == .perfect ? GuitarTheme.mint : GuitarTheme.gold
            easyJudgements.append(PlayAlongJudgement(
                text: verdictText,
                color: verdictColor,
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
                    text: verdictText,
                    color: verdictColor,
                    position: CGPoint(x: hitX + 46, y: y),
                    createdAt: now
                ))
            }
        }
    }

    private var resultSheet: some View {
        let summary = scorer.summary
        let mistakes = topRecordedMistakes
        let drillRange = weakestMistakeBarRange
        return VStack(spacing: 14) {
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { i in
                    SakuraIcon(
                        i < summary.stars ? .starFilled : .star,
                        size: 32,
                        color: i < summary.stars ? GuitarTheme.starGold : GuitarTheme.border
                    )
                }
            }

            Text("\(Int((summary.accuracy * 100).rounded()))%")
                .font(.system(size: 46, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(GuitarTheme.mint)

            if summary.perfect + summary.good > 0 || summary.checkedStrumDirections > 0 {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        if summary.perfect + summary.good > 0 {
                            RhythmSummaryBadge(meanOffsetMs: summary.meanOffsetMs)
                        }
                        if summary.checkedStrumDirections > 0 {
                            StrumSummaryBadge(
                                matched: summary.matchedStrumDirections,
                                checked: summary.checkedStrumDirections
                            )
                        }
                    }
                    VStack(spacing: 6) {
                        if summary.perfect + summary.good > 0 {
                            RhythmSummaryBadge(meanOffsetMs: summary.meanOffsetMs)
                        }
                        if summary.checkedStrumDirections > 0 {
                            StrumSummaryBadge(
                                matched: summary.matchedStrumDirections,
                                checked: summary.checkedStrumDirections
                            )
                        }
                    }
                }
            }

            HStack(spacing: 12) {
                statPill(String(localized: "Tuyệt"), value: summary.perfect, color: GuitarTheme.mint)
                statPill(String(localized: "Tốt"), value: summary.good, color: GuitarTheme.gold)
                statPill(String(localized: "Lỡ"), value: summary.miss, color: GuitarTheme.pink)
            }

            if !mistakes.isEmpty {
                MistakeRecapSection(
                    mistakes: mistakes,
                    weakestBarRange: drillRange,
                    onDrillMistakes: drillRange.map { range in
                        { startMistakeDrill(bars: range) }
                    }
                )
            }

            HStack(spacing: 12) {
                Button {
                    VoiceTutor.shared.stop()
                    startRun()
                } label: {
                    HStack(spacing: 6) {
                        SakuraIcon(.refresh, size: 15, color: GuitarTheme.ink)
                        Text("Chơi lại")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 48))

                Button {
                    showResult = false
                    closePlayAlong()
                } label: {
                    HStack(spacing: 6) {
                        SakuraIcon(.check, size: 15, color: .white)
                        Text("Tiếp tục")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: 48))
            }
        }
        .guitarCard(padding: 20)
        .frame(maxWidth: 520)
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
    }

    private func closePlayAlong() {
        runToken = UUID()
        VoiceTutor.shared.stop()
        audio.stop()
        if let onClose { onClose() } else { dismiss() }
    }

    private func statPill(_ label: String, value: Int, color: Color) -> some View {
        VStack(spacing: 3) {
            Text("\(value)")
                .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(color)
            Text(label)
                .font(.caption.weight(.bold))
                .foregroundStyle(GuitarTheme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

private struct MistakeRecapSection: View {
    let mistakes: [RecordedPlayMistake]
    let weakestBarRange: ClosedRange<Int>?
    let onDrillMistakes: (() -> Void)?

    private var drillButtonTitle: String {
        guard let range = weakestBarRange else { return "Tập lại ô nhịp sai" }
        if range.lowerBound == range.upperBound {
            return "Tập lại ô nhịp sai (Ô \(range.lowerBound + 1))"
        }
        return "Tập lại ô nhịp sai (Ô \(range.lowerBound + 1)–\(range.upperBound + 1))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Điểm cần sửa")
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.inkSecondary)

            ForEach(mistakes) { mistake in
                HStack(spacing: 7) {
                    SakuraIcon(.targetFront, size: 14, color: GuitarTheme.pink)
                    Text(mistake.chipTitle)
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(GuitarTheme.roseSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(GuitarTheme.pink.opacity(0.36), lineWidth: 1)
                )
            }

            if let onDrillMistakes {
                Button(action: onDrillMistakes) {
                    HStack(spacing: 7) {
                        SakuraIcon(.targetFront, size: 15, color: GuitarTheme.pink)
                        Text(drillButtonTitle)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(GuitarButtonStyle(
                    primary: false,
                    fill: GuitarTheme.surface,
                    foreground: GuitarTheme.pink,
                    minHeight: 46,
                    radius: 14
                ))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct EasyPlayAlongResultSheet: View {
    let summary: PlayAlongResult
    var topMistakes: [RecordedPlayMistake] = []
    var weakestBarRange: ClosedRange<Int>? = nil
    let reduceMotion: Bool
    var onDrillMistakes: (() -> Void)? = nil
    let onReplay: () -> Void
    let onDone: () -> Void

    @State private var revealedStars = 0

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) {
                ForEach(0..<3, id: \.self) { index in
                    let lit = index < summary.stars && index < revealedStars
                    SakuraIcon(
                        index < summary.stars ? .starFilled : .star,
                        size: 42,
                        color: lit ? GuitarTheme.starGold : GuitarTheme.border
                    )
                    .scaleEffect(lit ? 1.0 : (index < summary.stars ? 0.55 : 1.0))
                    .animation(
                        reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.58).delay(Double(index) * 0.14),
                        value: revealedStars
                    )
                }
            }

            Text("\(Int((summary.accuracy * 100).rounded()))%")
                .font(.system(size: 50, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(GuitarTheme.mint)

            if summary.perfect + summary.good > 0 || summary.checkedStrumDirections > 0 {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        if summary.perfect + summary.good > 0 {
                            RhythmSummaryBadge(meanOffsetMs: summary.meanOffsetMs)
                        }
                        if summary.checkedStrumDirections > 0 {
                            StrumSummaryBadge(
                                matched: summary.matchedStrumDirections,
                                checked: summary.checkedStrumDirections
                            )
                        }
                    }
                    VStack(spacing: 6) {
                        if summary.perfect + summary.good > 0 {
                            RhythmSummaryBadge(meanOffsetMs: summary.meanOffsetMs)
                        }
                        if summary.checkedStrumDirections > 0 {
                            StrumSummaryBadge(
                                matched: summary.matchedStrumDirections,
                                checked: summary.checkedStrumDirections
                            )
                        }
                    }
                }
            }

            if !topMistakes.isEmpty {
                MistakeRecapSection(
                    mistakes: topMistakes,
                    weakestBarRange: weakestBarRange,
                    onDrillMistakes: onDrillMistakes
                )
            }

            HStack(spacing: 12) {
                Button(action: onReplay) {
                    HStack(spacing: 6) {
                        SakuraIcon(.refresh, size: 15, color: GuitarTheme.ink)
                        Text("Chơi lại")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 50))

                Button(action: onDone) {
                    HStack(spacing: 6) {
                        SakuraIcon(.check, size: 15, color: .white)
                        Text("Tiếp tục")
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: 50))
            }
        }
        .guitarCard(padding: 22)
        .frame(maxWidth: 500)
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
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

private struct PlayAlongMiniMapPill: View {
    let groups: [HighwayGroup]
    let totalBeats: Double
    let currentBeat: Double
    let results: [Int: HitGrade]
    let laneColors: [Color]
    let height: CGFloat

    var body: some View {
        Canvas { context, size in
            let pill = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.height / 2)
            context.fill(pill, with: .color(GuitarTheme.ink.opacity(0.90)))
            context.stroke(pill, with: .color(Color.white.opacity(0.25)), lineWidth: 1.5)

            let padX = max(14, size.height * 0.52)
            let w = max(20, size.width - padX * 2)
            let denom = max(1.0, totalBeats)
            let progress = min(1.0, max(0.0, currentBeat / denom))

            let trackRect = CGRect(x: padX, y: size.height * 0.34, width: w, height: size.height * 0.32)
            context.fill(Path(roundedRect: trackRect, cornerRadius: 4), with: .color(Color.white.opacity(0.14)))

            let fillW = w * CGFloat(progress)
            if fillW >= 1 {
                let fillRect = CGRect(x: padX, y: size.height * 0.34, width: fillW, height: size.height * 0.32)
                context.fill(Path(roundedRect: fillRect, cornerRadius: 4), with: .color(GuitarTheme.primary.opacity(0.55)))
            }

            let tickW = min(4.0, max(2.0, (w / CGFloat(max(1, groups.count))) * 0.62))
            for group in groups {
                let frac = min(1.0, max(0.0, group.beat / denom))
                let segX = padX + w * CGFloat(frac)
                let grade = group.noteIDs.first.flatMap { results[$0] }
                let color: Color
                switch grade {
                case .perfect, .good: color = GuitarTheme.primary
                case .miss: color = Color.white.opacity(0.32)
                case nil: color = laneColors[group.colorIndex % max(1, laneColors.count)]
                }
                let tick = CGRect(x: segX - tickW / 2, y: 5, width: tickW, height: max(6, size.height - 10))
                context.fill(Path(roundedRect: tick, cornerRadius: tickW / 2), with: .color(color))
            }

            let cursorX = padX + w * CGFloat(progress)
            let cursor = CGRect(x: cursorX - 3, y: 4, width: 6, height: max(8, size.height - 8))
            context.fill(Path(roundedRect: cursor, cornerRadius: 3), with: .color(.white))
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tiến độ bài nhạc")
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
            Text(String(localized: "Sớm"))
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(GuitarTheme.muted)
            GeometryReader { proxy in
                let trackW = max(20, proxy.size.width)
                let midY = proxy.size.height * 0.5
                let dotX = clampedFraction * (trackW - 8) + 4
                ZStack {
                    Capsule()
                        .fill(GuitarTheme.ink.opacity(0.18))
                        .frame(width: trackW, height: 3)
                        .position(x: trackW * 0.5, y: midY)
                    Rectangle()
                        .fill(GuitarTheme.ink.opacity(0.45))
                        .frame(width: 1.5, height: 8)
                        .position(x: trackW * 0.5, y: midY)
                    Circle()
                        .fill(dotColor)
                        .frame(width: 8, height: 8)
                        .position(x: dotX, y: midY)
                }
            }
            .frame(width: 48, height: 12)
            Text(String(localized: "Trễ"))
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(GuitarTheme.muted)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(GuitarTheme.surface.opacity(0.95), in: Capsule())
        .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1.2))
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

    var body: some View {
        HStack(spacing: 6) {
            SakuraIcon(abs(meanOffsetMs) < 35 ? .metronome : .speed, size: 14, color: tint)
            Text(label)
        }
        .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
        .foregroundStyle(tint)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(tint.opacity(0.16), in: Capsule())
    }
}

private struct StrumSummaryBadge: View {
    let matched: Int
    let checked: Int

    private var ratio: Double {
        guard checked > 0 else { return 1.0 }
        return Double(matched) / Double(checked)
    }

    private var tint: Color {
        if ratio >= 0.85 { return GuitarTheme.mint }
        if ratio >= 0.60 { return GuitarTheme.gold }
        return GuitarTheme.tangerine
    }

    var body: some View {
        HStack(spacing: 6) {
            SakuraIcon(.guitar, size: 14, color: tint)
            Text("Chiều quạt đúng \(matched)/\(checked) (\(Int((ratio * 100).rounded()))%)")
        }
        .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
        .foregroundStyle(tint)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(tint.opacity(0.16), in: Capsule())
    }
}
