import SwiftUI

struct ChordLibraryView: View {
    let chords: [ChordShape]
    let audio: GuitarAudio

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @State private var selected: ChordShape?
    @State private var sheetChord: ChordShape?
    @State private var containerWidth: CGFloat = 0

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var activeChord: ChordShape? {
        selected ?? chords.first
    }

    private var gridColumns: [GridItem] {
        let count: Int = if containerWidth >= 920 {
            6
        } else if containerWidth >= 680 {
            5
        } else if containerWidth >= 500 {
            4
        } else {
            3
        }
        return Array(repeating: GridItem(.flexible(), spacing: 14), count: count)
    }

    private var gridDiagramSize: CGFloat {
        containerWidth >= 680 ? 110 : 96
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 12) {
                    GuitarBackButton()
                    Text("Thư viện hợp âm")
                        .font(.system(isWide ? .largeTitle : .title2, design: .rounded, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                }

                if isWide {
                    if let chord = activeChord {
                        detailPanel(for: chord)
                    }

                    LazyVGrid(columns: gridColumns, spacing: 14) {
                        ForEach(chords) { shape in
                            let isSelected = activeChord?.id == shape.id
                            Button {
                                selected = shape
                                playChord(shape, audio: audio, instrument: instrument)
                            } label: {
                                VStack(spacing: 8) {
                                    Text(shape.name)
                                        .font(.system(.headline, design: .rounded, weight: .bold))
                                        .foregroundStyle(isSelected ? GuitarTheme.mint : .white)
                                    ChordDiagramView(shape: shape, size: gridDiagramSize)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(
                                    isSelected ? GuitarTheme.primary.opacity(0.22) : GuitarTheme.surface,
                                    in: RoundedRectangle(cornerRadius: 22, style: .continuous)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                                        .stroke(isSelected ? GuitarTheme.mint : .white.opacity(0.06), lineWidth: isSelected ? 2 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 12)], spacing: 12) {
                        ForEach(chords) { shape in
                            Button {
                                sheetChord = shape
                            } label: {
                                VStack(spacing: 8) {
                                    Text(shape.name)
                                        .font(.system(.headline, design: .rounded, weight: .bold))
                                        .foregroundStyle(.white)
                                    ChordDiagramView(shape: shape, size: 88)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 20))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 20)
                                        .stroke(.white.opacity(0.06), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .guitarReadWidth($containerWidth)
            .guitarWidePage(isRegular: isWide, maxWidth: 1400)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sheetChord) { shape in
            ChordDetailSheet(shape: shape, audio: audio, instrument: instrument)
                .presentationDetents([.medium])
        }
        .onAppear {
            if isWide && selected == nil {
                selected = chords.first
            }
        }
        .onDisappear { audio.stop() }
    }

    private func detailPanel(for shape: ChordShape) -> some View {
        let notes = chordNotes(for: shape)
        let fingers = fingerPlacements(for: shape)

        return BentoCard(shape.name, icon: "guitars.fill", tint: GuitarTheme.mint, padding: 20) {
            HStack(alignment: .center, spacing: 24) {
                ChordDiagramView(shape: shape, size: 170)
                    .padding(14)
                    .background(GuitarTheme.raised.opacity(0.55), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Nốt trong hợp âm")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GuitarTheme.muted)
                        HStack(spacing: 8) {
                            ForEach(Array(notes.enumerated()), id: \.offset) { _, entry in
                                VStack(spacing: 2) {
                                    Text(entry.note)
                                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                                        .foregroundStyle(entry.isRoot ? GuitarTheme.onMint : GuitarTheme.ink)
                                    Text("D\(entry.string)")
                                        .font(.caption2.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(entry.isRoot ? GuitarTheme.onMint.opacity(0.8) : GuitarTheme.muted)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(entry.isRoot ? GuitarTheme.mint : GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Ngón bấm")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GuitarTheme.muted)
                        if fingers.isEmpty {
                            Text("Dây buông")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(GuitarTheme.ink)
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 8)], alignment: .leading, spacing: 8) {
                                ForEach(fingers, id: \.string) { item in
                                    Text("Ngón \(item.finger): Dây \(item.string) · Phím \(item.fret)")
                                        .font(.caption.weight(.bold).monospacedDigit())
                                        .foregroundStyle(GuitarTheme.lavender)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(GuitarTheme.lavender.opacity(0.14), in: Capsule())
                                }
                            }
                        }
                    }

                    Button {
                        playChord(shape, audio: audio, instrument: instrument)
                    } label: {
                        Label("Nghe hợp âm", systemImage: "speaker.wave.2.fill")
                    }
                    .buttonStyle(GuitarButtonStyle(primary: true))
                    .frame(maxWidth: 260)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } trailing: {
            Text(instrument.title)
                .font(.caption.weight(.bold))
                .foregroundStyle(GuitarTheme.muted)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(GuitarTheme.raised, in: Capsule())
        }
    }

    private func chordNotes(for shape: ChordShape) -> [(string: Int, note: String, isRoot: Bool)] {
        let tuning = Tuning.standard.pitches
        var items: [(Int, String, Bool)] = []
        for string in (1...6).reversed() {
            guard let fret = shape.frets[6 - string] else { continue }
            let midi = tuning[6 - string] + fret
            items.append((string, Pitch.letter(midi), string == shape.root))
        }
        return items
    }

    private func fingerPlacements(for shape: ChordShape) -> [(string: Int, fret: Int, finger: Int)] {
        var items: [(Int, Int, Int)] = []
        for string in (1...6).reversed() {
            guard let fret = shape.frets[6 - string], fret > 0 else { continue }
            let finger = shape.fingers[6 - string]
            if finger > 0 {
                items.append((string, fret, finger))
            }
        }
        return items.sorted { $0.2 < $1.2 }
    }
}

@MainActor
private func playChord(_ shape: ChordShape, audio: GuitarAudio, instrument: GuitarInstrument) {
    var notes: [GuitarNote] = []
    for string in (1...6).reversed() {
        guard let fret = shape.frets[6 - string] else { continue }
        let finger = shape.fingers[6 - string]
        notes.append(GuitarNote(string: string, fret: fret, finger: finger > 0 ? finger : nil, pluck: nil))
    }
    guard !notes.isEmpty else { return }
    let event = TabEvent(startTick: 0, durationTick: 1920, notes: notes, chord: shape.name, stroke: "d")
    let lesson = GuitarLesson(
        schemaVersion: 2,
        id: "preview-\(shape.name)",
        title: shape.name,
        track: .chords,
        detail: "",
        coaching: "",
        tempo: 60,
        ticksPerBeat: 480,
        meter: [4, 4],
        tuningMidiByStringFromSixToOne: Tuning.standard.pitches,
        events: [event]
    )
    audio.play(lesson, tempo: 60, window: 0..<1920, loop: false, metronome: false, instrument: instrument)
}

private struct ChordDetailSheet: View {
    let shape: ChordShape
    let audio: GuitarAudio
    let instrument: GuitarInstrument

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Text(shape.name)
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.raised, foreground: .white, size: 44))
                .accessibilityLabel("Đóng")
            }

            ChordDiagramView(shape: shape, size: 190)

            Button {
                playChord(shape, audio: audio, instrument: instrument)
            } label: {
                Label("Nghe", systemImage: "speaker.wave.2.fill")
            }
            .buttonStyle(GuitarButtonStyle(primary: true))
        }
        .padding(22)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onDisappear { audio.stop() }
    }
}
