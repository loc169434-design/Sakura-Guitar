import SwiftUI

struct QuizPromptView: View {
    let prompt: QuizPrompt

    var body: some View {
        switch prompt {
        case .fretboard(let string, let fret):
            FretboardView(
                frets: 0...max(4, fret),
                highlights: [FretHighlight(string: string, fret: fret, label: "?", color: GuitarTheme.mint)]
            )

        case .fretTarget(let note, let string):
            VStack(spacing: 10) {
                Text(note)
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .foregroundStyle(GuitarTheme.mint)
                Text("Dây \(string)")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.primary, in: Capsule())
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)

        case .tab(let string, let fret):
            TabSnippetView(events: [[(string, fret)]])

        case .staff(let writtenMidi), .staffToTab(let writtenMidi):
            StaffNoteView(writtenMidi: writtenMidi)

        case .chord(let shape):
            ChordDiagramView(shape: shape, size: 170)
                .frame(maxWidth: .infinity)

        case .rhythm(let values):
            RhythmView(values: values)

        case .string(let target):
            VStack(spacing: 10) {
                ForEach(1...6, id: \.self) { string in
                    let isTarget = string == target
                    HStack(spacing: 12) {
                        Text("\(string)")
                            .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(isTarget ? GuitarTheme.onMint : GuitarTheme.muted)
                            .frame(width: 26, height: 26)
                            .background(isTarget ? GuitarTheme.mint : GuitarTheme.raised, in: Circle())
                        Rectangle()
                            .fill(isTarget ? GuitarTheme.mint : GuitarTheme.muted.opacity(0.35))
                            .frame(height: 0.7 + CGFloat(string) * 0.45)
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

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var questions: [QuizQuestion] = []
    @State private var index = 0
    @State private var correctCount = 0
    @State private var selectedOption: Int?
    @State private var tappedPosition: (Int, Int)?
    @State private var showPlusOne = false
    @State private var shakeOffset: CGFloat = 0
    @State private var successTrigger = 0
    @State private var finished = false
    @State private var advanceTask: Task<Void, Never>?

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var contentMaxWidth: CGFloat {
        isWide ? 980 : GuitarTheme.readableMaxWidth
    }

    var body: some View {
        VStack(spacing: 16) {
            topBar

            if finished {
                Spacer(minLength: 0)
                resultCard
                Spacer(minLength: 0)
            } else if questions.indices.contains(index) {
                let question = questions[index]
                ScrollView {
                    VStack(spacing: 16) {
                        HStack {
                            Text(promptTitle(question.kind))
                                .font(.system(.title3, design: .rounded, weight: .bold))
                            Spacer()
                            if showPlusOne {
                                Text("+1")
                                    .font(.system(.headline, design: .rounded, weight: .bold))
                                    .foregroundStyle(GuitarTheme.mint)
                                    .transition(.scale.combined(with: .opacity))
                            }
                        }

                        QuizPromptView(prompt: question.prompt)
                            .guitarCard()
                            .offset(x: shakeOffset)

                        answerArea(question)
                    }
                    .frame(maxWidth: contentMaxWidth)
                    .padding(.horizontal, isWide ? 24 : 18)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.top, 8)
        .foregroundStyle(GuitarTheme.ink)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sensoryFeedback(.success, trigger: successTrigger)
        .onAppear {
            if questions.isEmpty { generate() }
        }
        .onDisappear { advanceTask?.cancel() }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            GuitarBackButton {
                if let onClose { onClose() } else { dismiss() }
            }

            HStack(spacing: 4) {
                let total = max(1, questions.count)
                ForEach(0..<total, id: \.self) { step in
                    Capsule()
                        .fill(step < index ? GuitarTheme.mint : (step == index && !finished ? GuitarTheme.primary : GuitarTheme.raised))
                        .frame(height: 8)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Tiến độ")
            .accessibilityValue("\(min(index + 1, max(1, questions.count))) trên \(max(1, questions.count))")
        }
        .frame(maxWidth: contentMaxWidth)
        .padding(.horizontal, isWide ? 24 : 18)
    }

    @ViewBuilder
    private func answerArea(_ question: QuizQuestion) -> some View {
        if question.kind == .noteToFret {
            let maxFret = drill.params.maxFret ?? 3
            let highlights = noteToFretHighlights(question)
            FretboardView(frets: 0...maxFret, highlights: highlights) { s, f in
                guard tappedPosition == nil else { return }
                handleFretTap(string: s, fret: f, question: question)
            }
            .guitarCard()
        } else {
            let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { idx, option in
                    optionButton(option, index: idx, question: question)
                }
            }
        }
    }

    private func optionButton(_ title: String, index idx: Int, question: QuizQuestion) -> some View {
        let isCorrect = idx == question.answerIndex
        let isChosen = idx == selectedOption
        let locked = selectedOption != nil

        let bg: Color = if !locked {
            GuitarTheme.surface
        } else if isCorrect {
            GuitarTheme.mint
        } else if isChosen {
            GuitarTheme.pink
        } else {
            GuitarTheme.surface
        }

        let fg: Color = if locked && (isCorrect || isChosen) {
            GuitarTheme.onMint
        } else {
            .white
        }

        return Button {
            guard !locked else { return }
            handleOptionTap(idx, question: question)
        } label: {
            Text(title)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 58)
                .padding(.horizontal, 10)
                .foregroundStyle(fg)
                .background(bg, in: RoundedRectangle(cornerRadius: 18))
                .overlay(
                    RoundedRectangle(cornerRadius: 18)
                        .stroke(.white.opacity(locked ? 0 : 0.08), lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func noteToFretHighlights(_ question: QuizQuestion) -> [FretHighlight] {
        guard let tapped = tappedPosition, let answer = question.answerPosition else { return [] }
        let isCorrect = tapped.0 == answer.string && tapped.1 == answer.fret
        if isCorrect {
            return [FretHighlight(string: tapped.0, fret: tapped.1, label: "✓", color: GuitarTheme.mint)]
        }
        return [
            FretHighlight(string: tapped.0, fret: tapped.1, label: "×", color: GuitarTheme.pink),
            FretHighlight(string: answer.string, fret: answer.fret, label: "✓", color: GuitarTheme.mint),
        ]
    }

    private func handleOptionTap(_ idx: Int, question: QuizQuestion) {
        selectedOption = idx
        let correct = idx == question.answerIndex
        recordOutcome(correct)
    }

    private func handleFretTap(string: Int, fret: Int, question: QuizQuestion) {
        tappedPosition = (string, fret)
        let correct = question.answerPosition.map { $0.string == string && $0.fret == fret } ?? false
        recordOutcome(correct)
    }

    private func recordOutcome(_ correct: Bool) {
        if correct {
            correctCount += 1
            successTrigger += 1
            withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.6)) {
                showPlusOne = true
            }
        } else if !reduceMotion {
            withAnimation(.default) { shakeOffset = -10 }
            Task {
                try? await Task.sleep(for: .milliseconds(90))
                withAnimation(.default) { shakeOffset = 8 }
                try? await Task.sleep(for: .milliseconds(90))
                withAnimation(.default) { shakeOffset = 0 }
            }
        }

        advanceTask?.cancel()
        advanceTask = Task {
            try? await Task.sleep(for: .milliseconds(800))
            guard !Task.isCancelled else { return }
            if index + 1 < questions.count {
                selectedOption = nil
                tappedPosition = nil
                showPlusOne = false
                index += 1
            } else {
                finished = true
                onDone(correctCount, questions.count)
            }
        }
    }

    private var resultCard: some View {
        let total = max(1, questions.count)
        let ratio = Double(correctCount) / Double(total)
        let stars = ratio >= 0.9 ? 3 : (ratio >= 0.75 ? 2 : (ratio >= 0.5 ? 1 : 0))

        return VStack(spacing: 20) {
            HStack(spacing: 10) {
                ForEach(0..<3, id: \.self) { i in
                    Image(systemName: i < stars ? "star.fill" : "star")
                        .font(.system(size: 34))
                        .foregroundStyle(i < stars ? GuitarTheme.gold : GuitarTheme.muted.opacity(0.4))
                }
            }

            ZStack {
                Circle()
                    .stroke(GuitarTheme.raised, lineWidth: 12)
                    .frame(width: 132, height: 132)
                Circle()
                    .trim(from: 0, to: ratio)
                    .stroke(GuitarTheme.mint, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 132, height: 132)
                Text("\(correctCount)/\(total)")
                    .font(.system(.title, design: .rounded, weight: .bold).monospacedDigit())
            }

            HStack(spacing: 12) {
                Button("Lại") {
                    generate()
                }
                .buttonStyle(GuitarButtonStyle(primary: false))

                Button("Xong") {
                    if let onClose { onClose() } else { dismiss() }
                }
                .buttonStyle(GuitarButtonStyle(primary: true))
            }
        }
        .guitarCard()
        .frame(maxWidth: contentMaxWidth)
        .padding(.horizontal, isWide ? 24 : 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
    }

    private func generate() {
        var rng = SplitMix64(seed: UInt64.random(in: 1...UInt64.max))
        questions = QuizEngine.make(drill: drill, chords: chords, count: 8, rng: &rng)
        index = 0
        correctCount = 0
        selectedOption = nil
        tappedPosition = nil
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
