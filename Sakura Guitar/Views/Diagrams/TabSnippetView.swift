import SwiftUI

struct TabSnippetView: View {
    let events: [[(string: Int, fret: Int)]]
    var showLabels = true
    var highlightColor: Color = GuitarTheme.mint

    private let stringLabels = ["e", "B", "G", "D", "A", "E"]

    var body: some View {
        Canvas { context, size in
            let labelW: CGFloat = showLabels ? 24 : 8
            let lineH: CGFloat = 20
            let topPad: CGFloat = 12
            let rightPad: CGFloat = 14
            let trackW = size.width - labelW - rightPad

            for string in 1...6 {
                let y = topPad + CGFloat(string - 1) * lineH
                var line = Path()
                line.move(to: CGPoint(x: labelW, y: y))
                line.addLine(to: CGPoint(x: size.width - rightPad, y: y))
                context.stroke(line, with: .color(.white.opacity(0.28)), lineWidth: 1.1)

                if showLabels {
                    context.draw(
                        Text(stringLabels[string - 1])
                            .font(.caption.weight(.bold).monospaced())
                            .foregroundStyle(GuitarTheme.muted),
                        at: CGPoint(x: 10, y: y)
                    )
                }
            }

            let count = max(1, events.count)
            for (idx, group) in events.enumerated() {
                let x = labelW + (CGFloat(idx) + 0.5) * (trackW / CGFloat(count))
                for note in group {
                    guard (1...6).contains(note.string) else { continue }
                    let y = topPad + CGFloat(note.string - 1) * lineH
                    let pill = CGRect(x: x - 12, y: y - 9, width: 24, height: 18)
                    context.fill(Path(roundedRect: pill, cornerRadius: 5), with: .color(GuitarTheme.surface))
                    context.draw(
                        Text("\(note.fret)")
                            .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                            .foregroundStyle(highlightColor),
                        at: CGPoint(x: x, y: y)
                    )
                }
            }
        }
        .frame(height: 124)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tab guitar")
    }
}
