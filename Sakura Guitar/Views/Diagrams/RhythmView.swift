import SwiftUI

struct RhythmView: View {
    let values: [String]
    var color: Color = .white

    var body: some View {
        Canvas { context, size in
            let count = max(1, values.count)
            let slotW = size.width / CGFloat(count)
            let baseY = size.height * 0.68

            for (idx, value) in values.enumerated() {
                let cx = (CGFloat(idx) + 0.5) * slotW
                switch value {
                case "whole":
                    let oval = Path(ellipseIn: CGRect(x: cx - 11, y: baseY - 7, width: 22, height: 14))
                    context.stroke(oval, with: .color(color), lineWidth: 3)

                case "half", "dottedHalf":
                    let oval = Path(ellipseIn: CGRect(x: cx - 9, y: baseY - 6.5, width: 18, height: 13))
                    context.stroke(oval, with: .color(color), lineWidth: 2.5)
                    var stem = Path()
                    stem.move(to: CGPoint(x: cx + 8, y: baseY))
                    stem.addLine(to: CGPoint(x: cx + 8, y: baseY - 40))
                    context.stroke(stem, with: .color(color), lineWidth: 2.4)
                    if value == "dottedHalf" {
                        context.fill(
                            Path(ellipseIn: CGRect(x: cx + 14, y: baseY - 3, width: 6, height: 6)),
                            with: .color(GuitarTheme.mint)
                        )
                    }

                case "eighthPair":
                    let x1 = cx - 13
                    let x2 = cx + 13
                    for x in [x1, x2] {
                        let oval = Path(ellipseIn: CGRect(x: x - 7.5, y: baseY - 5.5, width: 15, height: 11))
                        context.fill(oval, with: .color(color))
                        var stem = Path()
                        stem.move(to: CGPoint(x: x + 6.5, y: baseY))
                        stem.addLine(to: CGPoint(x: x + 6.5, y: baseY - 38))
                        context.stroke(stem, with: .color(color), lineWidth: 2.3)
                    }
                    var beam = Path()
                    beam.move(to: CGPoint(x: x1 + 6.5, y: baseY - 38))
                    beam.addLine(to: CGPoint(x: x2 + 6.5, y: baseY - 38))
                    context.stroke(beam, with: .color(color), lineWidth: 5)

                default: // quarter
                    let oval = Path(ellipseIn: CGRect(x: cx - 9, y: baseY - 6.5, width: 18, height: 13))
                    context.fill(oval, with: .color(color))
                    var stem = Path()
                    stem.move(to: CGPoint(x: cx + 8, y: baseY))
                    stem.addLine(to: CGPoint(x: cx + 8, y: baseY - 40))
                    context.stroke(stem, with: .color(color), lineWidth: 2.4)
                }
            }
        }
        .frame(height: 92)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hình nốt nhịp")
    }
}
