import SwiftUI

struct ChordLibraryView: View {
    let chords: [ChordShape]
    let audio: GuitarAudio

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @State private var selected: ChordShape?
    @State private var previousSelectedFrets: [Int?]?
    @State private var capoFret: Int = 0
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
        GeometryReader { proxy in
            let isCompactHeight = proxy.size.height < 520
            let leftCols = Array(
                repeating: GridItem(.flexible(), spacing: 10),
                count: proxy.size.width >= 1080 ? 4 : (proxy.size.width >= 800 ? 3 : 2)
            )
            let diagramSize: CGFloat = isCompactHeight ? 78 : 96

            VStack(alignment: .leading, spacing: isCompactHeight ? 8 : 14) {
                HStack(spacing: 12) {
                    GuitarBackButton()
                    Text("Thư viện hợp âm")
                        .font(.system(isCompactHeight ? .title3 : .largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    Text("\(chords.count) hợp âm")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.mint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(GuitarTheme.mintSoft, in: Capsule())
                }

                HStack(alignment: .top, spacing: isCompactHeight ? 12 : 18) {
                    ScrollView(showsIndicators: false) {
                        LazyVGrid(columns: leftCols, spacing: 10) {
                            ForEach(chords) { shape in
                                let isSelected = activeChord?.id == shape.id
                                Button {
                                    let prevFrets = previousSelectedFrets
                                    selected = shape
                                    previousSelectedFrets = shape.frets
                                    playChord(shape, fromFrets: prevFrets, capoFret: capoFret, audio: audio, instrument: instrument)
                                } label: {
                                    VStack(spacing: 6) {
                                        Text(shape.name)
                                            .font(.system(.headline, design: .rounded, weight: .bold))
                                            .foregroundStyle(isSelected ? GuitarTheme.mint : GuitarTheme.ink)
                                        ChordDiagramView(shape: shape, size: diagramSize)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, isCompactHeight ? 8 : 12)
                                    .background {
                                        let card = RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        ZStack {
                                            card.fill(isSelected ? GuitarTheme.primaryDeep : GuitarTheme.lip).offset(y: 3)
                                            card.fill(isSelected ? GuitarTheme.mintSoft : GuitarTheme.surface)
                                            card.stroke(isSelected ? GuitarTheme.primary : GuitarTheme.border, lineWidth: isSelected ? 2 : 1.5)
                                        }
                                    }
                                    .padding(.bottom, 3)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.bottom, 12)
                    }
                    .frame(maxWidth: .infinity)

                    if let chord = activeChord {
                        detailPanel(for: chord, isCompactHeight: isCompactHeight)
                            .frame(width: min(560, max(350, proxy.size.width * 0.50)))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, isCompactHeight ? 6 : 12)
            .padding(.bottom, 10)
            .frame(maxWidth: GuitarTheme.canvasMaxWidth)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            #if DEBUG
            if selected == nil,
               let debugName = UserDefaults.standard.string(forKey: "debugChord"),
               let match = chords.first(where: { $0.name.caseInsensitiveCompare(debugName) == .orderedSame }) {
                selected = match
            }
            #endif
            if selected == nil {
                selected = chords.first
            }
            if previousSelectedFrets == nil {
                previousSelectedFrets = selected?.frets
            }
        }
        .onDisappear { audio.stop() }
    }

    private func detailPanel(for shape: ChordShape, isCompactHeight: Bool) -> some View {
        let notes = chordNotes(for: shape, capoFret: capoFret)
        let fingers = fingerPlacements(for: shape)
        let transposedName = Hand3DPoseEngine.transposedChordName(shape.name, capoFret: capoFret)

        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: isCompactHeight ? 10 : 14) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(capoFret > 0 && transposedName != shape.name ? "\(shape.name) → \(transposedName)" : shape.name)
                            .font(.system(isCompactHeight ? .title3 : .title, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                        Text(
                            capoFret > 0
                                ? "\(Hand3DPoseEngine.chordDisplayName(shape.name)) · Capo phím \(capoFret)"
                                : Hand3DPoseEngine.chordDisplayName(shape.name)
                        )
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    Spacer()
                    Text(instrument.title)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GuitarTheme.muted)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(GuitarTheme.raised, in: Capsule())
                }

                Hand3DCoachView(chord: shape, audio: audio, compact: isCompactHeight, capoFretBinding: $capoFret)
                    .id(shape.id)
                    .frame(height: isCompactHeight ? 236 : 338)

                HStack(alignment: .center, spacing: 12) {
                    ChordDiagramView(shape: shape, size: isCompactHeight ? 94 : 124)

                    VStack(alignment: .leading, spacing: 8) {
                        Text(capoFret > 0 ? "Nốt vang thực tế (Capo \(capoFret))" : "Nốt trong hợp âm")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GuitarTheme.muted)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 42), spacing: 6)], alignment: .leading, spacing: 6) {
                            ForEach(Array(notes.enumerated()), id: \.offset) { _, entry in
                                VStack(spacing: 1) {
                                    Text(entry.note)
                                        .font(.system(.caption, design: .rounded, weight: .bold))
                                        .foregroundStyle(entry.isRoot ? .white : GuitarTheme.ink)
                                    Text("D\(entry.string)")
                                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                        .foregroundStyle(entry.isRoot ? .white.opacity(0.85) : GuitarTheme.muted)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                                .background(
                                    entry.isRoot ? GuitarTheme.primary : GuitarTheme.raised,
                                    in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                                )
                            }
                        }

                        Button {
                            playChord(shape, capoFret: capoFret, audio: audio, instrument: instrument)
                        } label: {
                            Label("Nghe hợp âm", systemImage: "speaker.wave.2.fill")
                        }
                        .buttonStyle(GuitarButtonStyle(primary: true, minHeight: 44))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                FingerLegendRow()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Ngón bấm")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(GuitarTheme.muted)
                    if fingers.isEmpty {
                        Text("Dây buông")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(GuitarTheme.ink)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 6)], alignment: .leading, spacing: 6) {
                            ForEach(fingers, id: \.string) { item in
                                let fill = FingerColor.fill(for: item.finger)
                                Text("Ngón \(item.finger): Dây \(item.string) · P\(item.fret)")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(GuitarTheme.ink)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(fill.opacity(0.24), in: Capsule())
                            }
                        }
                    }
                }
            }
            .guitarCard(padding: isCompactHeight ? 12 : 16)
        }
    }

    private func chordNotes(for shape: ChordShape, capoFret: Int = 0) -> [(string: Int, note: String, isRoot: Bool)] {
        let tuning = Tuning.standard.pitches
        let shift = max(0, min(12, capoFret))
        var items: [(Int, String, Bool)] = []
        for string in (1...6).reversed() {
            guard let fret = shape.frets[6 - string] else { continue }
            let midi = tuning[6 - string] + fret + shift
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
private func playChord(
    _ shape: ChordShape,
    fromFrets: [Int?]? = nil,
    capoFret: Int = 0,
    audio: GuitarAudio,
    instrument: GuitarInstrument
) {
    let shiftedFrom = fromFrets.map { Hand3DPoseEngine.transposedFrets($0, capoFret: capoFret) }
    let shiftedTo = Hand3DPoseEngine.transposedFrets(shape.frets, capoFret: capoFret)
    let samples = PracticeSound.chordWithSlide(
        fromFrets: shiftedFrom,
        toFrets: shiftedTo,
        stroke: "d",
        length: 1.45,
        instrument: instrument,
        seed: shape.name.hashValue
    )
    guard !samples.isEmpty else { return }
    audio.playSamples(samples)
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
                    .foregroundStyle(GuitarTheme.ink)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.surface, foreground: GuitarTheme.ink, size: 44))
                .accessibilityLabel("Đóng")
            }

            ChordDiagramView(shape: shape, size: 170)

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
        .onDisappear { audio.stop() }
    }
}
