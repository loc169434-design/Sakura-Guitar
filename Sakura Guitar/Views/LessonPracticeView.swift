import SwiftUI

struct LessonPracticeView: View {
    let lesson: GuitarLesson
    let audio: GuitarAudio
    let isComplete: Bool
    let onComplete: () -> Void
    var onPlayAlong: (() -> Void)? = nil

    @AppStorage(GuitarUIMode.storageKey) private var uiMode: GuitarUIMode = .easy
    @AppStorage("guitar.notation") private var notation: GuitarNotation = .tab
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @AppStorage("guitar.skills.v1") private var storedSkills = Data()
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
    private var isRegularWidth: Bool { GuitarTheme.isWide(horizontalSizeClass) }
    private var useTwoPaneWorkspace: Bool { isRegularWidth }

    private var tracker: SkillTracker {
        SkillStore.load(from: storedSkills)
    }

    private var activeEvent: TabEvent? {
        if let coach, lesson.events.indices.contains(coach.eventIndex) { return lesson.events[coach.eventIndex] }
        if let tick = audio.tick {
            return lesson.events.last { $0.startTick <= tick && tick < $0.startTick + $0.durationTick }
        }
        return lesson.events.first { $0.startTick == selectedTick }
    }

    private var previewEvent: TabEvent? {
        activeEvent ?? lesson.events.first { lesson.ticks(in: bar).contains($0.startTick) } ?? lesson.events.first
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
        .guitarReadWidth($containerWidth)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .toolbarBackground(GuitarTheme.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
    }

    private var lessonContent: some View {
        Group {
            if uiMode == .easy {
                easyLessonContent
            } else {
                proLessonContent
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

    private var proLessonContent: some View {
        ScrollView {
            Group {
                if useTwoPaneWorkspace {
                    iPadWorkspace
                } else {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 12) {
                            GuitarBackButton {
                                VoiceTutor.shared.stop()
                                audio.stop()
                                dismiss()
                            }
                            Spacer()
                            EasyModeToggleButton()
                        }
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
    }

    // MARK: - Easy Lesson Mode

    private var orderedChords: [ChordShape] {
        guard let allChords = warmupCurriculum?.chords else { return [] }
        var seen = Set<String>()
        var result: [ChordShape] = []
        for event in lesson.events {
            if let name = event.chord, seen.insert(name).inserted,
               let shape = allChords.first(where: { $0.name == name }) {
                result.append(shape)
            }
        }
        return result
    }

    private var easyFirstNoteHighlights: [FretHighlight] {
        guard let first = lesson.events.first else { return [] }
        return first.notes.map { note in
            let label = note.finger.map(String.init) ?? (note.fret == 0 ? "0" : "\(note.fret)")
            return FretHighlight(string: note.string, fret: note.fret, label: label, color: GuitarTheme.mint)
        }
    }

    private var easyMaxFret: Int {
        let top = lesson.events.first?.notes.map(\.fret).max() ?? 0
        return max(4, min(12, top))
    }

    private var easyLessonContent: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: isRegularWidth ? 20 : 14) {
                    easyTopRow

                    if isRegularWidth {
                        let resolvedWidth = containerWidth > 0 ? min(1400, containerWidth) : 1100
                        let rightWidth = min(440, max(280, resolvedWidth * 0.38))

                        easyTitleBlock

                        HStack(alignment: .center, spacing: 28) {
                            easyRegularVisualCard
                                .frame(maxWidth: .infinity, maxHeight: .infinity)

                            VStack(spacing: 18) {
                                Spacer(minLength: 0)
                                easyPrimaryButtons(isRegular: true)
                                Spacer(minLength: 0)
                            }
                            .frame(width: rightWidth)
                            .frame(maxHeight: .infinity)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                        easyCreditFooter
                    } else {
                        easyTitleBlock
                        Spacer(minLength: 10)
                        easyCompactVisual
                        Spacer(minLength: 10)
                        easyPrimaryButtons(isRegular: false)
                        easyCreditFooter
                    }
                }
                .frame(maxWidth: isRegularWidth ? 1400 : .infinity)
                .padding(.horizontal, isRegularWidth ? 28 : 20)
                .padding(.vertical, isRegularWidth ? 18 : 12)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .topLeading)
            }
        }
    }

    private var easyTopRow: some View {
        let speaking = VoiceTutor.shared.isSpeaking
        return HStack(spacing: 10) {
            GuitarBackButton {
                VoiceTutor.shared.stop()
                audio.stop()
                dismiss()
            }

            Spacer()

            Button {
                guard !hearing else { return }
                if speaking {
                    VoiceTutor.shared.stop()
                } else {
                    audio.stop()
                    VoiceTutor.shared.say(lesson.coaching, interrupt: true)
                }
            } label: {
                Image(systemName: speaking ? "speaker.wave.2.fill" : "speaker.wave.2")
            }
            .buttonStyle(CircleIconButtonStyle(
                fill: speaking ? GuitarTheme.mint : GuitarTheme.raised,
                foreground: speaking ? GuitarTheme.onMint : GuitarTheme.lavender,
                size: 44
            ))
            .disabled(hearing || lesson.coaching.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("Nghe hướng dẫn")

            EasyModeToggleButton()
        }
    }

    private var easyTitleBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let style = lesson.style, !style.isEmpty {
                Text(style.capitalized)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.onMint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.mint, in: Capsule())
            }

            Text(lesson.title)
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
        }
    }

    @ViewBuilder
    private var easyRegularVisualCard: some View {
        let chords = orderedChords
        BentoCard(padding: 20) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                if !chords.isEmpty {
                    if chords.count <= 3 {
                        HStack(spacing: 18) {
                            Spacer(minLength: 0)
                            ForEach(chords) { shape in
                                easyChordTile(shape, diagramSize: 190)
                            }
                            Spacer(minLength: 0)
                        }
                    } else {
                        let gridCols = [
                            GridItem(.flexible(minimum: 180), spacing: 18),
                            GridItem(.flexible(minimum: 180), spacing: 18),
                        ]
                        LazyVGrid(columns: gridCols, spacing: 18) {
                            ForEach(chords) { shape in
                                easyChordTile(shape, diagramSize: 165)
                            }
                        }
                    }
                } else {
                    FretboardView(
                        frets: 0...easyMaxFret,
                        highlights: easyFirstNoteHighlights,
                        tuning: lesson.tuningMidiByStringFromSixToOne,
                        rowHeight: 56
                    )
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func easyChordTile(_ shape: ChordShape, diagramSize: CGFloat) -> some View {
        VStack(spacing: 10) {
            ChordDiagramView(shape: shape, size: diagramSize)
            Text(shape.name)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.mint)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .background(GuitarTheme.raised.opacity(0.65), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(.white.opacity(0.06), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var easyCompactVisual: some View {
        let chords = orderedChords
        if !chords.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(chords) { shape in
                        VStack(spacing: 10) {
                            ChordDiagramView(shape: shape, size: 150)
                            Text(shape.name)
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.mint)
                        }
                        .padding(14)
                        .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(.white.opacity(0.06), lineWidth: 1)
                        )
                    }
                }
                .padding(.vertical, 4)
            }
        } else {
            FretboardView(
                frets: 0...easyMaxFret,
                highlights: easyFirstNoteHighlights,
                tuning: lesson.tuningMidiByStringFromSixToOne,
                rowHeight: 48
            )
            .guitarCard()
        }
    }

    private func easyPrimaryButtons(isRegular: Bool) -> some View {
        VStack(spacing: 14) {
            Button {
                VoiceTutor.shared.stop()
                audio.stop()
                if let onPlayAlong {
                    onPlayAlong()
                } else {
                    onComplete()
                }
            } label: {
                HStack(spacing: 10) {
                    Spacer(minLength: 0)
                    Label("Chơi", systemImage: "play.fill")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    TapHint()
                        .fixedSize(horizontal: true, vertical: false)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: isRegular ? 86 : 76)
                .padding(.horizontal, 14)
                .foregroundStyle(.white)
                .background(Capsule().fill(GuitarTheme.heroGradient))
            }
            .buttonStyle(.plain)

            Button {
                VoiceTutor.shared.stop()
                if playing {
                    audio.stop()
                } else {
                    let window = 0..<(lesson.barCount * lesson.ticksPerBar)
                    audio.play(lesson, tempo: lesson.tempo, window: window, loop: false, metronome: false, instrument: instrument)
                }
            } label: {
                Label(playing ? "Dừng" : "Nghe mẫu", systemImage: playing ? "stop.fill" : "headphones")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: isRegular ? 80 : 76)
                    .padding(.horizontal, 18)
                    .foregroundStyle(.white)
                    .background(Capsule().fill(GuitarTheme.raised))
            }
            .buttonStyle(.plain)

            if let error = audio.error {
                GuitarNotice(message: error, icon: "exclamationmark.circle")
            }
        }
    }

    @ViewBuilder
    private var easyCreditFooter: some View {
        if let creditLine = lesson.credit?.displayLine, !creditLine.isEmpty {
            Text(creditLine)
                .font(.caption)
                .foregroundStyle(GuitarTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - iPad Lesson Workspace

    private var iPadWorkspace: some View {
        let resolvedWidth = containerWidth > 0 ? min(1400, containerWidth) : 1100
        let contentWidth = max(440, resolvedWidth - 48)
        let spacing: CGFloat = 16
        let rightWidth = min(380, max(210, (contentWidth - spacing) * 0.36))

        return VStack(alignment: .leading, spacing: 14) {
            iPadHeader

            HStack(alignment: .top, spacing: spacing) {
                // Left pane (~63%): large score, fretboard, and bar-thumbnail strip
                VStack(alignment: .leading, spacing: 14) {
                    iPadScoreCard
                    if let event = previewEvent {
                        FretboardCard(event: event, tuning: lesson.tuningMidiByStringFromSixToOne)
                    }
                    barThumbnailStripCard
                }
                .frame(maxWidth: .infinity)

                // Right pane (~37%): transport, coaching + speaker + credit, style tip, skills, action buttons
                VStack(alignment: .leading, spacing: 14) {
                    if coach != nil {
                        coachCard
                    } else {
                        iPadTransportCard(paneWidth: rightWidth)
                    }
                    iPadCoachingCard
                    if let style = lesson.style, let tip = TutorScript.styleExplanation(for: style) {
                        iPadStyleTipCard(style: style, tip: tip)
                    }
                    if let skills = lesson.skills, !skills.isEmpty {
                        iPadSkillsCard(skills: skills)
                    }
                    actionButtons
                }
                .frame(width: rightWidth)
            }
        }
        .frame(maxWidth: 1400)
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
    }

    private var iPadHeader: some View {
        let trackColor = GuitarTheme.track(lesson.track)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                GuitarBackButton {
                    VoiceTutor.shared.stop()
                    audio.stop()
                    dismiss()
                }
                Spacer()
                EasyModeToggleButton()
            }

            HStack(spacing: 10) {
                Label(lesson.track.rawValue, systemImage: lesson.track.icon)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(trackColor)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(trackColor.opacity(0.16), in: Capsule())

                Spacer(minLength: 8)

                Label("\(lesson.barCount) ô nhịp · \(lesson.tempo) BPM", systemImage: "metronome")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.muted)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.surface, in: Capsule())
            }

            Text(lesson.title)
                .font(.system(.title, design: .rounded, weight: .bold))
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var iPadScoreCard: some View {
        let initialDefaultTick = lesson.events.first?.id
        let scoreHighlight: Int? = (playing || coach != nil || selectedTick != initialDefaultTick) ? activeEvent?.id : nil
        return BentoCard("Bản nhạc", icon: "music.note.list", tint: GuitarTheme.mint, padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Button { changeBar(-1) } label: { barIcon("chevron.left") }
                        .disabled(bar == 0 || playing || coach != nil)
                        .accessibilityLabel("Ô nhịp trước")
                    Text("Ô \(bar + 1)/\(lesson.barCount)")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .fixedSize(horizontal: true, vertical: false)
                    Button { changeBar(1) } label: { barIcon("chevron.right") }
                        .disabled(bar + 1 == lesson.barCount || playing || coach != nil)
                        .accessibilityLabel("Ô nhịp tiếp theo")
                    Spacer()
                }
                GuitarScoreView(lesson: lesson, bar: bar, notation: notation, highlightedTick: scoreHighlight) { event in
                    guard !playing, coach == nil else { return }
                    selectedTick = event.id
                }
            }
        } trailing: {
            Menu {
                Picker("Cách đọc nhạc", selection: $notation) {
                    ForEach(GuitarNotation.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
            } label: {
                Text(notation.rawValue)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.mint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.raised, in: Capsule())
            }
            .accessibilityLabel("Cách đọc nhạc")
            .accessibilityValue(notation.rawValue)
        }
    }

    private var barThumbnailStripCard: some View {
        let thumbColumns = [GridItem(.adaptive(minimum: 72, maximum: 110), spacing: 8)]
        return BentoCard("Các ô nhịp", icon: "rectangle.grid.1x2", tint: GuitarTheme.lavender) {
            LazyVGrid(columns: thumbColumns, spacing: 8) {
                ForEach(0..<lesson.barCount, id: \.self) { barIndex in
                    let barEvents = lesson.events.filter { lesson.ticks(in: barIndex).contains($0.startTick) }
                    let chordNames = Array(Set(barEvents.compactMap(\.chord))).sorted()
                    let isSelected = barIndex == bar
                    Button {
                        guard !playing, coach == nil else { return }
                        bar = barIndex
                        selectedTick = nil
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Ô \(barIndex + 1)")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundStyle(isSelected ? GuitarTheme.onMint : .white)
                                Spacer(minLength: 2)
                                if let firstChord = chordNames.first {
                                    Text(firstChord)
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(isSelected ? GuitarTheme.onMint : GuitarTheme.mint)
                                        .lineLimit(1)
                                }
                            }
                            HStack(spacing: 3) {
                                ForEach(0..<min(6, max(1, barEvents.count)), id: \.self) { idx in
                                    let ev = barEvents.indices.contains(idx) ? barEvents[idx] : nil
                                    let avgStr = ev.map { notes in
                                        let sum = notes.notes.map(\.string).reduce(0, +)
                                        return CGFloat(sum) / CGFloat(max(1, notes.notes.count))
                                    } ?? 3.5
                                    let barH = max(4, min(14, (7.0 - avgStr) * 2.2 + 3))
                                    Capsule()
                                        .fill(isSelected ? GuitarTheme.onMint.opacity(0.75) : GuitarTheme.lavender.opacity(0.7))
                                        .frame(width: 4, height: barH)
                                }
                                Spacer(minLength: 0)
                            }
                            .frame(height: 14, alignment: .bottom)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            isSelected ? GuitarTheme.mint : GuitarTheme.raised,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(playing || coach != nil)
                    .accessibilityLabel("Ô nhịp \(barIndex + 1)")
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
    }

    @ViewBuilder
    private func iPadTransportCard(paneWidth: CGFloat) -> some View {
        BentoCard("Điều khiển", icon: "play.circle.fill", tint: GuitarTheme.primary) {
            VStack(spacing: 12) {
                if paneWidth >= 325 {
                    transportRow
                } else {
                    VStack(spacing: 10) {
                        HStack(spacing: 10) {
                            Spacer(minLength: 0)
                            loopButton
                            playButton
                            metronomeButton
                            Spacer(minLength: 0)
                        }
                        HStack {
                            Spacer(minLength: 0)
                            tempoStepper
                            Spacer(minLength: 0)
                        }
                    }
                }

                if let error = audio.error {
                    GuitarNotice(message: error, icon: "exclamationmark.circle")
                }
            }
        }
    }

    private var iPadCoachingCard: some View {
        let speaking = VoiceTutor.shared.isSpeaking
        return BentoCard("Gợi ý", icon: "text.bubble.fill", tint: GuitarTheme.lavender) {
            VStack(alignment: .leading, spacing: 10) {
                Text(lesson.coaching)
                    .font(.subheadline)
                    .foregroundStyle(GuitarTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                if let creditLine = lesson.credit?.displayLine, !creditLine.isEmpty {
                    Label(creditLine, systemImage: "music.quarternote.3")
                        .font(.caption)
                        .foregroundStyle(GuitarTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        } trailing: {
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
                fill: speaking ? GuitarTheme.mint : GuitarTheme.raised,
                foreground: speaking ? GuitarTheme.onMint : GuitarTheme.lavender,
                size: 40
            ))
            .disabled(hearing)
            .accessibilityLabel("Nghe giới thiệu bài học")
        }
    }

    private func iPadStyleTipCard(style: String, tip: String) -> some View {
        BentoCard("Mẹo · \(style.capitalized)", icon: "lightbulb.fill", tint: GuitarTheme.gold) {
            Text(tip)
                .font(.subheadline)
                .foregroundStyle(GuitarTheme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func iPadSkillsCard(skills: [String]) -> some View {
        BentoCard("Kỹ năng", icon: "chart.bar.fill", tint: GuitarTheme.mint) {
            VStack(spacing: 10) {
                ForEach(skills, id: \.self) { skill in
                    let val = tracker.level(for: skill)
                    HStack(spacing: 10) {
                        Text(skillLabel(skill))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GuitarTheme.muted)
                            .frame(minWidth: 78, alignment: .leading)
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(GuitarTheme.raised)
                                Capsule().fill(GuitarTheme.mint).frame(width: proxy.size.width * val)
                            }
                        }
                        .frame(height: 8)
                        Text("\(Int((val * 100).rounded()))%")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                            .frame(width: 34, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func skillLabel(_ key: String) -> String {
        switch key {
        case "openStrings": "Dây buông"
        case "fretNotes": "Bấm nốt"
        case "tabReading": "Đọc Tab"
        case "sheetReading": "Đọc Sheet"
        case "openChords": "Hợp âm"
        case "chordChanges": "Đổi hợp âm"
        case "strumming": "Quạt dây"
        case "fingerpicking": "Fingerstyle"
        case "melody": "Giai điệu"
        case "rhythm": "Nhịp"
        case "barreChords": "Hợp âm chặn"
        default: key
        }
    }

    // MARK: - Shared Components & iPhone Layout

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

    private var tempoStepper: some View {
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
    }

    private var playButton: some View {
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
    }

    private var loopButton: some View {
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
    }

    private var metronomeButton: some View {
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

    private var transportRow: some View {
        HStack(spacing: 12) {
            tempoStepper
            Spacer(minLength: 4)
            playButton
            Spacer(minLength: 4)
            HStack(spacing: 8) {
                loopButton
                metronomeButton
            }
        }
    }

    private var transportCard: some View {
        VStack(spacing: 10) {
            transportRow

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
        selectedTick = isRegularWidth ? nil : lesson.events.first { lesson.ticks(in: bar).contains($0.startTick) }?.id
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
