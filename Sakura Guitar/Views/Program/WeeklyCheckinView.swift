import SwiftUI

struct WeeklyCheckinView: View {
    let curriculum: Curriculum
    let plan: ProgramPlan
    let tracker: SkillTracker
    let lastSnapshot: PlacementSnapshot?
    let audio: GuitarAudio
    let onComplete: (_ newLevel: Int, _ accuracy: Double, _ updatedTracker: SkillTracker, _ jumpStage: Int?) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage("guitar.referenceA4") private var referenceA4 = 440
    @AppStorage("guitar.placement.v1") private var storedPlacement = Data()
    @State private var questions: [QuizQuestion] = []
    @State private var qIndex = 0
    @State private var correctCount = 0
    @State private var catCorrect: [String: Int] = [:]
    @State private var catTotal: [String: Int] = [:]
    @State private var step = 0 // 0=quiz, 1=mic fretted, 2=result
    @State private var micHits = 0
    @State private var micIdx = 0
    @State private var streak = 0
    @State private var micTaken = false
    @State private var micTargetStart = Date.now
    @State private var micTimerProgress: Double = 0
    @State private var micTaskToken = UUID()
    @State private var newLevel = 0
    @State private var updatedTracker = SkillTracker()
    @State private var computedSnapshot: PlacementSnapshot?
    @State private var offerStageJump: Int?

    private let model = PlacementModel.bundled()

    private var safeReferenceA4: Int {
        (435...445).contains(referenceA4) ? referenceA4 : 440
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    if step == 0 {
                        quizStep
                    } else if step == 1 {
                        micStep
                    } else {
                        summaryStep
                    }
                }
                .guitarPage()
            }
            .foregroundStyle(GuitarTheme.ink)
            .background(GuitarTheme.background.ignoresSafeArea())
            .navigationTitle("Kiểm tra tuần")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(GuitarTheme.background, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        micTaskToken = UUID()
                        audio.stop()
                        dismiss()
                    }
                    .foregroundStyle(GuitarTheme.muted)
                }
            }
        }
        .onAppear { buildQuestions() }
        .onDisappear {
            micTaskToken = UUID()
            audio.stop()
        }
        .onChange(of: audio.reading) { _, reading in
            handleMicReading(reading)
        }
    }

    private var quizStep: some View {
        VStack(spacing: 16) {
            Text("\(min(qIndex + 1, max(1, questions.count)))/\(max(1, questions.count))")
                .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(GuitarTheme.mint)

            if questions.indices.contains(qIndex) {
                let question = questions[qIndex]
                QuizPromptView(prompt: question.prompt)
                    .guitarCard()

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(Array(question.options.enumerated()), id: \.offset) { idx, title in
                        Button {
                            let hit = idx == question.answerIndex
                            if hit { correctCount += 1 }
                            catTotal[question.skill, default: 0] += 1
                            if hit { catCorrect[question.skill, default: 0] += 1 }

                            if qIndex + 1 < questions.count {
                                qIndex += 1
                            } else {
                                startMicCheckinStep()
                            }
                        } label: {
                            Text(title)
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.ink)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                                .overlay(RoundedRectangle(cornerRadius: 18).stroke(GuitarTheme.border, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var micStep: some View {
        let targets = curriculum.placement.micTasks.fretted.targets
        let target = targets[min(micIdx, max(0, targets.count - 1))]

        return VStack(spacing: 14) {
            HStack {
                Text("Gảy nốt kiểm tra")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                Spacer()
                Text("\(min(micIdx + 1, max(1, targets.count)))/\(max(1, targets.count))")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.muted)
            }

            HStack(spacing: 12) {
                Text("\(Pitch.letter(target.midi)) · Dây \(target.string), phím \(target.fret)")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.mint)
                Spacer()
                ProgressView(value: max(0, 1.0 - micTimerProgress))
                    .tint(GuitarTheme.mint)
                    .frame(width: 80)
            }

            FretboardView(
                frets: 0...4,
                highlights: [FretHighlight(string: target.string, fret: target.fret, label: "\(target.fret)")],
                rowHeight: 28
            )
            .guitarCard()

            if let error = audio.error {
                GuitarNotice(message: error, icon: "exclamationmark.circle", tint: GuitarTheme.warning)
            }

            Button("Bỏ qua") {
                micTaken = false
                computeOutcome()
            }
            .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 48))
        }
    }

    private var summaryStep: some View {
        let accuracy = Double(correctCount) / Double(max(1, questions.count))
        let levelName = model?.levels[safe: newLevel] ?? "Cơ bản"

        return VStack(spacing: 18) {
            VStack(spacing: 8) {
                Text("Ước tính tuần")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.muted)
                Text(levelName)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                Text("\(correctCount)/\(max(1, questions.count)) đúng")
                    .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.mint)
            }
            .padding(22)
            .frame(maxWidth: .infinity)
            .background(GuitarTheme.heroGradient, in: RoundedRectangle(cornerRadius: 24))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(GuitarTheme.border, lineWidth: 1.5))

            if let jump = offerStageJump {
                Button("Lên trình → chặng \(jump)") {
                    persistCheckinSnapshotIfAvailable()
                    onComplete(newLevel, accuracy, updatedTracker, jump)
                    dismiss()
                }
                .buttonStyle(GuitarButtonStyle(primary: true))
            }

            Button("Xong") {
                persistCheckinSnapshotIfAvailable()
                onComplete(newLevel, accuracy, updatedTracker, nil)
                dismiss()
            }
            .buttonStyle(GuitarButtonStyle(primary: offerStageJump == nil))
        }
    }

    private func buildQuestions() {
        var rng = SplitMix64(seed: UInt64.random(in: 1...UInt64.max))
        let stageIdx = plan.currentStageIndex(curriculum: curriculum)
        let reachedSkills = curriculum.stages.filter { $0.index <= stageIdx }.flatMap(\.skills)
        let topSkills = Array(Set(reachedSkills)).prefix(3)
        var picked: [QuizQuestion] = []

        for skill in topSkills {
            if let drill = curriculum.drills.first(where: { $0.skill == skill && $0.quiz != "noteToFret" }) {
                picked.append(contentsOf: QuizEngine.make(drill: drill, chords: curriculum.chords, count: 2, rng: &rng))
            }
        }
        while picked.count < 6, let fallback = curriculum.drills.first(where: { $0.quiz != "noteToFret" }) {
            picked.append(contentsOf: QuizEngine.make(drill: fallback, chords: curriculum.chords, count: 2, rng: &rng))
        }
        questions = Array(picked.prefix(6))
    }

    private func startMicCheckinStep() {
        step = 1
        micIdx = 0
        micHits = 0
        streak = 0
        micTaken = false
        micTimerProgress = 0
        micTargetStart = .now
        audio.listen()

        let token = UUID()
        micTaskToken = token
        let targetCount = curriculum.placement.micTasks.fretted.targets.count
        Task {
            while micTaskToken == token && step == 1 {
                let elapsed = Date.now.timeIntervalSince(micTargetStart)
                micTimerProgress = min(1.0, elapsed / 8.0)
                if elapsed >= 8.0 {
                    if micIdx + 1 < targetCount {
                        micIdx += 1
                        streak = 0
                        micTimerProgress = 0
                        micTargetStart = .now
                    } else {
                        computeOutcome()
                        return
                    }
                }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private func persistCheckinSnapshotIfAvailable() {
        guard let snapshot = computedSnapshot else { return }
        storedPlacement = PlacementHistoryStore.saveLatest(snapshot)
        PlacementHistoryStore.append(features: snapshot.features, level: snapshot.level)
    }

    private func handleMicReading(_ reading: PitchReading?) {
        guard step == 1, let reading else {
            streak = 0
            return
        }
        let targets = curriculum.placement.micTasks.fretted.targets
        guard targets.indices.contains(micIdx) else { return }
        let targetMidi = targets[micIdx].midi
        let ref = safeReferenceA4
        if Pitch.midi(reading.frequency, reference: ref) == targetMidi &&
            abs(Pitch.cents(reading.frequency, from: Pitch.frequency(targetMidi, reference: ref))) <= 50 {
            streak += 1
            if streak >= 3 {
                micTaken = true
                micHits += 1
                streak = 0
                if micIdx + 1 < targets.count {
                    micIdx += 1
                    micTimerProgress = 0
                    micTargetStart = .now
                } else {
                    computeOutcome()
                }
            }
        } else {
            streak = 0
        }
    }

    private func computeOutcome() {
        micTaskToken = UUID()
        audio.stop()
        let prev = lastSnapshot?.features
        var nextTracker = tracker
        for (skill, total) in catTotal {
            nextTracker.observe(skill: skill, correct: catCorrect[skill] ?? 0, total: total, guess: 0.25)
        }

        func skillRatio(_ skill: String, fallback: Double) -> Double {
            if let t = catTotal[skill], t > 0 {
                return Double(catCorrect[skill] ?? 0) / Double(t)
            }
            return fallback
        }

        let frettedRatio = micTaken
            ? Double(micHits) / Double(max(1, curriculum.placement.micTasks.fretted.targets.count))
            : (prev?.micFretted ?? 0)

        let features = PlacementFeatures(
            experience: prev?.experience ?? 0.33,
            chordsKnown: prev?.chordsKnown ?? 0.33,
            readsTab: prev?.readsTab ?? 1.0,
            quizFret: skillRatio("fretNotes", fallback: prev?.quizFret ?? 0.5),
            quizTab: skillRatio("tabReading", fallback: prev?.quizTab ?? 0.5),
            quizStaff: skillRatio("sheetReading", fallback: prev?.quizStaff ?? 0.5),
            quizChord: skillRatio("openChords", fallback: prev?.quizChord ?? 0.5),
            quizRhythm: skillRatio("rhythm", fallback: prev?.quizRhythm ?? 0.5),
            responseTime: prev?.responseTime ?? 0.4,
            micOpenStrings: prev?.micOpenStrings ?? (micTaken ? 0.8 : 0),
            micFretted: frettedRatio,
            micMelody: prev?.micMelody ?? 0,
            micStrum: prev?.micStrum ?? 0,
            micTaken: (micTaken || (prev?.micTaken ?? 0) > 0.5) ? 1.0 : 0.0
        )

        let probs = model?.predict(features) ?? [1, 0, 0, 0]
        let lvl = model?.level(for: features) ?? plan.level
        newLevel = lvl
        updatedTracker = nextTracker
        computedSnapshot = PlacementSnapshot(features: features, level: lvl, probabilities: probs, date: .now)
        let targetStage = ProgramPlan.startStage(for: lvl)
        if lvl > plan.level && targetStage > plan.currentStageIndex(curriculum: curriculum) {
            offerStageJump = targetStage
        } else {
            offerStageJump = nil
        }
        step = 2
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
