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
    @State private var containerWidth: CGFloat = 0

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
        horizontalSizeClass == .regular && containerWidth >= 700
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
        .background(
            GeometryReader { proxy in
                Color.clear
                    .onAppear { containerWidth = proxy.size.width }
                    .onChange(of: proxy.size.width) { _, newValue in containerWidth = newValue }
            }
        )
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private var sessionBody: some View {
        if completedSession {
            celebrationView
        } else if isRegularWidth, let item = currentItem {
            HStack(alignment: .top, spacing: 20) {
                itemContent(item)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                sessionSidebar(current: item)
                    .frame(width: 280)
                    .padding(.top, 16)
                    .padding(.trailing, 20)
            }
            .frame(maxWidth: 1120)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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

                        if case .lesson(let lesson) = item, scores[lesson.id] == nil {
                            Button("Tự đánh dấu") {
                                audio.stop()
                                scores[lesson.id] = 0.7
                                advanceToNext()
                            }
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(GuitarTheme.surface.opacity(0.92), in: Capsule())
                            .overlay(Capsule().stroke(.white.opacity(0.14), lineWidth: 1))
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

    private func sessionSidebar(current item: CurriculumItem) -> some View {
        let doneCount = scores.count
        let meanAcc = doneCount > 0 ? scores.values.reduce(0, +) / Double(doneCount) : 0

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Buổi tập")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                    Spacer()
                    Text("\(min(itemIndex + 1, max(1, session.items.count)))/\(max(1, session.items.count))")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.mint)
                }

                HStack(spacing: 4) {
                    ForEach(0..<max(1, session.items.count), id: \.self) { idx in
                        Capsule()
                            .fill(idx < itemIndex ? GuitarTheme.mint : (idx == itemIndex ? GuitarTheme.primary : GuitarTheme.raised))
                            .frame(height: 6)
                    }
                }

                if doneCount > 0 {
                    HStack {
                        Text("Điểm trung bình")
                            .font(.caption)
                            .foregroundStyle(GuitarTheme.muted)
                        Spacer()
                        Text("\(Int((meanAcc * 100).rounded()))%")
                            .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.mint)
                    }
                }
            }
            .guitarCard()

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(session.items.enumerated()), id: \.offset) { idx, itemID in
                    if let listed = curriculum.item(itemID) {
                        let isDone = idx < itemIndex || scores[itemID] != nil
                        let isCurrent = idx == itemIndex
                        HStack(spacing: 10) {
                            Image(systemName: isDone ? "checkmark.circle.fill" : (isCurrent ? "play.circle.fill" : "circle"))
                                .foregroundStyle(isDone ? GuitarTheme.mint : (isCurrent ? GuitarTheme.primary : GuitarTheme.muted))
                            Text(listed.title)
                                .font(.caption.weight(isCurrent ? .bold : .medium))
                                .foregroundStyle(isCurrent ? .white : GuitarTheme.muted)
                                .lineLimit(2)
                            Spacer(minLength: 4)
                            if let score = scores[itemID] {
                                Text("\(Int((score * 100).rounded()))%")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundStyle(GuitarTheme.mint)
                            }
                        }
                    }
                }
            }
            .guitarCard()

            if case .lesson(let lesson) = item, scores[lesson.id] == nil {
                Button("Tự đánh dấu") {
                    audio.stop()
                    scores[lesson.id] = 0.7
                    advanceToNext()
                }
                .buttonStyle(GuitarButtonStyle(primary: false))
            }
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
                    VStack(spacing: 18) {
                        ZStack {
                            Circle()
                                .fill(GuitarTheme.mint.opacity(0.18))
                                .frame(width: 140, height: 140)
                            Image(systemName: "sparkles")
                                .font(.system(size: 56, weight: .bold))
                                .foregroundStyle(GuitarTheme.mint)
                        }
                        Text("Xong buổi!")
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        Text("\(count) bài · \(Int((meanAcc * 100).rounded()))%")
                            .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.mint)
                    }
                    .frame(maxWidth: .infinity)
                    .guitarCard()

                    VStack(spacing: 14) {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(session.items, id: \.self) { itemID in
                                if let listed = curriculum.item(itemID) {
                                    HStack {
                                        Text(listed.title)
                                            .font(.subheadline.weight(.semibold))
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
                        .guitarCard()

                        Button("Hoàn thành") {
                            onFinish(scores)
                            dismiss()
                        }
                        .buttonStyle(GuitarButtonStyle(primary: true))
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: 840)
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 22) {
                    Spacer()
                    ZStack {
                        Circle()
                            .fill(GuitarTheme.mint.opacity(0.18))
                            .frame(width: 140, height: 140)
                        Image(systemName: "sparkles")
                            .font(.system(size: 56, weight: .bold))
                            .foregroundStyle(GuitarTheme.mint)
                    }

                    Text("Xong buổi!")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))

                    Text("\(count) bài · \(Int((meanAcc * 100).rounded()))%")
                        .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.mint)

                    Spacer()

                    Button("Hoàn thành") {
                        onFinish(scores)
                        dismiss()
                    }
                    .buttonStyle(GuitarButtonStyle(primary: true))
                }
                .guitarPage()
            }
        }
    }
}
