import SwiftUI

struct TabSnippetView: View {
    let events: [[(string: Int, fret: Int)]]
    var showLabels = true
    var highlightColor: Color = GuitarTheme.mint
    var height: CGFloat? = nil

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private let stringLabels = ["e", "B", "G", "D", "A", "E"]

    private var effectiveHeight: CGFloat {
        height ?? (horizontalSizeClass == .regular ? 148 : 124)
    }

    var body: some View {
        Canvas { context, size in
            let scale = min(1.3, max(1.0, size.height / 124))
            let labelW: CGFloat = showLabels ? 24 * scale : 8
            let topPad: CGFloat = 12 * scale
            let lineH: CGFloat = max(16, (size.height - topPad * 2) / 5)
            let rightPad: CGFloat = 14
            let trackW = size.width - labelW - rightPad

            for string in 1...6 {
                let y = topPad + CGFloat(string - 1) * lineH
                var line = Path()
                line.move(to: CGPoint(x: labelW, y: y))
                line.addLine(to: CGPoint(x: size.width - rightPad, y: y))
                context.stroke(line, with: .color(GuitarTheme.ink.opacity(0.35)), lineWidth: 1.1)

                if showLabels {
                    context.draw(
                        Text(stringLabels[string - 1])
                            .font(.caption.weight(.bold).monospaced())
                            .foregroundStyle(GuitarTheme.ink.opacity(0.75)),
                        at: CGPoint(x: 10 * scale, y: y)
                    )
                }
            }

            let count = max(1, events.count)
            for (idx, group) in events.enumerated() {
                let x = labelW + (CGFloat(idx) + 0.5) * (trackW / CGFloat(count))
                for note in group {
                    guard (1...6).contains(note.string) else { continue }
                    let y = topPad + CGFloat(note.string - 1) * lineH
                    let pillW = 24 * scale
                    let pillH = 18 * scale
                    let pill = CGRect(x: x - pillW / 2, y: y - pillH / 2, width: pillW, height: pillH)
                    context.fill(Path(roundedRect: pill, cornerRadius: 5 * scale), with: .color(GuitarTheme.ivoryPaper))
                    context.draw(
                        Text("\(note.fret)")
                            .font(.system(size: 15 * scale, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(highlightColor),
                        at: CGPoint(x: x, y: y)
                    )
                }
            }
        }
        .frame(height: effectiveHeight)
        .background(GuitarTheme.ivoryPaper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(GuitarTheme.border, lineWidth: 1.2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Tab guitar")
    }
}
