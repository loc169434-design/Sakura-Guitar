import SwiftUI

enum PegTurnDirection: Equatable {
    case tighten
    case loosen
    case tuned

    static func isCounterClockwise(string: Int, direction: PegTurnDirection) -> Bool {
        let isLeftBank = string >= 4
        switch direction {
        case .tighten: return isLeftBank
        case .loosen: return !isLeftBank
        case .tuned: return false
        }
    }
}

struct HeadstockView: View {
    let instrument: GuitarInstrument
    let tuning: Tuning
    let selected: Int?
    let tuned: Set<Int>
    var turnDirection: PegTurnDirection? = nil
    var showPegCoach: Bool = false
    let onSelect: (Int) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let leftStrings = [4, 5, 6]
    private static let rightStrings = [3, 2, 1]
    private static let rowFractions: [CGFloat] = [0.22, 0.43, 0.64]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion || !showPegCoach || selected == nil)) { timeline in
            let pulsePhase: CGFloat = {
                guard !reduceMotion, showPegCoach, selected != nil else { return 0 }
                let t = timeline.date.timeIntervalSinceReferenceDate
                return CGFloat(0.5 - 0.5 * cos(t * .pi / 1.05))
            }()

            GeometryReader { proxy in
                let size = proxy.size
                let cx = size.width / 2

                ZStack {
                    Canvas { context, canvasSize in
                        drawHeadstock(&context, size: canvasSize)
                    }
                    .accessibilityHidden(true)

                    ForEach(0..<3, id: \.self) { row in
                        let y = size.height * Self.rowFractions[row]
                        let pegSize = min(50, max(36, size.height * 0.19))
                        pegButton(string: Self.leftStrings[row], pegSize: pegSize, pulsePhase: pulsePhase)
                            .position(x: cx - size.width * 0.39, y: y)
                        pegButton(string: Self.rightStrings[row], pegSize: pegSize, pulsePhase: pulsePhase)
                            .position(x: cx + size.width * 0.39, y: y)
                    }
                }
            }
        }
        .frame(maxWidth: 340)
        .aspectRatio(1.22, contentMode: .fit)
    }

    @ViewBuilder
    private func pegButton(string: Int, pegSize: CGFloat = 50, pulsePhase: CGFloat = 0) -> some View {
        let midi = tuning.midi(for: string)
        let letter = Pitch.letter(midi)
        let isSelected = selected == string
        let isTuned = tuned.contains(string)

        let coachTint: Color = switch turnDirection {
        case .tighten: GuitarTheme.gold
        case .loosen: GuitarTheme.pink
        case .tuned: GuitarTheme.primary
        case nil: GuitarTheme.teal
        }

        let fillColor: Color = isSelected
            ? GuitarTheme.primary
            : (isTuned ? GuitarTheme.mintSoft : GuitarTheme.surface)
        let textColor: Color = isSelected
            ? .white
            : (isTuned ? GuitarTheme.mint : GuitarTheme.ink)
        let strokeColor: Color = isSelected
            ? GuitarTheme.primaryDeep
            : (isTuned ? GuitarTheme.primary : GuitarTheme.border)
        let lipColor: Color = isSelected ? GuitarTheme.primaryDeep : GuitarTheme.lip

        Button {
            onSelect(string)
        } label: {
            ZStack {
                if isSelected && showPegCoach {
                    let ringScale = 1.24 + (1.46 - 1.24) * pulsePhase
                    let ringOpacity = Double(0.72 - (0.72 - 0.30) * pulsePhase)
                    Circle()
                        .stroke(coachTint.opacity(ringOpacity), lineWidth: 3)
                        .frame(width: pegSize * ringScale, height: pegSize * ringScale)

                    if let turnDirection, turnDirection != .tuned {
                        let ccw = PegTurnDirection.isCounterClockwise(string: string, direction: turnDirection)
                        PegRotationArc(counterClockwise: ccw, color: coachTint)
                            .frame(width: pegSize * 1.42, height: pegSize * 1.42)
                    }
                }

                ZStack(alignment: .topTrailing) {
                    Text(letter)
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .frame(width: pegSize, height: pegSize)
                        .foregroundStyle(textColor)
                        .background {
                            ZStack {
                                Circle().fill(lipColor).offset(y: 2.5)
                                Circle().fill(fillColor)
                                Circle().stroke(strokeColor, lineWidth: (isTuned || isSelected) ? 2 : 1.5)
                            }
                        }
                        .padding(.bottom, 2.5)
                        .scaleEffect(isSelected ? 1.08 : 1)

                    if isTuned && !isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(GuitarTheme.primary)
                            .background(GuitarTheme.surface, in: Circle())
                            .offset(x: 3, y: -3)
                    } else if isSelected && showPegCoach {
                        if let turnDirection, turnDirection != .tuned {
                            let ccw = PegTurnDirection.isCounterClockwise(string: string, direction: turnDirection)
                            Image(systemName: ccw ? "arrow.counterclockwise" : "arrow.clockwise")
                                .font(.system(size: 11, weight: .black))
                                .foregroundStyle(.white)
                                .frame(width: 20, height: 20)
                                .background(coachTint, in: Circle())
                                .overlay(Circle().stroke(.white, lineWidth: 1.5))
                                .offset(x: 5, y: -5)
                        } else if turnDirection == .tuned {
                            Image(systemName: "checkmark")
                                .font(.system(size: 10, weight: .black))
                                .foregroundStyle(.white)
                                .frame(width: 20, height: 20)
                                .background(GuitarTheme.primary, in: Circle())
                                .overlay(Circle().stroke(.white, lineWidth: 1.5))
                                .offset(x: 5, y: -5)
                        }
                    }
                }
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dây \(string), \(Pitch.name(midi))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func drawHeadstock(_ context: inout GraphicsContext, size: CGSize) {
        let w = size.width
        let h = size.height
        let cx = w / 2
        let nutY = h * 0.84
        let hw = instrument == .acoustic ? w * 0.33 : w * 0.37
        let nw = instrument == .acoustic ? w * 0.21 : w * 0.25

        // Machine-head shafts / classical tuner keys behind the headstock wood
        for row in 0..<3 {
            let y = h * Self.rowFractions[row]
            let leftPegX = cx - w * 0.39
            let rightPegX = cx + w * 0.39
            if instrument == .acoustic {
                drawShaft(&context, from: CGPoint(x: cx - hw * 0.28, y: y), to: CGPoint(x: leftPegX, y: y))
                drawShaft(&context, from: CGPoint(x: cx + hw * 0.28, y: y), to: CGPoint(x: rightPegX, y: y))
            } else {
                drawClassicalKey(&context, centerX: cx - hw * 0.56, innerX: cx - hw * 0.32, y: y)
                drawClassicalKey(&context, centerX: cx + hw * 0.56, innerX: cx + hw * 0.32, y: y)
            }
        }

        // Neck fretboard below nut
        let neckRect = CGRect(x: cx - nw / 2, y: nutY, width: nw, height: h - nutY)
        context.fill(Path(neckRect), with: .color(GuitarTheme.color(0x2B1A12)))
        var fretLine = Path()
        fretLine.move(to: CGPoint(x: cx - nw / 2, y: h * 0.93))
        fretLine.addLine(to: CGPoint(x: cx + nw / 2, y: h * 0.93))
        context.stroke(fretLine, with: .color(GuitarTheme.color(0xD8D4DC).opacity(0.65)), lineWidth: 2)

        // Headstock wood body
        let outline = headstockPath(cx: cx, h: h, nutY: nutY, hw: hw, nw: nw)
        let woodTop = instrument == .acoustic ? GuitarTheme.color(0x5A2E1A) : GuitarTheme.color(0x7A4A2A)
        let woodBottom = instrument == .acoustic ? GuitarTheme.color(0x3A1C10) : GuitarTheme.color(0x4E2C17)
        context.fill(
            outline,
            with: .linearGradient(
                Gradient(colors: [woodTop, woodBottom]),
                startPoint: CGPoint(x: cx, y: 0),
                endPoint: CGPoint(x: cx, y: nutY)
            )
        )
        context.stroke(outline, with: .color(GuitarTheme.mapleEdge.opacity(0.65)), lineWidth: 1.8)

        // Slots & rollers for classical, or posts for acoustic
        let slotW = hw * 0.16
        let slotTop = h * 0.14
        let slotHeight = h * 0.57
        if instrument == .classical {
            for sign in [-1.0, 1.0] {
                let slotX = cx + CGFloat(sign) * hw * 0.18
                let slotRect = CGRect(x: slotX - slotW / 2, y: slotTop, width: slotW, height: slotHeight)
                let slotPath = Path(roundedRect: slotRect, cornerRadius: slotW * 0.45)
                context.fill(slotPath, with: .color(GuitarTheme.background))
                context.stroke(slotPath, with: .color(.black.opacity(0.35)), lineWidth: 1)

                for row in 0..<3 {
                    let y = h * Self.rowFractions[row]
                    let rollerRect = CGRect(x: slotX - slotW * 0.62, y: y - 4, width: slotW * 1.24, height: 8)
                    context.fill(Path(roundedRect: rollerRect, cornerRadius: 4),
                                 with: .color(GuitarTheme.color(0xEDE6D8)))
                }
            }
        } else {
            for row in 0..<3 {
                let y = h * Self.rowFractions[row]
                for sign in [-1.0, 1.0] {
                    let px = cx + CGFloat(sign) * hw * 0.28
                    context.fill(Path(ellipseIn: CGRect(x: px - 6, y: y - 6, width: 12, height: 12)),
                                 with: .color(GuitarTheme.color(0x8C8E99)))
                    context.fill(Path(ellipseIn: CGRect(x: px - 4, y: y - 4, width: 8, height: 8)),
                                 with: .color(GuitarTheme.color(0xD8DAE3)))
                }
            }
        }

        // Nut
        let nutRect = CGRect(x: cx - nw / 2, y: nutY - 3, width: nw, height: 6)
        context.fill(Path(roundedRect: nutRect, cornerRadius: 2),
                     with: .color(GuitarTheme.color(0xF5EFE2)))

        // Logo
        context.draw(
            Text("SAKURA")
                .font(.system(size: 7.5, weight: .heavy, design: .rounded))
                .tracking(1.5)
                .foregroundStyle(.white.opacity(0.60)),
            at: CGPoint(x: cx, y: h * 0.77)
        )
        context.fill(
            Path(ellipseIn: CGRect(x: cx - 2, y: h * 0.77 - 10, width: 4, height: 4)),
            with: .color(GuitarTheme.pink)
        )

        // Strings from posts to nut and down neck
        let widths: [CGFloat] = [2.6, 2.2, 1.8, 1.5, 1.1, 0.9]
        for string in (1...6).reversed() {
            let idxFromSix = 6 - string
            let nutX = cx - nw * 0.4 + CGFloat(idxFromSix) * (nw * 0.8 / 5)
            let post = postPosition(for: string, cx: cx, h: h, hw: hw)
            var path = Path()
            path.move(to: post)
            path.addLine(to: CGPoint(x: nutX, y: nutY))
            path.addLine(to: CGPoint(x: nutX, y: h))

            let isSelected = selected == string
            let color: Color = if isSelected {
                GuitarTheme.mint
            } else if instrument == .acoustic {
                string >= 3 ? GuitarTheme.color(0xD9A55B) : GuitarTheme.color(0xE6E6EE)
            } else {
                string >= 4 ? GuitarTheme.color(0xC9C9D1) : GuitarTheme.color(0xF2EBDD)
            }

            if isSelected {
                context.stroke(path, with: .color(GuitarTheme.primary.opacity(0.45)), lineWidth: widths[idxFromSix] + 5)
            }
            context.stroke(path, with: .color(color), lineWidth: widths[idxFromSix])

            // String winding dot on post for classical
            if instrument == .classical {
                context.fill(Path(ellipseIn: CGRect(x: post.x - 3, y: post.y - 3, width: 6, height: 6)),
                             with: .color(color))
            }
        }
    }

    private func headstockPath(cx: CGFloat, h: CGFloat, nutY: CGFloat, hw: CGFloat, nw: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: cx - nw / 2, y: nutY))
        if instrument == .acoustic {
            p.addLine(to: CGPoint(x: cx - hw / 2, y: h * 0.14))
            p.addQuadCurve(to: CGPoint(x: cx - hw * 0.2, y: h * 0.06),
                           control: CGPoint(x: cx - hw / 2, y: h * 0.05))
            p.addQuadCurve(to: CGPoint(x: cx + hw * 0.2, y: h * 0.06),
                           control: CGPoint(x: cx, y: h * 0.10))
            p.addQuadCurve(to: CGPoint(x: cx + hw / 2, y: h * 0.14),
                           control: CGPoint(x: cx + hw / 2, y: h * 0.05))
            p.addLine(to: CGPoint(x: cx + nw / 2, y: nutY))
        } else {
            p.addLine(to: CGPoint(x: cx - hw / 2, y: h * 0.10))
            p.addQuadCurve(to: CGPoint(x: cx, y: h * 0.07),
                           control: CGPoint(x: cx - hw * 0.25, y: 0))
            p.addQuadCurve(to: CGPoint(x: cx + hw / 2, y: h * 0.10),
                           control: CGPoint(x: cx + hw * 0.25, y: 0))
            p.addLine(to: CGPoint(x: cx + nw / 2, y: nutY))
        }
        p.closeSubpath()
        return p
    }

    private func drawShaft(_ context: inout GraphicsContext, from start: CGPoint, to end: CGPoint) {
        var shaft = Path()
        shaft.move(to: start)
        shaft.addLine(to: end)
        context.stroke(shaft, with: .color(GuitarTheme.color(0xA4A6B3)), lineWidth: 5)
        context.stroke(shaft, with: .color(.white.opacity(0.35)), lineWidth: 1.5)
    }

    private func drawClassicalKey(_ context: inout GraphicsContext, centerX: CGFloat, innerX: CGFloat, y: CGFloat) {
        var stem = Path()
        stem.move(to: CGPoint(x: innerX, y: y))
        stem.addLine(to: CGPoint(x: centerX, y: y))
        context.stroke(stem, with: .color(GuitarTheme.color(0xC5B89E)), lineWidth: 4)

        let oval = CGRect(x: centerX - 11, y: y - 7, width: 22, height: 14)
        let ovalPath = Path(ellipseIn: oval)
        context.fill(ovalPath, with: .color(GuitarTheme.color(0xF2EAD8)))
        context.stroke(ovalPath, with: .color(.black.opacity(0.2)), lineWidth: 1)
    }

    private func postPosition(for string: Int, cx: CGFloat, h: CGFloat, hw: CGFloat) -> CGPoint {
        let offset = instrument == .acoustic ? hw * 0.28 : hw * 0.18
        if let row = Self.leftStrings.firstIndex(of: string) {
            return CGPoint(x: cx - offset, y: h * Self.rowFractions[row])
        }
        let row = Self.rightStrings.firstIndex(of: string) ?? 0
        return CGPoint(x: cx + offset, y: h * Self.rowFractions[row])
    }
}

private struct PegRotationArc: View {
    let counterClockwise: Bool
    let color: Color

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) * 0.46
            let startDeg: Double = counterClockwise ? -30 : -150
            let endDeg: Double = counterClockwise ? -225 : 45
            let steps = 28

            var arc = Path()
            for i in 0...steps {
                let t = Double(i) / Double(steps)
                let deg = startDeg + (endDeg - startDeg) * t
                let rad = deg * .pi / 180
                let pt = CGPoint(
                    x: center.x + radius * CGFloat(cos(rad)),
                    y: center.y + radius * CGFloat(sin(rad))
                )
                if i == 0 {
                    arc.move(to: pt)
                } else {
                    arc.addLine(to: pt)
                }
            }
            context.stroke(
                arc,
                with: .color(color),
                style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round)
            )

            let endRad = endDeg * .pi / 180
            let tip = CGPoint(
                x: center.x + radius * CGFloat(cos(endRad)),
                y: center.y + radius * CGFloat(sin(endRad))
            )
            // Tangent in screen (y-down) space: increasing angle is CW (+1), decreasing is CCW (-1)
            let dir: Double = counterClockwise ? -1 : 1
            let tangent = atan2(dir * cos(endRad), -dir * sin(endRad))
            let arrowLen: CGFloat = 7
            var head = Path()
            head.move(to: tip)
            head.addLine(to: CGPoint(
                x: tip.x - arrowLen * CGFloat(cos(tangent - 0.55)),
                y: tip.y - arrowLen * CGFloat(sin(tangent - 0.55))
            ))
            head.move(to: tip)
            head.addLine(to: CGPoint(
                x: tip.x - arrowLen * CGFloat(cos(tangent + 0.55)),
                y: tip.y - arrowLen * CGFloat(sin(tangent + 0.55))
            ))
            context.stroke(
                head,
                with: .color(color),
                style: StrokeStyle(lineWidth: 2.8, lineCap: .round, lineJoin: .round)
            )
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
