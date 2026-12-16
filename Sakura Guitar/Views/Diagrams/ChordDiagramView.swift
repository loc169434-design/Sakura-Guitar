import SwiftUI

enum FingerColor {
    static func fill(for finger: Int?, fallback: Color = GuitarTheme.mint) -> Color {
        switch finger {
        case 1: return GuitarTheme.fingerColors[0] // Sky Blue #38BDF8
        case 2: return GuitarTheme.fingerColors[1] // Leaf Green #22C55E
        case 3: return GuitarTheme.fingerColors[2] // Sunbeam Gold #FACC15
        case 4: return GuitarTheme.fingerColors[3] // Coral Rose #FB7185
        default: return fallback
        }
    }

    static func foreground(for finger: Int?) -> Color {
        switch finger {
        case 1, 3: return GuitarTheme.ink
        case 2, 4: return .white
        default: return .white
        }
    }
}

struct ChordDiagramView: View {
    let shape: ChordShape
    var size: CGFloat = 140
    var accent: Color = GuitarTheme.mint
    var useFingerColors: Bool = true
    var problemString: Int? = nil
    var verifiedStrings: [Int: Bool] = [:]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var frettedValues: [Int] {
        shape.frets.compactMap { $0 }.filter { $0 > 0 }
    }

    private var baseFret: Int {
        guard let maxFret = frettedValues.max(), let minFret = frettedValues.min() else { return 1 }
        return maxFret <= 5 ? 1 : minFret
    }

    var body: some View {
        let height = size * 1.15
        let shouldAnimatePulse = problemString != nil && !reduceMotion
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !shouldAnimatePulse)) { timeline in
            let t = shouldAnimatePulse ? timeline.date.timeIntervalSinceReferenceDate : 0
            let pulseAmt: CGFloat = shouldAnimatePulse ? CGFloat(0.5 + 0.5 * sin(t * 5.4)) : 0.65
            drawDiagramCanvas(height: height, pulseAmt: pulseAmt)
        }
        .frame(width: size, height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hợp âm \(shape.name)")
    }

    private func drawDiagramCanvas(height: CGFloat, pulseAmt: CGFloat) -> some View {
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

            // Rosewood fingerboard backing with warm maple border
            let woodRect = CGRect(x: leftPad - 4, y: topPad, width: gridW + 8, height: gridH)
            let woodPath = Path(roundedRect: woodRect, cornerRadius: 6)
            context.fill(
                woodPath,
                with: .linearGradient(
                    Gradient(colors: [GuitarTheme.rosewood, GuitarTheme.rosewoodDeep]),
                    startPoint: CGPoint(x: leftPad, y: topPad),
                    endPoint: CGPoint(x: leftPad, y: topPad + gridH)
                )
            )
            context.stroke(woodPath, with: .color(GuitarTheme.mapleEdge), lineWidth: 1.5)

            // Mother-of-pearl inlay dots on frets 3, 5, 7, 9
            for row in 1...5 {
                let actualFret = baseFret + row - 1
                if [3, 5, 7, 9].contains(actualFret) {
                    let y = topPad + (CGFloat(row) - 0.5) * rowH
                    let r = max(2.2, size * 0.022)
                    context.fill(
                        Path(ellipseIn: CGRect(x: leftPad + gridW / 2 - r, y: y - r, width: r * 2, height: r * 2)),
                        with: .color(Color.white.opacity(0.28))
                    )
                }
            }

            // Ivory bone nut or crisp dark base fret label
            if baseFret == 1 {
                let nutRect = CGRect(x: leftPad - 4, y: topPad - 3, width: gridW + 8, height: 5.5)
                context.fill(Path(roundedRect: nutRect, cornerRadius: 2), with: .color(GuitarTheme.color(0xFAF3E3)))
                context.stroke(Path(roundedRect: nutRect, cornerRadius: 2), with: .color(GuitarTheme.lip), lineWidth: 0.7)
            } else {
                context.draw(
                    Text("\(baseFret)fr")
                        .font(.system(size: max(9, size * 0.088), weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(GuitarTheme.ink),
                    at: CGPoint(x: leftPad * 0.42, y: topPad + rowH * 0.5)
                )
            }

            // 6 vertical strings (left 0..2 = bronze bass strings 6..4, right 3..5 = silver treble 3..1)
            for col in 0..<6 {
                let stringNum = 6 - col
                let x = leftPad + CGFloat(col) * colW
                let isProblem = problemString == stringNum || (verifiedStrings[stringNum] == false && shape.frets[col] != nil)
                let isVerified = !isProblem && verifiedStrings[stringNum] == true && shape.frets[col] != nil

                if isProblem {
                    var glow = Path()
                    glow.move(to: CGPoint(x: x, y: topPad))
                    glow.addLine(to: CGPoint(x: x, y: topPad + gridH))
                    context.stroke(
                        glow,
                        with: .color(GuitarTheme.pink.opacity(0.22 + 0.16 * Double(pulseAmt))),
                        lineWidth: max(5.0, colW * 0.36)
                    )
                }

                var line = Path()
                line.move(to: CGPoint(x: x, y: topPad))
                line.addLine(to: CGPoint(x: x, y: topPad + gridH))
                let stringTint: Color = if isProblem {
                    GuitarTheme.pink
                } else if isVerified {
                    GuitarTheme.primary.opacity(0.92)
                } else {
                    col < 3 ? GuitarTheme.color(0xD9A55B).opacity(0.86) : Color(white: 0.88).opacity(0.82)
                }
                let baseW = max(1, 2.1 - CGFloat(col) * 0.18)
                context.stroke(line, with: .color(stringTint), lineWidth: isProblem ? max(2.0, baseW + 0.6) : baseW)
            }

            // 6 horizontal silver fret wires
            for row in 0...5 {
                let y = topPad + CGFloat(row) * rowH
                var line = Path()
                line.move(to: CGPoint(x: leftPad - 3, y: y))
                line.addLine(to: CGPoint(x: leftPad + gridW + 3, y: y))
                context.stroke(line, with: .color(GuitarTheme.color(0xC9CED6).opacity(row == 0 ? 0.72 : 0.45)), lineWidth: 1.2)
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

            // Open/muted markers, verified emerald ticks, and finger dots with coral warning halos
            let dotSize = min(rowH * 0.68, colW * 0.82)
            let headerY = topPad * 0.42
            for col in 0..<6 {
                let stringNum = 6 - col
                let x = leftPad + CGFloat(col) * colW
                let fret = shape.frets[col]
                let finger = shape.fingers[col]
                let isProblem = problemString == stringNum || (verifiedStrings[stringNum] == false && fret != nil)
                let isVerified = !isProblem && verifiedStrings[stringNum] == true && fret != nil

                if fret == nil {
                    if isProblem {
                        let haloR = max(5.5, size * 0.058) * (1.0 + 0.16 * pulseAmt)
                        let haloRect = CGRect(x: x - haloR, y: headerY - haloR, width: haloR * 2, height: haloR * 2)
                        context.fill(Path(ellipseIn: haloRect), with: .color(GuitarTheme.pink.opacity(0.20)))
                        context.stroke(Path(ellipseIn: haloRect), with: .color(GuitarTheme.pink), lineWidth: max(1.4, size * 0.013))
                    }
                    context.draw(
                        Text("×")
                            .font(.system(size: max(10, size * 0.105), weight: .heavy))
                            .foregroundStyle(isProblem ? GuitarTheme.pink : GuitarTheme.muted),
                        at: CGPoint(x: x, y: headerY)
                    )
                } else if fret == 0 {
                    let r = max(3.2, size * 0.034)
                    if isProblem {
                        let haloR = r * (1.55 + 0.25 * pulseAmt)
                        let haloRect = CGRect(x: x - haloR, y: headerY - haloR, width: haloR * 2, height: haloR * 2)
                        context.fill(Path(ellipseIn: haloRect), with: .color(GuitarTheme.pink.opacity(0.20)))
                        context.stroke(Path(ellipseIn: haloRect), with: .color(GuitarTheme.pink.opacity(0.85)), lineWidth: 1.5)
                    } else if isVerified {
                        let fillRect = CGRect(x: x - r, y: headerY - r, width: r * 2, height: r * 2)
                        context.fill(Path(ellipseIn: fillRect), with: .color(GuitarTheme.primary.opacity(0.22)))
                    }
                    let circle = Path(ellipseIn: CGRect(x: x - r, y: headerY - r, width: r * 2, height: r * 2))
                    context.stroke(circle, with: .color(isProblem ? GuitarTheme.pink : GuitarTheme.mint), lineWidth: 1.8)
                } else if let fret {
                    // Subtle top tick on verified fretted string or coral top warning dot on muted/dead fretted string
                    if isVerified {
                        let tickHalf = max(2.6, size * 0.026)
                        var tick = Path()
                        tick.move(to: CGPoint(x: x - tickHalf, y: headerY))
                        tick.addLine(to: CGPoint(x: x - tickHalf * 0.22, y: headerY + tickHalf * 0.72))
                        tick.addLine(to: CGPoint(x: x + tickHalf * 1.05, y: headerY - tickHalf * 0.68))
                        context.stroke(
                            tick,
                            with: .color(GuitarTheme.primary),
                            style: StrokeStyle(lineWidth: max(1.5, size * 0.015), lineCap: .round, lineJoin: .round)
                        )
                    } else if isProblem {
                        let warnR = max(3.0, size * 0.030)
                        let warnRect = CGRect(x: x - warnR, y: headerY - warnR, width: warnR * 2, height: warnR * 2)
                        context.fill(Path(ellipseIn: warnRect), with: .color(GuitarTheme.pink))
                    }

                    let rel = fret - baseFret + 1
                    guard (1...5).contains(rel) else { continue }
                    let y = topPad + (CGFloat(rel) - 0.5) * rowH
                    if isProblem {
                        let haloSize = dotSize * (1.36 + 0.22 * pulseAmt)
                        let haloCircle = Path(ellipseIn: CGRect(x: x - haloSize / 2, y: y - haloSize / 2, width: haloSize, height: haloSize))
                        context.fill(haloCircle, with: .color(GuitarTheme.pink.opacity(0.24)))
                        context.stroke(haloCircle, with: .color(GuitarTheme.pink), lineWidth: max(1.8, size * 0.016))
                    }
                    let dotFill = useFingerColors ? FingerColor.fill(for: finger, fallback: accent) : accent
                    let dotForeground = useFingerColors ? FingerColor.foreground(for: finger) : GuitarTheme.onMint
                    let circle = Path(ellipseIn: CGRect(x: x - dotSize / 2, y: y - dotSize / 2, width: dotSize, height: dotSize))
                    context.fill(circle, with: .color(dotFill))
                    if isProblem {
                        context.stroke(circle, with: .color(.white), lineWidth: max(1.2, size * 0.011))
                    }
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
