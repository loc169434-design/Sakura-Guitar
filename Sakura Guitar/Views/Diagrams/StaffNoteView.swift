import SwiftUI

struct StaffNoteView: View {
    let writtenMidi: Int
    var accent: Color = GuitarTheme.mint
    var height: CGFloat? = nil

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var effectiveHeight: CGFloat {
        height ?? (horizontalSizeClass == .regular ? 186 : 150)
    }

    var body: some View {
        Canvas { context, size in
            let scale = min(1.4, max(1.0, size.height / 150))
            let lineSpacing: CGFloat = 14 * scale
            let halfStep = lineSpacing / 2
            let centerY = size.height / 2
            let bottomLineY = centerY + 2 * lineSpacing
            let leftX: CGFloat = 20
            let rightX: CGFloat = size.width - 20

            // 5 staff lines (positions 0, 2, 4, 6, 8)
            for step in stride(from: 0, through: 8, by: 2) {
                let y = bottomLineY - CGFloat(step) * halfStep
                var line = Path()
                line.move(to: CGPoint(x: leftX, y: y))
                line.addLine(to: CGPoint(x: rightX, y: y))
                context.stroke(line, with: .color(GuitarTheme.ink.opacity(0.45)), lineWidth: 1.3 * scale)
            }

            // Treble clef
            context.draw(
                Text("𝄞")
                    .font(.system(size: 68 * scale))
                    .foregroundStyle(GuitarTheme.ink.opacity(0.88)),
                at: CGPoint(x: leftX + 24 * scale, y: centerY - 2 * scale)
            )

            // Note position (matches GuitarScoreView math: E4 = 64 -> position 0)
            let position = Self.staffPosition(writtenMidi)
            let noteX = size.width * 0.60
            let noteY = bottomLineY - CGFloat(position) * halfStep

            if position < -1 {
                for step in stride(from: -2, through: position, by: -2) {
                    drawLedger(&context, x: noteX, y: bottomLineY - CGFloat(step) * halfStep, scale: scale)
                }
            } else if position > 9 {
                for step in stride(from: 10, through: position, by: 2) {
                    drawLedger(&context, x: noteX, y: bottomLineY - CGFloat(step) * halfStep, scale: scale)
                }
            }

            let head = Path(ellipseIn: CGRect(x: noteX - 9 * scale, y: noteY - 6.5 * scale, width: 18 * scale, height: 13 * scale))
            context.fill(head, with: .color(accent))

            let stemUp = position < 4
            let stemX = noteX + (stemUp ? 8 * scale : -8 * scale)
            var stem = Path()
            stem.move(to: CGPoint(x: stemX, y: noteY))
            stem.addLine(to: CGPoint(x: stemX, y: noteY + (stemUp ? -38 * scale : 38 * scale)))
            context.stroke(stem, with: .color(accent), lineWidth: 2.2 * scale)

            if Pitch.names[(writtenMidi % 12 + 12) % 12].contains("♯") {
                context.draw(
                    Text("♯")
                        .font(.system(size: 20 * scale, weight: .bold))
                        .foregroundStyle(accent),
                    at: CGPoint(x: noteX - 18 * scale, y: noteY)
                )
            }
        }
        .frame(height: effectiveHeight)
        .background(GuitarTheme.ivoryPaper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(GuitarTheme.border, lineWidth: 1.2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Khuông nhạc, nốt \(Pitch.name(writtenMidi))")
    }

    private func drawLedger(_ context: inout GraphicsContext, x: CGFloat, y: CGFloat, scale: CGFloat) {
        var line = Path()
        line.move(to: CGPoint(x: x - 14 * scale, y: y))
        line.addLine(to: CGPoint(x: x + 14 * scale, y: y))
        context.stroke(line, with: .color(GuitarTheme.ink.opacity(0.75)), lineWidth: 1.5 * scale)
    }

    static func staffPosition(_ midi: Int) -> Int {
        let letters = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6]
        return (midi / 12 - 1) * 7 + letters[(midi % 12 + 12) % 12] - (4 * 7 + 2)
    }
}
