import SwiftUI

struct FretHighlight: Identifiable {
    let string: Int
    let fret: Int
    var label: String?
    var color: Color = GuitarTheme.mint
    var textColor: Color = GuitarTheme.onMint

    var id: String { "\(string)-\(fret)-\(label ?? "")" }
}

struct FretboardView: View {
    let frets: ClosedRange<Int>
    let highlights: [FretHighlight]
    var tuning: [Int] = Tuning.standard.pitches
    var rowHeight: CGFloat? = nil
    var onTap: ((Int, Int) -> Void)?

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    private let inlayFrets: Set<Int> = [3, 5, 7, 9, 12]

    private var effectiveRowHeight: CGFloat {
        rowHeight ?? (horizontalSizeClass == .regular ? 52 : 44)
    }

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { proxy in
                let labelW: CGFloat = 28
                let fretCount = CGFloat(max(1, frets.count))
                let cellW = (proxy.size.width - labelW) / fretCount
                let rowH = effectiveRowHeight
                let boardH = rowH * 6

                ZStack(alignment: .topLeading) {
                    // Fretboard wood & wires
                    Canvas { context, _ in
                        let boardRect = CGRect(x: labelW, y: 0, width: proxy.size.width - labelW, height: boardH)
                        context.fill(Path(roundedRect: boardRect, cornerRadius: 10), with: .color(GuitarTheme.color(0x2B1A12)))

                        let showNut = frets.lowerBound == 0
                        for (idx, fret) in frets.enumerated() {
                            let x = labelW + CGFloat(idx + 1) * cellW
                            if fret == 0 && showNut {
                                let nutRect = CGRect(x: x - 3, y: 0, width: 6, height: boardH)
                                context.fill(Path(nutRect), with: .color(GuitarTheme.color(0xF5EFE2)))
                            } else {
                                var wire = Path()
                                wire.move(to: CGPoint(x: x, y: 0))
                                wire.addLine(to: CGPoint(x: x, y: boardH))
                                context.stroke(wire, with: .color(.white.opacity(0.22)), lineWidth: 1.5)
                            }

                            if inlayFrets.contains(fret) {
                                let dotX = labelW + (CGFloat(idx) + 0.5) * cellW
                                if fret == 12 {
                                    for yFrac in [0.3, 0.7] {
                                        let r = CGRect(x: dotX - 4, y: boardH * yFrac - 4, width: 8, height: 8)
                                        context.fill(Path(ellipseIn: r), with: .color(.white.opacity(0.22)))
                                    }
                                } else {
                                    let r = CGRect(x: dotX - 4, y: boardH * 0.5 - 4, width: 8, height: 8)
                                    context.fill(Path(ellipseIn: r), with: .color(.white.opacity(0.22)))
                                }
                            }
                        }

                        // 6 strings, string 1 at top (tab convention)
                        let widths: [CGFloat] = [1.0, 1.2, 1.5, 1.8, 2.2, 2.6]
                        for string in 1...6 {
                            let y = (CGFloat(string - 1) + 0.5) * rowH
                            var line = Path()
                            line.move(to: CGPoint(x: labelW, y: y))
                            line.addLine(to: CGPoint(x: proxy.size.width, y: y))
                            context.stroke(line, with: .color(GuitarTheme.color(0xD8D4E8).opacity(0.55)), lineWidth: widths[string - 1])

                            let noteLabel = string == 1 ? "e" : Pitch.letter(tuning[6 - string])
                            context.draw(
                                Text(noteLabel)
                                    .font(.caption.weight(.bold).monospaced())
                                    .foregroundStyle(GuitarTheme.muted),
                                at: CGPoint(x: labelW * 0.45, y: y)
                            )
                        }
                    }
                    .frame(height: boardH)
                    .accessibilityHidden(true)

                    // Interactive cells & highlights
                    VStack(spacing: 0) {
                        ForEach(1...6, id: \.self) { string in
                            HStack(spacing: 0) {
                                Color.clear.frame(width: labelW, height: rowH)
                                ForEach(Array(frets), id: \.self) { fret in
                                    let hit = highlights.first { $0.string == string && $0.fret == fret }
                                    cellView(string: string, fret: fret, highlight: hit, width: cellW, height: rowH)
                                }
                            }
                        }
                    }
                }
            }
            .frame(height: effectiveRowHeight * 6)

            // Fret number footer
            GeometryReader { proxy in
                let labelW: CGFloat = 28
                let cellW = (proxy.size.width - labelW) / CGFloat(max(1, frets.count))
                HStack(spacing: 0) {
                    Color.clear.frame(width: labelW)
                    ForEach(Array(frets), id: \.self) { fret in
                        Text("\(fret)")
                            .font(.caption2.weight(.semibold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                            .frame(width: cellW)
                    }
                }
            }
            .frame(height: 16)
            .accessibilityHidden(true)
        }
    }

    @ViewBuilder
    private func cellView(string: Int, fret: Int, highlight: FretHighlight?, width: CGFloat, height: CGFloat) -> some View {
        let content = ZStack {
            if let highlight {
                let circleSize = min(height * 0.82, min(height > 44 ? 36 : 30, width - 4))
                Circle()
                    .fill(highlight.color)
                    .frame(width: circleSize, height: circleSize)
                    .shadow(color: highlight.color.opacity(0.45), radius: 6)
                if let label = highlight.label, !label.isEmpty {
                    Text(label)
                        .font(.system(size: max(10, circleSize * 0.48), weight: .bold, design: .rounded))
                        .foregroundStyle(highlight.textColor)
                }
            }
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())

        if let onTap {
            Button { onTap(string, fret) } label: { content }
                .buttonStyle(.plain)
                .accessibilityLabel("Dây \(string), phím \(fret)")
        } else {
            content
        }
    }
}
