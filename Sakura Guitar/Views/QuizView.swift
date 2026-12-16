import SwiftUI
import UIKit

struct QuizPromptView: View {
    let prompt: QuizPrompt
    var compact: Bool = false

    var body: some View {
        switch prompt {
        case .fretboard(let string, let fret):
            FretboardView(
                frets: 0...max(4, fret),
                highlights: [FretHighlight(string: string, fret: fret, label: "?", color: GuitarTheme.primary)],
                rowHeight: compact ? 24 : 34
            )

        case .fretTarget(let note, let string):
            VStack(spacing: compact ? 6 : 10) {
                Text(note)
                    .font(.system(size: compact ? 48 : 64, weight: .bold, design: .rounded))
                    .foregroundStyle(GuitarTheme.mint)
                Text("Dây \(string)")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.primary, in: Capsule())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, compact ? 4 : 10)

        case .tab(let string, let fret):
            TabSnippetView(events: [[(string, fret)]])

        case .staff(let writtenMidi), .staffToTab(let writtenMidi):
            StaffNoteView(writtenMidi: writtenMidi)

        case .chord(let shape):
            ChordDiagramView(shape: shape, size: compact ? 126 : 176)
                .frame(maxWidth: .infinity)

        case .rhythm(let values):
            RhythmView(values: values)

        case .string(let target):
            VStack(spacing: compact ? 6 : 10) {
                ForEach(1...6, id: \.self) { string in
                    let isTarget = string == target
                    HStack(spacing: 12) {
                        Text("\(string)")
                            .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(isTarget ? .white : GuitarTheme.ink)
                            .frame(width: compact ? 22 : 26, height: compact ? 22 : 26)
                            .background(isTarget ? GuitarTheme.primary : GuitarTheme.raised, in: Circle())
                        Rectangle()
                            .fill(isTarget ? GuitarTheme.primary : GuitarTheme.border)
                            .frame(height: 0.9 + CGFloat(string) * 0.45)
                    }
                }
            }
        }
    }
}

struct QuizView: View {
    let drill: Drill
    let chords: [ChordShape]
    let onDone: (_ correct: Int, _ total: Int) -> Void
    var onClose: (() -> Void)? = nil
    var customQuestions: [QuizQuestion]? = nil
    var badgeTitle: String? = nil
    var embedded: Bool = false
    var onMistake: (() -> Bool)? = nil
    var canInteract: (() -> Bool)? = nil
    var onBlockedInteraction: (() -> Void)? = nil
    var onFinishWithAccuracy: ((Double) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var questions: [QuizQuestion] = []
    @State private var index = 0
    @State private var correctCount = 0
    @State private var selectedOption: Int?
    @State private var tappedPosition: (Int, Int)?
    @State private var blockedByHearts = false
    @State private var penalizedQuestionIndices: Set<Int> = []
    @State private var showPlusOne = false
    @State private var shakeOffset: CGFloat = 0
    @State private var successTrigger = 0
    @State private var finished = false
    @State private var advanceTask: Task<Void, Never>?

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var isHeartsLockedOut: Bool {
        if let canInteract {
            return !canInteract()
        }
        return blockedByHearts
    }

    var body: some View {
        GeometryReader { proxy in
            let isCompactHeight = proxy.size.height < 500
            let maxW: CGFloat = isWide ? 1140 : .infinity
            let horizPad: CGFloat = isWide ? 28 : 16

            VStack(spacing: isCompactHeight ? 10 : 16) {
                topBar(horizPad: horizPad)

                if finished {
                    Spacer(minLength: 0)
                    resultCard(isCompactHeight: isCompactHeight)
                        .frame(maxWidth: isWide ? 760 : 680)
                        .padding(.horizontal, horizPad)
                    Spacer(minLength: 0)
                } else if questions.indices.contains(index) {
                    let question = questions[index]
                    HStack(alignment: .center, spacing: isCompactHeight ? 16 : 24) {
                        // Left column (~46%): Visual prompt + clear bold question text
                        VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 14) {
                            if let badgeTitle {
                                Text(badgeTitle)
                                    .font(.system(.caption2, design: .rounded, weight: .bold))
                                    .foregroundStyle(GuitarTheme.sky)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(GuitarTheme.sky.opacity(0.14), in: Capsule())
                            }

                            HStack(spacing: 8) {
                                Text(promptTitle(question.kind))
                                    .font(.system(isCompactHeight ? .headline : .title2, design: .rounded, weight: .bold))
                                    .foregroundStyle(GuitarTheme.ink)
                                    .lineLimit(2)

                                Spacer(minLength: 4)

                                if showPlusOne {
                                    Text("+1")
                                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(GuitarTheme.primary, in: Capsule())
                                        .transition(.scale.combined(with: .opacity))
                                }
                            }

                            Spacer(minLength: 0)

                            QuizPromptView(prompt: question.prompt, compact: isCompactHeight)
                                .frame(maxWidth: .infinity)

                            Spacer(minLength: 0)
                        }
                        .guitarCard(padding: isCompactHeight ? 14 : 20, radius: 22)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .frame(width: (min(maxW, proxy.size.width) - horizPad * 2 - (isCompactHeight ? 16 : 24)) * 0.46)
                        .offset(x: shakeOffset)

                        // Right column (~54%): 2x2 tactile 3D answer buttons or interactive fretboard
                        answerArea(question, isCompactHeight: isCompactHeight)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(maxWidth: maxW, maxHeight: .infinity)
                    .padding(.horizontal, horizPad)
                    .padding(.bottom, isCompactHeight ? 10 : 18)
                }
            }
            .padding(.top, embedded ? 2 : (isCompactHeight ? 6 : 12))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background {
            if !embedded {
                GuitarTheme.background.ignoresSafeArea()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.success, trigger: successTrigger)
        .onAppear {
            if questions.isEmpty { generate() }
        }
        .onDisappear { advanceTask?.cancel() }
    }

    private func topBar(horizPad: CGFloat) -> some View {
        HStack(spacing: 14) {
            if !embedded {
                GuitarBackButton {
                    if let onClose { onClose() } else { dismiss() }
                }
            }

            HStack(spacing: 5) {
                let total = max(1, questions.count)
                ForEach(0..<total, id: \.self) { step in
                    Capsule()
                        .fill(step < index ? GuitarTheme.primary : (step == index && !finished ? GuitarTheme.sky : GuitarTheme.raised))
                        .frame(height: 11)
                        .overlay(
                            Capsule()
                                .stroke(step >= index ? GuitarTheme.border : .clear, lineWidth: 1)
                        )
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tiến độ")
            .accessibilityValue("\(min(index + 1, max(1, questions.count))) trên \(max(1, questions.count))")

            Text("\(min(index + 1, max(1, questions.count)))/\(max(1, questions.count))")
                .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(GuitarTheme.muted)
                .fixedSize()
        }
        .frame(maxWidth: isWide ? 1140 : .infinity)
        .padding(.horizontal, horizPad)
    }

    @ViewBuilder
    private func answerArea(_ question: QuizQuestion, isCompactHeight: Bool) -> some View {
        let lockedOut = isHeartsLockedOut
        VStack(spacing: isCompactHeight ? 8 : 12) {
            if lockedOut {
                HStack(spacing: 10) {
                    Image(systemName: "heart.slash.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(GuitarTheme.pink)
                    Text("Bạn đã hết mạng — mở Sakura Pro để tiếp tục câu này")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Button {
                        onBlockedInteraction?()
                    } label: {
                        Text("Mở Pro")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(GuitarTheme.pink, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(GuitarTheme.pink, lineWidth: 1.5)
                )
            }

            if question.kind == .noteToFret {
                let maxFret = drill.params.maxFret ?? 3
                let highlights = noteToFretHighlights(question)
                VStack(spacing: isCompactHeight ? 6 : 10) {
                    Text("Chạm đúng dây & phím trên cần đàn")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.muted)
                    Spacer(minLength: 0)
                    FretboardView(
                        frets: 0...maxFret,
                        highlights: highlights,
                        rowHeight: isCompactHeight ? 28 : 42
                    ) { s, f in
                        if isHeartsLockedOut {
                            onBlockedInteraction?()
                            return
                        }
                        guard tappedPosition == nil else { return }
                        handleFretTap(string: s, fret: f, question: question)
                    }
                    Spacer(minLength: 0)
                }
                .guitarCard(padding: isCompactHeight ? 12 : 18, radius: 22)
            } else {
                let spacing: CGFloat = isCompactHeight ? 10 : 14
                let cols = [GridItem(.flexible(), spacing: spacing), GridItem(.flexible(), spacing: spacing)]
                VStack(spacing: spacing) {
                    Spacer(minLength: 0)
                    LazyVGrid(columns: cols, spacing: spacing) {
                        ForEach(Array(question.options.enumerated()), id: \.offset) { idx, option in
                            optionButton(option, index: idx, question: question, isCompactHeight: isCompactHeight)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func optionButton(_ title: String, index idx: Int, question: QuizQuestion, isCompactHeight: Bool) -> some View {
        let isChosen = idx == selectedOption
        let locked = selectedOption != nil
        let isCorrect = idx == question.answerIndex && !(blockedByHearts && !isChosen)
        let lockedOut = isHeartsLockedOut

        let fill: Color = if !locked {
            lockedOut ? GuitarTheme.raised : GuitarTheme.surface
        } else if isCorrect {
            GuitarTheme.primary
        } else if isChosen {
            GuitarTheme.pink
        } else {
            GuitarTheme.raised
        }

        let lip: Color = if !locked {
            GuitarTheme.lip
        } else if isCorrect {
            GuitarTheme.primaryDeep
        } else if isChosen {
            GuitarTheme.lipColor(for: GuitarTheme.pink)
        } else {
            GuitarTheme.lip
        }

        let fg: Color = if !locked {
            lockedOut ? GuitarTheme.muted : GuitarTheme.ink
        } else if isCorrect || isChosen {
            .white
        } else {
            GuitarTheme.muted
        }

        return Button {
            if isHeartsLockedOut {
                onBlockedInteraction?()
                return
            }
            guard !locked else { return }
            handleOptionTap(idx, question: question)
        } label: {
            Text(title)
                .font(.system(isCompactHeight ? .headline : .title3, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: isCompactHeight ? 84 : 124)
                .padding(.horizontal, 12)
        }
        .buttonStyle(
            GuitarButtonStyle(
                primary: locked && (isCorrect || isChosen),
                fill: fill,
                lip: lip,
                foreground: fg,
                minHeight: isCompactHeight ? 84 : 124,
                radius: 20
            )
        )
        .disabled(locked)
    }

    private func noteToFretHighlights(_ question: QuizQuestion) -> [FretHighlight] {
        guard let tapped = tappedPosition, let answer = question.answerPosition else { return [] }
        let isCorrect = tapped.0 == answer.string && tapped.1 == answer.fret
        if isCorrect {
            return [FretHighlight(string: tapped.0, fret: tapped.1, label: "✓", color: GuitarTheme.primary, textColor: .white)]
        }
        if blockedByHearts {
            return [FretHighlight(string: tapped.0, fret: tapped.1, label: "×", color: GuitarTheme.pink, textColor: .white)]
        }
        return [
            FretHighlight(string: tapped.0, fret: tapped.1, label: "×", color: GuitarTheme.pink, textColor: .white),
            FretHighlight(string: answer.string, fret: answer.fret, label: "✓", color: GuitarTheme.primary, textColor: .white),
        ]
    }

    private func handleOptionTap(_ idx: Int, question: QuizQuestion) {
        if isHeartsLockedOut {
            onBlockedInteraction?()
            return
        }
        blockedByHearts = false
        selectedOption = idx
        let correct = idx == question.answerIndex
        recordOutcome(correct)
    }

    private func handleFretTap(string: Int, fret: Int, question: QuizQuestion) {
        if isHeartsLockedOut {
            onBlockedInteraction?()
            return
        }
        blockedByHearts = false
        tappedPosition = (string, fret)
        let correct = question.answerPosition.map { $0.string == string && $0.fret == fret } ?? false
        recordOutcome(correct)
    }

    private func recordOutcome(_ correct: Bool) {
        var canAdvance = true
        if correct {
            let wasPenalized = penalizedQuestionIndices.contains(index)
            if !wasPenalized {
                correctCount += 1
            }
            successTrigger += 1
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if !wasPenalized {
                withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.6)) {
                    showPlusOne = true
                }
            }
        } else {
            penalizedQuestionIndices.insert(index)
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            canAdvance = onMistake?() ?? true
            if !canAdvance {
                blockedByHearts = true
            }
            if !reduceMotion {
                withAnimation(.default) { shakeOffset = -10 }
                Task {
                    try? await Task.sleep(for: .milliseconds(90))
                    withAnimation(.default) { shakeOffset = 8 }
                    try? await Task.sleep(for: .milliseconds(90))
                    withAnimation(.default) { shakeOffset = 0 }
                }
            }
        }

        advanceTask?.cancel()
        advanceTask = Task {
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            if !canAdvance {
                selectedOption = nil
                tappedPosition = nil
                return
            }
            if index + 1 < questions.count {
                selectedOption = nil
                tappedPosition = nil
                showPlusOne = false
                index += 1
            } else {
                let ratio = Double(correctCount) / Double(max(1, questions.count))
                onDone(correctCount, questions.count)
                onFinishWithAccuracy?(ratio)
                if !(embedded && onFinishWithAccuracy != nil) {
                    finished = true
                }
            }
        }
    }

    private func resultCard(isCompactHeight: Bool) -> some View {
        let total = max(1, questions.count)
        let ratio = Double(correctCount) / Double(total)
        let stars = StarProgressStore.stars(forAccuracy: ratio)
        let headline = switch stars {
        case 3: "3 Sao Vàng! Xuất sắc!"
        case 2: "2 Sao! Rất tốt!"
        case 1: "1 Sao! Đạt yêu cầu!"
        default: "Chưa đạt sao — Thử lại nhé!"
        }

        return HStack(spacing: isCompactHeight ? 20 : 28) {
            ZStack {
                Circle()
                    .stroke(GuitarTheme.raised, lineWidth: 12)
                    .frame(width: isCompactHeight ? 112 : 138, height: isCompactHeight ? 112 : 138)
                Circle()
                    .trim(from: 0, to: ratio)
                    .stroke(GuitarTheme.primary, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: isCompactHeight ? 112 : 138, height: isCompactHeight ? 112 : 138)
                Text("\(correctCount)/\(total)")
                    .font(.system(isCompactHeight ? .title2 : .title, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.ink)
            }

            VStack(alignment: .leading, spacing: isCompactHeight ? 10 : 14) {
                StarRow(filled: stars, size: isCompactHeight ? 30 : 36)

                Text(headline)
                    .font(.system(isCompactHeight ? .title2 : .title, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)

                HStack(spacing: 12) {
                    Button("Làm lại") {
                        generate()
                    }
                    .buttonStyle(GuitarButtonStyle(primary: false, minHeight: isCompactHeight ? 46 : 52))

                    Button("Tiếp tục") {
                        if let onClose { onClose() } else { dismiss() }
                    }
                    .buttonStyle(GuitarButtonStyle(primary: true, minHeight: isCompactHeight ? 46 : 52))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .guitarCard(padding: isCompactHeight ? 18 : 26, radius: 24)
    }

    private func generate() {
        if let customQuestions, !customQuestions.isEmpty {
            questions = customQuestions
        } else {
            var rng = SplitMix64(seed: UInt64.random(in: 1...UInt64.max))
            questions = QuizEngine.make(drill: drill, chords: chords, count: 8, rng: &rng)
        }
        index = 0
        correctCount = 0
        selectedOption = nil
        tappedPosition = nil
        blockedByHearts = false
        penalizedQuestionIndices = []
        showPlusOne = false
        finished = false
    }

    private func promptTitle(_ kind: QuizKind) -> String {
        switch kind {
        case .stringName: "Dây số mấy?"
        case .fretNote: "Nốt gì đây?"
        case .noteToFret: "Chạm đúng phím"
        case .tabRead: "Vị trí nào?"
        case .staffNote: "Nốt gì?"
        case .staffToTab: "Bấm phím nào?"
        case .chordName: "Hợp âm gì?"
        case .rhythmCount: "Bao nhiêu phách?"
        case .mixed: "Chọn đáp án"
        }
    }
}

extension QuizView {
    init(
        title: String,
        questions: [QuizQuestion],
        chords: [ChordShape],
        badgeTitle: String? = "🔄 Ôn bài cũ & Bài mới",
        embedded: Bool = true,
        onDone: ((_ correct: Int, _ total: Int) -> Void)? = nil,
        onMistake: (() -> Bool)? = nil,
        canInteract: (() -> Bool)? = nil,
        onBlockedInteraction: (() -> Void)? = nil,
        onFinishWithAccuracy: ((Double) -> Void)? = nil
    ) {
        self.drill = Drill(
            id: "spaced-review",
            unit: "",
            title: title,
            quiz: "mixed",
            params: QuizParams(
                strings: nil,
                maxFret: 5,
                naturalOnly: nil,
                chords: nil,
                values: nil,
                minMidi: nil,
                maxMidi: nil
            ),
            skill: "mixed"
        )
        self.chords = chords
        self.onDone = onDone ?? { _, _ in }
        self.onClose = nil
        self.customQuestions = questions
        self.badgeTitle = badgeTitle
        self.embedded = embedded
        self.onMistake = onMistake
        self.canInteract = canInteract
        self.onBlockedInteraction = onBlockedInteraction
        self.onFinishWithAccuracy = onFinishWithAccuracy
    }
}
