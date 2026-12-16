import Charts
import SwiftUI

struct WarmupView: View {
    let curriculum: Curriculum
    let audio: GuitarAudio
    let onAllowContinue: () -> Void
    let onClose: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(WarmupStore.allowSkipKey) private var allowSkip = true
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic

    private enum RoundPhase {
        case active
        case result(passed: Bool, summary: WarmupSummary)
    }

    private enum FeedbackState: Equatable {
        case none
        case correct
        case wrong
    }

    @State private var phase: RoundPhase = .active
    @State private var totalSeconds = 30
    @State private var remainingSeconds = 30.0
    @State private var requiredCorrect = 4
    @State private var currentStreakDays = 0
    @State private var totalPointsBefore = 0
    @State private var history7Days: [WarmupDay] = []

    @State private var candidates: [WarmupCandidate] = []
    @State private var currentPrompt: WarmupPrompt?
    @State private var promptShownAt: Date = .now
    @State private var rng = SplitMix64(seed: UInt64.random(in: 1...UInt64.max))

    @State private var correctCount = 0
    @State private var answeredCount = 0
    @State private var combo = 0
    @State private var sessionPoints = 0
    @State private var lastPointsAdded: Int?
    @State private var recentOutcomes: [Bool] = []

    @State private var selectedOption: Int?
    @State private var tappedFret: FretPosition?
    @State private var feedback: FeedbackState = .none
    @State private var shakeOffset: CGFloat = 0
    @State private var successTrigger = 0

    @State private var timerTask: Task<Void, Never>?
    @State private var advanceTask: Task<Void, Never>?
    @State private var roundStartDate: Date = .now
    @State private var containerWidth: CGFloat = 0

    private var isRegularWidth: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var railWidth: CGFloat {
        let width = containerWidth > 0 ? min(1400, containerWidth) : 1100
        return min(360, max(210, (width - 56) * 0.32))
    }

    private var isHearing: Bool {
        audio.mode == .listening || audio.mode == .requesting
    }

    private var isCurrentlyPassing: Bool {
        WarmupEngine.isPassed(correct: correctCount, total: answeredCount, required: requiredCorrect)
    }

    private var accuracyPercent: Int {
        guard answeredCount > 0 else { return 0 }
        return Int((Double(correctCount) / Double(answeredCount) * 100).rounded())
    }

    var body: some View {
        Group {
            switch phase {
            case .active:
                activeBody
            case .result(let passed, let summary):
                resultBody(passed: passed, summary: summary)
            }
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .guitarReadWidth($containerWidth)
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.success, trigger: successTrigger)
        .onAppear {
            if currentPrompt == nil {
                startRound(speakIntro: true)
            }
        }
        .onDisappear {
            stopEverything()
        }
    }

    // MARK: - Active Layout

    private var activeBody: some View {
        GeometryReader { proxy in
            let compactHeight = proxy.size.height < 520
            let leftRailWidth: CGFloat = compactHeight ? min(260, max(210, proxy.size.width * 0.30)) : railWidth
            ScrollView {
                VStack(spacing: compactHeight ? 10 : 16) {
                    regularHeader
                    HStack(alignment: .top, spacing: compactHeight ? 14 : 20) {
                        VStack(spacing: compactHeight ? 10 : 16) {
                            compactHeight ? AnyView(compactCountdownAndStatsCard) : AnyView(VStack(spacing: 16) {
                                countdownCard
                                progressStatsCard
                                weeklyChartCard
                            })
                            if isCurrentlyPassing {
                                Button("Hoàn thành") {
                                    finishRound()
                                }
                                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compactHeight ? 46 : 52))
                            }
                        }
                        .frame(width: leftRailWidth)

                        VStack(spacing: compactHeight ? 10 : 16) {
                            promptColumn(compactHeight: compactHeight)
                            if !compactHeight {
                                recentOutcomesCard
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxWidth: 1400)
                .padding(.horizontal, compactHeight ? 16 : 24)
                .padding(.vertical, compactHeight ? 10 : 16)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private var compactCountdownAndStatsCard: some View {
        BentoCard("Tiến độ", icon: "flame.fill", tint: GuitarTheme.tangerine, padding: 12) {
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    countdownRing(size: 64, lineWidth: 6, font: .subheadline.weight(.bold))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(correctCount)/\(requiredCorrect) đúng")
                            .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(correctCount >= requiredCorrect ? GuitarTheme.mint : GuitarTheme.ink)
                        Text("\(sessionPoints) đ · \(answeredCount > 0 ? "\(accuracyPercent)%" : "—")")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                        HStack(spacing: 4) {
                            StreakFlame(size: 16, lit: currentStreakDays > 0)
                            Text("\(currentStreakDays) ngày")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.gold)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var regularHeader: some View {
        HStack(spacing: 14) {
            closeButton
            Label("Ôn bài cũ", systemImage: "flame.fill")
                .font(.system(.title2, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
            Spacer()
            if isCurrentlyPassing {
                Text("Đủ chỉ tiêu")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.onMint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.mint, in: Capsule())
            }
        }
    }

    private var compactTopBar: some View {
        HStack(spacing: 12) {
            closeButton

            countdownRing(size: 46, lineWidth: 5, font: .caption.weight(.bold))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text("Ôn bài cũ")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                    if isCurrentlyPassing {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GuitarTheme.mint)
                    }
                }
                HStack(spacing: 8) {
                    Text("\(correctCount)/\(requiredCorrect) đúng")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(isCurrentlyPassing ? GuitarTheme.mint : GuitarTheme.muted)
                    Text("· \(sessionPoints) đ")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.gold)
                    if combo >= 2 {
                        Text("×\(combo)")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.onMint)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(GuitarTheme.mint, in: Capsule())
                    }
                }
            }

            Spacer(minLength: 4)

            if isCurrentlyPassing {
                Button("Xong") {
                    finishRound()
                }
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.onMint)
                .padding(.horizontal, 14)
                .frame(minHeight: 40)
                .background(GuitarTheme.mint, in: Capsule())
            }
        }
        .padding(.horizontal, 18)
    }

    private var closeButton: some View {
        GuitarBackButton {
            stopEverything()
            onClose()
        }
    }

    private var countdownCard: some View {
        BentoCard("Thời gian", icon: "timer", tint: GuitarTheme.mint) {
            VStack(spacing: 10) {
                countdownRing(size: 104, lineWidth: 9, font: .title2.weight(.bold))
                Text("Mục tiêu \(requiredCorrect) câu đúng · ≥70%")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GuitarTheme.muted)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var progressStatsCard: some View {
        let ratio = min(1.0, Double(correctCount) / Double(max(1, requiredCorrect)))
        return BentoCard("Tiến độ", icon: "flame.fill", tint: GuitarTheme.gold) {
            VStack(alignment: .leading, spacing: 12) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(GuitarTheme.raised)
                        Capsule()
                            .fill(isCurrentlyPassing ? GuitarTheme.mint : GuitarTheme.primary)
                            .frame(width: proxy.size.width * ratio)
                    }
                }
                .frame(height: 8)

                statRow(
                    label: "Câu đúng",
                    value: "\(correctCount)/\(requiredCorrect)",
                    color: correctCount >= requiredCorrect ? GuitarTheme.mint : GuitarTheme.ink
                )
                statRow(
                    label: "Chính xác",
                    value: answeredCount > 0 ? "\(accuracyPercent)%" : "—",
                    color: accuracyPercent >= 70 ? GuitarTheme.mint : GuitarTheme.muted
                )
                statRow(label: "Điểm", value: "\(sessionPoints)", color: GuitarTheme.gold)
                statRow(label: "Combo", value: combo > 0 ? "×\(combo)" : "—", color: GuitarTheme.lavender)
                HStack {
                    Text("Chuỗi ngày")
                        .font(.subheadline)
                        .foregroundStyle(GuitarTheme.muted)
                    Spacer()
                    HStack(spacing: 4) {
                        StreakFlame(size: 18, lit: currentStreakDays > 0)
                        Text("\(currentStreakDays)")
                            .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.gold)
                    }
                }
            }
        }
    }

    private var weeklyChartCard: some View {
        BentoCard("7 ngày gần nhất", icon: "chart.bar.fill", tint: GuitarTheme.teal) {
            Chart {
                ForEach(Array(history7Days.enumerated()), id: \.offset) { idx, day in
                    BarMark(
                        x: .value("Ngày", shortDayLabel(day.date, index: idx)),
                        y: .value("Điểm", day.points)
                    )
                    .foregroundStyle(day.active ? GuitarTheme.mint : GuitarTheme.raised)
                    .cornerRadius(4)
                }
            }
            .chartYAxis(.hidden)
            .chartXAxis {
                AxisMarks { value in
                    AxisValueLabel()
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(GuitarTheme.muted)
                }
            }
            .frame(height: 92)
        }
    }

    private var recentOutcomesCard: some View {
        BentoCard("Lượt trả lời", icon: "checkmark.circle", tint: GuitarTheme.lavender) {
            if recentOutcomes.isEmpty {
                Text("Trả lời câu hỏi phía trên để tích điểm và giữ chuỗi ngày.")
                    .font(.caption)
                    .foregroundStyle(GuitarTheme.muted)
            } else {
                HStack(spacing: 8) {
                    ForEach(Array(recentOutcomes.suffix(12).enumerated()), id: \.offset) { _, ok in
                        Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(.body.weight(.bold))
                            .foregroundStyle(ok ? GuitarTheme.mint : GuitarTheme.pink)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func statRow(label: String, value: String, color: Color) -> some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundStyle(GuitarTheme.muted)
            Spacer()
            Text(value)
                .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(color)
        }
    }

    private func countdownRing(size: CGFloat, lineWidth: CGFloat, font: Font) -> some View {
        let fraction = max(0, min(1, remainingSeconds / Double(max(1, totalSeconds))))
        let secs = max(0, Int(ceil(remainingSeconds)))
        let ringColor: Color = secs <= 5 ? GuitarTheme.pink : (secs <= 10 ? GuitarTheme.gold : GuitarTheme.mint)

        return ZStack {
            Circle()
                .stroke(GuitarTheme.raised, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: fraction)
                .stroke(ringColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(secs)s")
                .font(font.monospacedDigit())
                .foregroundStyle(ringColor)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Còn \(secs) giây")
    }

    @ViewBuilder
    private func promptColumn(compactHeight: Bool = false) -> some View {
        if let prompt = currentPrompt {
            VStack(spacing: compactHeight ? 8 : 16) {
                HStack {
                    Text(promptTitle(prompt.kind))
                        .font(.system(compactHeight ? .headline : .title3, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                    Spacer()
                    if let points = lastPointsAdded, feedback == .correct {
                        Text("+\(points)")
                            .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.mint)
                            .transition(.scale.combined(with: .opacity))
                    }
                }

                promptVisual(prompt, compactHeight: compactHeight)
                    .padding(compactHeight ? 8 : 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
                        let fill: Color = feedback == .correct ? GuitarTheme.mintSoft : GuitarTheme.surface
                        let stroke: Color = feedback == .correct
                            ? GuitarTheme.primary
                            : (feedback == .wrong ? GuitarTheme.pink : GuitarTheme.border)
                        shape.fill(GuitarTheme.lip).offset(y: 3.5)
                        shape.fill(fill)
                        shape.stroke(stroke, lineWidth: feedback == .none ? 1.5 : 2)
                    }
                    .padding(.bottom, 3.5)
                    .offset(x: shakeOffset)

                answerArea(prompt, compactHeight: compactHeight)
            }
        }
    }

    private func promptTitle(_ kind: WarmupPromptKind) -> String {
        switch kind {
        case .tabToFret: "Chạm đúng phím"
        case .noteName: "Nốt gì?"
        case .chordName: "Hợp âm gì?"
        case .strumPattern: "Chọn nhịp quạt"
        }
    }

    @ViewBuilder
    private func promptVisual(_ prompt: WarmupPrompt, compactHeight: Bool = false) -> some View {
        switch prompt.content {
        case .tabToFret(let string, let fret, _):
            TabSnippetView(events: [[(string, fret)]], highlightColor: GuitarTheme.mint)

        case .noteNameStaff(let writtenMidi, _):
            StaffNoteView(writtenMidi: writtenMidi)

        case .noteNameTab(let string, let fret, _):
            TabSnippetView(events: [[(string, fret)]], highlightColor: GuitarTheme.mint)

        case .chordName(let shape):
            ChordDiagramView(shape: shape, size: compactHeight ? 112 : (isRegularWidth ? 185 : 155))
                .frame(maxWidth: .infinity)

        case .strumPattern(let strokes, let rhythmValues, let lessonID):
            VStack(spacing: compactHeight ? 8 : 12) {
                RhythmView(values: rhythmValues)
                HStack(spacing: 10) {
                    Text(TutorScript.strumCount(strokes: strokes))
                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(GuitarTheme.teal)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        playStrumPattern(strokes: strokes, lessonID: lessonID)
                    } label: {
                        Label("Nghe", systemImage: audio.mode == .playing ? "stop.fill" : "speaker.wave.2.fill")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.onMint)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background(GuitarTheme.mint, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Nghe mẫu nhịp quạt")
                }
            }
        }
    }

    @ViewBuilder
    private func answerArea(_ prompt: WarmupPrompt, compactHeight: Bool = false) -> some View {
        switch prompt.content {
        case .tabToFret(_, _, let maxFret):
            FretboardView(frets: 0...maxFret, highlights: tabFretHighlights(prompt), rowHeight: compactHeight ? 28 : 44) { s, f in
                guard feedback == .none, tappedFret == nil else { return }
                handleFretTap(string: s, fret: f, prompt: prompt)
            }
            .guitarCard(padding: compactHeight ? 8 : 16)

        default:
            let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(Array(prompt.options.enumerated()), id: \.offset) { idx, title in
                    optionButton(title, index: idx, prompt: prompt, compactHeight: compactHeight)
                }
            }
        }
    }

    private func optionButton(_ title: String, index idx: Int, prompt: WarmupPrompt, compactHeight: Bool = false) -> some View {
        let isCorrect = idx == prompt.answerIndex
        let isChosen = idx == selectedOption
        let locked = selectedOption != nil

        let bg: Color = if !locked {
            GuitarTheme.surface
        } else if isCorrect {
            GuitarTheme.primary
        } else if isChosen {
            GuitarTheme.pink
        } else {
            GuitarTheme.surface
        }

        let fg: Color = if locked && (isCorrect || isChosen) {
            .white
        } else {
            GuitarTheme.ink
        }

        return Button {
            guard !locked, feedback == .none else { return }
            handleOptionTap(idx, prompt: prompt)
        } label: {
            Text(title)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: compactHeight ? 48 : 58)
                .padding(.horizontal, 10)
                .foregroundStyle(fg)
                .background {
                    let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                    shape.fill(GuitarTheme.lipColor(for: bg)).offset(y: 3.5)
                    shape.fill(bg)
                    if !locked {
                        shape.stroke(GuitarTheme.border, lineWidth: 1.5)
                    }
                }
                .padding(.bottom, 3.5)
        }
        .buttonStyle(.plain)
    }

    private func tabFretHighlights(_ prompt: WarmupPrompt) -> [FretHighlight] {
        guard let tapped = tappedFret, let target = prompt.answerPosition else { return [] }
        if tapped == target {
            return [FretHighlight(string: tapped.string, fret: tapped.fret, label: "✓", color: GuitarTheme.mint)]
        }
        return [
            FretHighlight(string: tapped.string, fret: tapped.fret, label: "×", color: GuitarTheme.pink),
            FretHighlight(string: target.string, fret: target.fret, label: "✓", color: GuitarTheme.mint),
        ]
    }

    // MARK: - Result Layout

    private func resultBody(passed: Bool, summary: WarmupSummary) -> some View {
        GeometryReader { proxy in
            let compactHeight = proxy.size.height < 500
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: compactHeight ? 8 : 16) {
                    HStack {
                        closeButton
                        Spacer()
                    }
                    .padding(.horizontal, isRegularWidth ? 24 : 18)
                    .padding(.top, compactHeight ? 6 : 10)

                    HStack(alignment: .center, spacing: compactHeight ? 14 : 24) {
                        resultHeroCard(passed: passed, compactHeight: compactHeight)
                        resultDetailsCard(passed: passed, summary: summary, compactHeight: compactHeight)
                    }
                    .frame(maxWidth: 980)
                    .padding(.horizontal, compactHeight ? 16 : 24)
                    .padding(.bottom, compactHeight ? 10 : 16)
                }
                .frame(minHeight: proxy.size.height)
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func resultHeroCard(passed: Bool, compactHeight: Bool = false) -> some View {
        VStack(spacing: compactHeight ? 8 : 14) {
            ZStack {
                Circle()
                    .fill((passed ? GuitarTheme.mint : GuitarTheme.gold).opacity(0.18))
                    .frame(width: compactHeight ? 82 : 112, height: compactHeight ? 82 : 112)
                if passed {
                    StreakFlame(size: compactHeight ? 54 : 74, lit: true)
                } else {
                    Image(systemName: "clock.badge.exclamationmark")
                        .font(.system(size: compactHeight ? 36 : 48, weight: .bold))
                        .foregroundStyle(GuitarTheme.gold)
                }
            }

            Text(passed ? "Mở khoá bài mới!" : "Chưa đạt chỉ tiêu")
                .font(.system(compactHeight ? .title3 : .title, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)

            Text("\(correctCount)/\(requiredCorrect) đúng · \(accuracyPercent)%")
                .font(.system(compactHeight ? .subheadline : .headline, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(passed ? GuitarTheme.mint : GuitarTheme.muted)
        }
        .frame(maxWidth: .infinity)
        .guitarCard(padding: compactHeight ? 12 : 18)
    }

    private func resultDetailsCard(passed: Bool, summary: WarmupSummary, compactHeight: Bool = false) -> some View {
        VStack(spacing: compactHeight ? 8 : 16) {
            VStack(spacing: compactHeight ? 6 : 10) {
                statRow(
                    label: "Mục tiêu",
                    value: "\(requiredCorrect) đúng · ≥70%",
                    color: GuitarTheme.muted
                )
                statRow(
                    label: "Điểm phiên",
                    value: passed ? "+\(sessionPoints)" : "0",
                    color: passed ? GuitarTheme.gold : GuitarTheme.muted
                )
                statRow(
                    label: "Tổng điểm",
                    value: "\(summary.points)",
                    color: GuitarTheme.gold
                )
                statRow(
                    label: "Chuỗi ngày",
                    value: "\(summary.streakDays) ngày",
                    color: GuitarTheme.mint
                )
            }
            .guitarCard(padding: compactHeight ? 10 : 18)

            if passed {
                Button("Tiếp tục") {
                    stopEverything()
                    onAllowContinue()
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compactHeight ? 44 : 52))
            } else {
                HStack(spacing: 10) {
                    Button("Thử lại") {
                        startRound(speakIntro: true)
                    }
                    .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compactHeight ? 44 : 52))

                    if allowSkip {
                        Button("Bỏ qua") {
                            WarmupStore.recordSkip()
                            stopEverything()
                            onAllowContinue()
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false, minHeight: compactHeight ? 44 : 52))
                    }
                }
            }
        }
    }

    // MARK: - Actions & Logic

    private func startRound(speakIntro: Bool) {
        advanceTask?.cancel()
        timerTask?.cancel()
        audio.stop()

        let completed = WarmupStore.currentCompletedIDs()
        let tracker = WarmupStore.currentSkillTracker()
        let storeData = WarmupStore.loadData()
        let summary = WarmupStore.loadSummary()
        history7Days = WarmupStore.dailyHistory(days: 7)
        let skills = WarmupEngine.reviewSkills(completedIDs: completed, tracker: tracker, curriculum: curriculum)
        let duration = WarmupEngine.durationSeconds(skillCount: skills.count)

        totalSeconds = duration
        remainingSeconds = Double(duration)
        requiredCorrect = summary.requiredToday
        currentStreakDays = summary.streakDays
        totalPointsBefore = summary.points

        correctCount = 0
        answeredCount = 0
        combo = 0
        sessionPoints = 0
        lastPointsAdded = nil
        recentOutcomes = []
        selectedOption = nil
        tappedFret = nil
        feedback = .none
        shakeOffset = 0
        phase = .active

        let today = WarmupEngine.dayNumber(for: .now)
        candidates = WarmupEngine.rankedCandidatesWithStarterFallback(
            completedIDs: completed,
            tracker: tracker,
            statsByItem: storeData.itemStats,
            userBias: storeData.userBias,
            currentDay: today,
            curriculum: curriculum
        )

        currentPrompt = WarmupEngine.nextPrompt(
            candidates: candidates,
            curriculum: curriculum,
            avoidingItemSkill: nil,
            avoidingPromptKey: nil,
            rng: &rng
        )
        promptShownAt = .now
        roundStartDate = .now

        if speakIntro {
            speakSafely(TutorScript.warmupIntro(required: requiredCorrect, seconds: duration), interrupt: true)
        }

        startCountdown()
    }

    private func startCountdown() {
        timerTask?.cancel()
        let duration = Double(totalSeconds)
        let start = roundStartDate
        timerTask = Task { @MainActor in
            while !Task.isCancelled {
                let elapsed = Date.now.timeIntervalSince(start)
                let left = max(0, duration - elapsed)
                remainingSeconds = left
                if left <= 0 {
                    finishRound()
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    private func handleFretTap(string: Int, fret: Int, prompt: WarmupPrompt) {
        tappedFret = FretPosition(string: string, fret: fret)
        let isCorrect = prompt.answerPosition == FretPosition(string: string, fret: fret)
        recordAnswer(isCorrect: isCorrect, prompt: prompt)
    }

    private func handleOptionTap(_ index: Int, prompt: WarmupPrompt) {
        selectedOption = index
        let isCorrect = index == prompt.answerIndex
        recordAnswer(isCorrect: isCorrect, prompt: prompt)
    }

    private func recordAnswer(isCorrect: Bool, prompt: WarmupPrompt) {
        audio.stop()
        let responseMs = Int((Date.now.timeIntervalSince(promptShownAt) * 1000).rounded())
        answeredCount += 1
        recentOutcomes.append(isCorrect)

        if isCorrect {
            correctCount += 1
            combo += 1
            let added = WarmupEngine.pointsForCorrect(combo: combo)
            sessionPoints += added
            lastPointsAdded = added
            feedback = .correct
            successTrigger += 1
            speakSafely(TutorScript.correct(streak: combo, seed: answeredCount), interrupt: true)
        } else {
            combo = 0
            lastPointsAdded = nil
            feedback = .wrong
            speakSafely(TutorScript.wrong(hint: prompt.hint, seed: answeredCount), interrupt: true)
            if !reduceMotion {
                withAnimation(.default) { shakeOffset = -10 }
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(90))
                    withAnimation(.default) { shakeOffset = 8 }
                    try? await Task.sleep(for: .milliseconds(90))
                    withAnimation(.default) { shakeOffset = 0 }
                }
            }
        }

        WarmupStore.recordAnswer(
            itemID: prompt.itemID,
            skill: prompt.skill,
            kind: prompt.kind,
            correct: isCorrect,
            responseMs: responseMs,
            predictedRecall: prompt.predictedRecall
        )

        let delayMs = isCorrect ? 320 : 800
        advanceTask?.cancel()
        advanceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(delayMs))
            guard !Task.isCancelled, case .active = phase else { return }
            advanceToNextPrompt(previous: prompt)
        }
    }

    private func advanceToNextPrompt(previous: WarmupPrompt) {
        let completed = WarmupStore.currentCompletedIDs()
        let tracker = WarmupStore.currentSkillTracker()
        let storeData = WarmupStore.loadData()
        let today = WarmupEngine.dayNumber(for: .now)

        candidates = WarmupEngine.rankedCandidatesWithStarterFallback(
            completedIDs: completed,
            tracker: tracker,
            statsByItem: storeData.itemStats,
            userBias: storeData.userBias,
            currentDay: today,
            curriculum: curriculum
        )

        selectedOption = nil
        tappedFret = nil
        feedback = .none
        lastPointsAdded = nil
        currentPrompt = WarmupEngine.nextPrompt(
            candidates: candidates,
            curriculum: curriculum,
            avoidingItemSkill: (previous.itemID, previous.skill),
            avoidingPromptKey: previous.promptKey,
            rng: &rng
        )
        promptShownAt = .now
    }

    private func finishRound() {
        guard case .active = phase else { return }
        timerTask?.cancel()
        advanceTask?.cancel()
        audio.stop()

        let passed = WarmupEngine.isPassed(correct: correctCount, total: answeredCount, required: requiredCorrect)
        let summary = WarmupStore.recordSessionFinish(
            correct: correctCount,
            total: answeredCount,
            pointsEarned: sessionPoints,
            required: requiredCorrect,
            passed: passed
        )
        phase = .result(passed: passed, summary: summary)
        speakSafely(TutorScript.warmupResult(correct: correctCount, required: requiredCorrect, passed: passed), interrupt: true)
    }

    private func playStrumPattern(strokes: [String], lessonID: String?) {
        VoiceTutor.shared.stop()
        if audio.mode == .playing || audio.mode == .preparing {
            audio.stop()
            return
        }
        if let lessonID, let lesson = curriculum.lesson(lessonID) {
            audio.play(lesson, tempo: lesson.tempo, window: lesson.ticks(in: 0), loop: false, metronome: false, instrument: instrument)
            return
        }
        let synthetic = syntheticStrumLesson(strokes: strokes)
        audio.play(synthetic, tempo: synthetic.tempo, window: synthetic.ticks(in: 0), loop: false, metronome: false, instrument: instrument)
    }

    private func syntheticStrumLesson(strokes: [String]) -> GuitarLesson {
        let tpb = 480
        let count = max(1, strokes.count)
        let totalTicks = count <= 3 ? tpb * 3 : tpb * 4
        let step = max(120, totalTicks / count)
        let downNotes: [GuitarNote] = [
            GuitarNote(string: 6, fret: 0, finger: nil, pluck: nil),
            GuitarNote(string: 5, fret: 2, finger: nil, pluck: nil),
            GuitarNote(string: 4, fret: 2, finger: nil, pluck: nil),
            GuitarNote(string: 3, fret: 0, finger: nil, pluck: nil),
            GuitarNote(string: 2, fret: 0, finger: nil, pluck: nil),
            GuitarNote(string: 1, fret: 0, finger: nil, pluck: nil),
        ]
        let upNotes: [GuitarNote] = [
            GuitarNote(string: 3, fret: 0, finger: nil, pluck: nil),
            GuitarNote(string: 2, fret: 0, finger: nil, pluck: nil),
            GuitarNote(string: 1, fret: 0, finger: nil, pluck: nil),
        ]
        let events = strokes.enumerated().map { idx, stroke in
            TabEvent(
                startTick: idx * step,
                durationTick: step,
                notes: stroke == "u" ? upNotes : downNotes,
                chord: "Em",
                stroke: stroke
            )
        }
        return GuitarLesson(
            schemaVersion: 2,
            id: "warmup-strum-preview",
            title: "Nhịp quạt",
            track: .chords,
            detail: "",
            coaching: "",
            tempo: 80,
            ticksPerBeat: tpb,
            meter: [count <= 3 ? 3 : 4, 4],
            tuningMidiByStringFromSixToOne: Tuning.standard.pitches,
            events: events
        )
    }

    private func shortDayLabel(_ date: Date, index: Int) -> String {
        switch Calendar.current.component(.weekday, from: date) {
        case 1: "CN"
        case 2: "T2"
        case 3: "T3"
        case 4: "T4"
        case 5: "T5"
        case 6: "T6"
        default: "T7"
        }
    }

    private func speakSafely(_ text: String, interrupt: Bool) {
        guard !isHearing else { return }
        VoiceTutor.shared.say(text, interrupt: interrupt)
    }

    private func stopEverything() {
        timerTask?.cancel()
        advanceTask?.cancel()
        audio.stop()
        VoiceTutor.shared.stop()
    }
}
