import SwiftUI
import UIKit

struct EarTrainerView: View {
    let curriculum: Curriculum?
    let audio: GuitarAudio
    let onObserveSkill: (String, Int, Int) -> Void

    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @AppStorage("studio.earBest.v1") private var bestPercent: Int = 0
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var selectedMode: EarTrainingMode = .chordQuality
    @State private var roundSeed: UInt64 = 1
    @State private var questions: [EarQuestion] = []
    @State private var questionIndex: Int = 0
    @State private var selectedOption: Int?
    @State private var correctCount: Int = 0
    @State private var combo: Int = 0
    @State private var isFinished: Bool = false
    @State private var isNewRecord: Bool = false
    @State private var advanceWorkItem: DispatchWorkItem?
    @State private var feedbackTrigger: Int = 0

    init(
        curriculum: Curriculum?,
        audio: GuitarAudio,
        onObserveSkill: @escaping (String, Int, Int) -> Void
    ) {
        self.curriculum = curriculum
        self.audio = audio
        self.onObserveSkill = onObserveSkill
    }

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var currentQuestion: EarQuestion? {
        guard questions.indices.contains(questionIndex) else { return nil }
        return questions[questionIndex]
    }

    private var accuracyPercent: Int {
        guard !questions.isEmpty else { return 0 }
        return Int((Double(correctCount) / Double(questions.count) * 100.0).rounded())
    }

    var body: some View {
        GeometryReader { proxy in
            let isCompactHeight = proxy.size.height < 500
            let maxW: CGFloat = isWide ? 1180 : .infinity
            let horizPad: CGFloat = isWide ? 24 : 14

            VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 14) {
                topBar

                if isFinished {
                    Spacer(minLength: 0)
                    summaryCard(isCompactHeight: isCompactHeight)
                    Spacer(minLength: 0)
                } else if let question = currentQuestion {
                    roundBody(question, isCompactHeight: isCompactHeight)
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
        .sensoryFeedback(.selection, trigger: feedbackTrigger)
        .onAppear {
            if questions.isEmpty {
                startRound(mode: selectedMode, playImmediately: true)
            }
        }
        .onDisappear {
            advanceWorkItem?.cancel()
            audio.stop()
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            GuitarBackButton {
                advanceWorkItem?.cancel()
                audio.stop()
                dismiss()
            }

            HStack(spacing: 5) {
                let total = max(1, questions.count)
                ForEach(0..<total, id: \.self) { idx in
                    Capsule()
                        .fill(idx < questionIndex ? GuitarTheme.primary : (idx == questionIndex && !isFinished ? GuitarTheme.sky : GuitarTheme.raised))
                        .frame(height: 10)
                        .overlay(
                            Capsule()
                                .stroke(idx >= questionIndex ? GuitarTheme.border : .clear, lineWidth: 1)
                        )
                }
            }

            Text("\(min(questionIndex + 1, max(1, questions.count)))/\(max(1, questions.count))")
                .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(GuitarTheme.muted)
                .fixedSize()

            if combo >= 2 {
                Label("×\(combo)", systemImage: "flame.fill")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(GuitarTheme.tangerine, in: Capsule())
                    .fixedSize()
            }

            if bestPercent > 0 {
                Label("\(bestPercent)%", systemImage: "trophy.fill")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.gold)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.starGold.opacity(0.22), in: Capsule())
                    .fixedSize()
            }
        }
    }

    private func roundBody(_ question: EarQuestion, isCompactHeight: Bool) -> some View {
        HStack(alignment: .center, spacing: isCompactHeight ? 14 : 22) {
            // Left white tactile card: 3 mode tabs + big green pulsing speaker + reveal
            leftAudioCard(question, isCompactHeight: isCompactHeight)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Right column: Large stacked tactile 3D answer buttons filling height cleanly
            rightAnswerColumn(question, isCompactHeight: isCompactHeight)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func leftAudioCard(_ question: EarQuestion, isCompactHeight: Bool) -> some View {
        VStack(spacing: isCompactHeight ? 10 : 16) {
            // 3 mode tabs
            HStack(spacing: 6) {
                ForEach(EarTrainingMode.allCases) { mode in
                    let selected = mode == selectedMode
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        startRound(mode: mode, playImmediately: true)
                    } label: {
                        Text(mode.title)
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .foregroundStyle(selected ? .white : GuitarTheme.ink)
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .padding(.horizontal, 6)
                            .background(selected ? GuitarTheme.primary : GuitarTheme.raised, in: Capsule())
                            .overlay(
                                Capsule()
                                    .stroke(selected ? GuitarTheme.primaryDeep : GuitarTheme.border, lineWidth: 1)
                            )
                            .frame(minHeight: 44)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            Spacer(minLength: 0)

            Text(question.prompt)
                .font(.system(isCompactHeight ? .headline : .title2, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
                .multilineTextAlignment(.center)

            if selectedOption != nil {
                revealCard(for: question, isCompactHeight: isCompactHeight)
            } else {
                PulsingPlayButton(
                    size: isCompactHeight ? 74 : 98,
                    systemImage: "speaker.wave.2.fill",
                    tint: GuitarTheme.primary,
                    accessibilityLabel: "Nghe âm thanh"
                ) {
                    playAudio(for: question)
                }

                Text("Bấm để nghe âm thanh")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.muted)
            }

            Spacer(minLength: 0)

            if let error = audio.error {
                GuitarNotice(message: error, icon: "exclamationmark.circle", tint: GuitarTheme.warning)
            }
        }
        .guitarCard(padding: isCompactHeight ? 14 : 20, radius: 22)
    }

    @ViewBuilder
    private func revealCard(for question: EarQuestion, isCompactHeight: Bool) -> some View {
        let isCorrect = selectedOption == question.answerIndex
        let correctAnswer = question.options.indices.contains(question.answerIndex) ? question.options[question.answerIndex] : ""

        HStack(spacing: 14) {
            if let chordName = question.chordName, let shape = chordShape(named: chordName) {
                ChordDiagramView(shape: shape, size: isCompactHeight ? 92 : 128)
            }

            VStack(alignment: .leading, spacing: 6) {
                Label(
                    isCorrect ? "Chính xác!" : "Đáp án: \(correctAnswer)",
                    systemImage: isCorrect ? "checkmark.circle.fill" : "info.circle.fill"
                )
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(isCorrect ? GuitarTheme.mint : GuitarTheme.warning)

                if let chordName = question.chordName {
                    Text(chordName)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                } else if let m1 = question.firstMidi, let m2 = question.secondMidi {
                    let kindLabel = question.harmonic ? "Đánh cùng lúc" : "Đánh nối tiếp"
                    Text("\(Pitch.letter(m1)) → \(Pitch.letter(m2)) · \(kindLabel)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(GuitarTheme.ink)
                }
            }
        }
        .padding(isCompactHeight ? 10 : 14)
        .frame(maxWidth: .infinity)
        .background(isCorrect ? GuitarTheme.mintSoft : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isCorrect ? GuitarTheme.primary.opacity(0.45) : GuitarTheme.border, lineWidth: 1.5)
        )
    }

    private func rightAnswerColumn(_ question: EarQuestion, isCompactHeight: Bool) -> some View {
        let count = max(1, question.options.count)
        let spacing: CGFloat = isCompactHeight ? 10 : 14
        let buttonMinHeight: CGFloat = count <= 2
            ? (isCompactHeight ? 110 : 160)
            : (isCompactHeight ? 54 : 84)

        return VStack(spacing: spacing) {
            ForEach(Array(question.options.enumerated()), id: \.offset) { idx, option in
                let isAnswered = selectedOption != nil
                let isSelected = selectedOption == idx
                let isRight = idx == question.answerIndex

                let fill: Color = if !isAnswered {
                    GuitarTheme.surface
                } else if isRight {
                    GuitarTheme.primary
                } else if isSelected {
                    GuitarTheme.pink
                } else {
                    GuitarTheme.raised
                }

                let lip: Color = if !isAnswered {
                    GuitarTheme.lip
                } else if isRight {
                    GuitarTheme.primaryDeep
                } else if isSelected {
                    GuitarTheme.lipColor(for: GuitarTheme.pink)
                } else {
                    GuitarTheme.lip
                }

                let fg: Color = if !isAnswered {
                    GuitarTheme.ink
                } else if isRight || isSelected {
                    .white
                } else {
                    GuitarTheme.muted
                }

                Button {
                    submitAnswer(idx, for: question)
                } label: {
                    HStack(spacing: 8) {
                        Text(option)
                            .font(.system(isCompactHeight ? .headline : .title3, design: .rounded, weight: .bold))
                            .multilineTextAlignment(.center)
                        if isAnswered && (isRight || isSelected) {
                            Image(systemName: isRight ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .font(.body.weight(.bold))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .buttonStyle(
                    GuitarButtonStyle(
                        primary: isAnswered && (isRight || isSelected),
                        fill: fill,
                        lip: lip,
                        foreground: fg,
                        minHeight: buttonMinHeight,
                        radius: 20
                    )
                )
                .disabled(selectedOption != nil)
            }
        }
    }

    private func summaryCard(isCompactHeight: Bool) -> some View {
        let stars = EasyStars.count(done: correctCount, total: max(1, questions.count))
        return HStack(spacing: isCompactHeight ? 20 : 28) {
            VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 12) {
                StarRow(filled: stars, size: isCompactHeight ? 30 : 38)

                Text("\(accuracyPercent)%")
                    .font(.system(size: isCompactHeight ? 46 : 60, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(GuitarTheme.mint)

                Text("\(correctCount)/\(max(1, questions.count)) câu đúng · \(selectedMode.title)")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)

                if isNewRecord {
                    Label("Kỷ lục mới!", systemImage: "crown.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(GuitarTheme.tangerine, in: Capsule())
                }
            }

            Spacer(minLength: 12)

            VStack(spacing: 12) {
                Button("Chơi lại") {
                    startRound(mode: selectedMode, playImmediately: true)
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: isCompactHeight ? 48 : 56))

                Button("Đổi chế độ") {
                    let modes = EarTrainingMode.allCases
                    let nextIndex = ((modes.firstIndex(of: selectedMode) ?? 0) + 1) % modes.count
                    startRound(mode: modes[nextIndex], playImmediately: true)
                }
                .buttonStyle(GuitarButtonStyle(primary: false, minHeight: isCompactHeight ? 48 : 56))
            }
            .frame(maxWidth: 240)
        }
        .guitarCard(padding: isCompactHeight ? 18 : 26, radius: 24)
    }

    // MARK: - Round Flow & Audio

    private func startRound(mode: EarTrainingMode, playImmediately: Bool) {
        advanceWorkItem?.cancel()
        selectedMode = mode
        roundSeed &+= 1
        let seed = UInt64(Date.timeIntervalSinceReferenceDate.bitPattern) ^ roundSeed
        questions = EarTrainerEngine.makeRound(
            mode: mode,
            chords: curriculum?.chords ?? [],
            count: 8,
            seed: seed,
            allowQualityRepeats: true
        )
        questionIndex = 0
        selectedOption = nil
        correctCount = 0
        combo = 0
        isFinished = false
        isNewRecord = false

        if playImmediately, let first = questions.first {
            let work = DispatchWorkItem {
                playAudio(for: first)
            }
            advanceWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: work)
        }
    }

    private func submitAnswer(_ index: Int, for question: EarQuestion) {
        guard selectedOption == nil else { return }
        selectedOption = index
        feedbackTrigger += 1
        let isCorrect = index == question.answerIndex
        if isCorrect {
            correctCount += 1
            combo += 1
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        } else {
            combo = 0
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }

        advanceWorkItem?.cancel()
        let delay: TimeInterval = question.chordName != nil ? 1.25 : 0.95
        let work = DispatchWorkItem {
            if questionIndex + 1 < questions.count {
                questionIndex += 1
                selectedOption = nil
                if let next = currentQuestion {
                    playAudio(for: next)
                }
            } else {
                finishRound()
            }
        }
        advanceWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func finishRound() {
        audio.stop()
        isFinished = true
        let score = accuracyPercent
        if score > bestPercent {
            bestPercent = score
            UserDefaults.standard.set(score, forKey: "studio.earBest.v1")
            isNewRecord = true
        }
        onObserveSkill(selectedMode.skillKey, correctCount, max(1, questions.count))
    }

    private func playAudio(for question: EarQuestion) {
        if let chordName = question.chordName, let shape = chordShape(named: chordName) {
            let samples = PracticeSound.chord(
                frets: shape.frets,
                stroke: "d",
                length: 1.6,
                instrument: instrument
            )
            audio.playSamples(samples, loop: false)
        } else if let m1 = question.firstMidi, let m2 = question.secondMidi {
            let samples = PracticeSound.interval(
                firstMidi: m1,
                secondMidi: m2,
                harmonic: question.harmonic,
                instrument: instrument
            )
            audio.playSamples(samples, loop: false)
        }
    }

    private func chordShape(named name: String) -> ChordShape? {
        if let found = curriculum?.chords.first(where: { $0.name == name }) {
            return found
        }
        let fallbackFrets: [String: ([Int?], [Int], Int)] = [
            "Em": ([0, 2, 2, 0, 0, 0], [0, 2, 3, 0, 0, 0], 6),
            "Am": ([nil, 0, 2, 2, 1, 0], [0, 0, 2, 3, 1, 0], 5),
            "C": ([nil, 3, 2, 0, 1, 0], [0, 3, 2, 0, 1, 0], 5),
            "G": ([3, 2, 0, 0, 0, 3], [2, 1, 0, 0, 0, 3], 6),
            "D": ([nil, nil, 0, 2, 3, 2], [0, 0, 0, 1, 3, 2], 4),
            "Dm": ([nil, nil, 0, 2, 3, 1], [0, 0, 0, 2, 3, 1], 4),
            "E": ([0, 2, 2, 1, 0, 0], [0, 2, 3, 1, 0, 0], 6),
            "A": ([nil, 0, 2, 2, 2, 0], [0, 0, 1, 2, 3, 0], 5),
        ]
        guard let spec = fallbackFrets[name] else { return nil }
        return ChordShape(name: name, frets: spec.0, fingers: spec.1, root: spec.2, barre: nil)
    }
}
