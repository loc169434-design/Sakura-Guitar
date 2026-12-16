import SwiftUI

struct TheoryVisual: View {
    let name: String
    let chords: [ChordShape]

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    var body: some View {
        switch name {
        case "stringNames":
            VStack(spacing: 10) {
                ForEach(Array((1...6).reversed()), id: \.self) { string in
                    let letter = string == 1 ? "e" : Pitch.letter(Tuning.standard.midi(for: string))
                    HStack(spacing: 12) {
                        Text("\(string)")
                            .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.onMint)
                            .frame(width: 26, height: 26)
                            .background(GuitarTheme.mint, in: Circle())
                        Rectangle()
                            .fill(string >= 4 ? GuitarTheme.color(0xD9A55B).opacity(0.85) : GuitarTheme.ink.opacity(0.35))
                            .frame(height: 0.7 + CGFloat(string) * 0.45)
                        Text(letter)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .frame(width: 24)
                    }
                }
            }

        case "handPosition":
            FretboardView(
                frets: 0...4,
                highlights: [
                    FretHighlight(string: 1, fret: 1, label: "1", color: FingerColor.fill(for: 1), textColor: FingerColor.foreground(for: 1)),
                    FretHighlight(string: 1, fret: 2, label: "2", color: FingerColor.fill(for: 2), textColor: FingerColor.foreground(for: 2)),
                    FretHighlight(string: 1, fret: 3, label: "3", color: FingerColor.fill(for: 3), textColor: FingerColor.foreground(for: 3)),
                    FretHighlight(string: 1, fret: 4, label: "4", color: FingerColor.fill(for: 4), textColor: FingerColor.foreground(for: 4)),
                ]
            )

        case "fretNumbers":
            FretboardView(
                frets: 0...5,
                highlights: [
                    FretHighlight(string: 2, fret: 0, label: "B", color: GuitarTheme.raised, textColor: GuitarTheme.ink),
                    FretHighlight(string: 2, fret: 1, label: "C", color: GuitarTheme.primary, textColor: .white),
                    FretHighlight(string: 2, fret: 3, label: "D", color: GuitarTheme.primary, textColor: .white),
                    FretHighlight(string: 2, fret: 5, label: "E", color: GuitarTheme.pink, textColor: .white),
                ]
            )

        case "chordDiagramAnatomy":
            if let anatomyShape = chords.first(where: { $0.name == "Am" })
                ?? chords.first(where: { $0.name == "C" })
                ?? chords.first {
                VStack(spacing: 12) {
                    ChordDiagramView(shape: anatomyShape, size: isWide ? 205 : 165)
                    HStack(spacing: 10) {
                        badge("○ Buông", color: GuitarTheme.mint)
                        badge("× Tắt", color: GuitarTheme.muted)
                        badge("1 · 2 · 3 Ngón", color: GuitarTheme.lavender)
                    }
                }
            }

        case "strumArrows":
            HStack(spacing: isWide ? 36 : 28) {
                VStack(spacing: 8) {
                    Image(systemName: "arrow.down")
                        .font(.system(size: isWide ? 54 : 44, weight: .bold))
                        .foregroundStyle(GuitarTheme.mint)
                    Text("Quạt xuống")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.mint)
                }
                .padding(isWide ? 22 : 18)
                .background(GuitarTheme.mint.opacity(0.14), in: RoundedRectangle(cornerRadius: 20))

                VStack(spacing: 8) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: isWide ? 54 : 44, weight: .bold))
                        .foregroundStyle(GuitarTheme.pink)
                    Text("Quạt lên")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.pink)
                }
                .padding(isWide ? 22 : 18)
                .background(GuitarTheme.pink.opacity(0.14), in: RoundedRectangle(cornerRadius: 20))
            }

        case "tabAnatomy":
            TabSnippetView(events: [[(6, 0)], [(3, 2)], [(2, 1)], [(1, 0)]])

        case "tabToFretboard":
            VStack(spacing: 12) {
                TabSnippetView(events: [[(2, 1)]])
                FretboardView(frets: 0...4, highlights: [FretHighlight(string: 2, fret: 1, label: "1")])
            }

        case "rhythmValues":
            VStack(spacing: 8) {
                RhythmView(values: ["whole", "half", "quarter", "eighthPair"])
                HStack {
                    ForEach(["4", "2", "1", "½"], id: \.self) { label in
                        Text(label)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.mint)
                            .frame(maxWidth: .infinity)
                    }
                }
            }

        case "beatCount":
            VStack(spacing: 8) {
                RhythmView(values: ["quarter", "quarter", "quarter", "quarter"])
                HStack {
                    ForEach(["1", "2", "3", "4"], id: \.self) { label in
                        Text(label)
                            .font(.system(.headline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.mint)
                            .frame(maxWidth: .infinity)
                    }
                }
            }

        case "staffAnatomy":
            StaffNoteView(writtenMidi: 67)

        case "staffToTab":
            VStack(spacing: 12) {
                StaffNoteView(writtenMidi: 64)
                TabSnippetView(events: [[(4, 2)]])
            }

        case "pimaHand":
            HStack(spacing: isWide ? 22 : 14) {
                ForEach([("p", "6–4", GuitarTheme.primary),
                         ("i", "3", GuitarTheme.mint),
                         ("m", "2", GuitarTheme.gold),
                         ("a", "1", GuitarTheme.pink)], id: \.0) { finger, str, color in
                    VStack(spacing: 8) {
                        Text(finger)
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: isWide ? 66 : 54, height: isWide ? 66 : 54)
                            .background(color, in: Circle())
                        Text("Dây \(str)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GuitarTheme.muted)
                    }
                }
            }

        case "barre":
            if let fBarre = chords.first(where: { $0.name == "F·chặn" }) ?? chords.last {
                ChordDiagramView(shape: fBarre, size: isWide ? 210 : 170)
            }

        case "pentatonicBox":
            FretboardView(
                frets: 4...8,
                highlights: [
                    FretHighlight(string: 6, fret: 5, label: "A", color: GuitarTheme.starGold, textColor: GuitarTheme.ink),
                    FretHighlight(string: 6, fret: 8, label: "C", color: GuitarTheme.primary, textColor: .white),
                    FretHighlight(string: 5, fret: 5, label: "D", color: GuitarTheme.primary, textColor: .white),
                    FretHighlight(string: 5, fret: 7, label: "E", color: GuitarTheme.primary, textColor: .white),
                    FretHighlight(string: 4, fret: 5, label: "G", color: GuitarTheme.primary, textColor: .white),
                    FretHighlight(string: 4, fret: 7, label: "A", color: GuitarTheme.starGold, textColor: GuitarTheme.ink),
                    FretHighlight(string: 3, fret: 5, label: "C", color: GuitarTheme.primary, textColor: .white),
                    FretHighlight(string: 3, fret: 7, label: "D", color: GuitarTheme.primary, textColor: .white),
                    FretHighlight(string: 2, fret: 5, label: "E", color: GuitarTheme.primary, textColor: .white),
                    FretHighlight(string: 2, fret: 8, label: "G", color: GuitarTheme.primary, textColor: .white),
                    FretHighlight(string: 1, fret: 5, label: "A", color: GuitarTheme.starGold, textColor: GuitarTheme.ink),
                    FretHighlight(string: 1, fret: 8, label: "C", color: GuitarTheme.primary, textColor: .white),
                ]
            )

        default:
            EmptyView()
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(.caption, design: .rounded, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(color.opacity(0.14), in: Capsule())
    }
}
