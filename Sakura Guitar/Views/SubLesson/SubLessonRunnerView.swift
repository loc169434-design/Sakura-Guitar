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
    @State private var theoryCompleted = false
    @State private var drillScoresByStep: [Int: Double] = [:]
    @State private var practiceScoresByStep: [Int: Double] = [:]
    @State private var reviewScoresByStep: [Int: Double] = [:]
    @State private var replayCount = 0

    @State private var practiceVisualTab = 0 // 0 = 3D Hand, 1 = Score/Diagram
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
            audio.stop()
            VoiceTutor.shared.stop()
        }
        .fullScreenCover(item: $activePlayAlongLesson) { lesson in
            PlayAlongView(
                lesson: lesson,
                audio: audio,
                chords: curriculum.chords,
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

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(subLesson.tier.shortTitle)
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.mint)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(GuitarTheme.mintSoft, in: Capsule())

                    Text(subLesson.title)
                        .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            stepProgressStrip(compact: compact)

            heartsPill(compact: compact)
        }
        .frame(minHeight: 44)
    }

    private func stepProgressStrip(compact: Bool) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(exercises.enumerated()), id: \.offset) { idx, ex in
                let isDone = finished || idx < stepIndex
                let isCurrent = !finished && idx == stepIndex
                HStack(spacing: 4) {
                    Text("\(idx + 1)")
                        .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(isDone || isCurrent ? .white : GuitarTheme.muted)
                        .frame(width: 18, height: 18)
                        .background(
                            isDone ? GuitarTheme.mint : (isCurrent ? GuitarTheme.primary : GuitarTheme.raised),
                            in: Circle()
                        )
                    if !compact || isCurrent {
                        Text(ex.shortLabel)
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(isCurrent ? GuitarTheme.ink : GuitarTheme.muted)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, compact ? 6 : 8)
                .padding(.vertical, 4)
                .background(
                    isCurrent ? GuitarTheme.surface : GuitarTheme.raised.opacity(0.65),
                    in: Capsule()
                )
                .overlay(
                    Capsule().stroke(isCurrent ? GuitarTheme.primary : GuitarTheme.border, lineWidth: 1.2)
                )
            }
        }
    }

    private func heartsPill(compact: Bool) -> some View {
        Button {
            onOpenPaywall()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "heart.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(heartsState.isSubscriber ? GuitarTheme.gold : (heartsState.hearts <= 1 ? GuitarTheme.pink : GuitarTheme.pink))
                if heartsState.isSubscriber {
                    Text("∞ PRO")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.gold)
                } else {
                    Text("\(heartsState.hearts)/\(HeartsState.maxFreeHearts)")
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(heartsState.hearts <= 1 ? GuitarTheme.pink : GuitarTheme.ink)
                }
            }
            .padding(.horizontal, compact ? 10 : 12)
            .padding(.vertical, 7)
            .background(GuitarTheme.surface, in: Capsule())
            .overlay(
                Capsule().stroke(
                    heartsState.isSubscriber ? GuitarTheme.gold : (heartsState.hearts <= 1 ? GuitarTheme.pink : GuitarTheme.border),
                    lineWidth: 1.5
                )
            )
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
                badgeTitle: "🔄 Bước \(stepIndex + 1)/\(exercises.count) · Ôn bài cũ & Củng cố",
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

    // MARK: - Step 1: 3D Hand Placement Coach

    private func hand3DStage(
        title: String,
        chordNames: [String],
        lessonID: String?,
        resolvedWidth: CGFloat,
        compact: Bool
    ) -> some View {
        let gap: CGFloat = compact ? 12 : 20
        let rightW = min(compact ? 280 : 395, max(230, (resolvedWidth - gap) * 0.37))
        let resolvedPoses = resolvePoses(chordNames: chordNames, lessonID: lessonID, title: title)
        let clampedPoseIdx = min(max(0, hand3DSelectedPoseIndex), max(0, resolvedPoses.count - 1))
        let activePose = resolvedPoses.indices.contains(clampedPoseIdx) ? resolvedPoses[clampedPoseIdx] : resolvedPoses.first

        return HStack(alignment: .center, spacing: gap) {
            Hand3DCoachView(
                poses: resolvedPoses,
                audio: audio,
                compact: compact,
                onPoseIndexChanged: { idx in
                    hand3DSelectedPoseIndex = idx
                },
                onMicVerified: {
                    hand3DMicVerified = true
                }
            )
            .id("hand3d-\(replayCount)-\(stepIndex)")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .guitarCard(padding: compact ? 6 : 12, radius: 22)

            VStack(alignment: .leading, spacing: compact ? 8 : 12) {
                HStack(spacing: 6) {
                    Text("BƯỚC \(stepIndex + 1)/\(exercises.count)")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(GuitarTheme.primary, in: Capsule())

                    Text("Mô phỏng Tay 3D")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.mint)
                }

                Text(activePose?.chordName.map { "\(title) · \($0)" } ?? title)
                    .font(.system(compact ? .headline : .title3, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(2)

                if let activePose {
                    Text(activePose.subtitle)
                        .font(compact ? .caption : .subheadline)
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(compact ? 2 : 3)
                        .fixedSize(horizontal: false, vertical: true)

                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: compact ? 4 : 6) {
                            if activePose.steps.isEmpty {
                                HStack(alignment: .center, spacing: 8) {
                                    Image(systemName: "hand.wave.fill")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(GuitarTheme.mint)
                                    Text("Thả lỏng tay trái — gảy đều 6 dây buông E · A · D · G · B · e")
                                        .font(compact ? .caption2.weight(.semibold) : .caption)
                                        .foregroundStyle(GuitarTheme.ink)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, compact ? 6 : 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(GuitarTheme.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            } else {
                                ForEach(activePose.steps) { step in
                                    HStack(alignment: .center, spacing: 8) {
                                        Text("\(step.finger)")
                                            .font(.system(.caption2, design: .rounded, weight: .bold))
                                            .foregroundStyle(GuitarTheme.contrastForeground(for: FingerColor.fill(for: step.finger)))
                                            .frame(width: compact ? 20 : 22, height: compact ? 20 : 22)
                                            .background(FingerColor.fill(for: step.finger), in: Circle())
                                        let compactText = step.isBarre
                                            ? "\(step.fingerName) chặn phím \(step.fret)"
                                            : "\(step.fingerName) · Dây \(step.string) · Phím \(step.fret)"
                                        Text(compact ? compactText : step.instruction)
                                            .font(compact ? .caption2.weight(.semibold) : .caption)
                                            .foregroundStyle(GuitarTheme.ink)
                                            .lineLimit(compact ? 1 : 2)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, compact ? 4 : 6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(GuitarTheme.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                            }
                        }
                    }
                }

                Spacer(minLength: 0)

                if hand3DMicVerified {
                    Label("Micro xác nhận: bạn đã bấm đúng trên đàn thật!", systemImage: "checkmark.seal.fill")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.mint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(GuitarTheme.mintSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }

                Button {
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                    hand3DCompleted = true
                    advanceStep()
                } label: {
                    Label(hand3DMicVerified ? "Tuyệt vời · Tiếp tục" : "Đã hiểu · Tiếp tục", systemImage: "arrow.right.circle.fill")
                        .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 46 : 58, radius: 18))
            }
            .frame(width: rightW)
            .frame(maxHeight: .infinity, alignment: .leading)
            .guitarCard(padding: compact ? 12 : 18, radius: 22)
        }
    }

    // MARK: - Step: Guitar Practice

    private func practiceStage(lesson: GuitarLesson, resolvedWidth: CGFloat, compact: Bool) -> some View {
        let gap: CGFloat = compact ? 14 : 20
        let rightW = min(compact ? 300 : 410, max(240, (resolvedWidth - gap) * 0.40))
        let chords = orderedChords(for: lesson)

        return HStack(alignment: .center, spacing: gap) {
            VStack(spacing: compact ? 8 : 12) {
                HStack(spacing: 6) {
                    visualSwitchButton(title: "🖐 Tay 3D", active: practiceVisualTab == 0) {
                        practiceVisualTab = 0
                    }
                    visualSwitchButton(title: chords.isEmpty ? "🎸 Cần đàn" : "🎸 Hợp âm gỗ", active: practiceVisualTab == 1) {
                        practiceVisualTab = 1
                    }
                    Spacer(minLength: 0)
                    Text("\(lesson.barCount) ô · \(lesson.tempo) BPM")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                }

                if practiceVisualTab == 0 {
                    Hand3DCoachView(lesson: lesson, curriculum: curriculum, audio: audio, compact: compact)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if !chords.isEmpty {
                    Spacer(minLength: 0)
                    HStack(spacing: compact ? 8 : 12) {
                        ForEach(chords.prefix(4)) { shape in
                            VStack(spacing: 4) {
                                ChordDiagramView(shape: shape, size: compact ? 84 : 120)
                                Text(shape.name)
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(GuitarTheme.ink)
                            }
                            .padding(8)
                            .background(GuitarTheme.background, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    Spacer(minLength: 0)
                    FingerLegendRow()
                } else {
                    Spacer(minLength: 0)
                    GuitarScoreView(lesson: lesson, bar: 0, notation: .tab, highlightedTick: nil) { _ in }
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .guitarCard(padding: compact ? 10 : 16, radius: 22)

            VStack(alignment: .leading, spacing: compact ? 6 : 12) {
                LessonArtView(
                    spec: LessonArtwork.coverSpec(forLesson: lesson),
                    height: compact ? 68 : 126,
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
                    Text("📜 \(eraNote)")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(GuitarTheme.gold)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)

                VStack(spacing: compact ? 6 : 10) {
                    Button {
                        VoiceTutor.shared.stop()
                        audio.stop()
                        pendingPlayAlongAccuracy = nil
                        activePlayAlongLesson = lesson
                    } label: {
                        Label("VÀO CHƠI ĐÀN 3D", systemImage: "play.fill")
                            .font(.system(compact ? .subheadline : .headline, design: .rounded, weight: .bold))
                    }
                    .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 46 : 58, radius: 18))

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
                            Label(audio.mode == .playing ? "Dừng" : "Nghe mẫu", systemImage: audio.mode == .playing ? "stop.fill" : "headphones")
                                .font(.caption.weight(.bold))
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 44, radius: 14))

                        Button {
                            audio.stop()
                            recordSkillObservation(skills: lesson.skills ?? [], correct: 4, total: 5, guess: 0.25)
                            practiceScoresByStep[stepIndex] = 0.80
                            advanceStep()
                        } label: {
                            Text("Tự đánh dấu ✓")
                                .font(.caption.weight(.bold))
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 44, radius: 14))
                    }
                }
            }
            .frame(width: rightW)
            .frame(maxHeight: .infinity, alignment: .leading)
            .guitarCard(padding: compact ? 12 : 18, radius: 22)
        }
    }

    private func visualSwitchButton(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(active ? .white : GuitarTheme.ink)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(active ? GuitarTheme.primary : GuitarTheme.raised, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Angry Birds 3-Star Victory View

    private func victoryView(resolvedWidth: CGFloat, compact: Bool) -> some View {
        let gap: CGFloat = compact ? 16 : 24
        let totals = starStore.totalStars(in: curriculum)
        let tier = subLesson.tier

        let starHeadline: String = switch earnedStars {
        case 3: "Xuất sắc! 3 Sao Vàng!"
        case 2: "Tuyệt vời! 2 Sao!"
        case 1: "Hoàn thành! 1 Sao!"
        default: "Cố thêm chút nữa để lấy 1★!"
        }

        return HStack(alignment: .center, spacing: gap) {
            VStack(spacing: compact ? 10 : 18) {
                HStack(spacing: compact ? 12 : 18) {
                    ForEach(1...3, id: \.self) { star in
                        let lit = star <= visibleStars
                        Image(systemName: lit ? "star.fill" : "star")
                            .font(.system(size: compact ? 48 : 68, weight: .bold))
                            .foregroundStyle(lit ? GuitarTheme.starGold : GuitarTheme.border)
                            .scaleEffect(lit ? (star == 2 ? 1.15 : 1.0) : 0.9)
                            .shadow(color: lit ? GuitarTheme.gold.opacity(0.35) : .clear, radius: 8, y: 3)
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

                    Label("\(totals.earned)/\(totals.max) sao", systemImage: "star.fill")
                        .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.gold)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(GuitarTheme.starGold.opacity(0.22), in: Capsule())
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .guitarCard(padding: compact ? 16 : 26, radius: 24)

            VStack(alignment: .leading, spacing: compact ? 8 : 14) {
                Text(tier.title)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.mint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(GuitarTheme.mintSoft, in: Capsule())

                Text(subLesson.title)
                    .font(.system(compact ? .headline : .title3, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(2)

                VStack(spacing: compact ? 6 : 8) {
                    summaryRow(icon: "hand.raised.fill", title: "Mô phỏng Tay 3D", status: hand3DCompleted ? "✓" : "—", tint: GuitarTheme.sky)
                    if let avgDrill = averageScore(drillScoresByStep) {
                        summaryRow(icon: "checkmark.seal.fill", title: "Kiểm tra nhanh", status: "\(Int((avgDrill * 100).rounded()))%", tint: GuitarTheme.mint)
                    }
                    if let avgPractice = averageScore(practiceScoresByStep) {
                        summaryRow(icon: "guitars.fill", title: "Thực hành đàn", status: "\(Int((avgPractice * 100).rounded()))%", tint: GuitarTheme.primary)
                    }
                    if let avgReview = averageScore(reviewScoresByStep) {
                        summaryRow(icon: "arrow.triangle.2.circlepath", title: "Ôn bài cũ & mới", status: "\(Int((avgReview * 100).rounded()))%", tint: GuitarTheme.tangerine)
                    }
                }

                Spacer(minLength: 0)

                VStack(spacing: compact ? 8 : 10) {
                    if earnedStars >= 1 {
                        if let onOpenNextSubLesson {
                            Button {
                                onOpenNextSubLesson()
                            } label: {
                                Label("Bài tiếp theo ▶", systemImage: "arrow.right")
                            }
                            .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 46 : 56, radius: 18))
                        } else {
                            Button {
                                dismiss()
                            } label: {
                                Text("Xong")
                            }
                            .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 46 : 56, radius: 18))
                        }

                        Button {
                            replaySubLesson()
                        } label: {
                            Label("🔄 Chơi lại lấy 3★", systemImage: "arrow.counterclockwise")
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false, minHeight: compact ? 44 : 48, radius: 18))
                    } else {
                        Button {
                            replaySubLesson()
                        } label: {
                            Label("🔄 Chơi lại lấy 3★", systemImage: "arrow.counterclockwise")
                        }
                        .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compact ? 46 : 56, radius: 18))

                        Button {
                            dismiss()
                        } label: {
                            Text("Để sau")
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false, minHeight: compact ? 44 : 48, radius: 18))
                    }
                }
            }
            .frame(width: min(compact ? 310 : 410, resolvedWidth * 0.44))
            .frame(maxHeight: .infinity, alignment: .leading)
            .guitarCard(padding: compact ? 14 : 22, radius: 24)
        }
    }

    private func summaryRow(icon: String, title: String, status: String, tint: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(tint, in: Circle())
            Text(title)
                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                .foregroundStyle(GuitarTheme.ink)
            Spacer()
            Text(status)
                .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(GuitarTheme.background, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func fallbackStepCard(title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: 16) {
            Text(title)
                .font(.system(.title2, design: .rounded, weight: .bold))
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(GuitarTheme.muted)
            Button("Tiếp tục →", action: action)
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
        audio.stop()
        VoiceTutor.shared.stop()
        replayCount += 1
        stepIndex = 0
        hand3DSelectedPoseIndex = 0
        hand3DCompleted = false
        hand3DMicVerified = false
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
