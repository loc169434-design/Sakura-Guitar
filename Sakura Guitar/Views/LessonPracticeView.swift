import SwiftUI

struct LessonPracticeView: View {
    let lesson: GuitarLesson
    let audio: GuitarAudio
    let isComplete: Bool
    let onComplete: () -> Void
    var onPlayAlong: (() -> Void)? = nil

    @AppStorage("guitar.notation") private var notation: GuitarNotation = .tab
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var tempo: Int
    @State private var bar = 0
    @State private var selectedTick: Int?
    @State private var loop = false
    @State private var metronome = true
    @State private var coach: CoachSession?
    @State private var showWarmup: Bool
    @State private var containerWidth: CGFloat = 0
    private let warmupCurriculum: Curriculum?

    init(lesson: GuitarLesson, audio: GuitarAudio, isComplete: Bool, onComplete: @escaping () -> Void, onPlayAlong: (() -> Void)? = nil) {
        self.lesson = lesson
        self.audio = audio
        self.isComplete = isComplete
        self.onComplete = onComplete
        self.onPlayAlong = onPlayAlong
        _tempo = State(initialValue: lesson.tempo)
        _selectedTick = State(initialValue: lesson.events.first?.id)

        WarmupStore.applyDebugFlagsIfNeeded()
        let curriculum = Curriculum.bundled()
        self.warmupCurriculum = curriculum
        let shouldGate = curriculum != nil && WarmupStore.shouldShowWarmup(isNewItem: !isComplete)
        _showWarmup = State(initialValue: shouldGate)
    }

    private var hearing: Bool { audio.mode == .listening || audio.mode == .requesting }
    private var playing: Bool { audio.mode == .playing || audio.mode == .preparing }
    private var isRegularWidth: Bool { horizontalSizeClass == .regular && containerWidth >= 700 }
    private var rightColumnWidth: CGFloat { min(360, max(320, containerWidth * 0.38)) }

    private var activeEvent: TabEvent? {
        if let coach, lesson.events.indices.contains(coach.eventIndex) { return lesson.events[coach.eventIndex] }
        if let tick = audio.tick {
            return lesson.events.last { $0.startTick <= tick && tick < $0.startTick + $0.durationTick }
        }
        return lesson.events.first { $0.startTick == selectedTick }
    }

    var body: some View {
        Group {
            if showWarmup, let warmupCurriculum {
                WarmupView(
                    curriculum: warmupCurriculum,
                    audio: audio,
                    onAllowContinue: { showWarmup = false },
                    onClose: {
                        audio.stop()
                        VoiceTutor.shared.stop()
                        dismiss()
                    }
                )
            } else {
                lessonContent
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
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(showWarmup ? .hidden : .visible, for: .navigationBar)
        .toolbarBackground(GuitarTheme.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    private var lessonContent: some View {
        ScrollView {
            Group {
                if isRegularWidth {
                    HStack(alignment: .top, spacing: 20) {
                        VStack(alignment: .leading, spacing: 14) {
                            title
                            scoreCard
                            if let event = activeEvent {
                                FretboardCard(event: event, tuning: lesson.tuningMidiByStringFromSixToOne)
                            }
                        }
                        .frame(maxWidth: .infinity)

                        VStack(alignment: .leading, spacing: 14) {
                            if coach != nil {
                                coachCard
                            } else {
                                transportCard
                            }
                            actionButtons
                        }
                        .frame(width: rightColumnWidth)
                    }
                    .frame(maxWidth: 1040)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                    .frame(maxWidth: .infinity)
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        title
                        if coach != nil {
                            coachCard
                        } else {
                            transportCard
                        }
                        scoreCard
                        if let event = activeEvent {
                            FretboardCard(event: event, tuning: lesson.tuningMidiByStringFromSixToOne)
                        }
                        actionButtons
                    }
                    .guitarPage()
                }
            }
        }
        .onChange(of: audio.tick) { _, tick in
            guard let tick else { return }
            bar = min(tick / lesson.ticksPerBar, lesson.barCount - 1)
        }
        .onChange(of: audio.reading) { _, reading in
            guard coach != nil else { return }
            coach?.hear(reading, lesson: lesson)
            followCoach()
        }
        .onChange(of: audio.mode) { _, mode in
            if mode == .listening || mode == .requesting {
                VoiceTutor.shared.stop()
            }
        }
        .onDisappear {
            audio.stop()
            VoiceTutor.shared.stop()
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        if let onPlayAlong {
            Button {
                VoiceTutor.shared.stop()
                audio.stop()
                onPlayAlong()
            } label: {
                Label("Chơi theo", systemImage: "music.note")
            }
            .buttonStyle(GuitarButtonStyle(primary: true))
        }
        if coach == nil && lesson.noteCount > 0 {
            Button {
                VoiceTutor.shared.stop()
                audio.stop()
                coach = CoachSession()
                followCoach()
                audio.listen(checkOverlap: true)
            } label: {
                Label("Gia sư", systemImage: "mic.fill")
            }
            .buttonStyle(GuitarButtonStyle(primary: false))
        }
        Button {
            VoiceTutor.shared.stop()
            audio.stop()
            onComplete()
        } label: {
            Label("Hoàn thành",
                  systemImage: isComplete ? "checkmark.circle.fill" : "checkmark.circle")
        }
        .buttonStyle(GuitarButtonStyle(primary: onPlayAlong == nil))
    }

    private var title: some View {
        let trackColor = GuitarTheme.track(lesson.track)
        let speaking = VoiceTutor.shared.isSpeaking
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Label(lesson.track.rawValue, systemImage: lesson.track.icon)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(trackColor)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(trackColor.opacity(0.16), in: Capsule())

                Spacer()

                Button {
                    guard !hearing else { return }
                    if speaking {
                        VoiceTutor.shared.stop()
                    } else {
                        audio.stop()
                        VoiceTutor.shared.say(
                            TutorScript.lessonIntro(title: lesson.title, coaching: lesson.coaching),
                            interrupt: true
                        )
                    }
                } label: {
                    Image(systemName: speaking ? "speaker.wave.2.fill" : "speaker.wave.2")
                }
                .buttonStyle(CircleIconButtonStyle(
                    fill: speaking ? GuitarTheme.mint : GuitarTheme.surface,
                    foreground: speaking ? GuitarTheme.onMint : GuitarTheme.lavender,
                    size: 44
                ))
                .disabled(hearing)
                .accessibilityLabel("Nghe giới thiệu bài học")
            }

            Text(lesson.title)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)

            Text(lesson.coaching)
                .font(.subheadline)
                .foregroundStyle(GuitarTheme.muted)
                .lineLimit(2)

            if let creditLine = lesson.credit?.displayLine, !creditLine.isEmpty {
                Text(creditLine)
                    .font(.caption)
                    .foregroundStyle(GuitarTheme.muted.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
    }

    private var transportCard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                HStack(spacing: 4) {
                    Button { tempo = max(35, tempo - 5) } label: {
                        Image(systemName: "minus")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 44, height: 44)
                            .background(GuitarTheme.raised, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(playing || tempo <= 35)
                    .accessibilityLabel("Giảm tempo")

                    VStack(spacing: 0) {
                        Text("\(tempo)")
                            .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                        Text("BPM")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    .frame(minWidth: 40)

                    Button { tempo = min(180, tempo + 5) } label: {
                        Image(systemName: "plus")
                            .font(.subheadline.weight(.bold))
                            .frame(width: 44, height: 44)
                            .background(GuitarTheme.raised, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(playing || tempo >= 180)
                    .accessibilityLabel("Tăng tempo")
                }

                Spacer(minLength: 4)

                Button {
                    VoiceTutor.shared.stop()
                    if playing {
                        audio.stop()
                    } else {
                        let window = loop ? lesson.ticks(in: bar) : (bar * lesson.ticksPerBar)..<(lesson.barCount * lesson.ticksPerBar)
                        audio.play(lesson, tempo: tempo, window: window, loop: loop, metronome: metronome, instrument: instrument)
                    }
                } label: {
                    Image(systemName: playing ? "stop.fill" : "play.fill")
                }
                .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.primary, foreground: .white, size: 64))
                .accessibilityLabel(playing ? "Dừng" : "Nghe mẫu")

                Spacer(minLength: 4)

                HStack(spacing: 8) {
                    Button { loop.toggle() } label: {
                        Image(systemName: "repeat")
                    }
                    .buttonStyle(CircleIconButtonStyle(
                        fill: loop ? GuitarTheme.mint : GuitarTheme.raised,
                        foreground: loop ? GuitarTheme.onMint : GuitarTheme.muted,
                        size: 44
                    ))
                    .disabled(playing)
                    .accessibilityLabel("Lặp ô nhịp")
                    .accessibilityAddTraits(loop ? .isSelected : [])

                    Button { metronome.toggle() } label: {
                        Image(systemName: "metronome")
                    }
                    .buttonStyle(CircleIconButtonStyle(
                        fill: metronome ? GuitarTheme.mint : GuitarTheme.raised,
                        foreground: metronome ? GuitarTheme.onMint : GuitarTheme.muted,
                        size: 44
                    ))
                    .disabled(playing)
                    .accessibilityLabel("Gõ nhịp")
                    .accessibilityAddTraits(metronome ? .isSelected : [])
                }
            }

            if let error = audio.error {
                GuitarNotice(message: error, icon: "exclamationmark.circle")
            }
        }
        .guitarCard()
    }

    private var scoreCard: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Button { changeBar(-1) } label: { barIcon("chevron.left") }
                    .disabled(bar == 0 || playing || coach != nil)
                    .accessibilityLabel("Ô nhịp trước")
                Text("Ô \(bar + 1)/\(lesson.barCount)")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .accessibilityLabel("Ô nhịp \(bar + 1) trên \(lesson.barCount)")
                Button { changeBar(1) } label: { barIcon("chevron.right") }
                    .disabled(bar + 1 == lesson.barCount || playing || coach != nil)
                    .accessibilityLabel("Ô nhịp tiếp theo")
                Spacer(minLength: 0)
                Menu {
                    Picker("Cách đọc nhạc", selection: $notation) {
                        ForEach(GuitarNotation.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    Text(notation.rawValue)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 44)
                }
                .accessibilityLabel("Cách đọc nhạc")
                .accessibilityValue(notation.rawValue)
            }
            GuitarScoreView(lesson: lesson, bar: bar, notation: notation, highlightedTick: activeEvent?.id) { event in
                guard !playing, coach == nil else { return }
                selectedTick = event.id
            }
        }
        .guitarCard()
    }

    private func barIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.subheadline.weight(.semibold))
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private var coachCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Gia sư", systemImage: "waveform")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.mint)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    coach = nil
                    audio.stop()
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.raised, foreground: GuitarTheme.muted, size: 44))
                .accessibilityLabel("Thoát gia sư")
            }

            if let coach, lesson.events.indices.contains(coach.eventIndex) {
                let event = lesson.events[coach.eventIndex]
                if let note = event.notes.first, event.notes.count == 1 {
                    let expected = Pitch.name(note.midi(in: lesson.tuningMidiByStringFromSixToOne))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(expected)
                            .font(.system(size: 48, weight: .bold, design: .rounded))
                        Text("Dây \(note.string) · Phím \(note.fret)")
                            .font(.subheadline)
                            .foregroundStyle(GuitarTheme.muted)
                    }

                    HStack(spacing: 8) {
                        if audio.hearsOverlap {
                            coachChip("Nhiều nốt cùng vang", color: GuitarTheme.gold)
                        } else {
                            switch coach.feedback {
                            case .matched:
                                coachChip("Đúng", color: GuitarTheme.mint)
                            case .adjusted(let cents):
                                coachChip(cents < 0 ? "Thấp \(abs(cents))¢" : "Cao \(cents)¢", color: GuitarTheme.gold)
                            case .different(let heard):
                                coachChip("Nghe \(heard)", color: GuitarTheme.pink)
                            default:
                                EmptyView()
                            }
                        }
                        if lesson.track == .fingerstyle {
                            coachChip("Tắt tiếng dây khác", color: GuitarTheme.lavender)
                        }
                    }
                } else {
                    Text("Gảy cùng lúc")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(GuitarTheme.muted)
                }

                if let error = audio.error {
                    GuitarNotice(message: error, icon: "exclamationmark.circle")
                    if audio.permissionDenied {
                        Button("Mở Cài đặt") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false))
                    }
                }

                HStack(spacing: 12) {
                    Button {
                        if hearing {
                            audio.stop()
                        } else {
                            VoiceTutor.shared.stop()
                            audio.listen(checkOverlap: true)
                        }
                    } label: {
                        Image(systemName: hearing ? "stop.fill" : "mic.fill")
                    }
                    .buttonStyle(CircleIconButtonStyle(
                        fill: hearing ? GuitarTheme.mint : GuitarTheme.primary,
                        foreground: hearing ? GuitarTheme.onMint : .white,
                        size: 56
                    ))
                    .accessibilityLabel(hearing ? "Dừng micro" : "Bật micro")

                    Button(event.notes.count > 1 ? "Đã gảy" : "Bỏ qua") {
                        self.coach?.advance(lesson: lesson)
                        followCoach()
                    }
                    .buttonStyle(GuitarButtonStyle(primary: false))
                }
            } else if let coach {
                Text("\(coach.matched)/\(lesson.noteCount)")
                    .font(.system(.title, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.mint)
            }
        }
        .guitarCard()
    }

    private func coachChip(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(.caption, design: .rounded, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(color.opacity(0.16), in: Capsule())
    }

    private func followCoach() {
        guard let coach else { return }
        if lesson.events.indices.contains(coach.eventIndex) {
            let tick = lesson.events[coach.eventIndex].id
            selectedTick = tick
            bar = tick / lesson.ticksPerBar
        } else if hearing {
            audio.stop()
        }
    }

    private func changeBar(_ difference: Int) {
        bar += difference
        selectedTick = lesson.events.first { lesson.ticks(in: bar).contains($0.startTick) }?.id
    }
}

private struct FretboardCard: View {
    let event: TabEvent
    let tuning: [Int]
    @ScaledMetric(relativeTo: .body) private var column = 42.0
    @ScaledMetric(relativeTo: .body) private var row = 23.0

    private var shownFrets: [Int] {
        let top = event.notes.map(\.fret).max() ?? 0
        return top <= 4 ? Array(0...4) : [0] + Array(max(1, top - 3)...top)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let chord = event.chord {
                Text("Thế bấm \(chord)")
                    .font(.system(.headline, design: .rounded, weight: .bold))
            }
            ScrollView(.horizontal) {
                Grid(horizontalSpacing: 1, verticalSpacing: 2) {
                    GridRow {
                        Text("Dây").frame(width: column)
                        ForEach(shownFrets, id: \.self) { fret in
                            Text(fret == 0 ? "0" : "\(fret)").frame(width: column)
                        }
                    }
                    .font(.caption.monospacedDigit()).foregroundStyle(GuitarTheme.muted)

                    ForEach(1...6, id: \.self) { string in
                        GridRow {
                            Text(Pitch.name(tuning[6 - string]))
                                .font(.caption.monospacedDigit()).foregroundStyle(GuitarTheme.muted)
                                .frame(width: column)
                            ForEach(shownFrets, id: \.self) { fret in
                                let note = event.notes.first { $0.string == string && $0.fret == fret }
                                ZStack {
                                    Rectangle().fill(GuitarTheme.muted.opacity(0.36)).frame(height: 1)
                                    if let note {
                                        Text(note.finger.map(String.init) ?? (fret == 0 ? "○" : "●"))
                                            .font(.caption.weight(.semibold).monospacedDigit())
                                            .foregroundStyle(GuitarTheme.action)
                                            .padding(4)
                                            .background(GuitarTheme.surface, in: Circle())
                                            .overlay(Circle().stroke(GuitarTheme.mint, lineWidth: 1))
                                    }
                                }
                                .frame(width: column, height: row)
                                .background(GuitarTheme.raised.opacity(0.5))
                            }
                        }
                    }
                }
            }
            .accessibilityHidden(true)
        }
        .guitarCard()
    }
}
