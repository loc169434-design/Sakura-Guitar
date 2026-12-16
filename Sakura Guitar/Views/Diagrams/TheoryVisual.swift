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

        case "fingerArchTunnel":
            fingerArchTunnelVisual

        case "thumbNeckPivot":
            thumbNeckPivotVisual

        case "wristStrumArc":
            wristStrumArcVisual

        default:
            EmptyView()
        }
    }

    // MARK: - Picture-First Technique Micro-Guide Vector Diagrams

    private var fingerArchTunnelVisual: some View {
        HStack(spacing: isWide ? 16 : 10) {
            archPanel(isCorrect: true)
            archPanel(isCorrect: false)
        }
        .frame(maxWidth: .infinity)
    }

    private func archPanel(isCorrect: Bool) -> some View {
        let accent = isCorrect ? GuitarTheme.primary : GuitarTheme.pink
        let softFill = isCorrect ? GuitarTheme.mintSoft : GuitarTheme.roseSoft
        return VStack(spacing: isWide ? 10 : 6) {
            HStack(spacing: 5) {
                SakuraIcon(isCorrect ? .check : .close, size: 11, color: accent)
                Text(isCorrect ? "Vòm chữ C · Thoáng" : "Ngón bẹt · Tịt D1")
                    .font(.system(size: isWide ? 12 : 10.5, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(softFill, in: Capsule())

            Canvas { context, size in
                let w = size.width
                let h = size.height
                let boardY = h * 0.74
                let boardH = max(14, h * 0.16)
                let boardRect = CGRect(x: w * 0.08, y: boardY, width: w * 0.84, height: boardH)
                let boardPath = Path(roundedRect: boardRect, cornerRadius: 6)

                context.fill(
                    boardPath,
                    with: .linearGradient(
                        Gradient(colors: [GuitarTheme.rosewood, GuitarTheme.rosewoodDeep]),
                        startPoint: CGPoint(x: 0, y: boardY),
                        endPoint: CGPoint(x: 0, y: boardY + boardH)
                    )
                )
                context.stroke(boardPath, with: .color(GuitarTheme.mapleEdge), lineWidth: 1.4)

                let s3X = w * 0.24
                let s2X = w * 0.50
                let s1X = w * 0.76
                let stringY = boardY - 3

                // Tunnel clearance arc or flat collision zone over D1
                if isCorrect {
                    var tunnel = Path()
                    tunnel.addArc(
                        center: CGPoint(x: (s2X + s1X) * 0.5 + 4, y: stringY),
                        radius: (s1X - s2X) * 0.62,
                        startAngle: .degrees(185),
                        endAngle: .degrees(355),
                        clockwise: false
                    )
                    context.stroke(
                        tunnel,
                        with: .color(GuitarTheme.primary.opacity(0.45)),
                        style: StrokeStyle(lineWidth: 2, dash: [4, 3])
                    )

                    // Arched C-curve finger segments pressing D2 cleanly at ~85 deg
                    var finger = Path()
                    finger.move(to: CGPoint(x: w * 0.88, y: h * 0.22))
                    finger.addCurve(
                        to: CGPoint(x: s2X, y: stringY - 2),
                        control1: CGPoint(x: w * 0.72, y: h * 0.06),
                        control2: CGPoint(x: s2X + 2, y: h * 0.18)
                    )
                    context.stroke(
                        finger,
                        with: .color(GuitarTheme.color(0xD99B78)),
                        style: StrokeStyle(lineWidth: isWide ? 15 : 12, lineCap: .round, lineJoin: .round)
                    )
                } else {
                    // Collapsed flat finger belly muting D1
                    var finger = Path()
                    finger.move(to: CGPoint(x: w * 0.90, y: h * 0.54))
                    finger.addCurve(
                        to: CGPoint(x: s2X, y: stringY - 1),
                        control1: CGPoint(x: w * 0.78, y: h * 0.64),
                        control2: CGPoint(x: s2X + 18, y: stringY - 1)
                    )
                    context.stroke(
                        finger,
                        with: .color(GuitarTheme.color(0xD99B78)),
                        style: StrokeStyle(lineWidth: isWide ? 15 : 12, lineCap: .round, lineJoin: .round)
                    )

                    let muteHalo = CGRect(x: s1X - 11, y: stringY - 11, width: 22, height: 22)
                    context.fill(Path(ellipseIn: muteHalo), with: .color(GuitarTheme.pink.opacity(0.22)))
                    context.stroke(Path(ellipseIn: muteHalo), with: .color(GuitarTheme.pink), lineWidth: 1.6)
                }

                // Draw 3 string cross-sections (D3, D2 pressed, D1 open/muted)
                let specs: [(CGFloat, String, Color)] = [
                    (s3X, "D3", GuitarTheme.color(0xD9A55B)),
                    (s2X, "D2", GuitarTheme.fingerColors[0]),
                    (s1X, "D1", isCorrect ? GuitarTheme.primary : GuitarTheme.pink),
                ]
                for (sx, label, col) in specs {
                    let r: CGFloat = sx == s2X ? 5.5 : 4.8
                    let dot = CGRect(x: sx - r, y: stringY - r, width: r * 2, height: r * 2)
                    context.fill(Path(ellipseIn: dot), with: .color(col))
                    context.stroke(Path(ellipseIn: dot), with: .color(.white), lineWidth: 1.2)

                    if sx == s1X && isCorrect {
                        // Ringing soundwave arcs around open D1
                        for waveR in [9.0, 13.0] {
                            var wave = Path()
                            wave.addArc(center: CGPoint(x: sx, y: stringY - 1), radius: waveR, startAngle: .degrees(215), endAngle: .degrees(325), clockwise: false)
                            context.stroke(wave, with: .color(GuitarTheme.primary.opacity(0.65)), lineWidth: 1.4)
                        }
                    }

                    context.draw(
                        Text(label)
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(Color.white.opacity(0.92)),
                        at: CGPoint(x: sx, y: boardY + boardH * 0.5)
                    )
                }
            }
            .frame(height: isWide ? 148 : 114)
        }
        .padding(isWide ? 12 : 8)
        .frame(maxWidth: .infinity)
        .background(GuitarTheme.subSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(accent.opacity(0.32), lineWidth: 1.2)
        )
    }

    private var thumbNeckPivotVisual: some View {
        VStack(spacing: isWide ? 12 : 8) {
            HStack(spacing: isWide ? 16 : 10) {
                thumbNeckPanel(title: "Hợp âm mở · Giữa cần", isBarre: false)
                thumbNeckPanel(title: "Hợp âm chặn · Hạ thấp", isBarre: true)
            }
            HStack(spacing: 8) {
                badge("Điểm tựa đối lực", color: GuitarTheme.primary)
                badge("Không gồng lòng bàn tay", color: GuitarTheme.teal)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func thumbNeckPanel(title: String, isBarre: Bool) -> some View {
        let accent = isBarre ? GuitarTheme.teal : GuitarTheme.primary
        return VStack(spacing: isWide ? 8 : 6) {
            Text(title)
                .font(.system(size: isWide ? 12 : 10.5, weight: .bold, design: .rounded))
                .foregroundStyle(accent)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(accent.opacity(0.12), in: Capsule())

            Canvas { context, size in
                let w = size.width
                let h = size.height
                let neckRect = CGRect(x: w * 0.08, y: h * 0.24, width: w * 0.84, height: h * 0.50)
                let neckPath = Path(roundedRect: neckRect, cornerRadius: 12)

                // Back-of-neck warm mahogany/maple gradient
                context.fill(
                    neckPath,
                    with: .linearGradient(
                        Gradient(colors: [GuitarTheme.mapleEdge, GuitarTheme.color(0xB98B56), GuitarTheme.mapleEdge]),
                        startPoint: CGPoint(x: 0, y: neckRect.minY),
                        endPoint: CGPoint(x: 0, y: neckRect.maxY)
                    )
                )
                context.stroke(neckPath, with: .color(GuitarTheme.rosewood.opacity(0.55)), lineWidth: 1.4)

                // Midline guide across back of neck
                var midLine = Path()
                midLine.move(to: CGPoint(x: neckRect.minX + 6, y: neckRect.midY))
                midLine.addLine(to: CGPoint(x: neckRect.maxX - 6, y: neckRect.midY))
                context.stroke(
                    midLine,
                    with: .color(Color.white.opacity(0.55)),
                    style: StrokeStyle(lineWidth: 1.2, dash: [4, 3])
                )

                // Fret position guides P1, P2, P3
                for step in 1...3 {
                    let fx = neckRect.minX + neckRect.width * (CGFloat(step) / 3.6)
                    var fw = Path()
                    fw.move(to: CGPoint(x: fx, y: neckRect.minY + 3))
                    fw.addLine(to: CGPoint(x: fx, y: neckRect.maxY - 3))
                    context.stroke(fw, with: .color(GuitarTheme.rosewood.opacity(0.22)), lineWidth: 1)
                }

                // Thumb silhouette & contact pad on back of neck
                let padX = neckRect.minX + neckRect.width * (isBarre ? 0.34 : 0.50)
                let padY = isBarre ? (neckRect.midY + neckRect.height * 0.14) : neckRect.midY

                var thumbStem = Path()
                thumbStem.move(to: CGPoint(x: padX, y: h * 0.94))
                thumbStem.addLine(to: CGPoint(x: padX, y: padY + 4))
                context.stroke(
                    thumbStem,
                    with: .color(GuitarTheme.color(0xD99B78)),
                    style: StrokeStyle(lineWidth: isWide ? 18 : 15, lineCap: .round)
                )

                let padRect = CGRect(x: padX - 12, y: padY - 12, width: 24, height: 24)
                context.fill(Path(ellipseIn: padRect), with: .color(accent))
                context.stroke(Path(ellipseIn: padRect), with: .color(.white), lineWidth: 2)
                context.draw(
                    Text("T")
                        .font(.system(size: 11, weight: .heavy, design: .rounded))
                        .foregroundStyle(.white),
                    at: CGPoint(x: padX, y: padY)
                )
            }
            .frame(height: isWide ? 124 : 96)
        }
        .padding(isWide ? 12 : 8)
        .frame(maxWidth: .infinity)
        .background(GuitarTheme.subSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(GuitarTheme.border, lineWidth: 1)
        )
    }

    private var wristStrumArcVisual: some View {
        VStack(spacing: isWide ? 12 : 8) {
            Canvas { context, size in
                let w = size.width
                let h = size.height
                let leftX = w * 0.14
                let rightX = w * 0.90
                let topY = h * 0.16
                let rowGap = (h * 0.68) / 5.0

                // Subtle acoustic soundhole circle behind strings
                let holeR = min(w, h) * 0.34
                let holeCenter = CGPoint(x: w * 0.54, y: h * 0.50)
                let holeRect = CGRect(x: holeCenter.x - holeR, y: holeCenter.y - holeR, width: holeR * 2, height: holeR * 2)
                context.fill(Path(ellipseIn: holeRect), with: .color(GuitarTheme.rosewoodDeep.opacity(0.10)))
                context.stroke(Path(ellipseIn: holeRect.insetBy(dx: -4, dy: -4)), with: .color(GuitarTheme.mapleEdge.opacity(0.55)), lineWidth: 2)

                // 6 strings: D6 muted guard (coral ×) at top, D5..D1 active emerald zone
                for idx in 0..<6 {
                    let stringNum = 6 - idx
                    let y = topY + CGFloat(idx) * rowGap
                    let isMutedBass = stringNum == 6

                    var line = Path()
                    line.move(to: CGPoint(x: leftX, y: y))
                    line.addLine(to: CGPoint(x: rightX, y: y))
                    context.stroke(
                        line,
                        with: .color(isMutedBass ? GuitarTheme.pink.opacity(0.55) : GuitarTheme.ink.opacity(0.32)),
                        style: StrokeStyle(
                            lineWidth: isMutedBass ? 2.2 : (0.9 + CGFloat(6 - idx) * 0.25),
                            dash: isMutedBass ? [5, 4] : []
                        )
                    )

                    let labelText = isMutedBass ? "D6 ×" : "D\(stringNum)"
                    context.draw(
                        Text(labelText)
                            .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(isMutedBass ? GuitarTheme.pink : GuitarTheme.inkSecondary),
                        at: CGPoint(x: leftX * 0.52, y: y)
                    )
                }

                // Pendulum wrist pivot + curved downstroke & upstroke arcs spanning D5 -> D1
                let pivot = CGPoint(x: w * 0.28, y: topY + rowGap * 1.1)
                let arcStartY = topY + rowGap * 0.92
                let arcEndY = topY + rowGap * 5.15

                var downArc = Path()
                downArc.move(to: CGPoint(x: w * 0.48, y: arcStartY))
                downArc.addQuadCurve(
                    to: CGPoint(x: w * 0.48, y: arcEndY),
                    control: CGPoint(x: w * 0.58, y: (arcStartY + arcEndY) * 0.5)
                )
                context.stroke(
                    downArc,
                    with: .color(GuitarTheme.primary),
                    style: StrokeStyle(lineWidth: 3.5, lineCap: .round)
                )

                // Down arrow head
                var downHead = Path()
                downHead.move(to: CGPoint(x: w * 0.48 - 6, y: arcEndY - 7))
                downHead.addLine(to: CGPoint(x: w * 0.48, y: arcEndY + 2))
                downHead.addLine(to: CGPoint(x: w * 0.48 + 7, y: arcEndY - 6))
                context.stroke(downHead, with: .color(GuitarTheme.primary), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))

                var upArc = Path()
                upArc.move(to: CGPoint(x: w * 0.68, y: arcEndY))
                upArc.addQuadCurve(
                    to: CGPoint(x: w * 0.68, y: arcStartY + rowGap * 0.9),
                    control: CGPoint(x: w * 0.76, y: (arcStartY + arcEndY) * 0.54)
                )
                context.stroke(
                    upArc,
                    with: .color(GuitarTheme.teal),
                    style: StrokeStyle(lineWidth: 3.0, lineCap: .round, dash: [6, 4])
                )

                // Up arrow head
                let upTipY = arcStartY + rowGap * 0.9
                var upHead = Path()
                upHead.move(to: CGPoint(x: w * 0.68 - 6, y: upTipY + 7))
                upHead.addLine(to: CGPoint(x: w * 0.68, y: upTipY - 2))
                upHead.addLine(to: CGPoint(x: w * 0.68 + 6, y: upTipY + 7))
                context.stroke(upHead, with: .color(GuitarTheme.teal), style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round))

                // Wrist pivot dot
                let pivotRect = CGRect(x: pivot.x - 6, y: pivot.y - 6, width: 12, height: 12)
                context.fill(Path(ellipseIn: pivotRect), with: .color(GuitarTheme.ink))
                context.stroke(Path(ellipseIn: pivotRect), with: .color(.white), lineWidth: 2)
            }
            .frame(height: isWide ? 156 : 120)
            .padding(.horizontal, 6)
            .background(GuitarTheme.subSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(GuitarTheme.border, lineWidth: 1)
            )

            HStack(spacing: 8) {
                badge("Quạt từ D5 → D1", color: GuitarTheme.primary)
                badge("Né D6 (×)", color: GuitarTheme.pink)
                badge("Cổ tay mềm ↓ ↑", color: GuitarTheme.teal)
            }
        }
        .frame(maxWidth: .infinity)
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
