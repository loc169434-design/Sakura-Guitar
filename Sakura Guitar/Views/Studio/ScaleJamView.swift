import SwiftUI

struct ScaleJamView: View {
    let curriculum: Curriculum?
    let audio: GuitarAudio

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @AppStorage("guitar.referenceA4") private var reference = 440

    @State private var rootPitchClass = 9
    @State private var scale: ScaleKind = .minorPentatonic
    @State private var box: FretBoxPosition = .all
    @State private var showDegrees = false
    @State private var selectedPresetIndex = 0
    @State private var jamTempo = 96.0
    @State private var isPlayingJam = false
    @State private var isReloadingJam = false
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
            let bg: Color = isTapped ? GuitarTheme.pink : (pos.isRoot ? GuitarTheme.tangerine : GuitarTheme.primary)
            return FretHighlight(
                string: pos.string,
                fret: pos.fret,
                label: showDegrees ? pos.degreeLabel : pos.noteName,
                color: bg,
                textColor: .white
            )
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let isCompactHeight = proxy.size.height < 500
            let maxW: CGFloat = isWide ? 1320 : .infinity
            let horizPad: CGFloat = isWide ? 24 : 14

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: isCompactHeight ? 6 : 14) {
                    topBar(isCompactHeight: isCompactHeight)

                    fretboardCard(isCompactHeight: isCompactHeight)

                    jamBar(isCompactHeight: isCompactHeight)
                }
                .frame(maxWidth: maxW, alignment: .leading)
                .padding(.horizontal, horizPad)
                .padding(.vertical, isCompactHeight ? 4 : 12)
                .frame(maxWidth: .infinity)
            }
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
        .onChange(of: audio.mode) { _, newMode in
            if isPlayingJam && !isReloadingJam && newMode == .idle {
                isPlayingJam = false
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background && isPlayingJam {
                stopAll()
            }
        }
        .onDisappear {
            stopAll()
        }
    }

    private func topBar(isCompactHeight: Bool) -> some View {
        VStack(alignment: .leading, spacing: isCompactHeight ? 5 : 10) {
            HStack(spacing: 10) {
                GuitarBackButton {
                    stopAll()
                    dismiss()
                }

                Text("Cần đàn & Nhạc đệm")
                    .font(.system(isCompactHeight ? .headline : .title2, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 6)

                // Key pills C..B
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(0..<12, id: \.self) { pitchClass in
                            let selected = rootPitchClass == pitchClass
                            Button {
                                rootPitchClass = pitchClass
                            } label: {
                                Text(Pitch.names[pitchClass])
                                    .font(.system(.caption, design: .rounded, weight: .bold))
                                    .foregroundStyle(selected ? .white : GuitarTheme.ink)
                                    .frame(minWidth: 30, minHeight: isCompactHeight ? 28 : 32)
                                    .background(selected ? GuitarTheme.tangerine : GuitarTheme.surface, in: Capsule())
                                    .overlay(
                                        Capsule()
                                            .stroke(selected ? .clear : GuitarTheme.border, lineWidth: 1.5)
                                    )
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                // Scale kind pills
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ScaleKind.allCases) { kind in
                            let selected = scale == kind
                            Button {
                                scale = kind
                            } label: {
                                Text(kind.title)
                                    .font(.system(.caption, design: .rounded, weight: .bold))
                                    .foregroundStyle(selected ? .white : GuitarTheme.ink)
                                    .padding(.horizontal, 10)
                                    .frame(minHeight: isCompactHeight ? 28 : 30)
                                    .background(selected ? GuitarTheme.primary : GuitarTheme.surface, in: Capsule())
                                    .overlay(
                                        Capsule()
                                            .stroke(selected ? .clear : GuitarTheme.border, lineWidth: 1.5)
                                    )
                                    .frame(minHeight: 44)
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        Divider()
                            .frame(height: 18)

                        ForEach(FretBoxPosition.allCases) { item in
                            let selected = box == item
                            Button {
                                box = item
                            } label: {
                                Text(item.title)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(selected ? .white : GuitarTheme.muted)
                                    .padding(.horizontal, 10)
                                    .frame(minHeight: isCompactHeight ? 28 : 30)
                                    .background(selected ? GuitarTheme.teal : GuitarTheme.surface, in: Capsule())
                                    .overlay(
                                        Capsule()
                                            .stroke(selected ? .clear : GuitarTheme.border, lineWidth: 1.5)
                                    )
                                    .frame(minHeight: 44)
                                    .contentShape(Capsule())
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
                .frame(width: isWide ? 180 : 140)
            }
        }
    }

    private func fretboardCard(isCompactHeight: Bool) -> some View {
        VStack(alignment: .leading, spacing: isCompactHeight ? 4 : 10) {
            FretboardView(
                frets: 0...12,
                highlights: fretHighlights,
                rowHeight: 44
            ) { string, fret in
                pluckNote(string: string, fret: fret)
            }

            HStack(spacing: 12) {
                legendDot(color: GuitarTheme.tangerine, label: "Chủ âm")
                legendDot(color: GuitarTheme.primary, label: "Âm giai")
                Spacer(minLength: 4)
                tappedNoteText
            }
        }
        .guitarCard(padding: isCompactHeight ? 8 : 16, radius: 20)
    }

    private func jamBar(isCompactHeight: Bool) -> some View {
        VStack(spacing: isCompactHeight ? 6 : 12) {
            // Live animated bar-by-bar chord progression strip + groove selector
            HStack(spacing: 10) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(JamProgression.presets.enumerated()), id: \.element.id) { index, preset in
                            let selected = selectedPresetIndex == index
                            Button {
                                selectedPresetIndex = index
                                jamTempo = Double(preset.defaultTempo)
                            } label: {
                                Text(preset.title)
                                    .font(.system(.caption, design: .rounded, weight: .bold))
                                    .foregroundStyle(selected ? .white : GuitarTheme.ink)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: isCompactHeight ? 30 : 34)
                                    .background(selected ? GuitarTheme.teal : GuitarTheme.raised, in: Capsule())
                                    .overlay(
                                        Capsule()
                                            .stroke(selected ? .clear : GuitarTheme.border, lineWidth: 1)
                                    )
                                    .frame(minHeight: 44)
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    rootPitchClass = currentPreset.recommendedRoot
                    scale = currentPreset.recommendedScale
                    jamTempo = Double(currentPreset.defaultTempo)
                    if isPlayingJam { startJamLoop() }
                } label: {
                    Label("Khớp âm giai", systemImage: "wand.and.stars")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 12)
                        .frame(minHeight: isCompactHeight ? 32 : 36)
                        .background(GuitarTheme.teal, in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            // Bottom 1-row Nhạc nền Jam controls + active chord strip
            HStack(spacing: 10) {
                TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: !isPlayingJam)) { context in
                    let chords = currentPreset.chordNames
                    let barDuration = 4.0 * 60.0 / max(40.0, jamTempo)
                    let elapsed = max(0, context.date.timeIntervalSince(jamStartDate))
                    let activeBar = isPlayingJam ? (Int(floor(elapsed / barDuration)) % max(1, chords.count)) : -1

                    HStack(spacing: 6) {
                        ForEach(Array(chords.enumerated()), id: \.offset) { barIdx, chordName in
                            let active = barIdx == activeBar
                            Text(chordName)
                                .font(.system(isCompactHeight ? .subheadline : .headline, design: .rounded, weight: .bold))
                                .foregroundStyle(active ? .white : GuitarTheme.ink)
                                .frame(minWidth: isCompactHeight ? 40 : 56, minHeight: isCompactHeight ? 34 : 44)
                                .background(active ? GuitarTheme.primary : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(active ? GuitarTheme.primaryDeep : GuitarTheme.border, lineWidth: 1.5)
                                )
                        }
                    }
                }

                HStack(spacing: 6) {
                    Text("\(Int(jamTempo)) BPM")
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.ink)
                        .fixedSize()
                    Slider(value: $jamTempo, in: 70...130, step: 2) { editing in
                        if !editing, isPlayingJam {
                            startJamLoop()
                        }
                    }
                    .tint(GuitarTheme.teal)
                    .frame(minWidth: 64)
                }

                Button {
                    if isPlayingJam {
                        stopAll()
                    } else {
                        startJamLoop()
                    }
                } label: {
                    Label(isPlayingJam ? "Dừng" : "Chơi Jam", systemImage: isPlayingJam ? "stop.fill" : "play.fill")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(
                    GuitarButtonStyle(
                        primary: true,
                        fill: isPlayingJam ? GuitarTheme.pink : GuitarTheme.primary,
                        lip: isPlayingJam ? GuitarTheme.lipColor(for: GuitarTheme.pink) : GuitarTheme.primaryDeep,
                        foreground: .white,
                        minHeight: isCompactHeight ? 44 : 48,
                        radius: 14
                    )
                )
                .frame(width: isCompactHeight ? 156 : 176)
            }
        }
        .guitarCard(padding: isCompactHeight ? 8 : 14, radius: 20)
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
                .font(.caption.weight(.semibold))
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
        audio.playOverlaySamples(samples)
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
        isReloadingJam = true
        audio.playSamples(pcm, loop: true)
        jamStartDate = .now
        isPlayingJam = true
        isReloadingJam = false
    }

    private func stopAll() {
        isPlayingJam = false
        audio.stop()
    }
}
