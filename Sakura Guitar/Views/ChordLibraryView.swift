import SwiftUI

struct ChordLibraryView: View {
    let chords: [ChordShape]
    let audio: GuitarAudio

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @State private var selected: ChordShape?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Thư viện hợp âm")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 12)], spacing: 12) {
                    ForEach(chords) { shape in
                        Button {
                            selected = shape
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
            .guitarWidePage(isRegular: GuitarTheme.isWide(horizontalSizeClass))
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(GuitarTheme.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .sheet(item: $selected) { shape in
            ChordDetailSheet(shape: shape, audio: audio, instrument: instrument)
                .presentationDetents([.medium])
        }
        .onDisappear { audio.stop() }
    }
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
                playChord()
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

    private func playChord() {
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
}
