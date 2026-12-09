import SwiftUI

struct RhythmView: View {
    let values: [String]
    var color: Color = GuitarTheme.ink
    var height: CGFloat? = nil

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var effectiveHeight: CGFloat {
        height ?? (horizontalSizeClass == .regular ? 118 : 92)
    }

    var body: some View {
        Canvas { context, size in
            let scale = min(1.45, max(1.0, size.height / 92))
            let count = max(1, values.count)
            let slotW = size.width / CGFloat(count)
            let baseY = size.height * 0.68

            for (idx, value) in values.enumerated() {
                let cx = (CGFloat(idx) + 0.5) * slotW
                switch value {
                case "whole":
                    let oval = Path(ellipseIn: CGRect(x: cx - 11 * scale, y: baseY - 7 * scale, width: 22 * scale, height: 14 * scale))
                    context.stroke(oval, with: .color(color), lineWidth: 3 * scale)

                case "half", "dottedHalf":
                    let oval = Path(ellipseIn: CGRect(x: cx - 9 * scale, y: baseY - 6.5 * scale, width: 18 * scale, height: 13 * scale))
                    context.stroke(oval, with: .color(color), lineWidth: 2.5 * scale)
                    var stem = Path()
                    stem.move(to: CGPoint(x: cx + 8 * scale, y: baseY))
                    stem.addLine(to: CGPoint(x: cx + 8 * scale, y: baseY - 40 * scale))
                    context.stroke(stem, with: .color(color), lineWidth: 2.4 * scale)
                    if value == "dottedHalf" {
                        context.fill(
                            Path(ellipseIn: CGRect(x: cx + 14 * scale, y: baseY - 3 * scale, width: 6 * scale, height: 6 * scale)),
                            with: .color(GuitarTheme.mint)
                        )
                    }

                case "eighthPair":
                    let x1 = cx - 13 * scale
                    let x2 = cx + 13 * scale
                    for x in [x1, x2] {
                        let oval = Path(ellipseIn: CGRect(x: x - 7.5 * scale, y: baseY - 5.5 * scale, width: 15 * scale, height: 11 * scale))
                        context.fill(oval, with: .color(color))
                        var stem = Path()
                        stem.move(to: CGPoint(x: x + 6.5 * scale, y: baseY))
                        stem.addLine(to: CGPoint(x: x + 6.5 * scale, y: baseY - 38 * scale))
                        context.stroke(stem, with: .color(color), lineWidth: 2.3 * scale)
                    }
                    var beam = Path()
                    beam.move(to: CGPoint(x: x1 + 6.5 * scale, y: baseY - 38 * scale))
                    beam.addLine(to: CGPoint(x: x2 + 6.5 * scale, y: baseY - 38 * scale))
                    context.stroke(beam, with: .color(color), lineWidth: 5 * scale)

                default: // quarter
                    let oval = Path(ellipseIn: CGRect(x: cx - 9 * scale, y: baseY - 6.5 * scale, width: 18 * scale, height: 13 * scale))
                    context.fill(oval, with: .color(color))
                    var stem = Path()
                    stem.move(to: CGPoint(x: cx + 8 * scale, y: baseY))
                    stem.addLine(to: CGPoint(x: cx + 8 * scale, y: baseY - 40 * scale))
                    context.stroke(stem, with: .color(color), lineWidth: 2.4 * scale)
                }
            }
        }
        .frame(height: effectiveHeight)
        .background(GuitarTheme.ivoryPaper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(GuitarTheme.border, lineWidth: 1.2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hình nốt nhịp")
    }
}
