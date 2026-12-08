import SwiftUI

struct ScaleJamView: View {
    let curriculum: Curriculum?
    let audio: GuitarAudio

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @AppStorage("guitar.referenceA4") private var reference = 440

    @State private var rootPitchClass = 9
    @State private var scale: ScaleKind = .minorPentatonic
    @State private var box: FretBoxPosition = .all
    @State private var showDegrees = false
    @State private var selectedPresetIndex = 0
    @State private var jamTempo = 96.0
    @State private var isPlayingJam = false
    @State private var jamStartDate: Date = .now
    @State private var lastTappedNote: ScaleNotePosition?

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var positions: [ScaleNotePosition] {
        MusicTheoryEngine.positions(rootPitchClass: rootPitchClass, scale: scale, box: box)
    }

    private var currentPreset: JamProgression {
        JamProgression.presets[min(max(0, selectedPresetIndex), JamProgression.presets.count - 1)]
    }

    private var fretHighlights: [FretHighlight] {
        positions.map { pos in
            let isTapped = lastTappedNote?.id == pos.id
            let bg: Color = isTapped ? GuitarTheme.pink : (pos.isRoot ? GuitarTheme.gold : GuitarTheme.mint)
            let fg: Color = isTapped ? .white : GuitarTheme.onMint
            return FretHighlight(
                string: pos.string,
                fret: pos.fret,
                label: showDegrees ? pos.degreeLabel : pos.noteName,
                color: bg,
                textColor: fg
            )
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                topBar

                theoryControlsCard

                fretboardCard

                jamDockCard
            }
            .guitarWidePage(isRegular: isWide, maxWidth: isWide ? 1360 : 680)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: selectedPresetIndex) { _, _ in
            if isPlayingJam { startJamLoop() }
        }
        .onChange(of: instrument) { _, _ in
            if isPlayingJam { startJamLoop() }
        }
        .onDisappear {
            stopAll()
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            GuitarBackButton {
                stopAll()
                dismiss()
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("Âm giai & Jam")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Text("\(Pitch.names[rootPitchClass]) · \(scale.title)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(GuitarTheme.mint)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Text(instrument.title)
                .font(.caption.weight(.bold))
                .foregroundStyle(GuitarTheme.lavender)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(GuitarTheme.surface, in: Capsule())
        }
    }

    private var theoryControlsCard: some View {
        BentoCard("Cài đặt âm giai", icon: "tuningfork", tint: GuitarTheme.gold) {
            VStack(alignment: .leading, spacing: 12) {
                // Key selector C..B
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(0..<12, id: \.self) { pitchClass in
                            let selected = rootPitchClass == pitchClass
                            Button {
                                rootPitchClass = pitchClass
                            } label: {
                                Text(Pitch.names[pitchClass])
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                    .foregroundStyle(selected ? GuitarTheme.onMint : .white)
                                    .frame(minWidth: 42, minHeight: 38)
                                    .background(selected ? GuitarTheme.gold : GuitarTheme.raised, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Scale kind pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(ScaleKind.allCases) { kind in
                            let selected = scale == kind
                            Button {
                                scale = kind
                            } label: {
                                Text(kind.title)
                                    .font(.system(.caption, design: .rounded, weight: .bold))
                                    .foregroundStyle(selected ? .white : GuitarTheme.muted)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 36)
                                    .background(selected ? GuitarTheme.primary : GuitarTheme.raised, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Box position + Note/Degree toggle
                HStack(spacing: 10) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(FretBoxPosition.allCases) { item in
                                let selected = box == item
                                Button {
                                    box = item
                                } label: {
                                    Text(item.title)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(selected ? GuitarTheme.onMint : GuitarTheme.muted)
                                        .padding(.horizontal, 10)
                                        .frame(minHeight: 34)
                                        .background(selected ? GuitarTheme.mint : GuitarTheme.raised, in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    Picker("Hiển thị", selection: $showDegrees) {
                        Text("Tên nốt").tag(false)
                        Text("Bậc").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: isWide ? 210 : 150)
                }
            }
        }
    }

    private var fretboardCard: some View {
        BentoCard("Cần đàn 12 phím", icon: "guitars.fill", tint: GuitarTheme.mint) {
            FretboardView(
                frets: 0...12,
                highlights: fretHighlights,
                rowHeight: isWide ? 48 : 38
            ) { string, fret in
                pluckNote(string: string, fret: fret)
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    legendDot(color: GuitarTheme.gold, label: "Nốt chủ âm")
                    legendDot(color: GuitarTheme.mint, label: "Nốt âm giai")
                    if isWide {
                        Spacer(minLength: 4)
                        tappedNoteText
                    }
                }
                if !isWide {
                    tappedNoteText
                }
            }
        }
    }

    private var jamDockCard: some View {
        BentoCard("Nhạc nền Jam", icon: "waveform.path", tint: GuitarTheme.teal) {
            VStack(alignment: .leading, spacing: 14) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(JamProgression.presets.enumerated()), id: \.element.id) { index, preset in
                            let selected = selectedPresetIndex == index
                            Button {
                                selectedPresetIndex = index
                                jamTempo = Double(preset.defaultTempo)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(preset.title)
                                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                                        .foregroundStyle(selected ? .white : GuitarTheme.ink)
                                    Text(preset.subtitle)
                                        .font(.caption2)
                                        .foregroundStyle(selected ? .white.opacity(0.85) : GuitarTheme.muted)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(selected ? GuitarTheme.primary : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Live animated bar-by-bar chord progression strip
                TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: !isPlayingJam)) { context in
                    let chords = currentPreset.chordNames
                    let barDuration = 4.0 * 60.0 / max(40.0, jamTempo)
                    let elapsed = max(0, context.date.timeIntervalSince(jamStartDate))
                    let activeBar = isPlayingJam ? (Int(floor(elapsed / barDuration)) % max(1, chords.count)) : -1

                    HStack(spacing: 10) {
                        ForEach(Array(chords.enumerated()), id: \.offset) { barIdx, chordName in
                            let active = barIdx == activeBar
                            VStack(spacing: 4) {
                                Text("Ô \(barIdx + 1)")
                                    .font(.caption2.weight(.bold).monospacedDigit())
                                    .foregroundStyle(active ? GuitarTheme.onMint : GuitarTheme.muted)
                                Text(chordName)
                                    .font(.system(.title3, design: .rounded, weight: .bold))
                                    .foregroundStyle(active ? GuitarTheme.onMint : .white)
                            }
                            .frame(maxWidth: .infinity, minHeight: 58)
                            .background(active ? GuitarTheme.mint : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(active ? GuitarTheme.mint : .white.opacity(0.06), lineWidth: 1.5)
                            )
                            .scaleEffect(active ? 1.03 : 1.0)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Text("Nhịp \(Int(jamTempo)) BPM")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .lineLimit(1)
                        Spacer()
                        Button {
                            rootPitchClass = currentPreset.recommendedRoot
                            scale = currentPreset.recommendedScale
                            jamTempo = Double(currentPreset.defaultTempo)
                            if isPlayingJam { startJamLoop() }
                        } label: {
                            Label("Khớp âm giai", systemImage: "wand.and.stars")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(GuitarTheme.onMint)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(GuitarTheme.mint, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    HStack(spacing: 12) {
                        Slider(value: $jamTempo, in: 70...130, step: 2) { editing in
                            if !editing, isPlayingJam {
                                startJamLoop()
                            }
                        }
                        .tint(GuitarTheme.teal)

                        Button {
                            if isPlayingJam {
                                stopAll()
                            } else {
                                startJamLoop()
                            }
                        } label: {
                            Label(isPlayingJam ? "Dừng" : "Chơi Jam", systemImage: isPlayingJam ? "stop.fill" : "play.fill")
                                .font(.system(.headline, design: .rounded, weight: .bold))
                                .foregroundStyle(isPlayingJam ? .white : GuitarTheme.onMint)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, 18)
                                .frame(minHeight: 50)
                                .background(isPlayingJam ? GuitarTheme.pink : GuitarTheme.mint, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var tappedNoteText: some View {
        if let tapped = lastTappedNote {
            Text("\(tapped.noteName) · Bậc \(tapped.degreeLabel.isEmpty ? "—" : tapped.degreeLabel) · Dây \(tapped.string) Phím \(tapped.fret)")
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(GuitarTheme.pink)
                .lineLimit(1)
        } else {
            Text("Chạm phím bất kỳ để nghe đàn")
                .font(.caption)
                .foregroundStyle(GuitarTheme.muted)
                .lineLimit(1)
        }
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 9, height: 9)
            Text(label).font(.caption2.weight(.semibold)).foregroundStyle(GuitarTheme.muted)
        }
    }

    private func pluckNote(string: Int, fret: Int) {
        isPlayingJam = false
        let midi = Tuning.standard.midi(for: string) + fret
        let semitone = ((midi - rootPitchClass) % 12 + 12) % 12
        lastTappedNote = ScaleNotePosition(
            string: string,
            fret: fret,
            midi: midi,
            isRoot: semitone == 0,
            noteName: Pitch.letter(midi),
            degreeLabel: scale.degreeLabels[semitone] ?? ""
        )
        let samples = PracticeSound.guitar(midi: midi, reference: reference, length: 1.5, instrument: instrument)
        audio.playSamples(samples)
    }

    private func startJamLoop() {
        let chordsFrets = currentPreset.chordNames.map { name -> [Int?] in
            curriculum?.chord(name)?.frets ?? [0, 2, 2, 0, 0, 0]
        }
        let groove = BackingGroove(rawValue: currentPreset.grooveRaw) ?? .pop
        let pcm = PracticeSound.backingLoop(
            chordsFrets: chordsFrets,
            groove: groove,
            tempo: Int(jamTempo),
            instrument: instrument
        )
        jamStartDate = .now
        isPlayingJam = true
        audio.playSamples(pcm, loop: true)
    }

    private func stopAll() {
        isPlayingJam = false
        audio.stop()
    }
}
