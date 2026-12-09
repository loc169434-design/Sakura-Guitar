import SwiftUI

struct SessionRunnerView: View {
    let session: ProgramPlan.Session
    let curriculum: Curriculum
    let audio: GuitarAudio
    let onFinish: ([String: Double]) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var itemIndex = 0
    @State private var scores: [String: Double] = [:]
    @State private var completedSession = false
    @State private var showWarmup: Bool

    init(
        session: ProgramPlan.Session,
        curriculum: Curriculum,
        audio: GuitarAudio,
        onFinish: @escaping ([String: Double]) -> Void
    ) {
        self.session = session
        self.curriculum = curriculum
        self.audio = audio
        self.onFinish = onFinish
        WarmupStore.applyDebugFlagsIfNeeded()
        _showWarmup = State(initialValue: WarmupStore.shouldShowWarmup(isNewItem: true))
    }

    private var currentItem: CurriculumItem? {
        guard session.items.indices.contains(itemIndex) else { return nil }
        return curriculum.item(session.items[itemIndex])
    }

    private var isRegularWidth: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    var body: some View {
        Group {
            if showWarmup {
                WarmupView(
                    curriculum: curriculum,
                    audio: audio,
                    onAllowContinue: { showWarmup = false },
                    onClose: {
                        audio.stop()
                        VoiceTutor.shared.stop()
                        dismiss()
                    }
                )
            } else {
                sessionBody
            }
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private var sessionBody: some View {
        if completedSession {
            celebrationView
        } else {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    ForEach(0..<max(1, session.items.count), id: \.self) { idx in
                        Capsule()
                            .fill(idx < itemIndex ? GuitarTheme.mint : (idx == itemIndex ? GuitarTheme.primary : GuitarTheme.raised))
                            .frame(height: 6)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 6)
                .padding(.bottom, 4)

                if let item = currentItem {
                    ZStack(alignment: .bottomTrailing) {
                        itemContent(item)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        if case .lesson(let lesson) = item, scores[lesson.id] == nil {
                            Button("Tự đánh dấu") {
                                audio.stop()
                                scores[lesson.id] = 0.7
                                advanceToNext()
                            }
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 44)
                            .background {
                                Capsule().fill(GuitarTheme.lip).offset(y: 2.5)
                                Capsule().fill(GuitarTheme.surface)
                                Capsule().stroke(GuitarTheme.border, lineWidth: 1.5)
                            }
                            .padding(.trailing, 16)
                            .padding(.bottom, 16)
                        }
                    }
                } else {
                    celebrationView
                }
            }
        }
    }

    @ViewBuilder
    private func itemContent(_ item: CurriculumItem) -> some View {
        switch item {
        case .theory(let card):
            TheoryCardsView(
                card: card,
                chords: curriculum.chords,
                onComplete: { scores[card.id] = 1.0 },
                onClose: { handleItemClose(id: card.id) }
            )
            .id(card.id)

        case .drill(let drill):
            QuizView(
                drill: drill,
                chords: curriculum.chords,
                onDone: { correct, total in
                    scores[drill.id] = Double(correct) / Double(max(1, total))
                },
                onClose: { handleItemClose(id: drill.id) }
            )
            .id(drill.id)

        case .lesson(let lesson):
            PlayAlongView(
                lesson: lesson,
                audio: audio,
                chords: curriculum.chords,
                onFinish: { result in
                    scores[lesson.id] = result.accuracy
                },
                onClose: { handleItemClose(id: lesson.id) }
            )
            .id(lesson.id)
        }
    }

    private func handleItemClose(id: String) {
        if scores[id] != nil {
            advanceToNext()
        } else {
            audio.stop()
            dismiss()
        }
    }

    private func advanceToNext() {
        audio.stop()
        if itemIndex + 1 < session.items.count {
            itemIndex += 1
        } else {
            completedSession = true
        }
    }

    private var celebrationView: some View {
        let count = scores.count
        let meanAcc = count > 0 ? scores.values.reduce(0, +) / Double(count) : 1.0

        return Group {
            if isRegularWidth {
                HStack(alignment: .center, spacing: 28) {
                    VStack(spacing: 16) {
                        ZStack {
                            Circle()
                                .fill(GuitarTheme.mintSoft)
                                .frame(width: 120, height: 120)
                            Image(systemName: "sparkles")
                                .font(.system(size: 52, weight: .bold))
                                .foregroundStyle(GuitarTheme.mint)
                        }
                        Text("Xong buổi!")
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                        Text("\(count) bài · \(Int((meanAcc * 100).rounded()))%")
                            .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.mint)
                    }
                    .frame(maxWidth: .infinity)
                    .guitarCard()

                    VStack(spacing: 14) {
                        BentoCard("Kết quả", icon: "checkmark.seal.fill", tint: GuitarTheme.mint) {
                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(session.items, id: \.self) { itemID in
                                    if let listed = curriculum.item(itemID) {
                                        HStack {
                                            Text(listed.title)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(GuitarTheme.ink)
                                                .lineLimit(1)
                                            Spacer()
                                            if let score = scores[itemID] {
                                                Text("\(Int((score * 100).rounded()))%")
                                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                                    .foregroundStyle(GuitarTheme.mint)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        Button("Hoàn thành") {
                            onFinish(scores)
                            dismiss()
                        }
                        .buttonStyle(GuitarButtonStyle(primary: true))
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: 880)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                HStack(alignment: .center, spacing: 24) {
                    VStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(GuitarTheme.mintSoft)
                                .frame(width: 96, height: 96)
                            Image(systemName: "sparkles")
                                .font(.system(size: 42, weight: .bold))
                                .foregroundStyle(GuitarTheme.mint)
                        }
                        Text("Xong buổi!")
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                        Text("\(count) bài · \(Int((meanAcc * 100).rounded()))%")
                            .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.mint)
                    }
                    .frame(maxWidth: .infinity)
                    .guitarCard()

                    Button("Hoàn thành") {
                        onFinish(scores)
                        dismiss()
                    }
                    .buttonStyle(GuitarButtonStyle(primary: true))
                    .frame(maxWidth: 260)
                }
                .guitarPage()
            }
        }
    }
}
