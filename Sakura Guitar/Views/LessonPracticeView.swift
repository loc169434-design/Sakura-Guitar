import SwiftUI
import UIKit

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
    @State private var activeChordPreview: String?
    @State private var easyVisualTab = 0 // 0 = Hand 3D, 1 = Wooden Diagrams
    @State private var launchGuidedPhrase = true
    @State private var easyLiveDiagnosis: TutorDiagnosis?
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

    private var tracker: SkillTracker {
        SkillStore.load(from: storedSkills)
    }

    private var activeEvent: TabEvent? {
        if let coach, lesson.events.indices.contains(coach.eventIndex) { return lesson.events[coach.eventIndex] }
        if let tick = audio.tick {
            guard let event = lesson.event(atOrBefore: tick), tick < event.startTick + event.durationTick else { return nil }
            return event
        }
        return lesson.events.first { $0.startTick == selectedTick }
    }

    private var previewEvent: TabEvent? {
        activeEvent ?? lesson.events(in: bar).first ?? lesson.events.first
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
        .onChange(of: audio.reading) { _, _ in
            guard coach != nil else { return }
            feedLiveCoach()
        }
        .onChange(of: audio.chroma) { _, _ in
            guard coach != nil else { return }
            feedLiveCoach()
        }
        .onChange(of: audio.onsets) { _, _ in
            guard coach != nil else { return }
            feedLiveCoach()
        }
        .onChange(of: audio.mode) { _, mode in
            if mode == .listening || mode == .requesting {
                VoiceTutor.shared.stop()
            }
            if mode == .idle {
                activeChordPreview = nil
            }
        }
        .onChange(of: uiMode) { _, newMode in
            if newMode == .easy, coach != nil || hearing {
                coach = nil
                audio.stop()
            }
        }
        .onDisappear {
            audio.stop()
            VoiceTutor.shared.stop()
        }
    }

    // MARK: - Easy Lesson Mode (Effortless Landscape Split Stage)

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
            let color = fingerHighlightColor(note.finger)
            return FretHighlight(
                string: note.string,
                fret: note.fret,
                label: label,
                color: color,
                textColor: GuitarTheme.contrastForeground(for: color)
            )
        }
    }

    private var easyMaxFret: Int {
        let top = lesson.events.first?.notes.map(\.fret).max() ?? 0
        return max(4, min(12, top))
    }

    private var easyLessonContent: some View {
        GeometryReader { proxy in
            let compactHeight = proxy.size.height < 520
            let hPad: CGFloat = compactHeight ? 18 : 28
            let vPad: CGFloat = compactHeight ? 10 : 18
            let maxW: CGFloat = 1360
            let resolvedWidth = max(320, min(maxW, proxy.size.width) - hPad * 2)
            let rightWidth = min(compactHeight ? 320 : 440, max(250, resolvedWidth * 0.39))
            let columnGap: CGFloat = compactHeight ? 14 : 22
            let leftWidth = max(260, resolvedWidth - rightWidth - columnGap)

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: compactHeight ? 10 : 18) {
                    easyTopRow(compactHeight: compactHeight)

                    HStack(alignment: .center, spacing: columnGap) {
                        easyShowcaseCard(compactHeight: compactHeight, cardWidth: leftWidth)
                            .frame(width: leftWidth)
                            .frame(maxHeight: .infinity)

                        easyActionCard(compactHeight: compactHeight)
                            .frame(width: rightWidth)
                            .frame(maxHeight: .infinity)
                    }
                    .frame(width: resolvedWidth)
                    .frame(maxHeight: .infinity)
                }
                .frame(width: resolvedWidth)
                .padding(.horizontal, hPad)
                .padding(.vertical, vPad)
                .frame(width: proxy.size.width)
                .frame(minHeight: proxy.size.height, alignment: .topLeading)
            }
        }
    }

    private func easyTopRow(compactHeight: Bool) -> some View {
        let speaking = VoiceTutor.shared.isSpeaking
        return HStack(spacing: 10) {
            GuitarBackButton {
                VoiceTutor.shared.stop()
                audio.stop()
                dismiss()
            }

            if let style = lesson.style, !style.isEmpty {
                Text(style.capitalized)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.mint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.mintSoft, in: Capsule())
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            } else {
                let trackColor = GuitarTheme.track(lesson.track)
                Label(lesson.track.rawValue, systemImage: lesson.track.icon)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(trackColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(trackColor.opacity(0.14), in: Capsule())
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }

            Text(lesson.title)
                .font(.system(compactHeight ? .title3 : .title2, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            modeSwitchPill(label: "Xem bản Tab", icon: "music.note.list") {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                uiMode = .pro
            }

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
                fill: speaking ? GuitarTheme.primary : GuitarTheme.surface,
                foreground: speaking ? .white : GuitarTheme.ink,
                size: 44
            ))
            .disabled(hearing || lesson.coaching.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            .accessibilityLabel("Nghe hướng dẫn")
        }
        .frame(minHeight: 44)
    }

    private func modeSwitchPill(label: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                Text(label)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(GuitarTheme.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background {
                Capsule().fill(GuitarTheme.lip).offset(y: 2.5)
                Capsule().fill(GuitarTheme.surface)
                Capsule().stroke(GuitarTheme.border, lineWidth: 1.5)
            }
            .padding(.bottom, 2.5)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func easyShowcaseCard(compactHeight: Bool, cardWidth: CGFloat) -> some View {
        let chords = orderedChords
        let outerPad: CGFloat = compactHeight ? 10 : 18
        let innerWidth = max(200, cardWidth - outerPad * 2)
        let easyWrongNote: (string: Int, fret: Int)? = if let diag = easyLiveDiagnosis, let ps = diag.problemString {
            (string: ps, fret: diag.problemFret ?? diag.targetFret ?? 0)
        } else {
            nil
        }

        VStack(spacing: compactHeight ? 6 : 12) {
            HStack(spacing: 8) {
                SakuraSegmentedControl(
                    selection: $easyVisualTab,
                    options: [
                        SakuraSegmentOption(value: 0, title: "Bàn tay 3D", icon: .hand3d),
                        SakuraSegmentOption(value: 1, title: chords.isEmpty ? "Cần đàn" : "Sơ đồ", icon: chords.isEmpty ? .guitar : .chordGrid)
                    ],
                    compact: compactHeight
                )
                Spacer(minLength: 0)
                if let diag = easyLiveDiagnosis {
                    HStack(spacing: 5) {
                        SakuraIcon(.targetFront, size: 12.5, color: GuitarTheme.pink)
                        Text(diag.badgeText)
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.roseSoft, in: Capsule())
                    .overlay(Capsule().stroke(GuitarTheme.pink.opacity(0.45), lineWidth: 1))
                }
            }

            if easyVisualTab == 0 {
                Hand3DCoachView(
                    lesson: lesson,
                    curriculum: warmupCurriculum,
                    audio: audio,
                    compact: compactHeight,
                    onDiagnosisChanged: { diag in
                        easyLiveDiagnosis = diag
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Spacer(minLength: 0)
                if !chords.isEmpty {
                    let count = CGFloat(chords.count)
                    let itemSpacing: CGFloat = compactHeight ? 8 : 12
                    let tilePad: CGFloat = compactHeight ? 8 : 12
                    let maxSingleRowSize = floor((innerWidth - tilePad * 2 * count - itemSpacing * max(0, count - 1)) / max(1, count))
                    let targetSize: CGFloat = compactHeight
                        ? (chords.count >= 4 ? 90 : 112)
                        : (chords.count >= 4 ? 124 : 168)
                    let chordSize = chords.count <= 4
                        ? max(66, min(targetSize, maxSingleRowSize))
                        : (compactHeight ? 88 : 124)

                    if chords.count <= 4 {
                        HStack(spacing: itemSpacing) {
                            Spacer(minLength: 0)
                            ForEach(Array(chords.enumerated()), id: \.element.id) { idx, shape in
                                tappableChordCard(
                                    shape,
                                    diagramSize: chordSize,
                                    compact: compactHeight,
                                    problemString: idx == 0 ? easyLiveDiagnosis?.problemString : nil,
                                    verifiedStrings: idx == 0 ? (easyLiveDiagnosis?.stringStatuses ?? [:]) : [:]
                                )
                            }
                            Spacer(minLength: 0)
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        let cols = [
                            GridItem(.adaptive(minimum: chordSize + 24), spacing: itemSpacing)
                        ]
                        LazyVGrid(columns: cols, spacing: itemSpacing) {
                            ForEach(Array(chords.enumerated()), id: \.element.id) { idx, shape in
                                tappableChordCard(
                                    shape,
                                    diagramSize: chordSize,
                                    compact: compactHeight,
                                    problemString: idx == 0 ? easyLiveDiagnosis?.problemString : nil,
                                    verifiedStrings: idx == 0 ? (easyLiveDiagnosis?.stringStatuses ?? [:]) : [:]
                                )
                            }
                        }
                    }
                } else {
                    FretboardView(
                        frets: 0...easyMaxFret,
                        highlights: easyFirstNoteHighlights,
                        tuning: lesson.tuningMidiByStringFromSixToOne,
                        rowHeight: compactHeight ? 30 : 52,
                        heardWrongNote: easyWrongNote
                    )
                }

                Spacer(minLength: 0)

                lessonFingerLegend(compact: compactHeight)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .guitarCard(padding: outerPad, radius: 22)
    }

    private func tappableChordCard(
        _ shape: ChordShape,
        diagramSize: CGFloat,
        compact: Bool,
        problemString: Int? = nil,
        verifiedStrings: [Int: Bool] = [:]
    ) -> some View {
        let isPreviewing = activeChordPreview == shape.name
        let hasError = problemString != nil
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            VoiceTutor.shared.stop()
            activeChordPreview = shape.name
            let samples = PracticeSound.chord(frets: shape.frets, stroke: "d", length: 1.4, instrument: instrument)
            audio.playSamples(samples, loop: false)
        } label: {
            VStack(spacing: compact ? 4 : 8) {
                ChordDiagramView(
                    shape: shape,
                    size: diagramSize,
                    problemString: problemString,
                    verifiedStrings: verifiedStrings
                )
                HStack(spacing: 4) {
                    Text(shape.name)
                        .font(.system(compact ? .headline : .title3, design: .rounded, weight: .bold))
                        .foregroundStyle(isPreviewing ? GuitarTheme.primary : GuitarTheme.ink)
                    SakuraIcon(.speaker, size: 13, color: isPreviewing ? GuitarTheme.primary : GuitarTheme.muted)
                }
            }
            .padding(compact ? 8 : 12)
            .background(isPreviewing ? GuitarTheme.mintSoft : GuitarTheme.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        hasError
                            ? GuitarTheme.pink.opacity(0.65)
                            : (isPreviewing ? GuitarTheme.primary : GuitarTheme.border),
                        lineWidth: 1.5
                    )
            )
        }
        .buttonStyle(TactileCardButtonStyle())
        .accessibilityLabel("Nghe hợp âm \(shape.name)")
    }

    private func lessonFingerLegend(compact: Bool) -> some View {
        let items: [(Int, String)] = [(1, "1 Trỏ"), (2, "2 Giữa"), (3, "3 Áp"), (4, "4 Út")]
        return HStack(spacing: compact ? 10 : 14) {
            ForEach(items, id: \.0) { finger, label in
                HStack(spacing: 5) {
                    Circle()
                        .fill(fingerHighlightColor(finger))
                        .frame(width: 10, height: 10)
                    Text(label)
                        .font(.system(compact ? .caption2 : .caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private func easyActionCard(compactHeight: Bool) -> some View {
        VStack(alignment: .leading, spacing: compactHeight ? 5 : 14) {
            LessonArtView(
                spec: LessonArtwork.coverSpec(forLesson: lesson),
                height: compactHeight ? 70 : 162,
                cornerRadius: 16,
                tint: GuitarTheme.track(lesson.track),
                fallbackIcon: lesson.track.icon
            )

            if !lesson.coaching.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(lesson.coaching)
                    .font(compactHeight ? .subheadline : .body)
                    .foregroundStyle(GuitarTheme.muted)
                    .lineLimit(compactHeight ? 2 : 3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let eraNote = lesson.credit?.eraNote, !eraNote.isEmpty {
                HStack(spacing: 6) {
                    SakuraIcon(.theory, size: 13, color: GuitarTheme.gold)
                    Text(eraNote)
                        .font(.system(compactHeight ? .caption2 : .caption, design: .rounded, weight: .semibold))
                        .foregroundStyle(GuitarTheme.gold)
                        .lineLimit(compactHeight ? 1 : 2)
                        .truncationMode(.tail)
                }
                .padding(.horizontal, compactHeight ? 8 : 10)
                .padding(.vertical, compactHeight ? 2 : 5)
                .background(GuitarTheme.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(GuitarTheme.border, lineWidth: 1)
                )
            }

            Spacer(minLength: 0)

            VStack(spacing: compactHeight ? 6 : 12) {
                if onPlayAlong != nil && lesson.barCount >= 2 {
                    SakuraSegmentedControl(
                        selection: $launchGuidedPhrase,
                        options: [
                            SakuraSegmentOption(value: true, title: compactHeight ? "Từng câu" : "Hướng dẫn từng câu", icon: .targetFront),
                            SakuraSegmentOption(value: false, title: compactHeight ? "Cả bài" : "Chơi cả bài", icon: .play)
                        ],
                        compact: compactHeight,
                        expandEqually: true
                    )
                }

                Button {
                    VoiceTutor.shared.stop()
                    audio.stop()
                    if let onPlayAlong {
                        UserDefaults.standard.set(launchGuidedPhrase && lesson.barCount >= 2, forKey: "playalong.launchGuidedOnce")
                        onPlayAlong()
                    } else {
                        onComplete()
                    }
                } label: {
                    let isGuidedLaunch = onPlayAlong != nil && launchGuidedPhrase && lesson.barCount >= 2
                    HStack(spacing: 8) {
                        SakuraIcon(isGuidedLaunch ? .targetFront : .play, size: compactHeight ? 15 : 17, color: .white)
                        Text(isGuidedLaunch ? "TẬP CHẬM TỪNG CÂU" : "VÀO CHƠI ĐÀN")
                    }
                    .font(.system(compactHeight ? .headline : .title3, design: .rounded, weight: .bold))
                }
                .buttonStyle(GuitarButtonStyle(primary: true, minHeight: compactHeight ? 44 : 68, radius: 18))

                Button {
                    VoiceTutor.shared.stop()
                    if playing {
                        audio.stop()
                    } else {
                        let window = 0..<(lesson.barCount * lesson.ticksPerBar)
                        audio.play(lesson, tempo: lesson.tempo, window: window, loop: false, metronome: false, instrument: instrument)
                    }
                } label: {
                    HStack(spacing: 8) {
                        SakuraIcon(playing ? .pause : .speaker, size: compactHeight ? 15 : 16, color: GuitarTheme.ink)
                        Text(playing ? "Dừng nghe" : "Nghe đàn mẫu")
                    }
                    .font(.system(compactHeight ? .subheadline : .headline, design: .rounded, weight: .bold))
                }
                .buttonStyle(GuitarButtonStyle(primary: false, minHeight: compactHeight ? 38 : 56, radius: 18))
            }

            if let error = audio.error {
                GuitarNotice(message: error, icon: "exclamationmark.circle", tint: GuitarTheme.pink)
            }

            Spacer(minLength: 0)

            if let creditLine = lesson.credit?.displayLine, !creditLine.isEmpty {
                Text(creditLine)
                    .font(.caption2)
                    .foregroundStyle(GuitarTheme.muted)
                    .lineLimit(compactHeight ? 1 : 2)
                    .truncationMode(.tail)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .guitarCard(padding: compactHeight ? 10 : 22, radius: 22)
    }

    // MARK: - Pro Tab / Score Workspace (Landscape on iPhone & iPad)

    private var proLessonContent: some View {
        GeometryReader { proxy in
            let compactHeight = proxy.size.height < 520
            let hPad: CGFloat = compactHeight ? 16 : 24
            let maxW: CGFloat = 1400
            let resolvedWidth = min(maxW, proxy.size.width) - hPad * 2
            let spacing: CGFloat = compactHeight ? 14 : 18
            let rightWidth = min(400, max(240, (resolvedWidth - spacing) * 0.36))

            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: compactHeight ? 10 : 14) {
                    proHeader(compactHeight: compactHeight)

                    HStack(alignment: .top, spacing: spacing) {
                        // Left pane (~64%): Ivory printed sheet/tab, wooden fretboard, bar strip
                        VStack(alignment: .leading, spacing: compactHeight ? 10 : 14) {
                            scoreCard(compactHeight: compactHeight)
                            if let event = previewEvent {
                                FretboardCard(
                                    event: event,
                                    chordShape: event.chord.flatMap { warmupCurriculum?.chord($0) },
                                    diagnosis: coach?.lastDiagnosis,
                                    verifiedStrings: coach?.stringStatuses ?? [:],
                                    tuning: lesson.tuningMidiByStringFromSixToOne,
                                    rowHeight: compactHeight ? 28 : 42
                                )
                            }
                            if !compactHeight {
                                barThumbnailStripCard
                            }
                        }
                        .frame(maxWidth: .infinity)

                        // Right pane (~36%): Transport, coaching, skills, actions
                        VStack(alignment: .leading, spacing: compactHeight ? 10 : 14) {
                            if coach != nil {
                                coachCard
                            } else {
                                iPadTransportCard(paneWidth: rightWidth, compactHeight: compactHeight)
                            }
                            if !compactHeight {
                                iPadCoachingCard
                                if let style = lesson.style, let tip = TutorScript.styleExplanation(for: style) {
                                    iPadStyleTipCard(style: style, tip: tip)
                                }
                                if let skills = lesson.skills, !skills.isEmpty {
                                    iPadSkillsCard(skills: skills)
                                }
                            } else {
                                compactCoachingStrip
                            }
                            actionButtons(compactHeight: compactHeight)
                        }
                        .frame(width: rightWidth)
                    }
                }
                .frame(maxWidth: maxW)
                .padding(.horizontal, hPad)
                .padding(.vertical, compactHeight ? 10 : 14)
                .frame(width: proxy.size.width)
            }
        }
    }

    private func proHeader(compactHeight: Bool) -> some View {
        let trackColor = GuitarTheme.track(lesson.track)
        let speaking = VoiceTutor.shared.isSpeaking
        return HStack(spacing: 10) {
            GuitarBackButton {
                VoiceTutor.shared.stop()
                audio.stop()
                dismiss()
            }

            Label(lesson.track.rawValue, systemImage: lesson.track.icon)
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(trackColor)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(trackColor.opacity(0.14), in: Capsule())

            Text(lesson.title)
                .font(.system(compactHeight ? .title3 : .title2, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
                .lineLimit(1)
                .truncationMode(.tail)
                .accessibilityAddTraits(.isHeader)

            Spacer(minLength: 8)

            if !compactHeight {
                Label("\(lesson.barCount) ô · \(lesson.tempo) BPM", systemImage: "metronome")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.muted)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.surface, in: Capsule())
                    .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1.5))
            }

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
                fill: speaking ? GuitarTheme.primary : GuitarTheme.surface,
                foreground: speaking ? .white : GuitarTheme.ink,
                size: 44
            ))
            .disabled(hearing)
            .accessibilityLabel("Nghe giới thiệu bài học")

            modeSwitchPill(label: "Xem đơn giản", icon: "hand.tap.fill") {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                if coach != nil || hearing {
                    coach = nil
                    audio.stop()
                }
                uiMode = .easy
            }
        }
    }

    private func scoreCard(compactHeight: Bool) -> some View {
        let initialDefaultTick = lesson.events.first?.id
        let scoreHighlight: Int? = (playing || coach != nil || selectedTick != initialDefaultTick) ? activeEvent?.id : nil
        return BentoCard("Bản nhạc", icon: "music.note.list", tint: GuitarTheme.mint, padding: compactHeight ? 10 : 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Button { changeBar(-1) } label: { barIcon("chevron.left") }
                        .disabled(bar == 0 || playing || coach != nil)
                        .accessibilityLabel("Ô nhịp trước")
                    Text("Ô \(bar + 1)/\(lesson.barCount)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.ink)
                        .fixedSize(horizontal: true, vertical: false)
                    Button { changeBar(1) } label: { barIcon("chevron.right") }
                        .disabled(bar + 1 == lesson.barCount || playing || coach != nil)
                        .accessibilityLabel("Ô nhịp tiếp theo")
                    Spacer()
                }
                GuitarScoreView(lesson: lesson, bar: bar, notation: notation, highlightedTick: scoreHighlight,
                                scrollThrough: true) { event in
                    guard !playing, coach == nil else { return }
                    selectedTick = event.id
                    bar = event.startTick / lesson.ticksPerBar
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
                    .foregroundStyle(GuitarTheme.ink)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.raised, in: Capsule())
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Cách đọc nhạc")
            .accessibilityValue(notation.rawValue)
        }
    }

    private var barThumbnailStripCard: some View {
        let thumbColumns = [GridItem(.adaptive(minimum: 72, maximum: 110), spacing: 8)]
        return BentoCard("Các ô nhịp", icon: "rectangle.grid.1x2", tint: GuitarTheme.teal) {
            LazyVGrid(columns: thumbColumns, spacing: 8) {
                ForEach(0..<lesson.barCount, id: \.self) { barIndex in
                    let barEvents = Array(lesson.events(in: barIndex))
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
                                    .foregroundStyle(isSelected ? .white : GuitarTheme.ink)
                                Spacer(minLength: 2)
                                if let firstChord = chordNames.first {
                                    Text(firstChord)
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(isSelected ? .white : GuitarTheme.mint)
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
                                        .fill(isSelected ? Color.white.opacity(0.85) : GuitarTheme.teal.opacity(0.65))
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
                            isSelected ? GuitarTheme.primary : GuitarTheme.raised,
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
    private func iPadTransportCard(paneWidth: CGFloat, compactHeight: Bool) -> some View {
        BentoCard("Điều khiển", icon: "play.circle.fill", tint: GuitarTheme.primary, padding: compactHeight ? 12 : 16) {
            VStack(spacing: 10) {
                if paneWidth >= 325 {
                    transportRow
                } else {
                    VStack(spacing: 8) {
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
                    GuitarNotice(message: error, icon: "exclamationmark.circle", tint: GuitarTheme.pink)
                }
            }
        }
    }

    private var compactCoachingStrip: some View {
        VStack(alignment: .leading, spacing: 6) {
            LessonArtView(
                spec: LessonArtwork.coverSpec(forLesson: lesson),
                height: 74,
                cornerRadius: 14,
                tint: GuitarTheme.track(lesson.track),
                fallbackIcon: lesson.track.icon
            )
            Text(lesson.coaching)
                .font(.caption)
                .foregroundStyle(GuitarTheme.muted)
                .lineLimit(2)
            if let eraNote = lesson.credit?.eraNote, !eraNote.isEmpty {
                HStack(spacing: 5) {
                    SakuraIcon(.theory, size: 12, color: GuitarTheme.gold)
                    Text(eraNote)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(GuitarTheme.gold)
                        .lineLimit(2)
                }
            }
            if let creditLine = lesson.credit?.displayLine, !creditLine.isEmpty {
                Text(creditLine)
                    .font(.caption2)
                    .foregroundStyle(GuitarTheme.muted)
                    .lineLimit(1)
            }
        }
        .guitarCard(padding: 10, radius: 16)
    }

    private var iPadCoachingCard: some View {
        BentoCard("Gợi ý", icon: "text.bubble.fill", tint: GuitarTheme.teal) {
            VStack(alignment: .leading, spacing: 10) {
                LessonArtView(
                    spec: LessonArtwork.coverSpec(forLesson: lesson),
                    height: 118,
                    cornerRadius: 14,
                    tint: GuitarTheme.track(lesson.track),
                    fallbackIcon: lesson.track.icon
                )

                Text(lesson.coaching)
                    .font(.subheadline)
                    .foregroundStyle(GuitarTheme.ink)
                    .fixedSize(horizontal: false, vertical: true)

                if let eraNote = lesson.credit?.eraNote, !eraNote.isEmpty {
                    HStack(spacing: 6) {
                        SakuraIcon(.theory, size: 13, color: GuitarTheme.gold)
                        Text(eraNote)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GuitarTheme.gold)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.background, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(GuitarTheme.border, lineWidth: 1)
                    )
                }

                if let creditLine = lesson.credit?.displayLine, !creditLine.isEmpty {
                    Label(creditLine, systemImage: "music.quarternote.3")
                        .font(.caption)
                        .foregroundStyle(GuitarTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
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
                                Capsule().fill(GuitarTheme.primary).frame(width: proxy.size.width * val)
                            }
                        }
                        .frame(height: 8)
                        Text("\(Int((val * 100).rounded()))%")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.ink)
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

    // MARK: - Shared Controls

    @ViewBuilder
    private func actionButtons(compactHeight: Bool) -> some View {
        let minH: CGFloat = compactHeight ? 46 : 52
        if let onPlayAlong {
            if lesson.barCount >= 2 {
                SakuraSegmentedControl(
                    selection: $launchGuidedPhrase,
                    options: [
                        SakuraSegmentOption(value: true, title: "Từng câu", icon: .targetFront),
                        SakuraSegmentOption(value: false, title: "Cả bài", icon: .play)
                    ],
                    compact: true,
                    expandEqually: true
                )
            }
            Button {
                VoiceTutor.shared.stop()
                audio.stop()
                UserDefaults.standard.set(launchGuidedPhrase && lesson.barCount >= 2, forKey: "playalong.launchGuidedOnce")
                onPlayAlong()
            } label: {
                let isGuided = launchGuidedPhrase && lesson.barCount >= 2
                HStack(spacing: 8) {
                    SakuraIcon(isGuided ? .targetFront : .play, size: 15, color: .white)
                    Text(isGuided ? "Tập chậm từng câu" : "Vào chơi đàn")
                }
            }
            .buttonStyle(GuitarButtonStyle(primary: true, minHeight: minH))
        }
        if coach == nil && lesson.noteCount > 0 {
            Button {
                VoiceTutor.shared.stop()
                audio.stop()
                coach = CoachSession()
                followCoach()
                let hasChords = lesson.events.contains { $0.notes.count > 1 }
                audio.listen(checkOverlap: !hasChords)
            } label: {
                HStack(spacing: 8) {
                    SakuraIcon(.mic, size: 15, color: GuitarTheme.ink)
                    Text("Gia sư nghe trực tiếp")
                }
            }
            .buttonStyle(GuitarButtonStyle(primary: false, minHeight: minH))
        }
        Button {
            VoiceTutor.shared.stop()
            audio.stop()
            onComplete()
        } label: {
            HStack(spacing: 8) {
                SakuraIcon(.check, size: 15, color: onPlayAlong == nil ? .white : GuitarTheme.ink)
                Text("Hoàn thành")
            }
        }
        .buttonStyle(GuitarButtonStyle(primary: onPlayAlong == nil, minHeight: minH))
    }

    private var tempoStepper: some View {
        HStack(spacing: 4) {
            Button { tempo = max(35, tempo - 5) } label: {
                Image(systemName: "minus")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .frame(width: 44, height: 44)
                    .background(GuitarTheme.raised, in: Circle())
            }
            .buttonStyle(.plain)
            .disabled(playing || tempo <= 35)
            .accessibilityLabel("Giảm tempo")

            VStack(spacing: 0) {
                Text("\(tempo)")
                    .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.ink)
                Text("BPM")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(GuitarTheme.muted)
            }
            .frame(minWidth: 40)

            Button { tempo = min(180, tempo + 5) } label: {
                Image(systemName: "plus")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(GuitarTheme.ink)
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
        .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.primary, foreground: .white, size: 58))
        .accessibilityLabel(playing ? "Dừng" : "Nghe mẫu")
    }

    private var loopButton: some View {
        Button { loop.toggle() } label: {
            Image(systemName: "repeat")
        }
        .buttonStyle(CircleIconButtonStyle(
            fill: loop ? GuitarTheme.primary : GuitarTheme.raised,
            foreground: loop ? .white : GuitarTheme.ink,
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
            fill: metronome ? GuitarTheme.primary : GuitarTheme.raised,
            foreground: metronome ? .white : GuitarTheme.ink,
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

    private func barIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(GuitarTheme.ink)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
    }

    private var coachCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 7) {
                    SakuraIcon(.mic, size: 16, color: GuitarTheme.primary)
                    Text("Gia sư trực tiếp")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                }
                .accessibilityAddTraits(.isHeader)

                Spacer()

                if let coach, lesson.events.indices.contains(coach.eventIndex) {
                    Text("\(coach.eventIndex + 1)/\(lesson.events.count)")
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(GuitarTheme.surfaceMuted, in: Capsule())
                }

                Button {
                    coach = nil
                    audio.stop()
                } label: {
                    SakuraIcon(.close, size: 14, color: GuitarTheme.ink)
                }
                .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.raised, foreground: GuitarTheme.ink, size: 40))
                .accessibilityLabel("Thoát gia sư")
            }

            if let coach, lesson.events.indices.contains(coach.eventIndex) {
                let event = lesson.events[coach.eventIndex]
                if let note = event.notes.first, event.notes.count == 1 {
                    let expected = Pitch.name(note.midi(in: lesson.tuningMidiByStringFromSixToOne))
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(expected)
                            .font(.system(size: 40, weight: .bold, design: .rounded))
                            .foregroundStyle(GuitarTheme.ink)
                        Text("Dây \(note.string) · Phím \(note.fret)")
                            .font(.system(.subheadline, design: .rounded, weight: .semibold))
                            .foregroundStyle(GuitarTheme.muted)
                    }
                } else {
                    let chordShape = event.chord.flatMap { warmupCurriculum?.chord($0) }
                    let strokeHint: String = switch event.stroke?.lowercased() {
                    case "d": "Quạt xuống ↓"
                    case "u": "Quạt lên ↑"
                    default: "Gảy cùng lúc \(event.notes.count) dây"
                    }
                    HStack(spacing: 12) {
                        if let chordShape {
                            ChordDiagramView(
                                shape: chordShape,
                                size: 78,
                                problemString: coach.lastDiagnosis?.problemString,
                                verifiedStrings: coach.stringStatuses
                            )
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text(event.chord ?? "Hợp âm")
                                .font(.system(size: 32, weight: .heavy, design: .rounded))
                                .foregroundStyle(GuitarTheme.ink)
                            Text(strokeHint)
                                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                .foregroundStyle(GuitarTheme.muted)
                        }
                        Spacer(minLength: 0)
                    }
                }

                if let diag = coach.lastDiagnosis {
                    HStack(spacing: 7) {
                        SakuraIcon(.targetFront, size: 14, color: GuitarTheme.pink)
                        Text(diag.badgeText)
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(GuitarTheme.roseSoft, in: Capsule())
                    .overlay(Capsule().stroke(GuitarTheme.pink.opacity(0.48), lineWidth: 1))
                } else if coach.feedback == .matched {
                    HStack(spacing: 6) {
                        SakuraIcon(.check, size: 13, color: GuitarTheme.primary)
                        Text("Chuẩn xác · Sang câu tiếp")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.primary)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.mintSoft, in: Capsule())
                } else if hearing {
                    HStack(spacing: 6) {
                        SakuraIcon(.mic, size: 13, color: GuitarTheme.primary)
                        Text("Đang nghe đàn thật...")
                            .font(.system(.caption, design: .rounded, weight: .semibold))
                            .foregroundStyle(GuitarTheme.inkSecondary)
                    }
                }

                if let error = audio.error {
                    GuitarNotice(message: error, icon: "exclamationmark.circle", tint: GuitarTheme.pink)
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
                            let isPoly = event.notes.count > 1
                            audio.listen(checkOverlap: !isPoly)
                        }
                    } label: {
                        SakuraIcon(hearing ? .pause : .mic, size: 18, color: .white)
                    }
                    .buttonStyle(CircleIconButtonStyle(
                        fill: hearing ? GuitarTheme.mint : GuitarTheme.primary,
                        foreground: .white,
                        size: 52
                    ))
                    .accessibilityLabel(hearing ? "Dừng micro" : "Bật micro")

                    Button("Bỏ qua câu này") {
                        self.coach?.advance(lesson: lesson)
                        followCoach()
                    }
                    .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 46))
                }
            } else if let coach {
                HStack(spacing: 8) {
                    SakuraIcon(.check, size: 18, color: GuitarTheme.primary)
                    Text("Hoàn thành \(coach.matched)/\(lesson.events.count) câu")
                        .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.primary)
                }
            }
        }
        .guitarCard()
    }

    private func feedLiveCoach() {
        guard coach != nil else { return }
        let prevIndex = coach?.eventIndex
        let overlapProb = audio.lastOverlapProbability ?? (audio.hearsOverlap ? 0.85 : 0.0)
        coach?.hear(
            audio.reading,
            chroma: audio.chroma,
            samples: audio.recentSamples,
            sampleRate: audio.recentSampleRate,
            overlapProbability: overlapProb,
            capoFret: 0,
            allChords: warmupCurriculum?.chords ?? [],
            referenceA4: GuitarAudio.storedReferenceA4,
            lesson: lesson
        )
        if coach?.eventIndex != prevIndex {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        followCoach()
    }

    private func fingerHighlightColor(_ finger: Int?) -> Color {
        guard let finger, (1...GuitarTheme.fingerColors.count).contains(finger) else {
            return GuitarTheme.mint
        }
        return GuitarTheme.fingerColors[finger - 1]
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
    var chordShape: ChordShape? = nil
    var diagnosis: TutorDiagnosis? = nil
    var verifiedStrings: [Int: Bool] = [:]
    let tuning: [Int]
    var rowHeight: CGFloat = 40

    private var shownMaxFret: Int {
        let wrongFret = diagnosis?.problemFret ?? 0
        let top = max(wrongFret, event.notes.map(\.fret).max() ?? 0)
        return max(4, min(12, top))
    }

    private var heardWrongNote: (string: Int, fret: Int)? {
        guard let diagnosis, let ps = diagnosis.problemString else { return nil }
        return (string: ps, fret: diagnosis.problemFret ?? diagnosis.targetFret ?? 0)
    }

    private var highlights: [FretHighlight] {
        event.notes.map { note in
            let label = note.finger.map(String.init) ?? (note.fret == 0 ? "0" : "\(note.fret)")
            let color: Color = {
                guard let finger = note.finger, (1...GuitarTheme.fingerColors.count).contains(finger) else {
                    return GuitarTheme.mint
                }
                return GuitarTheme.fingerColors[finger - 1]
            }()
            return FretHighlight(
                string: note.string,
                fret: note.fret,
                label: label,
                color: color,
                textColor: GuitarTheme.contrastForeground(for: color)
            )
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let chord = event.chord {
                    Text("Thế bấm \(chord)")
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                }
                Spacer(minLength: 0)
                if let diagnosis {
                    HStack(spacing: 5) {
                        SakuraIcon(.targetFront, size: 12.5, color: GuitarTheme.pink)
                        Text(diagnosis.badgeText)
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(GuitarTheme.roseSoft, in: Capsule())
                    .overlay(Capsule().stroke(GuitarTheme.pink.opacity(0.45), lineWidth: 1))
                }
            }

            if let chordShape {
                HStack(alignment: .center, spacing: 14) {
                    ChordDiagramView(
                        shape: chordShape,
                        size: rowHeight < 32 ? 88 : 114,
                        problemString: diagnosis?.problemString,
                        verifiedStrings: verifiedStrings
                    )
                    FretboardView(
                        frets: 0...shownMaxFret,
                        highlights: highlights,
                        tuning: tuning,
                        rowHeight: rowHeight,
                        heardWrongNote: heardWrongNote
                    )
                    .accessibilityHidden(true)
                }
            } else {
                FretboardView(
                    frets: 0...shownMaxFret,
                    highlights: highlights,
                    tuning: tuning,
                    rowHeight: rowHeight,
                    heardWrongNote: heardWrongNote
                )
                .accessibilityHidden(true)
            }
        }
        .guitarCard(
            padding: 12,
            radius: 18,
            border: diagnosis != nil ? GuitarTheme.pink.opacity(0.55) : GuitarTheme.border
        )
    }
}
