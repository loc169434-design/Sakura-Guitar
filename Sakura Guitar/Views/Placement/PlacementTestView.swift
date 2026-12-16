import QuartzCore
import SwiftUI

struct PlacementTestView: View {
    let curriculum: Curriculum
    let audio: GuitarAudio
    var finishButtonTitle: ((Int) -> String)? = nil
    var onBackAction: (() -> Void)? = nil
    let onSkipToSetup: () -> Void
    let onFinish: (_ level: Int, _ features: PlacementFeatures, _ probs: [Double], _ tracker: SkillTracker) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("guitar.referenceA4") private var referenceA4 = 440

    private var isRegularWidth: Bool { GuitarTheme.isWide(horizontalSizeClass) }
    private var placementMaxWidth: CGFloat { isRegularWidth ? 980 : GuitarTheme.readableMaxWidth }
    private var safeReferenceA4: Int { (435...445).contains(referenceA4) ? referenceA4 : 440 }

    private let model = PlacementModel.bundled()
    private let quizQuestions: [QuizQuestion]

    private enum Phase {
        case intro
        case selfReport(Int)
        case quiz
        case micOpen
        case micFretted
        case micMelody
        case micStrum
        case result
    }

    @State private var phase: Phase
    @State private var experienceIndex = 0
    @State private var chordsKnownIndex = 0
    @State private var readsTabIndex = 0

    @State private var quizIndex = 0
    @State private var quizStartTime = Date.now
    @State private var responseTimes: [Double] = []
    @State private var catCorrect: [String: Int] = [:]
    @State private var catTotal: [String: Int] = [:]

    // Mic tracking
    @State private var micTaken = false
    @State private var targetIdx = 0
    @State private var streak = 0
    @State private var timerProgress: Double = 0
    @State private var targetStartTime = Date.now
    @State private var openHits = 0
    @State private var frettedHits = 0
    @State private var melodyHits = 0
    @State private var strumOnsets: [TimeInterval] = []
    @State private var strumSuccess = false
    @State private var taskToken = UUID()
    @State private var showExitConfirm = false

    // Melody mini-scorer
    @State private var melodyScorer: PlayAlongScorer?
    @State private var melodyStartTime: TimeInterval = 0
    @State private var melodyBeat: Double = 0

    // Result
    @State private var computedLevel = 0
    @State private var computedFeatures: PlacementFeatures?
    @State private var computedProbs: [Double] = []
    @State private var computedTracker = SkillTracker()

    init(
        curriculum: Curriculum,
        audio: GuitarAudio,
        finishButtonTitle: ((Int) -> String)? = nil,
        onBackAction: (() -> Void)? = nil,
        onSkipToSetup: @escaping () -> Void,
        onFinish: @escaping (_ level: Int, _ features: PlacementFeatures, _ probs: [Double], _ tracker: SkillTracker) -> Void
    ) {
        self.curriculum = curriculum
        self.audio = audio
        self.finishButtonTitle = finishButtonTitle
        self.onBackAction = onBackAction
        self.onSkipToSetup = onSkipToSetup
        self.onFinish = onFinish
        self.quizQuestions = QuizEngine.placementQuestions(bank: curriculum.placement, chords: curriculum.chords)

        #if DEBUG
        if UserDefaults.standard.bool(forKey: "demoPlacementResult") {
            let demoFeatures = PlacementFeatures(
                experience: 0.33, chordsKnown: 0.33, readsTab: 1.0,
                quizFret: 0.67, quizTab: 1.0, quizStaff: 0.33, quizChord: 0.67, quizRhythm: 0.67,
                responseTime: 0.4,
                micOpenStrings: 0.83, micFretted: 0.5, micMelody: 0.5, micStrum: 1.0, micTaken: 1.0
            )
            let loadedModel = PlacementModel.bundled()
            let probs = loadedModel?.predict(demoFeatures) ?? [0.1, 0.7, 0.2, 0.0]
            let lvl = loadedModel?.level(for: demoFeatures) ?? 1
            let tracker = PlacementModel.initialMastery(features: demoFeatures, level: lvl)
            _phase = State(initialValue: .result)
            _computedLevel = State(initialValue: lvl)
            _computedFeatures = State(initialValue: demoFeatures)
            _computedProbs = State(initialValue: probs)
            _computedTracker = State(initialValue: tracker)
            return
        }
        #endif
        _phase = State(initialValue: .intro)
    }

    var body: some View {
        VStack(spacing: 14) {
            topBar

            switch phase {
            case .intro:
                introView
            case .selfReport(let step):
                selfReportView(step: step)
            case .quiz:
                quizView
            case .micOpen:
                micNoteTaskView(isFretted: false)
            case .micFretted:
                micNoteTaskView(isFretted: true)
            case .micMelody:
                micMelodyView
            case .micStrum:
                micStrumView
            case .result:
                resultView
            }
        }
        .foregroundStyle(GuitarTheme.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onDisappear {
            taskToken = UUID()
            audio.stop()
        }
        .onChange(of: audio.reading) { _, reading in
            handleReading(reading)
        }
        .onChange(of: audio.onsets) { _, _ in
            handleOnset()
        }
        .onChange(of: audio.chroma?.bins ?? []) { _, _ in
            if case .micStrum = phase,
               let onsetTime = audio.lastOnsetTime,
               CACurrentMediaTime() - onsetTime <= 0.28 {
                tryRecordChordStrum(at: onsetTime)
            }
        }
        .confirmationDialog("Thoát bài kiểm tra trình độ?", isPresented: $showExitConfirm, titleVisibility: .visible) {
            Button("Thoát kiểm tra", role: .destructive) {
                exitPlacement()
            }
            Button("Tiếp tục làm", role: .cancel) {}
        }
    }

    private var topBar: some View {
        HStack {
            GuitarBackButton {
                handleBackTap()
            }
            Spacer()
        }
        .overlay {
            Text("Kiểm tra trình độ")
                .font(.system(.headline, design: .rounded, weight: .bold))
        }
        .frame(maxWidth: placementMaxWidth)
        .padding(.horizontal, isRegularWidth ? 28 : 18)
        .padding(.top, 8)
    }

    private func handleBackTap() {
        switch phase {
        case .intro, .result:
            exitPlacement()
        case .selfReport(let step):
            if step > 0 {
                phase = .selfReport(step - 1)
            } else {
                phase = .intro
            }
        case .quiz, .micOpen, .micFretted, .micMelody, .micStrum:
            showExitConfirm = true
        }
    }

    private func exitPlacement() {
        taskToken = UUID()
        audio.stop()
        if let onBackAction {
            onBackAction()
        } else {
            dismiss()
        }
    }

    private func skipEntireMicSection() {
        taskToken = UUID()
        audio.stop()
        micTaken = false
        openHits = 0
        frettedHits = 0
        melodyHits = 0
        strumOnsets.removeAll()
        strumSuccess = false
        finalizeResult()
    }

    private var introView: some View {
        GeometryReader { proxy in
            let compactHeight = proxy.size.height < 420
            ScrollView(showsIndicators: false) {
                HStack(alignment: .center, spacing: 24) {
                    VStack(spacing: compactHeight ? 12 : 18) {
                        ZStack {
                            Circle()
                                .fill(GuitarTheme.primary)
                                .frame(width: compactHeight ? 92 : 120, height: compactHeight ? 92 : 120)
                            Image(systemName: "guitars.fill")
                                .font(.system(size: compactHeight ? 40 : 52, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        .accessibilityHidden(true)

                        VStack(spacing: 6) {
                            Text("Xếp lộ trình riêng")
                                .font(.system(compactHeight ? .title : .largeTitle, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.ink)
                                .multilineTextAlignment(.center)
                            Text("~2 phút")
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.mint)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 6)
                                .background(GuitarTheme.mintSoft, in: Capsule())
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .guitarCard(padding: compactHeight ? 18 : 26)

                    VStack(spacing: 12) {
                        Button("Bắt đầu") {
                            phase = .selfReport(0)
                        }
                        .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compactHeight ? 54 : 62))

                        Button("Bỏ qua (Mới bắt đầu)") {
                            onSkipToSetup()
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false, minHeight: compactHeight ? 48 : 54))
                    }
                    .frame(maxWidth: compactHeight ? 300 : 340)
                }
                .frame(maxWidth: placementMaxWidth)
                .padding(.horizontal, isRegularWidth ? 28 : 20)
                .padding(.vertical, 12)
                .frame(width: proxy.size.width)
                .frame(minHeight: proxy.size.height, alignment: .center)
            }
        }
    }

    private func selfReportView(step: Int) -> some View {
        let report = curriculum.placement.selfReport
        let (title, options): (String, [String]) = switch step {
        case 0: ("Kinh nghiệm chơi đàn?", report.experience)
        case 1: ("Biết mấy hợp âm?", report.chordsKnown)
        default: ("Đã đọc được Tab?", report.readsTab)
        }

        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 18) {
                progressCapsule(fraction: Double(step + 1) / 3.0)

                Text(title)
                    .font(.system(.title, design: .rounded, weight: .bold))

                VStack(spacing: 10) {
                    ForEach(Array(options.enumerated()), id: \.offset) { idx, label in
                        Button {
                            switch step {
                            case 0:
                                experienceIndex = idx
                                phase = .selfReport(1)
                            case 1:
                                chordsKnownIndex = idx
                                phase = .selfReport(2)
                            default:
                                readsTabIndex = idx
                                quizIndex = 0
                                quizStartTime = .now
                                phase = .quiz
                            }
                        } label: {
                            Text(label)
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.ink)
                                .frame(maxWidth: .infinity, minHeight: 54, alignment: .leading)
                                .padding(.horizontal, 18)
                                .background {
                                    let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    shape.fill(GuitarTheme.lip).offset(y: 3)
                                    shape.fill(GuitarTheme.surface)
                                    shape.stroke(GuitarTheme.border, lineWidth: 1.5)
                                }
                                .padding(.bottom, 3)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .frame(maxWidth: placementMaxWidth)
            .padding(.horizontal, isRegularWidth ? 28 : 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
    }

    private var quizView: some View {
        ScrollView {
            VStack(spacing: 16) {
                progressCapsule(fraction: Double(quizIndex + 1) / Double(max(1, quizQuestions.count)))

                if quizQuestions.indices.contains(quizIndex) {
                    let question = quizQuestions[quizIndex]
                    QuizPromptView(prompt: question.prompt)
                        .guitarCard()

                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                        ForEach(Array(question.options.enumerated()), id: \.offset) { idx, option in
                            Button {
                                recordQuizAnswer(idx, question: question)
                            } label: {
                                Text(option)
                                    .font(.system(.headline, design: .rounded, weight: .bold))
                                    .foregroundStyle(GuitarTheme.ink)
                                    .multilineTextAlignment(.center)
                                    .frame(maxWidth: .infinity, minHeight: 54)
                                    .padding(.horizontal, 10)
                                    .background {
                                        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        shape.fill(GuitarTheme.lip).offset(y: 3)
                                        shape.fill(GuitarTheme.surface)
                                        shape.stroke(GuitarTheme.border, lineWidth: 1.5)
                                    }
                                    .padding(.bottom, 3)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
                .frame(maxWidth: placementMaxWidth)
            .padding(.horizontal, isRegularWidth ? 28 : 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
    }

    private func recordQuizAnswer(_ idx: Int, question: QuizQuestion) {
        let elapsed = Date.now.timeIntervalSince(quizStartTime)
        responseTimes.append(min(15.0, max(1.0, elapsed)))
        quizStartTime = .now

        let item = curriculum.placement.items[quizIndex]
        let isCorrect = idx == question.answerIndex
        catTotal[item.category, default: 0] += 1
        if isCorrect { catCorrect[item.category, default: 0] += 1 }

        if quizIndex + 1 < quizQuestions.count {
            quizIndex += 1
        } else {
            startMicOpen()
        }
    }

    private func micNoteTaskView(isFretted: Bool) -> some View {
        let openTargets = curriculum.placement.micTasks.openStrings.targets
        let frettedTargets = curriculum.placement.micTasks.fretted.targets
        let total = isFretted ? frettedTargets.count : openTargets.count
        let idx = min(targetIdx, max(0, total - 1))

        let midi: Int
        let stringNum: Int
        let fretNum: Int
        if isFretted {
            let t = frettedTargets[idx]
            midi = t.midi
            stringNum = t.string
            fretNum = t.fret
        } else {
            midi = openTargets[idx]
            stringNum = 6 - idx
            fretNum = 0
        }

        return ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                progressCapsule(fraction: Double(idx + 1) / Double(max(1, total)))

                Text(isFretted ? "Bấm & gảy nốt" : "Gảy dây buông")
                    .font(.system(.title2, design: .rounded, weight: .bold))

                ZStack {
                    Circle()
                        .stroke(GuitarTheme.raised, lineWidth: 10)
                        .frame(width: 120, height: 120)
                    Circle()
                        .trim(from: 0, to: max(0, 1 - timerProgress))
                        .stroke(GuitarTheme.mint, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                        .frame(width: 120, height: 120)

                    VStack(spacing: 2) {
                        Text(Pitch.letter(midi))
                            .font(.system(size: 48, weight: .bold, design: .rounded))
                        Text("Dây \(stringNum) · Phím \(fretNum)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GuitarTheme.muted)
                    }
                }

                if isFretted {
                    FretboardView(
                        frets: 0...4,
                        highlights: [FretHighlight(string: stringNum, fret: fretNum, label: "\(fretNum)")],
                        rowHeight: 28
                    )
                    .guitarCard()
                }

                if let error = audio.error {
                    GuitarNotice(message: error, icon: "exclamationmark.circle", tint: GuitarTheme.warning)
                }

                HStack(spacing: 12) {
                    Button("Bỏ qua") {
                        if isFretted {
                            startMicMelody()
                        } else {
                            startMicFretted()
                        }
                    }
                    .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 48))

                    Button("Bỏ qua phần micro") {
                        skipEntireMicSection()
                    }
                    .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 48))
                }
            }
            .frame(maxWidth: placementMaxWidth)
            .padding(.horizontal, isRegularWidth ? 28 : 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
    }

    private var micMelodyView: some View {
        let notes = curriculum.placement.micTasks.melody.notes
        let activeNote: PlacementMelodyNote? = {
            guard !notes.isEmpty else { return nil }
            if let scorer = melodyScorer,
               let pendingIdx = notes.indices.first(where: { idx in
                   scorer.track.notes.indices.contains(idx) && scorer.results[scorer.track.notes[idx].id] == nil
               }) {
                return notes[pendingIdx]
            }
            let beatIdx = min(max(0, Int(floor(melodyBeat + 0.25))), notes.count - 1)
            return notes[beatIdx]
        }()

        return ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                Text("Gảy theo nhịp")
                    .font(.system(.title2, design: .rounded, weight: .bold))

                if let scorer = melodyScorer {
                    Canvas { context, size in
                        let hitX = size.width * 0.22
                        let pxPerBeat = max(64, size.width / 5)
                        let midY = size.height / 2

                        var line = Path()
                        line.move(to: CGPoint(x: 0, y: midY))
                        line.addLine(to: CGPoint(x: size.width, y: midY))
                        context.stroke(line, with: .color(GuitarTheme.pink.opacity(0.6)), lineWidth: 2)

                        var hit = Path()
                        hit.move(to: CGPoint(x: hitX, y: 8))
                        hit.addLine(to: CGPoint(x: hitX, y: size.height - 8))
                        context.stroke(hit, with: .color(GuitarTheme.mint), lineWidth: 3)

                        for note in scorer.track.notes {
                            let x = hitX + CGFloat(note.beat - melodyBeat) * pxPerBeat
                            let grade = scorer.results[note.id]
                            let color: Color = grade == .perfect || grade == .good ? GuitarTheme.mint : (grade == .miss ? .gray : GuitarTheme.pink)
                            let rect = CGRect(x: x - 20, y: midY - 20, width: 40, height: 40)
                            context.fill(Path(ellipseIn: rect), with: .color(color))
                            context.draw(
                                Text("\(note.fret)")
                                    .font(.system(.headline, design: .rounded, weight: .bold))
                                    .foregroundStyle(.white),
                                at: CGPoint(x: x, y: midY)
                            )
                        }
                    }
                    .frame(height: 110)
                    .guitarCard()
                }

                if let active = activeNote {
                    FretboardView(
                        frets: 0...4,
                        highlights: [FretHighlight(string: active.string, fret: active.fret, label: "\(active.fret)")],
                        rowHeight: 28
                    )
                    .guitarCard()
                }

                if let error = audio.error {
                    GuitarNotice(message: error, icon: "exclamationmark.circle", tint: GuitarTheme.warning)
                }

                HStack(spacing: 12) {
                    Button("Bỏ qua") {
                        startMicStrum()
                    }
                    .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 48))

                    Button("Bỏ qua phần micro") {
                        skipEntireMicSection()
                    }
                    .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 48))
                }
            }
            .frame(maxWidth: placementMaxWidth)
            .padding(.horizontal, isRegularWidth ? 28 : 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
    }

    private var micStrumView: some View {
        let chordsList = curriculum.placement.micTasks.strum.chords
        let previewShapes = chordsList.compactMap { name in curriculum.chords.first(where: { $0.name == name }) }

        return ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                Text("Quạt hợp âm")
                    .font(.system(.title2, design: .rounded, weight: .bold))

                HStack(spacing: 16) {
                    ForEach(previewShapes) { shape in
                        VStack(spacing: 6) {
                            Text(shape.name)
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.mint)
                            ChordDiagramView(shape: shape, size: 110)
                        }
                        .guitarCard()
                    }
                }

                Text("\(min(2, strumOnsets.count))/2 lần quạt")
                    .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(strumSuccess ? GuitarTheme.mint : GuitarTheme.muted)

                if let error = audio.error {
                    GuitarNotice(message: error, icon: "exclamationmark.circle", tint: GuitarTheme.warning)
                }

                HStack(spacing: 12) {
                    Button("Bỏ qua") {
                        finalizeResult()
                    }
                    .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 48))

                    Button("Bỏ qua phần micro") {
                        skipEntireMicSection()
                    }
                    .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 48))
                }
            }
            .frame(maxWidth: placementMaxWidth)
            .padding(.horizontal, isRegularWidth ? 28 : 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity)
        }
    }

    private var resultView: some View {
        let tier = DifficultyTier(rawValue: min(max(0, computedLevel), 3)) ?? .beginner
        let levelTitle = model?.levels[safe: computedLevel] ?? tier.title
        let recommendedDays = computedLevel == 0 ? 90 : 60
        let ctaTitle = finishButtonTitle?(computedLevel) ?? "Tạo lộ trình"
        let skillRows: [(String, String)] = [
            ("openStrings", "Dây buông"),
            ("fretNotes", "Bấm nốt"),
            ("tabReading", "Đọc Tab"),
            ("sheetReading", "Đọc Sheet"),
            ("openChords", "Hợp âm"),
            ("rhythm", "Nhịp"),
        ]

        return GeometryReader { proxy in
            let compact = proxy.size.height < 520
            ScrollView {
                HStack(alignment: .center, spacing: compact ? 14 : 22) {
                    VStack(spacing: compact ? 8 : 12) {
                        Text(tier.title.uppercased())
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 5)
                            .background(GuitarTheme.primary, in: Capsule())

                        Text("Ước tính trình độ")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.muted)

                        Text(levelTitle)
                            .font(.system(compact ? .title2 : .largeTitle, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .multilineTextAlignment(.center)

                        Text("Gợi ý: \(recommendedDays) ngày")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.onMint)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(GuitarTheme.mint, in: Capsule())

                        Button(ctaTitle) {
                            guard let features = computedFeatures else { return }
                            onFinish(computedLevel, features, computedProbs, computedTracker)
                        }
                        .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 48 : 58))
                    }
                    .frame(maxWidth: .infinity)
                    .guitarCard(padding: compact ? 14 : 22, radius: 22)

                    VStack(spacing: compact ? 8 : 12) {
                        ForEach(skillRows, id: \.0) { key, title in
                            let value = computedTracker.level(for: key)
                            HStack(spacing: 10) {
                                Text(title)
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(GuitarTheme.ink)
                                    .frame(width: 90, alignment: .leading)
                                GeometryReader { barProxy in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(GuitarTheme.raised)
                                        Capsule()
                                            .fill(GuitarTheme.mint)
                                            .frame(width: barProxy.size.width * value)
                                    }
                                }
                                .frame(height: 10)
                                Text("\(Int((value * 100).rounded()))%")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(GuitarTheme.muted)
                                    .frame(width: 38, alignment: .trailing)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .guitarCard(padding: compact ? 14 : 20, radius: 22)
                }
                .frame(maxWidth: placementMaxWidth)
                .padding(.horizontal, isRegularWidth ? 28 : 20)
                .padding(.vertical, 12)
                .frame(width: proxy.size.width)
                .frame(minHeight: proxy.size.height, alignment: .center)
            }
        }
    }

    private func progressCapsule(fraction: Double) -> some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(GuitarTheme.raised)
                Capsule()
                    .fill(GuitarTheme.mint)
                    .frame(width: proxy.size.width * min(1, max(0, fraction)))
            }
        }
        .frame(height: 8)
    }

    // MARK: - Mic Task Runners

    private func startMicOpen() {
        phase = .micOpen
        targetIdx = 0
        streak = 0
        timerProgress = 0
        targetStartTime = .now
        openHits = 0
        audio.listen()
        let token = UUID()
        taskToken = token
        runTimeoutLoop(token: token, seconds: 8.0) {
            if targetIdx + 1 < curriculum.placement.micTasks.openStrings.targets.count {
                targetIdx += 1
                streak = 0
                timerProgress = 0
                targetStartTime = .now
                return true
            } else {
                startMicFretted()
                return false
            }
        }
    }

    private func startMicFretted() {
        phase = .micFretted
        targetIdx = 0
        streak = 0
        timerProgress = 0
        targetStartTime = .now
        frettedHits = 0
        if audio.mode != .listening { audio.listen() }
        let token = UUID()
        taskToken = token
        runTimeoutLoop(token: token, seconds: 8.0) {
            if targetIdx + 1 < curriculum.placement.micTasks.fretted.targets.count {
                targetIdx += 1
                streak = 0
                timerProgress = 0
                targetStartTime = .now
                return true
            } else {
                startMicMelody()
                return false
            }
        }
    }

    private func startMicMelody() {
        phase = .micMelody
        melodyHits = 0
        melodyBeat = 0
        let task = curriculum.placement.micTasks.melody
        let events = task.notes.enumerated().map { idx, n in
            TabEvent(startTick: idx * 480, durationTick: 480,
                     notes: [GuitarNote(string: n.string, fret: n.fret, finger: nil, pluck: nil)],
                     chord: nil)
        }
        let lesson = GuitarLesson(
            schemaVersion: 2, id: "pl-melody", title: "Melody", track: .basics,
            detail: "", coaching: "", tempo: task.tempo, ticksPerBeat: 480,
            meter: [4, 4], tuningMidiByStringFromSixToOne: Tuning.standard.pitches, events: events
        )
        let scorer = PlayAlongScorer(track: PlayTrack(lesson: lesson))
        melodyScorer = scorer
        melodyStartTime = CACurrentMediaTime()
        if audio.mode != .listening { audio.listen() }

        let token = UUID()
        taskToken = token
        Task {
            let totalDuration = scorer.songTime(forBeat: Double(task.notes.count)) + 0.5
            while taskToken == token {
                let elapsed = CACurrentMediaTime() - melodyStartTime
                melodyBeat = elapsed * Double(task.tempo) / 60.0
                _ = melodyScorer?.advance(to: elapsed)
                if elapsed >= totalDuration || melodyScorer?.isFinished == true {
                    if let s = melodyScorer {
                        melodyHits = s.summary.perfect + s.summary.good
                        if melodyHits > 0 { micTaken = true }
                    }
                    startMicStrum()
                    return
                }
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }

    private func startMicStrum() {
        phase = .micStrum
        strumOnsets.removeAll()
        strumSuccess = false
        if audio.mode != .listening { audio.listen() }
        let token = UUID()
        taskToken = token
        Task {
            try? await Task.sleep(for: .seconds(10))
            guard taskToken == token else { return }
            finalizeResult()
        }
    }

    private func runTimeoutLoop(token: UUID, seconds: Double, onTimeout: @escaping () -> Bool) {
        targetStartTime = .now
        Task {
            while taskToken == token {
                let elapsed = Date.now.timeIntervalSince(targetStartTime)
                timerProgress = min(1, elapsed / seconds)
                if elapsed >= seconds {
                    if onTimeout() {
                        targetStartTime = .now
                    } else {
                        return
                    }
                }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private func handleReading(_ reading: PitchReading?) {
        guard let reading else {
            streak = 0
            return
        }
        let ref = safeReferenceA4
        switch phase {
        case .micOpen:
            let targets = curriculum.placement.micTasks.openStrings.targets
            guard targets.indices.contains(targetIdx) else { return }
            let targetMidi = targets[targetIdx]
            let cents = abs(Pitch.cents(reading.frequency, from: Pitch.frequency(targetMidi, reference: ref)))
            if Pitch.midi(reading.frequency, reference: ref) == targetMidi && cents <= 50 {
                streak += 1
                if streak >= 3 {
                    micTaken = true
                    openHits += 1
                    streak = 0
                    if targetIdx + 1 < targets.count {
                        targetIdx += 1
                        timerProgress = 0
                        targetStartTime = .now
                    } else {
                        startMicFretted()
                    }
                }
            } else {
                streak = 0
            }

        case .micFretted:
            let targets = curriculum.placement.micTasks.fretted.targets
            guard targets.indices.contains(targetIdx) else { return }
            let targetMidi = targets[targetIdx].midi
            let cents = abs(Pitch.cents(reading.frequency, from: Pitch.frequency(targetMidi, reference: ref)))
            if Pitch.midi(reading.frequency, reference: ref) == targetMidi && cents <= 50 {
                streak += 1
                if streak >= 3 {
                    micTaken = true
                    frettedHits += 1
                    streak = 0
                    if targetIdx + 1 < targets.count {
                        targetIdx += 1
                        timerProgress = 0
                        targetStartTime = .now
                    } else {
                        startMicMelody()
                    }
                }
            } else {
                streak = 0
            }

        case .micMelody:
            let elapsed = max(0, CACurrentMediaTime() - melodyStartTime - 0.06)
            if let hit = melodyScorer?.input(time: elapsed, midi: Pitch.midi(reading.frequency, reference: ref), isOnset: false),
               (hit.grade == .perfect || hit.grade == .good) {
                micTaken = true
            }

        default:
            break
        }
    }

    private func tryRecordChordStrum(at onsetTime: TimeInterval) {
        guard let chroma = audio.chroma else { return }
        let targetShapes = curriculum.placement.micTasks.strum.chords.compactMap { name in
            curriculum.chords.first(where: { $0.name == name })
        }
        guard !targetShapes.isEmpty else { return }
        let matchesChord = targetShapes.contains { shape in
            let pcs = ChordRecognizer.pitchClasses(frets: shape.frets)
            return ChordRecognizer.matches(chroma: chroma.bins, pitchClasses: pcs, threshold: 0.45).matched
        }
        guard matchesChord else { return }

        if let last = strumOnsets.last {
            guard onsetTime - last >= 0.85 else { return }
            strumOnsets.append(onsetTime)
        } else {
            strumOnsets.append(onsetTime)
        }
        micTaken = true
        if strumOnsets.count >= 2 && !strumSuccess {
            strumSuccess = true
            finalizeResult()
        }
    }

    private func handleOnset() {
        let ref = safeReferenceA4
        switch phase {
        case .micMelody:
            let elapsed = max(0, (audio.lastOnsetTime ?? CACurrentMediaTime()) - melodyStartTime - 0.06)
            let midi = audio.reading.map { Pitch.midi($0.frequency, reference: ref) }
            if let hit = melodyScorer?.input(time: elapsed, midi: midi, isOnset: true),
               (hit.grade == .perfect || hit.grade == .good) {
                micTaken = true
            }

        case .micStrum:
            let now = audio.lastOnsetTime ?? CACurrentMediaTime()
            tryRecordChordStrum(at: now)

        default:
            break
        }
    }

    private func finalizeResult() {
        taskToken = UUID()
        audio.stop()

        let meanTime = responseTimes.isEmpty ? 5.0 : responseTimes.reduce(0, +) / Double(responseTimes.count)
        func ratio(_ cat: String) -> Double {
            let t = catTotal[cat] ?? 0
            return t > 0 ? Double(catCorrect[cat] ?? 0) / Double(t) : 0
        }

        let openRatio = micTaken ? Double(openHits) / Double(max(1, curriculum.placement.micTasks.openStrings.trials)) : 0
        let frettedRatio = micTaken ? Double(frettedHits) / Double(max(1, curriculum.placement.micTasks.fretted.trials)) : 0
        let melodyRatio = micTaken ? Double(melodyHits) / Double(max(1, curriculum.placement.micTasks.melody.trials)) : 0
        let strumRatio = micTaken ? (strumSuccess ? 1.0 : 0.0) : 0

        let features = PlacementFeatures(
            experience: Double(experienceIndex) / 3.0,
            chordsKnown: Double(chordsKnownIndex) / 3.0,
            readsTab: Double(readsTabIndex),
            quizFret: ratio("fret"),
            quizTab: ratio("tab"),
            quizStaff: ratio("staff"),
            quizChord: ratio("chord"),
            quizRhythm: ratio("rhythm"),
            responseTime: min(1.0, max(0.0, meanTime / 15.0)),
            micOpenStrings: openRatio,
            micFretted: frettedRatio,
            micMelody: melodyRatio,
            micStrum: strumRatio,
            micTaken: micTaken ? 1.0 : 0.0
        )

        let probs = model?.predict(features) ?? [1, 0, 0, 0]
        let lvl = model?.level(for: features) ?? 0
        let tracker = PlacementModel.initialMastery(features: features, level: lvl)

        computedFeatures = features
        computedProbs = probs
        computedLevel = lvl
        computedTracker = tracker
        phase = .result
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
