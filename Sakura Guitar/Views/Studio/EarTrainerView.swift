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

    private var isRegularWidth: Bool {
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
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                topBar
                modeSelectorRow

                if isFinished {
                    summaryCard
                } else if let question = currentQuestion {
                    roundBody(question)
                }
            }
            .frame(maxWidth: isRegularWidth ? 1200 : GuitarTheme.readableMaxWidth)
            .padding(.horizontal, isRegularWidth ? 28 : 18)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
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
        HStack {
            GuitarBackButton {
                advanceWorkItem?.cancel()
                audio.stop()
                dismiss()
            }

            Spacer()

            if bestPercent > 0 {
                Label("Kỷ lục \(bestPercent)%", systemImage: "trophy.fill")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.gold)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(GuitarTheme.gold.opacity(0.14), in: Capsule())
            }
        }
        .overlay {
            Text("Luyện tai nghe")
                .font(.system(.headline, design: .rounded, weight: .bold))
        }
    }

    private var modeSelectorRow: some View {
        HStack(spacing: 8) {
            ForEach(EarTrainingMode.allCases) { mode in
                let selected = mode == selectedMode
                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    startRound(mode: mode, playImmediately: true)
                } label: {
                    Text(mode.title)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .foregroundStyle(selected ? GuitarTheme.onMint : .white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .padding(.horizontal, 10)
                        .background(selected ? GuitarTheme.mint : GuitarTheme.surface, in: Capsule())
                        .overlay(
                            Capsule()
                                .stroke(selected ? .clear : .white.opacity(0.08), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func roundBody(_ question: EarQuestion) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            progressHeader

            if isRegularWidth {
                HStack(alignment: .top, spacing: 24) {
                    promptAudioCard(question)
                        .frame(maxWidth: .infinity)
                    optionsGrid(question)
                        .frame(maxWidth: .infinity)
                }
            } else {
                promptAudioCard(question)
                optionsGrid(question)
            }

            if let error = audio.error {
                GuitarNotice(message: error, icon: "exclamationmark.circle")
            }
        }
    }

    private var progressHeader: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(0..<max(1, questions.count), id: \.self) { idx in
                    Capsule()
                        .fill(idx < questionIndex ? GuitarTheme.mint : (idx == questionIndex ? GuitarTheme.primary : GuitarTheme.raised))
                        .frame(height: 7)
                }
            }

            HStack {
                Text("Câu \(min(questionIndex + 1, max(1, questions.count)))/\(max(1, questions.count))")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.muted)
                Spacer()
                if combo >= 2 {
                    Label("Chuỗi ×\(combo)", systemImage: "flame.fill")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.onMint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(GuitarTheme.gold, in: Capsule())
                }
                Text("\(correctCount) đúng")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.mint)
            }
        }
    }

    private func promptAudioCard(_ question: EarQuestion) -> some View {
        VStack(spacing: 16) {
            Text(question.prompt)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)

            PulsingPlayButton(
                size: 96,
                systemImage: "speaker.wave.2.fill",
                tint: GuitarTheme.primary,
                accessibilityLabel: "Nghe lại âm thanh"
            ) {
                playAudio(for: question)
            }

            Text("Bấm để nghe lại")
                .font(.caption.weight(.bold))
                .foregroundStyle(GuitarTheme.muted)

            if selectedOption != nil {
                revealCard(for: question)
            }
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(.white.opacity(0.06), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func revealCard(for question: EarQuestion) -> some View {
        let isCorrect = selectedOption == question.answerIndex
        let correctAnswer = question.options.indices.contains(question.answerIndex) ? question.options[question.answerIndex] : ""
        VStack(spacing: 10) {
            Label(
                isCorrect ? "Chính xác!" : "Đáp án: \(correctAnswer)",
                systemImage: isCorrect ? "checkmark.circle.fill" : "info.circle.fill"
            )
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .foregroundStyle(isCorrect ? GuitarTheme.mint : GuitarTheme.gold)

            if let chordName = question.chordName, let shape = chordShape(named: chordName) {
                VStack(spacing: 4) {
                    ChordDiagramView(shape: shape, size: 118)
                    Text(shape.name)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.mint)
                }
            } else if let m1 = question.firstMidi, let m2 = question.secondMidi {
                let kindLabel = question.harmonic ? "Đánh cùng lúc" : "Đánh nối tiếp"
                Text("\(Pitch.letter(m1)) → \(Pitch.letter(m2)) · \(kindLabel)")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.lavender)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func optionsGrid(_ question: EarQuestion) -> some View {
        let cols = [
            GridItem(.flexible(), spacing: 12),
            GridItem(.flexible(), spacing: 12),
        ]
        return LazyVGrid(columns: cols, spacing: 12) {
            ForEach(Array(question.options.enumerated()), id: \.offset) { idx, option in
                Button {
                    submitAnswer(idx, for: question)
                } label: {
                    let isAnswered = selectedOption != nil
                    let isSelected = selectedOption == idx
                    let isRight = idx == question.answerIndex

                    let fill: Color = {
                        if !isAnswered { return GuitarTheme.surface }
                        if isRight { return GuitarTheme.mint }
                        if isSelected { return GuitarTheme.pink }
                        return GuitarTheme.surface.opacity(0.6)
                    }()

                    let textColor: Color = {
                        if isAnswered && isRight { return GuitarTheme.onMint }
                        return .white
                    }()

                    HStack(spacing: 8) {
                        Text(option)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .multilineTextAlignment(.center)
                        if isAnswered && (isRight || isSelected) {
                            Image(systemName: isRight ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .font(.body.weight(.bold))
                        }
                    }
                    .foregroundStyle(textColor)
                    .frame(maxWidth: .infinity, minHeight: 72)
                    .padding(.horizontal, 12)
                    .background(fill, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(.white.opacity(isAnswered ? 0.04 : 0.08), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .disabled(selectedOption != nil)
            }
        }
    }

    private var summaryCard: some View {
        let stars = EasyStars.count(done: correctCount, total: max(1, questions.count))
        return Group {
            if isRegularWidth {
                HStack(alignment: .center, spacing: 24) {
                    celebrationHero(stars: stars)
                    celebrationActions
                }
            } else {
                VStack(spacing: 18) {
                    celebrationHero(stars: stars)
                    celebrationActions
                }
            }
        }
        .padding(.top, 8)
    }

    private func celebrationHero(stars: Int) -> some View {
        VStack(spacing: 14) {
            StarRow(filled: stars, size: 36)

            Text("\(accuracyPercent)%")
                .font(.system(size: 58, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(GuitarTheme.mint)

            Text("\(correctCount)/\(max(1, questions.count)) câu đúng · \(selectedMode.title)")
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(.white)

            if isNewRecord {
                Label("Kỷ lục mới!", systemImage: "crown.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.onMint)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.gold, in: Capsule())
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(.white.opacity(0.06), lineWidth: 1)
        )
    }

    private var celebrationActions: some View {
        VStack(spacing: 12) {
            Button("Chơi lại") {
                startRound(mode: selectedMode, playImmediately: true)
            }
            .buttonStyle(GuitarButtonStyle(primary: true))

            Button("Đổi chế độ") {
                let modes = EarTrainingMode.allCases
                let nextIndex = ((modes.firstIndex(of: selectedMode) ?? 0) + 1) % modes.count
                startRound(mode: modes[nextIndex], playImmediately: true)
            }
            .buttonStyle(GuitarButtonStyle(primary: false))
        }
        .frame(maxWidth: .infinity)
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
            seed: seed
        )
        questionIndex = 0
        selectedOption = nil
        correctCount = 0
        combo = 0
        isFinished = false
        isNewRecord = false

        if playImmediately, let first = questions.first {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                playAudio(for: first)
            }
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
