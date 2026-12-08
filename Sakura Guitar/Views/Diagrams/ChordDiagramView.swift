import SwiftUI

enum FingerColor {
    static func fill(for finger: Int?, fallback: Color = GuitarTheme.mint) -> Color {
        switch finger {
        case 1: return GuitarTheme.teal
        case 2: return GuitarTheme.mint
        case 3: return GuitarTheme.gold
        case 4: return GuitarTheme.pink
        default: return fallback
        }
    }

    static func foreground(for finger: Int?) -> Color {
        finger == 4 ? .white : GuitarTheme.onMint
    }
}

struct ChordDiagramView: View {
    let shape: ChordShape
    var size: CGFloat = 140
    var accent: Color = GuitarTheme.mint
    var useFingerColors: Bool = true

    private var frettedValues: [Int] {
        shape.frets.compactMap { $0 }.filter { $0 > 0 }
    }

    private var baseFret: Int {
        guard let maxFret = frettedValues.max(), let minFret = frettedValues.min() else { return 1 }
        return maxFret <= 5 ? 1 : minFret
    }

    var body: some View {
        let height = size * 1.15
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let leftPad = w * 0.16
            let rightPad = w * 0.10
            let topPad = h * 0.18
            let bottomPad = h * 0.08
            let gridW = w - leftPad - rightPad
            let gridH = h - topPad - bottomPad
            let colW = gridW / 5
            let rowH = gridH / 5

            // Nut or base fret label
            if baseFret == 1 {
                let nutRect = CGRect(x: leftPad, y: topPad - 3, width: gridW, height: 5)
                context.fill(Path(nutRect), with: .color(.white.opacity(0.9)))
            } else {
                context.draw(
                    Text("\(baseFret)fr")
                        .font(.system(size: max(9, size * 0.085), weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted),
                    at: CGPoint(x: leftPad * 0.45, y: topPad + rowH * 0.5)
                )
            }

            // 6 vertical strings (left = string 6, right = string 1)
            for col in 0..<6 {
                let x = leftPad + CGFloat(col) * colW
                var line = Path()
                line.move(to: CGPoint(x: x, y: topPad))
                line.addLine(to: CGPoint(x: x, y: topPad + gridH))
                context.stroke(line, with: .color(.white.opacity(0.32)), lineWidth: max(1, 2.0 - CGFloat(col) * 0.18))
            }

            // 6 horizontal fret lines
            for row in 0...5 {
                let y = topPad + CGFloat(row) * rowH
                var line = Path()
                line.move(to: CGPoint(x: leftPad, y: y))
                line.addLine(to: CGPoint(x: leftPad + gridW, y: y))
                context.stroke(line, with: .color(.white.opacity(row == 0 ? 0.45 : 0.22)), lineWidth: 1.2)
            }

            // Barre capsule if present
            if let barre = shape.barre {
                let relFret = barre.fret - baseFret + 1
                if (1...5).contains(relFret) {
                    let leftCol = CGFloat(6 - barre.to)
                    let rightCol = CGFloat(6 - barre.from)
                    let y = topPad + (CGFloat(relFret) - 0.5) * rowH
                    let barH = min(rowH * 0.62, colW * 0.78)
                    let x1 = leftPad + leftCol * colW - barH * 0.45
                    let x2 = leftPad + rightCol * colW + barH * 0.45
                    let rect = CGRect(x: x1, y: y - barH / 2, width: x2 - x1, height: barH)
                    let barreFinger = zip(shape.frets, shape.fingers)
                        .first { $0.0 == barre.fret && $0.1 > 0 }?.1 ?? 1
                    let barreFill = useFingerColors ? FingerColor.fill(for: barreFinger, fallback: accent) : accent
                    context.fill(Path(roundedRect: rect, cornerRadius: barH / 2), with: .color(barreFill))
                }
            }

            // Open/muted markers and finger dots
            let dotSize = min(rowH * 0.68, colW * 0.82)
            for col in 0..<6 {
                let x = leftPad + CGFloat(col) * colW
                let fret = shape.frets[col]
                let finger = shape.fingers[col]

                if fret == nil {
                    context.draw(
                        Text("×")
                            .font(.system(size: max(10, size * 0.10), weight: .bold))
                            .foregroundStyle(GuitarTheme.muted),
                        at: CGPoint(x: x, y: topPad * 0.45)
                    )
                } else if fret == 0 {
                    let r = max(3, size * 0.032)
                    let circle = Path(ellipseIn: CGRect(x: x - r, y: topPad * 0.45 - r, width: r * 2, height: r * 2))
                    context.stroke(circle, with: .color(accent), lineWidth: 1.5)
                } else if let fret {
                    let rel = fret - baseFret + 1
                    guard (1...5).contains(rel) else { continue }
                    let y = topPad + (CGFloat(rel) - 0.5) * rowH
                    let dotFill = useFingerColors ? FingerColor.fill(for: finger, fallback: accent) : accent
                    let dotForeground = useFingerColors ? FingerColor.foreground(for: finger) : GuitarTheme.onMint
                    let circle = Path(ellipseIn: CGRect(x: x - dotSize / 2, y: y - dotSize / 2, width: dotSize, height: dotSize))
                    context.fill(circle, with: .color(dotFill))
                    if finger > 0, size >= 90 {
                        context.draw(
                            Text("\(finger)")
                                .font(.system(size: max(9, dotSize * 0.56), weight: .bold, design: .rounded))
                                .foregroundStyle(dotForeground),
                            at: CGPoint(x: x, y: y)
                        )
                    }
                }
            }
        }
        .frame(width: size, height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hợp âm \(shape.name)")
    }
}

struct FingerLegendRow: View {
    private let items: [(Int, String)] = [
        (1, "1 Trỏ"),
        (2, "2 Giữa"),
        (3, "3 Áp"),
        (4, "4 Út"),
    ]

    var body: some View {
        HStack(spacing: 8) {
            ForEach(items, id: \.0) { finger, label in
                HStack(spacing: 4) {
                    Circle()
                        .fill(FingerColor.fill(for: finger))
                        .frame(width: 8, height: 8)
                    Text(label)
                        .font(.system(.caption2, design: .rounded, weight: .semibold))
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Mã màu ngón: 1 Trỏ, 2 Giữa, 3 Áp, 4 Út")
    }
}
