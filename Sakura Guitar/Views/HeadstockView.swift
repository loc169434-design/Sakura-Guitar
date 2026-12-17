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
    private static let rowFractions: [CGFloat] = [0.225, 0.43, 0.635]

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
                let metrics = HeadstockMetrics(size: size, instrument: instrument)

                ZStack {
                    Canvas { context, canvasSize in
                        let canvasMetrics = HeadstockMetrics(size: canvasSize, instrument: instrument)
                        drawHeadstock(&context, metrics: canvasMetrics)
                    }
                    .accessibilityHidden(true)

                    ForEach(0..<3, id: \.self) { row in
                        let y = size.height * Self.rowFractions[row]
                        pegButton(string: Self.leftStrings[row], pegSize: metrics.pegBadgeSize, pulsePhase: pulsePhase)
                            .position(x: cx - metrics.pegOffsetX, y: y)
                        pegButton(string: Self.rightStrings[row], pegSize: metrics.pegBadgeSize, pulsePhase: pulsePhase)
                            .position(x: cx + metrics.pegOffsetX, y: y)
                    }
                }
            }
        }
        .frame(maxWidth: 340)
        .aspectRatio(1.22, contentMode: .fit)
    }

    // MARK: - Interactive Peg Callout Badge (44pt min hit target, zero SF Symbols)

    @ViewBuilder
    private func pegButton(string: Int, pegSize: CGFloat = 46, pulsePhase: CGFloat = 0) -> some View {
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
        let subTextColor: Color = isSelected
            ? .white.opacity(0.86)
            : (isTuned ? GuitarTheme.mint.opacity(0.85) : GuitarTheme.inkSecondary)
        let strokeColor: Color = isSelected
            ? GuitarTheme.primaryDeep
            : (isTuned ? GuitarTheme.primary : GuitarTheme.border)
        let lipColor: Color = isSelected ? GuitarTheme.primaryDeep : GuitarTheme.lip

        Button {
            onSelect(string)
        } label: {
            ZStack {
                if isSelected && showPegCoach {
                    let ringScale = 1.22 + (1.44 - 1.22) * pulsePhase
                    let ringOpacity = Double(0.70 - (0.70 - 0.28) * pulsePhase)
                    Circle()
                        .stroke(coachTint.opacity(ringOpacity), lineWidth: 2.8)
                        .frame(width: pegSize * ringScale, height: pegSize * ringScale)

                    if let turnDirection, turnDirection != .tuned {
                        let ccw = PegTurnDirection.isCounterClockwise(string: string, direction: turnDirection)
                        PegRotationArc(counterClockwise: ccw, color: coachTint)
                            .frame(width: pegSize * 1.40, height: pegSize * 1.40)
                    }
                }

                ZStack(alignment: .topTrailing) {
                    VStack(spacing: -1) {
                        Text(letter)
                            .font(.system(pegSize >= 42 ? .headline : .subheadline, design: .rounded, weight: .heavy))
                            .foregroundStyle(textColor)
                        Text("D\(string)")
                            .font(.system(size: pegSize >= 42 ? 9.5 : 8.5, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(subTextColor)
                    }
                    .frame(width: pegSize, height: pegSize)
                    .background {
                        ZStack {
                            Circle().fill(lipColor).offset(y: 2.2)
                            Circle().fill(fillColor)
                            Circle().stroke(strokeColor, lineWidth: (isTuned || isSelected) ? 2 : 1.3)
                        }
                    }
                    .padding(.bottom, 2.2)
                    .scaleEffect(isSelected ? 1.07 : 1)

                    if isTuned && !isSelected {
                        ZStack {
                            Circle()
                                .fill(GuitarTheme.primary)
                            Circle()
                                .stroke(GuitarTheme.surface, lineWidth: 1.5)
                            SakuraIcon(.check, size: 10, color: .white)
                        }
                        .frame(width: 18, height: 18)
                        .offset(x: 3, y: -3)
                    } else if isSelected && showPegCoach {
                        if let turnDirection, turnDirection != .tuned {
                            let ccw = PegTurnDirection.isCounterClockwise(string: string, direction: turnDirection)
                            ZStack {
                                Circle()
                                    .fill(coachTint)
                                Circle()
                                    .stroke(.white, lineWidth: 1.5)
                                SakuraIcon(ccw ? .rotateCcw : .rotateCw, size: 11, color: .white)
                            }
                            .frame(width: 20, height: 20)
                            .offset(x: 5, y: -5)
                        } else if turnDirection == .tuned {
                            ZStack {
                                Circle()
                                    .fill(GuitarTheme.primary)
                                Circle()
                                    .stroke(.white, lineWidth: 1.5)
                                SakuraIcon(.check, size: 11, color: .white)
                            }
                            .frame(width: 20, height: 20)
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

    // MARK: - Aspect-Locked Luthier Geometry Metrics

    private struct HeadstockMetrics {
        let size: CGSize
        let instrument: GuitarInstrument
        let cx: CGFloat
        let h: CGFloat
        let nutY: CGFloat
        let waistTopY: CGFloat
        let shoulderY: CGFloat
        let headHalfW: CGFloat
        let topHalfW: CGFloat
        let nutHalfW: CGFloat
        let pegBadgeSize: CGFloat
        let pegOffsetX: CGFloat

        init(size: CGSize, instrument: GuitarInstrument) {
            self.size = size
            self.instrument = instrument
            let w = max(1, size.width)
            let h = max(1, size.height)
            self.cx = w * 0.5
            self.h = h
            self.nutY = h * 0.835
            self.waistTopY = h * 0.725
            self.shoulderY = h * (instrument == .acoustic ? 0.125 : 0.115)

            // Aspect-locked headstock width so wide containers never stretch the silhouette
            let halfW = min(
                w * (instrument == .acoustic ? 0.158 : 0.170),
                h * (instrument == .acoustic ? 0.198 : 0.212)
            )
            self.headHalfW = halfW
            self.topHalfW = halfW * (instrument == .acoustic ? 1.04 : 0.97)
            self.nutHalfW = halfW * (instrument == .acoustic ? 0.62 : 0.68)
            self.pegBadgeSize = min(46, max(36, h * 0.172))
            self.pegOffsetX = min(w * 0.392, halfW * 2.46)
        }

        func flankHalfWidth(atY y: CGFloat) -> CGFloat {
            let span = max(1, waistTopY - shoulderY)
            let t = min(1, max(0, (waistTopY - y) / span))
            return headHalfW + (topHalfW - headHalfW) * t
        }

        func nutStringX(forString string: Int) -> CGFloat {
            let idxFromSix = CGFloat(6 - string) // 0 for D6 .. 5 for D1
            let spread = nutHalfW * 0.79
            return cx - spread + idxFromSix * (spread * 2.0 / 5.0)
        }
    }

    // MARK: - Master Canvas Render Pipeline

    private func drawHeadstock(_ context: inout GraphicsContext, metrics m: HeadstockMetrics) {
        // 1. Classical engraved brass side plates OR Acoustic outer machine heads (drawn beneath wood overhang)
        if instrument == .classical {
            drawClassicalSidePlates(&context, metrics: m)
        }
        for row in 0..<3 {
            let y = m.h * Self.rowFractions[row]
            let leftString = Self.leftStrings[row]
            let rightString = Self.rightStrings[row]
            if instrument == .acoustic {
                drawAcousticTuningMachine(&context, metrics: m, y: y, sign: -1, isSelected: selected == leftString)
                drawAcousticTuningMachine(&context, metrics: m, y: y, sign: 1, isSelected: selected == rightString)
            } else {
                drawClassicalTuningPaddle(&context, metrics: m, y: y, sign: -1, isSelected: selected == leftString)
                drawClassicalTuningPaddle(&context, metrics: m, y: y, sign: 1, isSelected: selected == rightString)
            }
        }

        // 2. Rosewood / Ebony Neck Fretboard below Nut + 1st Nickel Fret + Mother-of-Pearl Inlay Dot
        drawNeckFretboard(&context, metrics: m)

        // 3. Sculpted Headstock Wood Body with Drop Shadow, 3-Stop Rich Wood Gradient, Clipped Grain & Maple Purfling
        let outline = headstockPath(metrics: m)
        context.drawLayer { shadowLayer in
            shadowLayer.addFilter(.shadow(color: .black.opacity(0.22), radius: 7, x: 0, y: 4))
            shadowLayer.fill(outline, with: .color(GuitarTheme.color(0x23120B)))
        }

        let woodStops: [Gradient.Stop] = if instrument == .acoustic {
            [
                .init(color: GuitarTheme.color(0x6D3820), location: 0.0),
                .init(color: GuitarTheme.color(0x4B2414), location: 0.52),
                .init(color: GuitarTheme.color(0x2F160C), location: 1.0)
            ]
        } else {
            [
                .init(color: GuitarTheme.color(0x8E5630), location: 0.0),
                .init(color: GuitarTheme.color(0x6A3C1F), location: 0.54),
                .init(color: GuitarTheme.color(0x472613), location: 1.0)
            ]
        }
        context.fill(
            outline,
            with: .linearGradient(
                Gradient(stops: woodStops),
                startPoint: CGPoint(x: m.cx - m.headHalfW * 0.3, y: m.h * 0.04),
                endPoint: CGPoint(x: m.cx + m.headHalfW * 0.25, y: m.nutY)
            )
        )

        drawClippedWoodGrain(&context, outline: outline, metrics: m)

        // Warm maple purfling bevel + crisp dark outer contour
        context.stroke(outline, with: .color(GuitarTheme.color(0x1E0F09).opacity(0.55)), lineWidth: 2.4)
        context.stroke(outline, with: .color(GuitarTheme.mapleEdge.opacity(0.80)), lineWidth: 1.4)

        // 4. Sakura Luthier Crown Inlay
        drawSakuraInlay(&context, metrics: m)

        // 5. Face Hardware: Classical Twin Recessed Slots + Rollers OR Acoustic Hex Bushings + Split Capstan Posts
        if instrument == .classical {
            drawClassicalSlotsAndRollers(&context, metrics: m)
        } else {
            drawAcousticFacePosts(&context, metrics: m)
        }

        // 6. Grooved Ivory Bone Nut with 6 Precision String Notches
        drawGroovedBoneNut(&context, metrics: m)

        // 7. Tangential Wound & Plain Strings + Coiled Post/Roller Windings
        drawStringsAndCoils(&context, metrics: m)
    }

    // MARK: - Sculpted Headstock Outline (S-Curve Waist + Dreadnought/Taylor vs Spanish Double-Arch Crown)

    private func headstockPath(metrics m: HeadstockMetrics) -> Path {
        var p = Path()
        let leftNut = CGPoint(x: m.cx - m.nutHalfW, y: m.nutY)
        let rightNut = CGPoint(x: m.cx + m.nutHalfW, y: m.nutY)
        let leftBout = CGPoint(x: m.cx - m.headHalfW, y: m.waistTopY)
        let rightBout = CGPoint(x: m.cx + m.headHalfW, y: m.waistTopY)
        let leftShoulder = CGPoint(x: m.cx - m.topHalfW, y: m.shoulderY)
        let rightShoulder = CGPoint(x: m.cx + m.topHalfW, y: m.shoulderY)

        let waistSpan = m.nutY - m.waistTopY
        p.move(to: leftNut)

        // Left graceful S-curve waist flare
        p.addCurve(
            to: leftBout,
            control1: CGPoint(x: m.cx - m.nutHalfW * 0.96, y: m.nutY - waistSpan * 0.48),
            control2: CGPoint(x: m.cx - m.headHalfW * 1.02, y: m.waistTopY + waistSpan * 0.36)
        )
        p.addLine(to: leftShoulder)

        if instrument == .acoustic {
            // Dreadnought / Taylor sculpted open-book crown crest
            let leftPeak = CGPoint(x: m.cx - m.topHalfW * 0.54, y: m.h * 0.052)
            let centerDip = CGPoint(x: m.cx, y: m.h * 0.076)
            let rightPeak = CGPoint(x: m.cx + m.topHalfW * 0.54, y: m.h * 0.052)

            p.addQuadCurve(
                to: leftPeak,
                control: CGPoint(x: m.cx - m.topHalfW * 0.98, y: m.h * 0.056)
            )
            p.addQuadCurve(
                to: centerDip,
                control: CGPoint(x: m.cx - m.topHalfW * 0.22, y: m.h * 0.076)
            )
            p.addQuadCurve(
                to: rightPeak,
                control: CGPoint(x: m.cx + m.topHalfW * 0.22, y: m.h * 0.076)
            )
            p.addQuadCurve(
                to: rightShoulder,
                control: CGPoint(x: m.cx + m.topHalfW * 0.98, y: m.h * 0.056)
            )
        } else {
            // Spanish Torres/Ramirez double-arch classical crown with central cleft
            let leftArchPeak = CGPoint(x: m.cx - m.topHalfW * 0.44, y: m.h * 0.044)
            let centerCleft = CGPoint(x: m.cx, y: m.h * 0.082)
            let rightArchPeak = CGPoint(x: m.cx + m.topHalfW * 0.44, y: m.h * 0.044)

            p.addQuadCurve(
                to: leftArchPeak,
                control: CGPoint(x: m.cx - m.topHalfW * 0.95, y: m.h * 0.045)
            )
            p.addQuadCurve(
                to: centerCleft,
                control: CGPoint(x: m.cx - m.topHalfW * 0.12, y: m.h * 0.048)
            )
            p.addQuadCurve(
                to: rightArchPeak,
                control: CGPoint(x: m.cx + m.topHalfW * 0.12, y: m.h * 0.048)
            )
            p.addQuadCurve(
                to: rightShoulder,
                control: CGPoint(x: m.cx + m.topHalfW * 0.95, y: m.h * 0.045)
            )
        }

        p.addLine(to: rightBout)

        // Right symmetric S-curve waist returning to Bone Nut
        p.addCurve(
            to: rightNut,
            control1: CGPoint(x: m.cx + m.headHalfW * 1.02, y: m.waistTopY + waistSpan * 0.36),
            control2: CGPoint(x: m.cx + m.nutHalfW * 0.96, y: m.nutY - waistSpan * 0.48)
        )
        p.closeSubpath()
        return p
    }

    // MARK: - Clipped Wood Grain, Neck Fretboard, Sakura Inlay & Grooved Bone Nut

    private func drawClippedWoodGrain(_ context: inout GraphicsContext, outline: Path, metrics m: HeadstockMetrics) {
        var grainLayer = context
        grainLayer.clip(to: outline)

        // Subtle bookmatched center luthiery seam
        var centerSeam = Path()
        centerSeam.move(to: CGPoint(x: m.cx, y: m.h * 0.04))
        centerSeam.addLine(to: CGPoint(x: m.cx, y: m.nutY))
        grainLayer.stroke(centerSeam, with: .color(.black.opacity(0.16)), lineWidth: 0.8)

        let grainOffsets: [CGFloat] = [-0.84, -0.68, -0.52, -0.36, -0.20, -0.09, 0.09, 0.20, 0.36, 0.52, 0.68, 0.84]
        for (idx, frac) in grainOffsets.enumerated() {
            let baseX = m.cx + frac * m.topHalfW
            let bow = (idx.isMultiple(of: 2) ? 1.0 : -1.0) * m.headHalfW * 0.045
            var fiber = Path()
            fiber.move(to: CGPoint(x: baseX, y: m.h * 0.03))
            fiber.addCurve(
                to: CGPoint(x: baseX + frac * m.headHalfW * 0.05, y: m.nutY),
                control1: CGPoint(x: baseX + bow, y: m.h * 0.30),
                control2: CGPoint(x: baseX - bow, y: m.h * 0.62)
            )
            let strokeColor: Color = idx.isMultiple(of: 3)
                ? GuitarTheme.mapleEdge.opacity(0.11)
                : .black.opacity(0.13)
            grainLayer.stroke(fiber, with: .color(strokeColor), lineWidth: idx.isMultiple(of: 2) ? 0.95 : 0.7)
        }
    }

    private func drawNeckFretboard(_ context: inout GraphicsContext, metrics m: HeadstockMetrics) {
        let bottomHalfW = m.nutHalfW * 1.06
        var neck = Path()
        neck.move(to: CGPoint(x: m.cx - m.nutHalfW, y: m.nutY))
        neck.addLine(to: CGPoint(x: m.cx + m.nutHalfW, y: m.nutY))
        neck.addLine(to: CGPoint(x: m.cx + bottomHalfW, y: m.h))
        neck.addLine(to: CGPoint(x: m.cx - bottomHalfW, y: m.h))
        neck.closeSubpath()

        context.fill(
            neck,
            with: .linearGradient(
                Gradient(colors: [GuitarTheme.color(0x2D1B13), GuitarTheme.color(0x1B100B)]),
                startPoint: CGPoint(x: m.cx, y: m.nutY),
                endPoint: CGPoint(x: m.cx, y: m.h)
            )
        )

        // Warm maple neck binding along left & right edges
        var leftBind = Path()
        leftBind.move(to: CGPoint(x: m.cx - m.nutHalfW, y: m.nutY))
        leftBind.addLine(to: CGPoint(x: m.cx - bottomHalfW, y: m.h))
        var rightBind = Path()
        rightBind.move(to: CGPoint(x: m.cx + m.nutHalfW, y: m.nutY))
        rightBind.addLine(to: CGPoint(x: m.cx + bottomHalfW, y: m.h))
        context.stroke(leftBind, with: .color(GuitarTheme.mapleEdge.opacity(0.65)), lineWidth: 1.3)
        context.stroke(rightBind, with: .color(GuitarTheme.mapleEdge.opacity(0.65)), lineWidth: 1.3)

        // 1st Nickel-Silver Fret Wire
        let fretY = m.h * 0.922
        let fretT = (fretY - m.nutY) / max(1, m.h - m.nutY)
        let fretHalfW = m.nutHalfW + (bottomHalfW - m.nutHalfW) * fretT
        var fretShadow = Path()
        fretShadow.move(to: CGPoint(x: m.cx - fretHalfW + 1, y: fretY + 1.2))
        fretShadow.addLine(to: CGPoint(x: m.cx + fretHalfW - 1, y: fretY + 1.2))
        context.stroke(fretShadow, with: .color(.black.opacity(0.45)), lineWidth: 2.0)

        var fretCrown = Path()
        fretCrown.move(to: CGPoint(x: m.cx - fretHalfW + 1, y: fretY))
        fretCrown.addLine(to: CGPoint(x: m.cx + fretHalfW - 1, y: fretY))
        context.stroke(fretCrown, with: .color(GuitarTheme.color(0xE2E8F0).opacity(0.88)), lineWidth: 2.2)

        // Mother-of-Pearl Fretboard Inlay Dot
        let dotRadius = max(2.4, m.nutHalfW * 0.085)
        let dotY = (fretY + m.h) * 0.505
        let dotRect = CGRect(x: m.cx - dotRadius, y: dotY - dotRadius, width: dotRadius * 2, height: dotRadius * 2)
        context.fill(
            Path(ellipseIn: dotRect),
            with: .radialGradient(
                Gradient(colors: [GuitarTheme.color(0xFFFFFF), GuitarTheme.color(0xE5DFD3), GuitarTheme.color(0xB8B2A6)]),
                center: CGPoint(x: m.cx - dotRadius * 0.3, y: dotY - dotRadius * 0.3),
                startRadius: 0,
                endRadius: dotRadius * 1.2
            )
        )
    }

    private func drawSakuraInlay(_ context: inout GraphicsContext, metrics m: HeadstockMetrics) {
        let blossomY = instrument == .acoustic ? m.h * 0.118 : m.h * 0.112
        let petalDist = max(2.3, m.headHalfW * 0.055)
        let petalR = max(1.6, m.headHalfW * 0.038)

        for i in 0..<5 {
            let angle = (Double(i) * 72.0 - 90.0) * .pi / 180.0
            let px = m.cx + CGFloat(cos(angle)) * petalDist
            let py = blossomY + CGFloat(sin(angle)) * petalDist
            let rect = CGRect(x: px - petalR, y: py - petalR, width: petalR * 2, height: petalR * 2)
            context.fill(Path(ellipseIn: rect), with: .color(GuitarTheme.color(0xFCE7F3).opacity(0.88)))
        }
        context.fill(
            Path(ellipseIn: CGRect(x: m.cx - 1.2, y: blossomY - 1.2, width: 2.4, height: 2.4)),
            with: .color(GuitarTheme.mapleEdge)
        )

        let labelY = m.h * 0.768
        context.draw(
            Text("SAKURA")
                .font(.system(size: max(6.5, min(8.0, m.headHalfW * 0.145)), weight: .heavy, design: .rounded))
                .tracking(1.4)
                .foregroundStyle(GuitarTheme.color(0xF5EFE2).opacity(0.68)),
            at: CGPoint(x: m.cx, y: labelY)
        )
    }

    private func drawGroovedBoneNut(_ context: inout GraphicsContext, metrics m: HeadstockMetrics) {
        let nutH: CGFloat = max(5.5, m.h * 0.026)
        let nutRect = CGRect(x: m.cx - m.nutHalfW, y: m.nutY - nutH * 0.5, width: m.nutHalfW * 2, height: nutH)
        let nutPath = Path(roundedRect: nutRect, cornerRadius: 2.2)

        // Subtle shadow onto fretboard
        let shadowRect = nutRect.offsetBy(dx: 0, dy: 1.6)
        context.fill(Path(roundedRect: shadowRect, cornerRadius: 2.2), with: .color(.black.opacity(0.38)))

        // Carved ivory bone gradient
        context.fill(
            nutPath,
            with: .linearGradient(
                Gradient(colors: [GuitarTheme.color(0xFCF9F2), GuitarTheme.color(0xEFE7D6), GuitarTheme.color(0xD8CCB4)]),
                startPoint: CGPoint(x: m.cx, y: nutRect.minY),
                endPoint: CGPoint(x: m.cx, y: nutRect.maxY)
            )
        )
        context.stroke(nutPath, with: .color(GuitarTheme.color(0x8C7A5B).opacity(0.55)), lineWidth: 0.8)

        // 6 precision string notches cut into the bone nut
        for string in 1...6 {
            let nx = m.nutStringX(forString: string)
            let slotW: CGFloat = string >= 4 ? 1.8 : 1.2
            let notchRect = CGRect(x: nx - slotW * 0.5, y: nutRect.minY + 0.5, width: slotW, height: nutH - 1.0)
            context.fill(Path(roundedRect: notchRect, cornerRadius: slotW * 0.4), with: .color(GuitarTheme.color(0x5C4934).opacity(0.68)))
        }
    }

    // MARK: - Acoustic Hardware (Stepped Collar, Tapered Shaft, Sculpted Tulip Key, Hex Washer & Split Capstan Post)

    private func drawAcousticTuningMachine(
        _ context: inout GraphicsContext,
        metrics m: HeadstockMetrics,
        y: CGFloat,
        sign: CGFloat,
        isSelected: Bool
    ) {
        let flankX = m.cx + sign * m.flankHalfWidth(atY: y)
        let collarOuterX = flankX + sign * (m.headHalfW * 0.11)
        let shaftEndX = flankX + sign * (m.headHalfW * 0.31)
        let keyInnerX = shaftEndX
        let keyOuterX = flankX + sign * (m.headHalfW * 0.72)

        // Subtle leader hairline to interactive callout badge
        let badgeInnerEdgeX = m.cx + sign * (m.pegOffsetX - m.pegBadgeSize * 0.52)
        if abs(badgeInnerEdgeX - m.cx) > abs(keyOuterX - m.cx) + 3 {
            var leader = Path()
            leader.move(to: CGPoint(x: keyOuterX + sign * 2, y: y))
            leader.addLine(to: CGPoint(x: badgeInnerEdgeX - sign * 2, y: y))
            context.stroke(
                leader,
                with: .color(isSelected ? GuitarTheme.primary.opacity(0.55) : GuitarTheme.border),
                style: StrokeStyle(lineWidth: isSelected ? 1.4 : 1.0, dash: [2.5, 2.5])
            )
        }

        // Tapered chrome spindle shaft
        let shaftHalfH0: CGFloat = 2.6
        let shaftHalfH1: CGFloat = 1.8
        var shaft = Path()
        shaft.move(to: CGPoint(x: collarOuterX, y: y - shaftHalfH0))
        shaft.addLine(to: CGPoint(x: shaftEndX, y: y - shaftHalfH1))
        shaft.addLine(to: CGPoint(x: shaftEndX, y: y + shaftHalfH1))
        shaft.addLine(to: CGPoint(x: collarOuterX, y: y + shaftHalfH0))
        shaft.closeSubpath()
        context.fill(
            shaft,
            with: .linearGradient(
                Gradient(colors: [GuitarTheme.color(0x94A3B8), GuitarTheme.color(0xF8FAFC), GuitarTheme.color(0x64748B)]),
                startPoint: CGPoint(x: collarOuterX, y: y - shaftHalfH0),
                endPoint: CGPoint(x: collarOuterX, y: y + shaftHalfH0)
            )
        )

        // Stepped chrome gear collar flush on outer headstock flank
        let tier1H = max(9, m.h * 0.044)
        let tier1Rect = CGRect(
            x: min(flankX - sign * 2, collarOuterX),
            y: y - tier1H * 0.5,
            width: abs(collarOuterX - (flankX - sign * 2)),
            height: tier1H
        )
        let tier2H = tier1H * 0.66
        let tier2End = collarOuterX + sign * 2.6
        let tier2Rect = CGRect(
            x: min(collarOuterX, tier2End),
            y: y - tier2H * 0.5,
            width: abs(tier2End - collarOuterX),
            height: tier2H
        )
        let chromeGrad = Gradient(colors: [GuitarTheme.color(0xE2E8F0), GuitarTheme.color(0xFFFFFF), GuitarTheme.color(0x64748B)])
        context.fill(
            Path(roundedRect: tier1Rect, cornerRadius: 1.8),
            with: .linearGradient(chromeGrad, startPoint: CGPoint(x: flankX, y: tier1Rect.minY), endPoint: CGPoint(x: flankX, y: tier1Rect.maxY))
        )
        context.stroke(Path(roundedRect: tier1Rect, cornerRadius: 1.8), with: .color(.black.opacity(0.28)), lineWidth: 0.7)
        context.fill(
            Path(roundedRect: tier2Rect, cornerRadius: 1.2),
            with: .linearGradient(chromeGrad, startPoint: CGPoint(x: collarOuterX, y: tier2Rect.minY), endPoint: CGPoint(x: collarOuterX, y: tier2Rect.maxY))
        )

        // Sculpted Grover/Schaller Tulip / Kidney Tuning Key (curved metallic Path)
        let keyW = abs(keyOuterX - keyInnerX)
        let halfH = max(10.5, m.h * 0.052)
        let neckHalfH = halfH * 0.34
        let midX = keyInnerX + sign * (keyW * 0.56)

        var tulip = Path()
        tulip.move(to: CGPoint(x: keyInnerX, y: y - neckHalfH))
        tulip.addCurve(
            to: CGPoint(x: midX, y: y - halfH),
            control1: CGPoint(x: keyInnerX + sign * (keyW * 0.22), y: y - neckHalfH * 1.15),
            control2: CGPoint(x: keyInnerX + sign * (keyW * 0.26), y: y - halfH)
        )
        tulip.addCurve(
            to: CGPoint(x: keyOuterX, y: y),
            control1: CGPoint(x: keyInnerX + sign * (keyW * 0.90), y: y - halfH),
            control2: CGPoint(x: keyOuterX + sign * (keyW * 0.06), y: y - halfH * 0.42)
        )
        tulip.addCurve(
            to: CGPoint(x: midX, y: y + halfH),
            control1: CGPoint(x: keyOuterX + sign * (keyW * 0.06), y: y + halfH * 0.42),
            control2: CGPoint(x: keyInnerX + sign * (keyW * 0.90), y: y + halfH)
        )
        tulip.addCurve(
            to: CGPoint(x: keyInnerX, y: y + neckHalfH),
            control1: CGPoint(x: keyInnerX + sign * (keyW * 0.26), y: y + halfH),
            control2: CGPoint(x: keyInnerX + sign * (keyW * 0.22), y: y + neckHalfH * 1.15)
        )
        tulip.closeSubpath()

        let keyGradient = Gradient(stops: [
            .init(color: isSelected ? GuitarTheme.mintSoft : GuitarTheme.color(0xF8FAFC), location: 0.0),
            .init(color: isSelected ? GuitarTheme.color(0x86EFAC) : GuitarTheme.color(0xCBD5E1), location: 0.50),
            .init(color: isSelected ? GuitarTheme.primary : GuitarTheme.color(0x64748B), location: 1.0)
        ])
        context.fill(
            tulip,
            with: .linearGradient(
                keyGradient,
                startPoint: CGPoint(x: midX, y: y - halfH),
                endPoint: CGPoint(x: midX, y: y + halfH)
            )
        )
        context.stroke(
            tulip,
            with: .color(isSelected ? GuitarTheme.primaryDeep : GuitarTheme.color(0x475569).opacity(0.75)),
            lineWidth: isSelected ? 1.3 : 0.9
        )
    }

    private func acousticPostCenter(for string: Int, metrics m: HeadstockMetrics) -> CGPoint {
        let postOffset = m.headHalfW * 0.55
        if let row = Self.leftStrings.firstIndex(of: string) {
            return CGPoint(x: m.cx - postOffset, y: m.h * Self.rowFractions[row])
        }
        let row = Self.rightStrings.firstIndex(of: string) ?? 0
        return CGPoint(x: m.cx + postOffset, y: m.h * Self.rowFractions[row])
    }

    private func drawAcousticFacePosts(_ context: inout GraphicsContext, metrics m: HeadstockMetrics) {
        let hexRadius = max(6.2, m.headHalfW * 0.135)
        let postRadius = hexRadius * 0.52

        for string in 1...6 {
            let center = acousticPostCenter(for: string, metrics: m)
            let isSelected = selected == string
            let coilColor: Color = if isSelected {
                GuitarTheme.mint
            } else {
                string >= 3 ? GuitarTheme.color(0xD9A55B) : GuitarTheme.color(0xE2E8F0)
            }

            // 6-sided Hexagonal Chrome Washer Bushing
            var hex = Path()
            for v in 0..<6 {
                let angle = (Double(v) * 60.0 - 30.0) * .pi / 180.0
                let pt = CGPoint(
                    x: center.x + CGFloat(cos(angle)) * hexRadius,
                    y: center.y + CGFloat(sin(angle)) * hexRadius
                )
                if v == 0 { hex.move(to: pt) } else { hex.addLine(to: pt) }
            }
            hex.closeSubpath()

            context.fill(
                hex,
                with: .linearGradient(
                    Gradient(colors: [GuitarTheme.color(0xE2E8F0), GuitarTheme.color(0x94A3B8), GuitarTheme.color(0x64748B)]),
                    startPoint: CGPoint(x: center.x - hexRadius, y: center.y - hexRadius),
                    endPoint: CGPoint(x: center.x + hexRadius, y: center.y + hexRadius)
                )
            )
            context.stroke(hex, with: .color(.black.opacity(0.45)), lineWidth: 0.85)

            // Coiled bronze / silver string winding ring around capstan post
            let coilOuterR = postRadius + 2.1
            let coilRect = CGRect(x: center.x - coilOuterR, y: center.y - coilOuterR, width: coilOuterR * 2, height: coilOuterR * 2)
            context.stroke(Path(ellipseIn: coilRect), with: .color(coilColor), lineWidth: 2.0)
            let innerCoilR = postRadius + 0.9
            let innerCoilRect = CGRect(x: center.x - innerCoilR, y: center.y - innerCoilR, width: innerCoilR * 2, height: innerCoilR * 2)
            context.stroke(Path(ellipseIn: innerCoilRect), with: .color(.black.opacity(0.28)), lineWidth: 0.65)

            // Split Capstan Post top + dark split-slot groove
            let postRect = CGRect(x: center.x - postRadius, y: center.y - postRadius, width: postRadius * 2, height: postRadius * 2)
            context.fill(
                Path(ellipseIn: postRect),
                with: .radialGradient(
                    Gradient(colors: [GuitarTheme.color(0xFFFFFF), GuitarTheme.color(0xCBD5E1)]),
                    center: CGPoint(x: center.x - postRadius * 0.25, y: center.y - postRadius * 0.25),
                    startRadius: 0,
                    endRadius: postRadius * 1.15
                )
            )
            var splitSlot = Path()
            let angle: Double = string >= 4 ? -0.45 : 0.45
            splitSlot.move(to: CGPoint(x: center.x - CGFloat(cos(angle)) * postRadius * 0.82, y: center.y - CGFloat(sin(angle)) * postRadius * 0.82))
            splitSlot.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle)) * postRadius * 0.82, y: center.y + CGFloat(sin(angle)) * postRadius * 0.82))
            context.stroke(splitSlot, with: .color(GuitarTheme.color(0x334155)), lineWidth: 1.1)
        }
    }

    // MARK: - Classical Hardware (Engraved Brass Side Plates, Sculpted Oval Pearloid Paddles, Deep Recessed Twin Slots & Pearloid Rollers)

    private func drawClassicalSidePlates(_ context: inout GraphicsContext, metrics m: HeadstockMetrics) {
        let topY = m.h * (Self.rowFractions[0] - 0.055)
        let botY = m.h * (Self.rowFractions[2] + 0.055)
        let plateThick = max(4.2, m.headHalfW * 0.095)

        for sign: CGFloat in [-1, 1] {
            var plate = Path()
            let xTopIn = m.cx + sign * (m.flankHalfWidth(atY: topY) - 1.5)
            let xBotIn = m.cx + sign * (m.flankHalfWidth(atY: botY) - 1.5)
            let xTopOut = xTopIn + sign * plateThick
            let xBotOut = xBotIn + sign * plateThick

            plate.move(to: CGPoint(x: xTopIn, y: topY))
            plate.addQuadCurve(
                to: CGPoint(x: xTopOut, y: topY + 5),
                control: CGPoint(x: xTopOut, y: topY)
            )
            plate.addLine(to: CGPoint(x: xBotOut, y: botY - 5))
            plate.addQuadCurve(
                to: CGPoint(x: xBotIn, y: botY),
                control: CGPoint(x: xBotOut, y: botY)
            )
            plate.closeSubpath()

            context.fill(
                plate,
                with: .linearGradient(
                    Gradient(colors: [GuitarTheme.color(0xFEF08A), GuitarTheme.color(0xD97706), GuitarTheme.color(0x92400E)]),
                    startPoint: CGPoint(x: xTopIn, y: topY),
                    endPoint: CGPoint(x: xBotOut, y: botY)
                )
            )
            context.stroke(plate, with: .color(GuitarTheme.color(0x78350F).opacity(0.65)), lineWidth: 0.8)

            // Engraved brass filigree ticks & mounting screws between rollers
            for tickFrac in [0.185, 0.328, 0.532, 0.675] {
                let ty = m.h * CGFloat(tickFrac)
                let tx = m.cx + sign * (m.flankHalfWidth(atY: ty) + plateThick * 0.36)
                let screwRect = CGRect(x: tx - 1.2, y: ty - 1.2, width: 2.4, height: 2.4)
                context.fill(Path(ellipseIn: screwRect), with: .color(GuitarTheme.color(0x78350F)))
            }
        }
    }

    private func drawClassicalTuningPaddle(
        _ context: inout GraphicsContext,
        metrics m: HeadstockMetrics,
        y: CGFloat,
        sign: CGFloat,
        isSelected: Bool
    ) {
        let flankX = m.cx + sign * m.flankHalfWidth(atY: y)
        let plateOuterX = flankX + sign * max(4.0, m.headHalfW * 0.085)
        let shaftEndX = plateOuterX + sign * (m.headHalfW * 0.22)
        let paddleOuterX = plateOuterX + sign * (m.headHalfW * 0.64)

        // Subtle leader hairline to interactive callout badge
        let badgeInnerEdgeX = m.cx + sign * (m.pegOffsetX - m.pegBadgeSize * 0.52)
        if abs(badgeInnerEdgeX - m.cx) > abs(paddleOuterX - m.cx) + 3 {
            var leader = Path()
            leader.move(to: CGPoint(x: paddleOuterX + sign * 2, y: y))
            leader.addLine(to: CGPoint(x: badgeInnerEdgeX - sign * 2, y: y))
            context.stroke(
                leader,
                with: .color(isSelected ? GuitarTheme.primary.opacity(0.55) : GuitarTheme.border),
                style: StrokeStyle(lineWidth: isSelected ? 1.4 : 1.0, dash: [2.5, 2.5])
            )
        }

        // Brass worm-gear collar & tapered brass stem
        var stem = Path()
        stem.move(to: CGPoint(x: plateOuterX, y: y))
        stem.addLine(to: CGPoint(x: shaftEndX, y: y))
        context.stroke(stem, with: .color(GuitarTheme.color(0xD97706)), lineWidth: 4.2)
        context.stroke(stem, with: .color(GuitarTheme.color(0xFEF08A).opacity(0.8)), lineWidth: 1.4)

        // Sculpted Oval Ivory Pearloid Paddle
        let paddleW = abs(paddleOuterX - shaftEndX)
        let paddleH = max(18, m.h * 0.092)
        let minX = min(shaftEndX, paddleOuterX)
        let paddleRect = CGRect(x: minX, y: y - paddleH * 0.5, width: paddleW, height: paddleH)
        let paddlePath = Path(roundedRect: paddleRect, cornerRadius: paddleW * 0.46)

        let pearlStops: [Gradient.Stop] = isSelected
            ? [
                .init(color: GuitarTheme.mintSoft, location: 0.0),
                .init(color: GuitarTheme.color(0xA7F3D0), location: 0.55),
                .init(color: GuitarTheme.primary, location: 1.0)
            ]
            : [
                .init(color: GuitarTheme.color(0xFFFDF9), location: 0.0),
                .init(color: GuitarTheme.color(0xF3ECE0), location: 0.55),
                .init(color: GuitarTheme.color(0xD6C8B0), location: 1.0)
            ]
        context.fill(
            paddlePath,
            with: .linearGradient(
                Gradient(stops: pearlStops),
                startPoint: CGPoint(x: paddleRect.midX, y: paddleRect.minY),
                endPoint: CGPoint(x: paddleRect.midX, y: paddleRect.maxY)
            )
        )
        context.stroke(
            paddlePath,
            with: .color(isSelected ? GuitarTheme.primaryDeep : GuitarTheme.color(0x8C7A5B).opacity(0.65)),
            lineWidth: isSelected ? 1.3 : 0.9
        )

        // Subtle pearloid luster sheen ellipse
        let sheenRect = paddleRect.insetBy(dx: paddleW * 0.24, dy: paddleH * 0.24).offsetBy(dx: 0, dy: -paddleH * 0.08)
        if sheenRect.width > 1 && sheenRect.height > 1 {
            context.fill(Path(ellipseIn: sheenRect), with: .color(.white.opacity(0.45)))
        }
    }

    private func classicalSlotRect(sign: CGFloat, metrics m: HeadstockMetrics) -> CGRect {
        let slotW = m.headHalfW * 0.34
        let slotCenterX = m.cx + sign * (m.headHalfW * 0.44)
        let slotTop = m.h * 0.148
        let slotBottom = m.h * 0.708
        return CGRect(x: slotCenterX - slotW * 0.5, y: slotTop, width: slotW, height: slotBottom - slotTop)
    }

    private func classicalRollerAttachPoint(for string: Int, metrics m: HeadstockMetrics) -> CGPoint {
        if let row = Self.leftStrings.firstIndex(of: string) {
            let slot = classicalSlotRect(sign: -1, metrics: m)
            // D4 (row 0) inner third, D5 (row 1) middle, D6 (row 2) outer third
            let fracs: [CGFloat] = [0.74, 0.50, 0.26]
            return CGPoint(x: slot.minX + slot.width * fracs[row], y: m.h * Self.rowFractions[row])
        }
        let row = Self.rightStrings.firstIndex(of: string) ?? 0
        let slot = classicalSlotRect(sign: 1, metrics: m)
        // D3 (row 0) inner third, D2 (row 1) middle, D1 (row 2) outer third
        let fracs: [CGFloat] = [0.26, 0.50, 0.74]
        return CGPoint(x: slot.minX + slot.width * fracs[row], y: m.h * Self.rowFractions[row])
    }

    private func drawClassicalSlotsAndRollers(_ context: inout GraphicsContext, metrics m: HeadstockMetrics) {
        let rollerH: CGFloat = max(7.0, m.h * 0.032)

        for sign: CGFloat in [-1, 1] {
            let slotRect = classicalSlotRect(sign: sign, metrics: m)
            let cornerR = slotRect.width * 0.44
            let slotPath = Path(roundedRect: slotRect, cornerRadius: cornerR)

            // Deep recessed dark wood/shadow slot interior
            context.fill(
                slotPath,
                with: .linearGradient(
                    Gradient(colors: [GuitarTheme.color(0x160D08), GuitarTheme.color(0x261710), GuitarTheme.color(0x1A100B)]),
                    startPoint: CGPoint(x: slotRect.minX, y: slotRect.minY),
                    endPoint: CGPoint(x: slotRect.maxX, y: slotRect.maxY)
                )
            )

            // Warm outer wood bevel rim + dark inner recessed shadow
            context.stroke(slotPath, with: .color(GuitarTheme.mapleEdge.opacity(0.45)), lineWidth: 1.5)
            let innerShadowRect = slotRect.insetBy(dx: 1.1, dy: 1.1)
            context.stroke(Path(roundedRect: innerShadowRect, cornerRadius: max(1, cornerR - 1)), with: .color(.black.opacity(0.65)), lineWidth: 1.4)

            // 3 Horizontal Ivory Pearloid Rollers spanning the slot
            var slotClip = context
            slotClip.clip(to: slotPath)
            for row in 0..<3 {
                let y = m.h * Self.rowFractions[row]
                let rollerRect = CGRect(
                    x: slotRect.minX - 1,
                    y: y - rollerH * 0.5,
                    width: slotRect.width + 2,
                    height: rollerH
                )
                let rollerShadow = rollerRect.offsetBy(dx: 0, dy: 1.8)
                slotClip.fill(Path(rollerShadow), with: .color(.black.opacity(0.45)))

                slotClip.fill(
                    Path(rollerRect),
                    with: .linearGradient(
                        Gradient(colors: [
                            GuitarTheme.color(0xFFFDF8),
                            GuitarTheme.color(0xEDE4D3),
                            GuitarTheme.color(0xBFB299)
                        ]),
                        startPoint: CGPoint(x: rollerRect.midX, y: rollerRect.minY),
                        endPoint: CGPoint(x: rollerRect.midX, y: rollerRect.maxY)
                    )
                )
            }
        }
    }

    // MARK: - Tangential Strings & Coiled Windings

    private func drawStringsAndCoils(_ context: inout GraphicsContext, metrics m: HeadstockMetrics) {
        let widths: [CGFloat] = [2.5, 2.15, 1.8, 1.45, 1.12, 0.9]
        let hexRadius = max(6.2, m.headHalfW * 0.135)
        let postTangentR = hexRadius * 0.52 + 1.4
        let rollerH: CGFloat = max(7.0, m.h * 0.032)

        for string in (1...6).reversed() {
            let idxFromSix = 6 - string
            let nutX = m.nutStringX(forString: string)
            let isSelected = selected == string
            let isLeftBank = string >= 4

            let stringColor: Color = if isSelected {
                GuitarTheme.mint
            } else if instrument == .acoustic {
                string >= 3 ? GuitarTheme.color(0xD9A55B) : GuitarTheme.color(0xE6E9F0)
            } else {
                string >= 4 ? GuitarTheme.color(0xCBD0D8) : GuitarTheme.color(0xF5EFE2)
            }

            let anchorPoint: CGPoint
            if instrument == .acoustic {
                // Tangential attachment to the inner edge of the split capstan post
                let center = acousticPostCenter(for: string, metrics: m)
                let tangentX = center.x + (isLeftBank ? postTangentR : -postTangentR)
                anchorPoint = CGPoint(x: tangentX, y: center.y)
            } else {
                anchorPoint = classicalRollerAttachPoint(for: string, metrics: m)
            }

            // Wound nylon / silver coils wrapped around classical pearloid roller
            if instrument == .classical {
                for turn in -1...1 {
                    let cxTurn = anchorPoint.x + CGFloat(turn) * 1.65
                    var coil = Path()
                    coil.move(to: CGPoint(x: cxTurn, y: anchorPoint.y - rollerH * 0.52))
                    coil.addLine(to: CGPoint(x: cxTurn, y: anchorPoint.y + rollerH * 0.52))
                    context.stroke(
                        coil,
                        with: .color(stringColor),
                        style: StrokeStyle(lineWidth: max(1.1, widths[idxFromSix] * 0.78), lineCap: .round)
                    )
                }
            }

            var path = Path()
            path.move(to: anchorPoint)
            path.addLine(to: CGPoint(x: nutX, y: m.nutY))
            path.addLine(to: CGPoint(x: nutX, y: m.h))

            if isSelected {
                context.stroke(
                    path,
                    with: .color(GuitarTheme.primary.opacity(0.42)),
                    style: StrokeStyle(lineWidth: widths[idxFromSix] + 4.8, lineCap: .round, lineJoin: .round)
                )
            }
            context.stroke(
                path,
                with: .color(stringColor),
                style: StrokeStyle(lineWidth: widths[idxFromSix], lineCap: .round, lineJoin: .round)
            )
        }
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
