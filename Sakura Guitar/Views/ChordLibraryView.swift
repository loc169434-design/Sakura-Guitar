import SwiftUI

struct ChordLibraryView: View {
    let chords: [ChordShape]
    let audio: GuitarAudio

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @State private var selected: ChordShape?
    @State private var previousSelectedFrets: [Int?]?
    @AppStorage("guitar.capoFret") private var capoFret = 0
    @AppStorage("guitar.referenceA4") private var reference = 440
    @AppStorage("guitar.tuning") private var tuning: Tuning = .standard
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
                    Text(String(localized: "Thư viện hợp âm"))
                        .font(.system(isCompactHeight ? .title3 : .title, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)
                    Spacer(minLength: 8)
                    HStack(spacing: 5) {
                        SakuraIcon(.chordGrid, size: 13, color: GuitarTheme.chipInactiveText)
                        Text(String(localized: "\(chords.count) hợp âm"))
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.chipInactiveText)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.surfaceMuted, in: Capsule())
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
                                    playChord(shape, fromFrets: prevFrets, capoFret: capoFret, audio: audio, instrument: instrument, tuning: tuning, reference: reference)
                                } label: {
                                    let card = RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    VStack(spacing: 6) {
                                        Text(NSLocalizedString(shape.name, comment: "Chord"))
                                            .font(.system(.headline, design: .rounded, weight: .bold))
                                            .foregroundStyle(isSelected ? GuitarTheme.primary : GuitarTheme.ink)
                                        ChordDiagramView(shape: shape, size: diagramSize)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, isCompactHeight ? 8 : 12)
                                    .background {
                                        card
                                            .fill(isSelected ? GuitarTheme.mintSoft.opacity(0.42) : GuitarTheme.surface)
                                            .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 3)
                                    }
                                    .overlay {
                                        card.stroke(isSelected ? GuitarTheme.primary : GuitarTheme.border, lineWidth: isSelected ? 1.5 : 1)
                                    }
                                }
                                .buttonStyle(TactileCardButtonStyle(radius: 18))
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

    private struct ChordStringTile: Identifiable {
        let string: Int
        let note: String
        let midi: Int?
        let isRoot: Bool
        var id: Int { string }
    }

    private func detailPanel(for shape: ChordShape, isCompactHeight: Bool) -> some View {
        let tiles = chordStringTiles(for: shape, capoFret: capoFret)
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
                                ? "\(Hand3DPoseEngine.chordDisplayName(shape.name)) · Capo \(capoFret)"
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
                    .frame(height: isCompactHeight ? 256 : 396)

                HStack(alignment: .center, spacing: 14) {
                    ChordDiagramView(shape: shape, size: isCompactHeight ? 98 : 132)

                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            ForEach(tiles) { entry in
                                let playable = entry.midi != nil
                                Button {
                                    if let midi = entry.midi {
                                        let samples = PracticeSound.guitar(
                                            midi: midi,
                                            reference: reference,
                                            length: 1.05,
                                            instrument: instrument
                                        )
                                        audio.playSamples(samples)
                                    }
                                } label: {
                                    VStack(spacing: 2) {
                                        Text(entry.note)
                                            .font(.system(.caption, design: .rounded, weight: .bold))
                                            .foregroundStyle(
                                                entry.isRoot ? .white : (playable ? GuitarTheme.ink : GuitarTheme.muted.opacity(0.6))
                                            )
                                        Text("D\(entry.string)")
                                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                            .foregroundStyle(
                                                entry.isRoot ? .white.opacity(0.85) : GuitarTheme.muted
                                            )
                                    }
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(
                                        entry.isRoot
                                            ? GuitarTheme.primary
                                            : (playable ? GuitarTheme.raised : GuitarTheme.raised.opacity(0.45)),
                                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .stroke(entry.isRoot ? GuitarTheme.primaryDeep : GuitarTheme.border.opacity(playable ? 1 : 0.5), lineWidth: 1)
                                    )
                                }
                                .buttonStyle(.plain)
                                .disabled(!playable)
                .accessibilityLabel(playable ? String(localized: "Dây \(entry.string), nốt \(entry.note)") : String(localized: "Dây \(entry.string), không gảy"))
                            }
                        }

                        Button {
                            playChord(shape, capoFret: capoFret, audio: audio, instrument: instrument, tuning: tuning, reference: reference)
                        } label: {
                            HStack(spacing: 7) {
                                SakuraIcon(.speaker, size: 15, color: .white)
                                Text("Nghe")
                            }
                        }
                        .buttonStyle(GuitarButtonStyle(primary: true, minHeight: 46))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .guitarCard(padding: isCompactHeight ? 12 : 16)
        }
    }

    private func chordStringTiles(for shape: ChordShape, capoFret: Int = 0) -> [ChordStringTile] {
        let pitches = tuning.pitches
        let shift = max(0, min(12, capoFret))
        return (1...6).reversed().map { string in
            if let fret = shape.frets[6 - string] {
                let midi = pitches[6 - string] + fret + shift
                return ChordStringTile(
                    string: string,
                    note: Pitch.letter(midi),
                    midi: midi,
                    isRoot: string == shape.root
                )
            } else {
                return ChordStringTile(
                    string: string,
                    note: "×",
                    midi: nil,
                    isRoot: false
                )
            }
        }
    }
}

@MainActor
private func playChord(
    _ shape: ChordShape,
    fromFrets: [Int?]? = nil,
    capoFret: Int = 0,
    audio: GuitarAudio,
    instrument: GuitarInstrument,
    tuning: Tuning,
    reference: Int
) {
    let shiftedFrom = fromFrets.map { Hand3DPoseEngine.transposedFrets($0, capoFret: capoFret) }
    let shiftedTo = Hand3DPoseEngine.transposedFrets(shape.frets, capoFret: capoFret)
    let samples = PracticeSound.chordWithSlide(
        fromFrets: shiftedFrom,
        toFrets: shiftedTo,
        tuning: tuning.pitches,
        stroke: "d",
        length: 1.45,
        instrument: instrument,
        seed: shape.name.hashValue,
        reference: reference
    )
    guard !samples.isEmpty else { return }
    audio.playSamples(samples)
}

private struct ChordDetailSheet: View {
    let shape: ChordShape
    let audio: GuitarAudio
    let instrument: GuitarInstrument
    @AppStorage("guitar.capoFret") private var capoFret = 0
    @AppStorage("guitar.referenceA4") private var reference = 440
    @AppStorage("guitar.tuning") private var tuning: Tuning = .standard

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                Text(NSLocalizedString(shape.name, comment: "Chord"))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                Spacer()
                Button { dismiss() } label: {
                    SakuraIcon(.close, size: 16, color: GuitarTheme.ink)
                }
                .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.surface, foreground: GuitarTheme.ink, size: 44))
                .accessibilityLabel(String(localized: "Đóng"))
            }

            ChordDiagramView(shape: shape, size: 170)

            Button {
                playChord(shape, capoFret: capoFret, audio: audio, instrument: instrument, tuning: tuning, reference: reference)
            } label: {
                HStack(spacing: 7) {
                    SakuraIcon(.speaker, size: 15, color: .white)
                    Text("Nghe")
                }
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
