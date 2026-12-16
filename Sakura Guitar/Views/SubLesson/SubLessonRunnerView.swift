import SwiftUI

struct SubLessonRunnerView: View {
    let subLesson: SubLesson
    let curriculum: Curriculum
    let audio: GuitarAudio
    @Binding var heartsState: HeartsState
    @Binding var starStore: StarProgressStore
    let onMarkItemsCompleted: ([String]) -> Void
    let onOpenPaywall: () -> Void
    var onOpenNextSubLesson: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @AppStorage("guitar.skills.v1") private var storedSkills = Data()

    @State private var stepIndex = 0
    @State private var hand3DSelectedPoseIndex = 0
    @State private var hand3DCompleted = false
    @State private var hand3DMicVerified = false
    @State private var step1Diagnosis: TutorDiagnosis?
    @State private var verifiedPoseIndices: Set<Int> = []
    @State private var autoAdvancePoseTask: Task<Void, Never>?
    @State private var theoryCompleted = false
    @State private var drillScoresByStep: [Int: Double] = [:]
    @State private var practiceScoresByStep: [Int: Double] = [:]
    @State private var reviewScoresByStep: [Int: Double] = [:]
    @State private var replayCount = 0

    @State private var practiceVisualTab = 0 // 0 = 3D Hand, 1 = Score/Diagram
    @State private var practiceGuidedMode = true
    @State private var practiceLiveDiagnosis: TutorDiagnosis?
    @State private var activePlayAlongLesson: GuitarLesson?
    @State private var pendingPlayAlongAccuracy: Double?
    @State private var heartShakeOffset: CGFloat = 0

    @State private var finished = false
    @State private var earnedStars = 0
    @State private var finalPercent = 0
    @State private var visibleStars = 0
    @State private var reviewQuestionsCache: [Int: [QuizQuestion]] = [:]

    private var exercises: [SubExercise] {
        subLesson.exercises
    }

    private var currentExercise: SubExercise? {
        guard exercises.indices.contains(stepIndex) else { return nil }
        return exercises[stepIndex]
    }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.height < 520
            let hPad: CGFloat = compact ? 16 : 26
            let vPad: CGFloat = compact ? 8 : 14
            let maxW: CGFloat = 1360
            let resolvedWidth = max(320, min(maxW, proxy.size.width) - hPad * 2)

            VStack(spacing: compact ? 8 : 14) {
                topBar(compact: compact)
                    .frame(width: resolvedWidth)

                if finished {
                    victoryView(resolvedWidth: resolvedWidth, compact: compact)
                        .frame(width: resolvedWidth)
                        .frame(maxHeight: .infinity)
                } else if let exercise = currentExercise {
                    exerciseStage(exercise, resolvedWidth: resolvedWidth, compact: compact)
                        .frame(width: resolvedWidth)
                        .frame(maxHeight: .infinity)
                }
            }
            .padding(.horizontal, hPad)
            .padding(.vertical, vPad)
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .top)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.light)
        .onAppear {
            heartsState.refreshRegeneration(now: Date.now.timeIntervalSince1970)
            preloadReviewQuestionsIfNeeded()
        }
        .onDisappear {
            autoAdvancePoseTask?.cancel()
            autoAdvancePoseTask = nil
            audio.stop()
            VoiceTutor.shared.stop()
        }
        .fullScreenCover(item: $activePlayAlongLesson) { lesson in
            PlayAlongView(
                lesson: lesson,
                audio: audio,
                chords: curriculum.chords,
                initialGuidedPhraseMode: practiceGuidedMode && lesson.barCount >= 2,
                onFinish: { result in
                    let hits = result.perfect + result.good
                    recordSkillObservation(skills: lesson.skills ?? [], correct: hits, total: result.total, guess: 0.15)
                    pendingPlayAlongAccuracy = result.accuracy
                },
                onClose: {
                    activePlayAlongLesson = nil
                    if let acc = pendingPlayAlongAccuracy {
                        pendingPlayAlongAccuracy = nil
                        practiceScoresByStep[stepIndex] = acc
                        advanceStep()
                    }
                }
            )
        }
    }

    // MARK: - Top Exercise & Hearts Header

    private func topBar(compact: Bool) -> some View {
        HStack(spacing: compact ? 8 : 12) {
            GuitarBackButton {
                audio.stop()
                VoiceTutor.shared.stop()
                dismiss()
            }

            HStack(spacing: 8) {
                Text(tierCleanTitle(subLesson.tier))
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.chipInactiveText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(GuitarTheme.surfaceMuted, in: Capsule())

                Text(subLesson.title)
                    .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            stepProgressStrip(compact: compact)

            heartsPill(compact: compact)
        }
        .frame(minHeight: 44)
    }

    private func tierCleanTitle(_ tier: DifficultyTier) -> String {
        switch tier {
        case .beginner: "Nhập môn"
        case .elementary: "Cơ bản"
        case .intermediate: "Trung cấp"
        case .advanced: "Nâng cao"
        }
    }

    private func stepIcon(for exercise: SubExercise) -> SakuraIconName {
        switch exercise {
        case .hand3D: .hand3d
        case .theory: .theory
        case .drill: .quiz
        case .practice: .guitar
        case .spacedReview: .refresh
        }
    }

    private func stepProgressStrip(compact: Bool) -> some View {
        HStack(spacing: compact ? 4 : 6) {
            ForEach(Array(exercises.enumerated()), id: \.offset) { idx, ex in
                let isDone = finished || idx < stepIndex
                let isCurrent = !finished && idx == stepIndex
                HStack(spacing: 5) {
                    ZStack {
                        Circle()
                            .fill(
                                isDone
                                    ? GuitarTheme.mintSoft
                                    : (isCurrent ? GuitarTheme.primary : GuitarTheme.border.opacity(0.75))
                            )
                            .frame(width: 18, height: 18)

                        if isDone {
                            SakuraIcon(.check, size: 10, color: GuitarTheme.primary)
                        } else {
                            Text("\(idx + 1)")
                                .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(isCurrent ? .white : GuitarTheme.inkSecondary)
                        }
                    }

                    SakuraIcon(
                        stepIcon(for: ex),
                        size: compact ? 13 : 14,
                        color: isCurrent ? GuitarTheme.ink : (isDone ? GuitarTheme.primary : GuitarTheme.inkSecondary)
                    )
                }
                .padding(.horizontal, compact ? 7 : 9)
                .padding(.vertical, 5)
                .background(
                    isCurrent || isDone ? GuitarTheme.surface : GuitarTheme.surfaceMuted,
                    in: Capsule()
                )
                .overlay(
                    Capsule().stroke(
                        isCurrent ? GuitarTheme.primary : (isDone ? GuitarTheme.primary.opacity(0.4) : GuitarTheme.border),
                        lineWidth: isCurrent ? 1.5 : 1
                    )
                )
                .shadow(color: isCurrent ? Color.black.opacity(0.04) : .clear, radius: 4, y: 1.5)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Bước \(idx + 1): \(ex.shortLabel)")
            }
        }
    }

    private func heartsPill(compact: Bool) -> some View {
        Button {
            onOpenPaywall()
        } label: {
            HStack(spacing: 5) {
                SakuraIcon(
                    heartsState.isSubscriber ? .crown : (heartsState.hearts > 0 ? .heartFilled : .heart),
                    size: 14,
                    color: heartsState.isSubscriber ? GuitarTheme.starGold : GuitarTheme.pink
                )
                if heartsState.isSubscriber {
                    Text("PRO")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                } else {
                    Text("\(heartsState.hearts)/\(HeartsState.maxFreeHearts)")
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(heartsState.hearts <= 1 ? GuitarTheme.pink : GuitarTheme.ink)
                }
            }
            .padding(.horizontal, compact ? 10 : 12)
            .frame(height: 36)
            .guitarHairlinePill(
                border: heartsState.hearts <= 1 && !heartsState.isSubscriber
                    ? GuitarTheme.pink.opacity(0.6)
                    : GuitarTheme.border
            )
            .frame(minHeight: 44)
            .offset(x: heartShakeOffset)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(heartsState.isSubscriber ? "Sakura Pro không giới hạn mạng" : "Còn \(heartsState.hearts) mạng")
    }

    // MARK: - Exercise Stage Switch

    @ViewBuilder
    private func exerciseStage(_ exercise: SubExercise, resolvedWidth: CGFloat, compact: Bool) -> some View {
        switch exercise {
        case .hand3D(let title, let chordNames, let lessonID):
            hand3DStage(
                title: title,
                chordNames: chordNames,
                lessonID: lessonID,
                resolvedWidth: resolvedWidth,
                compact: compact
            )

        case .theory(let cardID):
            if let card = curriculum.theory.first(where: { $0.id == cardID }) {
                TheoryCardsView(
                    card: card,
                    chords: curriculum.chords,
                    onComplete: {
                        theoryCompleted = true
                        advanceStep()
                    },
                    onClose: nil,
                    embedded: true
                )
                .id("theory-\(stepIndex)-\(card.id)")
            } else {
                fallbackStepCard(title: "Kiến thức nền", subtitle: subLesson.subtitle) {
                    theoryCompleted = true
                    advanceStep()
                }
            }

        case .drill(let drillID):
            if let drill = curriculum.drills.first(where: { $0.id == drillID }) {
                let currentStep = stepIndex
                QuizView(
                    drill: drill,
                    chords: curriculum.chords,
                    onDone: { correct, total in
                        recordSkillObservation(skills: [drill.skill], correct: correct, total: total, guess: 0.25)
                    },
                    onClose: { dismiss() },
                    badgeTitle: "Bước \(stepIndex + 1)/\(exercises.count) · Kiểm tra nhanh",
                    embedded: true,
                    onMistake: handleQuizMistake,
                    canInteract: {
                        heartsState.canStartLesson(now: Date.now.timeIntervalSince1970)
                    },
                    onBlockedInteraction: {
                        triggerHeartShake()
                        onOpenPaywall()
                    },
                    onFinishWithAccuracy: { acc in
                        drillScoresByStep[currentStep] = acc
                        advanceStep()
                    }
                )
                .id("drill-\(replayCount)-\(stepIndex)-\(drillID)")
            } else {
                fallbackStepCard(title: "Kiểm tra nhanh", subtitle: subLesson.subtitle) {
                    drillScoresByStep[stepIndex] = 0.85
                    advanceStep()
                }
            }

        case .practice(let lessonID):
            if let lesson = curriculum.lesson(lessonID) {
                practiceStage(lesson: lesson, resolvedWidth: resolvedWidth, compact: compact)
            } else {
                fallbackStepCard(title: "Thực hành đàn", subtitle: subLesson.subtitle) {
                    practiceScoresByStep[stepIndex] = 0.85
                    advanceStep()
                }
            }

        case .spacedReview(let reviewIDs, let currentIDs):
            let currentStep = stepIndex
            let questions = reviewQuestionsCache[stepIndex] ?? buildReviewQuestions(reviewItemIDs: reviewIDs, currentItemIDs: currentIDs)
            QuizView(
                title: "Ôn bài cũ & Bài mới",
                questions: questions,
                chords: curriculum.chords,
                badgeTitle: "Bước \(stepIndex + 1)/\(exercises.count) · Ôn bài cũ & Củng cố",
                embedded: true,
                onDone: { correct, total in
                    recordSkillObservation(
                        skills: skillsForItems(reviewIDs + currentIDs),
                        correct: correct,
                        total: total,
                        guess: 0.25
                    )
                },
                onMistake: handleQuizMistake,
                canInteract: {
                    heartsState.canStartLesson(now: Date.now.timeIntervalSince1970)
                },
                onBlockedInteraction: {
                    triggerHeartShake()
                    onOpenPaywall()
                },
                onFinishWithAccuracy: { acc in
                    reviewScoresByStep[currentStep] = acc
                    advanceStep()
                }
            )
            .id("review-\(replayCount)-\(stepIndex)")
        }
    }

    // MARK: - Step 1: 3D Hand Placement Coach + Synced Visual Diagram Card

    private func hand3DStage(
        title: String,
        chordNames: [String],
        lessonID: String?,
        resolvedWidth: CGFloat,
        compact: Bool
    ) -> some View {
        let gap: CGFloat = compact ? 12 : 20
        let rightW = min(compact ? 286 : 400, max(236, (resolvedWidth - gap) * 0.37))
        let resolvedPoses = resolvePoses(chordNames: chordNames, lessonID: lessonID, title: title)
        let clampedPoseIdx = min(max(0, hand3DSelectedPoseIndex), max(0, resolvedPoses.count - 1))
        let activePose = resolvedPoses.indices.contains(clampedPoseIdx) ? resolvedPoses[clampedPoseIdx] : resolvedPoses.first
        let activeChordShape = activePose?.chordName.flatMap { curriculum.chord($0) }
        let isCurrentPoseVerified = verifiedPoseIndices.contains(clampedPoseIdx) || hand3DMicVerified
        let heardWrongNote: (string: Int, fret: Int)? = if let diag = step1Diagnosis, let ps = diag.problemString {
            (string: ps, fret: diag.problemFret ?? diag.targetFret ?? 0)
        } else {
            nil
        }

        return HStack(alignment: .center, spacing: gap) {
            Hand3DCoachView(
                poses: resolvedPoses,
                audio: audio,
                compact: compact,
                externalPoseIndex: clampedPoseIdx,
                onPoseIndexChanged: { idx in
                    autoAdvancePoseTask?.cancel()
                    autoAdvancePoseTask = nil
                    step1Diagnosis = nil
                    hand3DSelectedPoseIndex = idx
                },
                onMicVerified: {
                    step1Diagnosis = nil
                    verifiedPoseIndices.insert(clampedPoseIdx)
                    if verifiedPoseIndices.count >= resolvedPoses.count {
                        hand3DMicVerified = true
                    }
                    if clampedPoseIdx + 1 < resolvedPoses.count {
                        let nextIdx = clampedPoseIdx + 1
                        autoAdvancePoseTask?.cancel()
                        autoAdvancePoseTask = Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(900))
                            guard !Task.isCancelled else { return }
                            step1Diagnosis = nil
                            hand3DSelectedPoseIndex = nextIdx
                        }
                    } else {
                        hand3DMicVerified = true
                    }
                },
                onDiagnosisChanged: { diag in
                    step1Diagnosis = diag
                }
            )
            .id("hand3d-\(replayCount)-\(stepIndex)")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .guitarCard(padding: compact ? 6 : 12, radius: 22)

            VStack(alignment: .leading, spacing: compact ? 8 : 14) {
                step1RightHeader(
                    poses: resolvedPoses,
                    activeIndex: clampedPoseIdx,
                    activeShape: activeChordShape,
                    fallbackTitle: activePose?.title ?? title,
                    compact: compact
                )

                if let shape = activeChordShape {
                    let verifiedMap: [Int: Bool] = if isCurrentPoseVerified {
                        Dictionary(uniqueKeysWithValues: (0..<6).compactMap { col in
                            shape.frets[col] != nil ? (6 - col, true) : nil
                        })
                    } else {
                        step1Diagnosis?.stringStatuses ?? [:]
                    }

                    VStack(spacing: compact ? 8 : 12) {
                        Spacer(minLength: 0)

                        ChordDiagramView(
                            shape: shape,
                            size: compact ? 132 : 224,
                            problemString: step1Diagnosis?.problemString,
                            verifiedStrings: verifiedMap
                        )

                        HStack(spacing: 16) {
                            HStack(spacing: 5) {
                                Circle()
                                    .stroke(GuitarTheme.primary, lineWidth: 2)
                                    .frame(width: 8, height: 8)
                                Text("Buông")
                                    .font(.system(.caption2, design: .rounded, weight: .semibold))
                                    .foregroundStyle(GuitarTheme.inkSecondary)
                            }
                            HStack(spacing: 4) {
                                Text("×")
                                    .font(.system(size: 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(GuitarTheme.inkSecondary)
                                Text("Nghỉ")
                                    .font(.system(.caption2, design: .rounded, weight: .semibold))
                                    .foregroundStyle(GuitarTheme.inkSecondary)
                            }
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(compact ? 10 : 16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(GuitarTheme.subSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(
                                step1Diagnosis != nil
                                    ? GuitarTheme.pink.opacity(0.65)
                                    : (isCurrentPoseVerified ? GuitarTheme.primary.opacity(0.55) : GuitarTheme.border),
                                lineWidth: (step1Diagnosis != nil || isCurrentPoseVerified) ? 1.5 : 1
                            )
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .onTapGesture {
                        if let activePose {
                            playPosePreview(activePose)
                        }
                    }
                } else {
                    let spec = fretboardDiagramSpec(for: activePose, lessonID: lessonID)
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        FretboardView(
                            frets: spec.frets,
                            highlights: spec.highlights,
                            rowHeight: compact ? 24 : 36,
                            heardWrongNote: heardWrongNote
                        ) { string, fret in
                            let midi = Tuning.standard.midi(for: string) + fret
                            let samples = PracticeSound.guitar(midi: midi, reference: 440, length: 1.0, instrument: instrument)
                            audio.playSamples(samples)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(compact ? 8 : 14)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(GuitarTheme.subSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(
                                step1Diagnosis != nil
                                    ? GuitarTheme.pink.opacity(0.65)
                                    : (isCurrentPoseVerified ? GuitarTheme.primary.opacity(0.55) : GuitarTheme.border),
                                lineWidth: (step1Diagnosis != nil || isCurrentPoseVerified) ? 1.5 : 1
                            )
                    )
                }

                if let diag = step1Diagnosis {
                    HStack(spacing: 6) {
                        SakuraIcon(.targetFront, size: 13.5, color: GuitarTheme.pink)
                        Text(diag.badgeText)
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5.5)
                    .background(GuitarTheme.roseSoft, in: Capsule())
                    .overlay(Capsule().stroke(GuitarTheme.pink.opacity(0.45), lineWidth: 1))
                    .frame(maxWidth: .infinity, alignment: .center)
                } else if isCurrentPoseVerified {
                    HStack(spacing: 6) {
                        SakuraIcon(.check, size: 14, color: GuitarTheme.primary)
                        Text("Đã bấm chuẩn")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.primary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.mintSoft, in: Capsule())
                    .frame(maxWidth: .infinity, alignment: .center)
                }

                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    hand3DCompleted = true
                    advanceStep()
                } label: {
                    HStack(spacing: 8) {
                        Text("Tiếp tục")
                        SakuraIcon(.back, size: 15, color: .white)
                            .scaleEffect(x: -1, y: 1)
                    }
                    .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 46 : 52, radius: 15))
            }
            .frame(maxHeight: .infinity)
            .guitarCard(padding: compact ? 12 : 18, radius: 22)
            .frame(width: rightW)
        }
    }

    @ViewBuilder
    private func step1RightHeader(
        poses: [Hand3DPose],
        activeIndex: Int,
        activeShape: ChordShape?,
        fallbackTitle: String,
        compact: Bool
    ) -> some View {
        let fullName = activeShape.map { Hand3DPoseEngine.chordDisplayName($0.name) }
        if poses.count > 1 {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: 10) {
                    step1ChordTabsTrack(poses: poses, activeIndex: activeIndex, compact: compact)
                    if let fullName {
                        Text(fullName)
                            .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: .semibold))
                            .foregroundStyle(GuitarTheme.inkSecondary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    Spacer(minLength: 0)
                }

                VStack(alignment: .leading, spacing: 5) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        step1ChordTabsTrack(poses: poses, activeIndex: activeIndex, compact: compact)
                    }
                    if let fullName {
                        Text(fullName)
                            .font(.system(.caption, design: .rounded, weight: .semibold))
                            .foregroundStyle(GuitarTheme.inkSecondary)
                            .lineLimit(1)
                    }
                }
            }
        } else if let shape = activeShape {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(shape.name)
                    .font(.system(compact ? .title3 : .title2, design: .rounded, weight: .heavy))
                    .foregroundStyle(GuitarTheme.ink)
                Text(Hand3DPoseEngine.chordDisplayName(shape.name))
                    .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(GuitarTheme.inkSecondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        } else {
            Text(fallbackTitle)
                .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
                .lineLimit(1)
        }
    }

    private func step1ChordTabsTrack(poses: [Hand3DPose], activeIndex: Int, compact: Bool) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(poses.enumerated()), id: \.offset) { idx, item in
                let selected = idx == activeIndex
                let isVerified = verifiedPoseIndices.contains(idx)
                Button {
                    autoAdvancePoseTask?.cancel()
                    autoAdvancePoseTask = nil
                    step1Diagnosis = nil
                    hand3DSelectedPoseIndex = idx
                    playPosePreview(item)
                } label: {
                    HStack(spacing: 4) {
                        if isVerified {
                            SakuraIcon(.check, size: 11, color: GuitarTheme.primary)
                        }
                        Text(item.chordName ?? "\(idx + 1)")
                            .font(.system(compact ? .caption : .subheadline, design: .rounded, weight: selected ? .bold : .semibold))
                            .foregroundStyle(selected ? GuitarTheme.ink : (isVerified ? GuitarTheme.primary : GuitarTheme.inkSecondary))
                    }
                    .padding(.horizontal, compact ? 10 : 13)
                    .frame(minWidth: 38, minHeight: compact ? 28 : 32)
                    .background {
                        if selected {
                            Capsule()
                                .fill(GuitarTheme.surface)
                                .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(GuitarTheme.surfaceMuted, in: Capsule())
        .overlay(Capsule().stroke(GuitarTheme.border.opacity(0.85), lineWidth: 1))
        .frame(minHeight: 40)
    }

    private func playPosePreview(_ pose: Hand3DPose) {
        let frets: [Int?] = pose.stringStates.map { state in
            switch state {
            case .muted: nil
            case .open: 0
            case .fretted(let fret, _): fret
            }
        }
        let samples = PracticeSound.chord(frets: frets, stroke: "d", length: 1.35, instrument: instrument)
        guard !samples.isEmpty else { return }
        audio.playSamples(samples)
    }

    private func fretboardDiagramSpec(
        for pose: Hand3DPose?,
        lessonID: String?
    ) -> (frets: ClosedRange<Int>, highlights: [FretHighlight]) {
        if let pose, !pose.steps.isEmpty {
            let minFret = pose.steps.map(\.fret).min() ?? 1
            let maxFret = pose.steps.map(\.fret).max() ?? 4
            let lower = maxFret <= 4 ? 0 : max(0, minFret - 1)
            let upper = max(lower + 4, maxFret)
            let highlights = pose.steps.map { step in
                FretHighlight(
                    string: step.string,
                    fret: step.fret,
                    label: "\(step.finger)",
                    color: FingerColor.fill(for: step.finger),
                    textColor: FingerColor.foreground(for: step.finger)
                )
            }
            return (lower...upper, highlights)
        }

        let lessonStrings: [Int]
        if let lessonID, let lesson = curriculum.lesson(lessonID) {
            let unique = Set(lesson.events.flatMap { $0.notes.map(\.string) })
            lessonStrings = unique.isEmpty ? Array(1...6) : unique.sorted()
        } else {
            lessonStrings = Array(1...6)
        }

        let highlights = lessonStrings.map { string in
            let midi = Tuning.standard.midi(for: string)
            let label = string == 1 ? "e" : Pitch.letter(midi)
            return FretHighlight(
                string: string,
                fret: 0,
                label: label,
                color: GuitarTheme.mint,
                textColor: .white
            )
        }
        return (0...4, highlights)
    }

    // MARK: - Step: Guitar Practice

    private func practiceStage(lesson: GuitarLesson, resolvedWidth: CGFloat, compact: Bool) -> some View {
        let gap: CGFloat = compact ? 14 : 20
        let rightW = min(compact ? 300 : 410, max(240, (resolvedWidth - gap) * 0.40))
        let chords = orderedChords(for: lesson)

        return HStack(alignment: .center, spacing: gap) {
            VStack(spacing: compact ? 8 : 12) {
                HStack(spacing: 8) {
                    SakuraSegmentedControl(
                        selection: $practiceVisualTab,
                        options: [
                            SakuraSegmentOption(value: 0, title: "Tay 3D", icon: .hand3d),
                            SakuraSegmentOption(value: 1, title: chords.isEmpty ? "Cần đàn" : "Sơ đồ", icon: chords.isEmpty ? .guitar : .chordGrid)
                        ],
                        compact: compact
                    )
                    Spacer(minLength: 0)
                    Text("\(lesson.barCount) ô · \(lesson.tempo) BPM")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.inkSecondary)
                }

                if practiceVisualTab == 0 {
                    Hand3DCoachView(
                        lesson: lesson,
                        curriculum: curriculum,
                        audio: audio,
                        compact: compact,
                        onDiagnosisChanged: { diag in
                            practiceLiveDiagnosis = diag
                        }
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !chords.isEmpty {
                    Spacer(minLength: 0)
                    HStack(spacing: compact ? 8 : 12) {
                        ForEach(Array(chords.prefix(4).enumerated()), id: \.element.id) { idx, shape in
                            let isFirst = idx == 0
                            VStack(spacing: 4) {
                                ChordDiagramView(
                                    shape: shape,
                                    size: compact ? 88 : 128,
                                    problemString: isFirst ? practiceLiveDiagnosis?.problemString : nil,
                                    verifiedStrings: isFirst ? (practiceLiveDiagnosis?.stringStatuses ?? [:]) : [:]
                                )
                                Text(shape.name)
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(GuitarTheme.ink)
                            }
                            .padding(8)
                            .background(GuitarTheme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    Spacer(minLength: 0)
                } else {
                    Spacer(minLength: 0)
                    GuitarScoreView(lesson: lesson, bar: 0, notation: .tab, highlightedTick: nil) { _ in }
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .guitarCard(padding: compact ? 10 : 16, radius: 22)

            VStack(alignment: .leading, spacing: compact ? 6 : 10) {
                LessonArtView(
                    spec: LessonArtwork.coverSpec(forLesson: lesson),
                    height: compact ? 64 : 114,
                    cornerRadius: 14,
                    tint: GuitarTheme.track(lesson.track),
                    fallbackIcon: lesson.track.icon
                )

                Text(lesson.title)
                    .font(.system(compact ? .headline : .title3, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(1)

                if !lesson.coaching.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(lesson.coaching)
                        .font(compact ? .caption : .subheadline)
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(compact ? 2 : 3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let eraNote = lesson.credit?.eraNote, !eraNote.isEmpty {
                    HStack(spacing: 5) {
                        SakuraIcon(.theory, size: 13, color: GuitarTheme.inkSecondary)
                        Text(eraNote)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(GuitarTheme.inkSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 0)

                if lesson.barCount >= 2 {
                    SakuraSegmentedControl(
                        selection: $practiceGuidedMode,
                        options: [
                            SakuraSegmentOption(value: true, title: compact ? "Từng câu" : "Hướng dẫn từng câu", icon: .targetFront),
                            SakuraSegmentOption(value: false, title: compact ? "Cả bài" : "Chơi cả bài", icon: .play)
                        ],
                        compact: compact,
                        expandEqually: true
                    )
                }

                VStack(spacing: compact ? 6 : 10) {
                    Button {
                        VoiceTutor.shared.stop()
                        audio.stop()
                        pendingPlayAlongAccuracy = nil
                        activePlayAlongLesson = lesson
                    } label: {
                        HStack(spacing: 8) {
                            SakuraIcon(practiceGuidedMode && lesson.barCount >= 2 ? .targetFront : .play, size: 14, color: .white)
                            Text(practiceGuidedMode && lesson.barCount >= 2 ? "TẬP CHẬM TỪNG CÂU" : "VÀO CHƠI ĐÀN 3D")
                        }
                        .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                    }
                    .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 46 : 54, radius: 15))

                    HStack(spacing: 8) {
                        Button {
                            VoiceTutor.shared.stop()
                            if audio.mode == .playing {
                                audio.stop()
                            } else {
                                let window = 0..<(lesson.barCount * lesson.ticksPerBar)
                                audio.play(lesson, tempo: lesson.tempo, window: window, loop: false, metronome: false, instrument: instrument)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                SakuraIcon(audio.mode == .playing ? .pause : .speaker, size: 14, color: GuitarTheme.ink)
                                Text(audio.mode == .playing ? "Dừng" : "Nghe mẫu")
                            }
                            .font(.caption.weight(.bold))
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 44, radius: 13))

                        Button {
                            audio.stop()
                            recordSkillObservation(skills: lesson.skills ?? [], correct: 4, total: 5, guess: 0.25)
                            practiceScoresByStep[stepIndex] = 0.80
                            advanceStep()
                        } label: {
                            HStack(spacing: 5) {
                                SakuraIcon(.check, size: 14, color: GuitarTheme.ink)
                                Text("Tự đánh dấu")
                            }
                            .font(.caption.weight(.bold))
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 44, radius: 13))
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .leading)
            .guitarCard(padding: compact ? 12 : 18, radius: 22)
            .frame(width: rightW)
        }
    }

    // MARK: - 3-Star Victory View

    private func victoryView(resolvedWidth: CGFloat, compact: Bool) -> some View {
        let gap: CGFloat = compact ? 16 : 24
        let totals = starStore.totalStars(in: curriculum)
        let tier = subLesson.tier

        let starHeadline: String = switch earnedStars {
        case 3: "Xuất sắc! 3 Sao Vàng!"
        case 2: "Tuyệt vời! 2 Sao!"
        case 1: "Hoàn thành! 1 Sao!"
        default: "Cố thêm chút nữa để mở sao!"
        }

        return HStack(alignment: .center, spacing: gap) {
            VStack(spacing: compact ? 10 : 18) {
                HStack(spacing: compact ? 12 : 18) {
                    ForEach(1...3, id: \.self) { star in
                        let lit = star <= visibleStars
                        SakuraIcon(
                            lit ? .starFilled : .star,
                            size: compact ? 48 : 66,
                            color: lit ? GuitarTheme.starGold : GuitarTheme.border
                        )
                        .scaleEffect(lit ? (star == 2 ? 1.14 : 1.0) : 0.9)
                        .shadow(color: lit ? GuitarTheme.starGold.opacity(0.28) : .clear, radius: 8, y: 3)
                        .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.55), value: visibleStars)
                    }
                }

                Text(starHeadline)
                    .font(.system(compact ? .title2 : .largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .multilineTextAlignment(.center)

                HStack(spacing: 10) {
                    Text("\(finalPercent)%")
                        .font(.system(compact ? .headline : .title3, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(GuitarTheme.primary, in: Capsule())

                    HStack(spacing: 5) {
                        SakuraIcon(.starFilled, size: 14, color: GuitarTheme.starGold)
                        Text("\(totals.earned)/\(totals.max) sao")
                            .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.ink)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.surfaceMuted, in: Capsule())
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .guitarCard(padding: compact ? 16 : 26, radius: 24)

            VStack(alignment: .leading, spacing: compact ? 8 : 14) {
                Text(tierCleanTitle(tier))
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.chipInactiveText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(GuitarTheme.surfaceMuted, in: Capsule())

                Text(subLesson.title)
                    .font(.system(compact ? .headline : .title3, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(2)

                VStack(spacing: compact ? 6 : 8) {
                    summaryRow(icon: .hand3d, title: "Mô phỏng Tay 3D", status: nil, isCompletedCheck: hand3DCompleted)
                    if let avgDrill = averageScore(drillScoresByStep) {
                        summaryRow(icon: .quiz, title: "Kiểm tra nhanh", status: "\(Int((avgDrill * 100).rounded()))%", isCompletedCheck: false)
                    }
                    if let avgPractice = averageScore(practiceScoresByStep) {
                        summaryRow(icon: .guitar, title: "Thực hành đàn", status: "\(Int((avgPractice * 100).rounded()))%", isCompletedCheck: false)
                    }
                    if let avgReview = averageScore(reviewScoresByStep) {
                        summaryRow(icon: .refresh, title: "Ôn bài cũ & mới", status: "\(Int((avgReview * 100).rounded()))%", isCompletedCheck: false)
                    }
                }

                Spacer(minLength: 0)

                VStack(spacing: compact ? 8 : 10) {
                    if earnedStars >= 1 {
                        if let onOpenNextSubLesson {
                            Button {
                                onOpenNextSubLesson()
                            } label: {
                                HStack(spacing: 8) {
                                    Text("Bài tiếp theo")
                                    SakuraIcon(.back, size: 15, color: .white)
                                        .scaleEffect(x: -1, y: 1)
                                }
                            }
                            .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 46 : 54, radius: 15))
                        } else {
                            Button {
                                dismiss()
                            } label: {
                                Text("Xong")
                            }
                            .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 46 : 54, radius: 15))
                        }

                        Button {
                            replaySubLesson()
                        } label: {
                            HStack(spacing: 8) {
                                SakuraIcon(.refresh, size: 15, color: GuitarTheme.ink)
                                Text("Chơi lại lấy 3 sao")
                            }
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false, minHeight: compact ? 44 : 48, radius: 15))
                    } else {
                        Button {
                            replaySubLesson()
                        } label: {
                            HStack(spacing: 8) {
                                SakuraIcon(.refresh, size: 15, color: .white)
                                Text("Chơi lại lấy 3 sao")
                            }
                        }
                        .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 46 : 54, radius: 15))

                        Button {
                            dismiss()
                        } label: {
                            Text("Để sau")
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false, minHeight: compact ? 44 : 48, radius: 15))
                    }
                }
            }
            .frame(maxHeight: .infinity, alignment: .leading)
            .guitarCard(padding: compact ? 14 : 22, radius: 24)
            .frame(width: min(compact ? 310 : 410, resolvedWidth * 0.44))
        }
    }

    private func summaryRow(icon: SakuraIconName, title: String, status: String?, isCompletedCheck: Bool) -> some View {
        HStack(spacing: 10) {
            SakuraIcon(icon, size: 14, color: GuitarTheme.ink)
                .frame(width: 28, height: 28)
                .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(GuitarTheme.border, lineWidth: 1)
                )
            Text(title)
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(GuitarTheme.ink)
            Spacer()
            if let status {
                Text(status)
                    .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.primary)
            } else if isCompletedCheck {
                SakuraIcon(.check, size: 15, color: GuitarTheme.primary)
            } else {
                Text("—")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.inkSecondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(GuitarTheme.subSurface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(GuitarTheme.border, lineWidth: 1)
        )
    }

    private func fallbackStepCard(title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 16) {
            Text(title)
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(GuitarTheme.muted)
            Button(action: action) {
                HStack(spacing: 8) {
                    Text("Tiếp tục")
                    SakuraIcon(.back, size: 15, color: .white)
                        .scaleEffect(x: -1, y: 1)
                }
            }
            .buttonStyle(GuitarButtonStyle(primary: true))
            .frame(maxWidth: 280)
        }
        .guitarCard(padding: 24, radius: 22)
    }

    // MARK: - Helpers

    private func resolvePoses(chordNames: [String], lessonID: String?, title: String) -> [Hand3DPose] {
        var poses: [Hand3DPose] = chordNames.compactMap { name in
            curriculum.chord(name).map { Hand3DPoseEngine.pose(for: $0) }
        }
        if poses.isEmpty, let lessonID, let lesson = curriculum.lesson(lessonID) {
            let chordList = orderedChords(for: lesson)
            if !chordList.isEmpty {
                poses = chordList.map { Hand3DPoseEngine.pose(for: $0) }
            } else {
                poses = [Hand3DPoseEngine.pose(for: lesson, curriculum: curriculum)]
            }
        }
        if poses.isEmpty {
            poses = [Hand3DPoseEngine.pose(for: [], title: title)]
        }
        return poses
    }

    private func orderedChords(for lesson: GuitarLesson) -> [ChordShape] {
        var seen: Set<String> = []
        var list: [ChordShape] = []
        for name in lesson.events.compactMap(\.chord) where seen.insert(name).inserted {
            if let shape = curriculum.chord(name) {
                list.append(shape)
            }
        }
        return list
    }

    private func handleQuizMistake() -> Bool {
        let now = Date.now.timeIntervalSince1970
        let consumed = heartsState.consumeHeart(now: now)
        triggerHeartShake()
        if !consumed || (!heartsState.isSubscriber && heartsState.hearts <= 0) {
            onOpenPaywall()
            return false
        }
        return true
    }

    private func triggerHeartShake() {
        guard !reduceMotion else { return }
        Task {
            for offset in [-7.0, 7.0, -4.0, 4.0, 0.0] {
                withAnimation(.easeInOut(duration: 0.06)) {
                    heartShakeOffset = CGFloat(offset)
                }
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private func averageScore(_ map: [Int: Double]) -> Double? {
        guard !map.isEmpty else { return nil }
        return map.values.reduce(0, +) / Double(map.count)
    }

    private func skillsForItems(_ ids: [String]) -> [String] {
        var result: [String] = []
        for id in ids {
            if let drill = curriculum.drill(id) {
                result.append(drill.skill)
            } else if let lesson = curriculum.lesson(id) {
                result.append(contentsOf: lesson.skills ?? [])
            }
        }
        return result
    }

    private func recordSkillObservation(skills: [String], correct: Int, total: Int, guess: Double) {
        let valid = Array(Set(skills.filter { !$0.isEmpty && $0 != "mixed" }))
        guard !valid.isEmpty, total > 0 else { return }
        var nextTracker = SkillStore.load(from: storedSkills)
        for skill in valid {
            nextTracker.observe(skill: skill, correct: correct, total: total, guess: guess)
        }
        storedSkills = SkillStore.save(nextTracker)
    }

    private func preloadReviewQuestionsIfNeeded() {
        guard reviewQuestionsCache.isEmpty else { return }
        var cache: [Int: [QuizQuestion]] = [:]
        for (idx, ex) in exercises.enumerated() {
            if case .spacedReview(let reviewIDs, let currentIDs) = ex {
                cache[idx] = buildReviewQuestions(reviewItemIDs: reviewIDs, currentItemIDs: currentIDs)
            }
        }
        reviewQuestionsCache = cache
    }

    private func buildReviewQuestions(reviewItemIDs: [String], currentItemIDs: [String]) -> [QuizQuestion] {
        let baseSeed = UInt64(abs(subLesson.id.hashValue)) ^ (0xA5A5_5A5A &+ UInt64(replayCount) &* 0x9E37_79B9)
        var rng = SplitMix64(seed: max(1, baseSeed))

        func makeQuestions(from ids: [String], limit: Int) -> [QuizQuestion] {
            var collected: [QuizQuestion] = []
            for id in ids {
                if let drill = curriculum.drills.first(where: { $0.id == id }) {
                    collected.append(contentsOf: QuizEngine.make(drill: drill, chords: curriculum.chords, count: 2, rng: &rng))
                } else if let lesson = curriculum.lesson(id) {
                    let chordNames = Array(Set(lesson.events.compactMap(\.chord)))
                    if !chordNames.isEmpty {
                        let synthDrill = Drill(
                            id: "rev-\(id)",
                            unit: subLesson.unitID,
                            title: lesson.title,
                            quiz: "chordName",
                            params: QuizParams(strings: nil, maxFret: 5, naturalOnly: nil, chords: chordNames, values: nil, minMidi: nil, maxMidi: nil),
                            skill: "openChords"
                        )
                        collected.append(contentsOf: QuizEngine.make(drill: synthDrill, chords: curriculum.chords, count: 2, rng: &rng))
                    } else {
                        let strings = Array(Set(lesson.events.flatMap { $0.notes.map(\.string) })).sorted()
                        let maxFret = max(3, min(7, lesson.events.flatMap(\.notes).map(\.fret).max() ?? 4))
                        let synthDrill = Drill(
                            id: "rev-\(id)",
                            unit: subLesson.unitID,
                            title: lesson.title,
                            quiz: "fretNote",
                            params: QuizParams(strings: strings.isEmpty ? [1, 2, 3] : strings, maxFret: maxFret, naturalOnly: true, chords: nil, values: nil, minMidi: nil, maxMidi: nil),
                            skill: "fretNotes"
                        )
                        collected.append(contentsOf: QuizEngine.make(drill: synthDrill, chords: curriculum.chords, count: 2, rng: &rng))
                    }
                }
                if collected.count >= limit { break }
            }
            return Array(collected.prefix(limit))
        }

        var combined = makeQuestions(from: reviewItemIDs, limit: 3)
        combined.append(contentsOf: makeQuestions(from: currentItemIDs, limit: 3))

        if combined.count < 4 {
            let fallbackDrill = Drill(
                id: "rev-fallback-\(subLesson.id)",
                unit: subLesson.unitID,
                title: subLesson.title,
                quiz: "mixed",
                params: QuizParams(strings: [1, 2, 3], maxFret: 4, naturalOnly: true, chords: nil, values: nil, minMidi: nil, maxMidi: nil),
                skill: "mixed"
            )
            let extra = QuizEngine.make(drill: fallbackDrill, chords: curriculum.chords, count: 4, rng: &rng)
            combined.append(contentsOf: extra.prefix(max(0, 4 - combined.count)))
        }
        return Array(combined.prefix(6))
    }

    private func advanceStep() {
        autoAdvancePoseTask?.cancel()
        autoAdvancePoseTask = nil
        step1Diagnosis = nil
        practiceLiveDiagnosis = nil
        verifiedPoseIndices.removeAll()
        audio.stop()
        hand3DSelectedPoseIndex = 0
        if stepIndex + 1 < exercises.count {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                stepIndex += 1
            }
        } else {
            finishSubLesson()
        }
    }

    private func finishSubLesson() {
        var scores: [Double] = []
        for idx in exercises.indices {
            if let s = drillScoresByStep[idx] { scores.append(s) }
            if let s = practiceScoresByStep[idx] { scores.append(s) }
            if let s = reviewScoresByStep[idx] { scores.append(s) }
        }
        if scores.isEmpty && (hand3DCompleted || theoryCompleted) {
            scores.append(0.95)
        }

        let avg = scores.isEmpty ? 0.85 : scores.reduce(0, +) / Double(scores.count)
        let stars = StarProgressStore.stars(forAccuracy: avg)
        earnedStars = stars
        finalPercent = Int((avg * 100).rounded())

        starStore.recordResult(subLessonID: subLesson.id, accuracy: avg)
        if stars >= 1 {
            onMarkItemsCompleted(subLesson.primaryItemIDs)
        }

        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            finished = true
            visibleStars = reduceMotion ? stars : 0
        }

        if stars > 0 {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            if !reduceMotion {
                Task {
                    for count in 1...stars {
                        try? await Task.sleep(for: .milliseconds(170))
                        visibleStars = count
                    }
                }
            }
        }
    }

    private func replaySubLesson() {
        let now = Date.now.timeIntervalSince1970
        heartsState.refreshRegeneration(now: now)
        guard heartsState.canStartLesson(now: now) else {
            triggerHeartShake()
            onOpenPaywall()
            return
        }
        autoAdvancePoseTask?.cancel()
        autoAdvancePoseTask = nil
        audio.stop()
        VoiceTutor.shared.stop()
        replayCount += 1
        stepIndex = 0
        hand3DSelectedPoseIndex = 0
        hand3DCompleted = false
        hand3DMicVerified = false
        step1Diagnosis = nil
        practiceLiveDiagnosis = nil
        verifiedPoseIndices.removeAll()
        theoryCompleted = false
        drillScoresByStep = [:]
        practiceScoresByStep = [:]
        reviewScoresByStep = [:]
        practiceVisualTab = 0
        pendingPlayAlongAccuracy = nil
        finished = false
        earnedStars = 0
        finalPercent = 0
        visibleStars = 0
        reviewQuestionsCache = [:]
        preloadReviewQuestionsIfNeeded()
    }
}
