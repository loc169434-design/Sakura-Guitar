import SwiftUI

struct StaffNoteView: View {
    let writtenMidi: Int
    var accent: Color = GuitarTheme.mint

    var body: some View {
        Canvas { context, size in
            let lineSpacing: CGFloat = 14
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
                context.stroke(line, with: .color(.white.opacity(0.35)), lineWidth: 1.3)
            }

            // Treble clef
            context.draw(
                Text("𝄞")
                    .font(.system(size: 68))
                    .foregroundStyle(.white.opacity(0.9)),
                at: CGPoint(x: leftX + 24, y: centerY - 2)
            )

            // Note position (matches GuitarScoreView math: E4 = 64 -> position 0)
            let position = Self.staffPosition(writtenMidi)
            let noteX = size.width * 0.60
            let noteY = bottomLineY - CGFloat(position) * halfStep

            if position < -1 {
                for step in stride(from: -2, through: position, by: -2) {
                    drawLedger(&context, x: noteX, y: bottomLineY - CGFloat(step) * halfStep)
                }
            } else if position > 9 {
                for step in stride(from: 10, through: position, by: 2) {
                    drawLedger(&context, x: noteX, y: bottomLineY - CGFloat(step) * halfStep)
                }
            }

            let head = Path(ellipseIn: CGRect(x: noteX - 9, y: noteY - 6.5, width: 18, height: 13))
            context.fill(head, with: .color(accent))

            let stemUp = position < 4
            let stemX = noteX + (stemUp ? 8 : -8)
            var stem = Path()
            stem.move(to: CGPoint(x: stemX, y: noteY))
            stem.addLine(to: CGPoint(x: stemX, y: noteY + (stemUp ? -38 : 38)))
            context.stroke(stem, with: .color(accent), lineWidth: 2.2)

            if Pitch.names[(writtenMidi % 12 + 12) % 12].contains("♯") {
                context.draw(
                    Text("♯")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundStyle(accent),
                    at: CGPoint(x: noteX - 18, y: noteY)
                )
            }
        }
        .frame(height: 150)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Khuông nhạc, nốt \(Pitch.name(writtenMidi))")
    }

    private func drawLedger(_ context: inout GraphicsContext, x: CGFloat, y: CGFloat) {
        var line = Path()
        line.move(to: CGPoint(x: x - 14, y: y))
        line.addLine(to: CGPoint(x: x + 14, y: y))
        context.stroke(line, with: .color(.white.opacity(0.65)), lineWidth: 1.5)
    }

    static func staffPosition(_ midi: Int) -> Int {
        let letters = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6]
        return (midi / 12 - 1) * 7 + letters[(midi % 12 + 12) % 12] - (4 * 7 + 2)
    }
}
