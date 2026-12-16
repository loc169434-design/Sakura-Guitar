import SwiftUI

struct PlayAlongParticle: Identifiable {
    let id = UUID()
    let string: Int
    let velocity: CGPoint
    let color: Color
    let createdAt: TimeInterval
}

struct PlayAlongJudgement: Identifiable {
    let id = UUID()
    let text: String
    let color: Color
    let string: Int
    let createdAt: TimeInterval
}

struct Highway3DCanvas: View {
    let groups: [HighwayGroup]
    let beatsPerBar: Double
    let totalBeats: Double
    let minGap: Double
    let currentBeat: Double
    let now: TimeInterval
    let results: [Int: HitGrade]
    let nextPendingGroupIndex: Int?
    let laneFlashes: [Int: TimeInterval]
    let stringVibrations: [Int: TimeInterval]
    let problemStringFlash: (string: Int, expiresAt: TimeInterval)?
    let combo: Int
    let particles: [PlayAlongParticle]
    let judgements: [PlayAlongJudgement]
    let laneColors: [Color]
    let isPaused: Bool
    let isPausedOrWaiting: Bool
    let reduceMotion: Bool
    var showMinimap: Bool = false

    private let groupBeats: [Double]

    init(
        groups: [HighwayGroup],
        beatsPerBar: Double,
        totalBeats: Double,
        minGap: Double,
        currentBeat: Double,
        now: TimeInterval,
        results: [Int: HitGrade],
        nextPendingGroupIndex: Int?,
        laneFlashes: [Int: TimeInterval],
        stringVibrations: [Int: TimeInterval] = [:],
        problemStringFlash: (string: Int, expiresAt: TimeInterval)? = nil,
        combo: Int = 0,
        particles: [PlayAlongParticle],
        judgements: [PlayAlongJudgement],
        laneColors: [Color],
        isPaused: Bool = false,
        isPausedOrWaiting: Bool,
        reduceMotion: Bool,
        showMinimap: Bool = false
    ) {
        self.groups = groups
        self.beatsPerBar = beatsPerBar
        self.totalBeats = totalBeats
        self.minGap = minGap
        self.currentBeat = currentBeat
        self.now = now
        self.results = results
        self.nextPendingGroupIndex = nextPendingGroupIndex
        self.laneFlashes = laneFlashes
        self.stringVibrations = stringVibrations
        self.problemStringFlash = problemStringFlash
        self.combo = combo
        self.particles = particles
        self.judgements = judgements
        self.laneColors = laneColors
        self.isPaused = isPaused
        self.isPausedOrWaiting = isPausedOrWaiting
        self.reduceMotion = reduceMotion
        self.showMinimap = showMinimap
        self.groupBeats = groups.map(\.beat)
    }

    var body: some View {
        Canvas { context, size in
            guard size.width > 20, size.height > 40 else { return }

            let pxPerBeat = min(size.width / 1.4, max(86, size.width / 4.4, 30 / max(0.25, minGap)))
            let proj = HighwayProjection(size: size, pxPerBeat: pxPerBeat)
            let visibleBeats = Double((size.width - proj.hitX) / (proj.farScale * pxPerBeat)) + 1.5

            let resolveContext = context
            var textCache: [String: GraphicsContext.ResolvedText] = [:]
            func resolved(_ key: String, _ text: Text) -> GraphicsContext.ResolvedText {
                if let cached = textCache[key] { return cached }
                let value = resolveContext.resolve(text)
                textCache[key] = value
                return value
            }

            drawSkyAndStars(&context, size: size, proj: proj)
            let slab = drawFretboardSlab(&context, size: size, proj: proj)
            drawBeatAndBarLines(&context, proj: proj, visibleBeats: visibleBeats, slab: slab, resolved: resolved)
            drawStringsAndFlashes(&context, size: size, proj: proj, slab: slab)
            drawHitLine(&context, proj: proj, slab: slab, resolved: resolved)
            drawBlocks(&context, proj: proj, visibleBeats: visibleBeats, resolved: resolved)
            drawFutureArcsAndBall(&context, proj: proj)
            if showMinimap {
                drawMinimap(&context, size: size, slab: slab)
            }
            drawParticlesAndJudgements(&context, size: size, proj: proj, slab: slab, resolved: resolved)
        }
    }

    // MARK: - Sunny Meadow Daylight Stage

    private func drawSkyAndStars(_ context: inout GraphicsContext, size: CGSize, proj: HighwayProjection) {
        let skyRect = CGRect(origin: .zero, size: size)
        context.fill(
            Path(skyRect),
            with: .linearGradient(
                Gradient(colors: [
                    GuitarTheme.meadowTop,
                    GuitarTheme.meadowMid,
                    GuitarTheme.meadowBottom,
                ]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: size.height)
            )
        )

        let horizonY = size.height * proj.boardTop
        let horizonGlow = CGRect(x: 0, y: horizonY - 36, width: size.width, height: 72)
        context.fill(
            Path(horizonGlow),
            with: .linearGradient(
                Gradient(colors: [.clear, Color.white.opacity(0.28), .clear]),
                startPoint: CGPoint(x: 0, y: horizonGlow.minY),
                endPoint: CGPoint(x: 0, y: horizonGlow.maxY)
            )
        )

        let driftBase = reduceMotion ? 0 : now
        for i in 0..<24 {
            let fx = CGFloat((i * 73 + 19) % 100) / 100.0
            let fy = CGFloat((i * 41 + 7) % 100) / 100.0
            let speed = 0.006 + CGFloat(i % 4) * 0.003
            let shiftedX = (fx - CGFloat(driftBase) * speed).truncatingRemainder(dividingBy: 1.0)
            let x = (shiftedX < 0 ? shiftedX + 1.0 : shiftedX) * size.width
            let y = 12 + fy * max(20, horizonY - 24)
            let radius: CGFloat = i % 4 == 0 ? 2.6 : 1.6
            let twinkle = reduceMotion ? 0.55 : (0.35 + 0.45 * abs(sin(now * (0.9 + Double(i % 3) * 0.4) + Double(i))))
            context.fill(
                Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                with: .color(Color.white.opacity(twinkle * 0.72))
            )
        }
    }

    // MARK: - Handcrafted Rosewood Fretboard Slab

    private struct BoardSlab {
        let farLeft: CGFloat
        let farRight: CGFloat
        let nearLeft: CGFloat
        let nearRight: CGFloat
        let topY: CGFloat
        let bottomY: CGFloat
        let topPath: Path
    }

    private func drawFretboardSlab(_ context: inout GraphicsContext, size: CGSize, proj: HighwayProjection) -> BoardSlab {
        let leftMargin = size.width * 0.02
        let rightMargin = size.width * 0.98
        let nearLeft = leftMargin
        let nearRight = rightMargin
        let farLeft = proj.vanishX + (leftMargin - proj.vanishX) * proj.farScale
        let farRight = proj.vanishX + (rightMargin - proj.vanishX) * proj.farScale

        let topY = proj.laneY(depth: 0) - 10 * proj.farScale
        let bottomY = proj.laneY(depth: 1) + 10

        var topPath = Path()
        topPath.move(to: CGPoint(x: farLeft, y: topY))
        topPath.addLine(to: CGPoint(x: farRight, y: topY))
        topPath.addLine(to: CGPoint(x: nearRight, y: bottomY))
        topPath.addLine(to: CGPoint(x: nearLeft, y: bottomY))
        topPath.closeSubpath()

        context.fill(
            topPath,
            with: .linearGradient(
                Gradient(colors: [
                    GuitarTheme.color(0x34241D),
                    GuitarTheme.color(0x241813),
                ]),
                startPoint: CGPoint(x: proj.vanishX, y: topY),
                endPoint: CGPoint(x: proj.vanishX, y: bottomY)
            )
        )

        // Subtle warm rosewood grain lines
        for idx in 1...4 {
            let t = CGFloat(idx) / 5.0
            let y = topY + (bottomY - topY) * t
            let lx = farLeft + (nearLeft - farLeft) * t
            let rx = farRight + (nearRight - farRight) * t
            var grain = Path()
            grain.move(to: CGPoint(x: lx, y: y))
            grain.addLine(to: CGPoint(x: rx, y: y))
            context.stroke(grain, with: .color(Color.black.opacity(0.18)), lineWidth: 1)
        }

        // Solid dark-wood 3D front lip
        let frontEdgeH: CGFloat = 12
        let frontRect = CGRect(x: nearLeft, y: bottomY, width: nearRight - nearLeft, height: frontEdgeH)
        context.fill(
            Path(frontRect),
            with: .linearGradient(
                Gradient(colors: [GuitarTheme.color(0x18100C), GuitarTheme.color(0x100A07)]),
                startPoint: CGPoint(x: nearLeft, y: bottomY),
                endPoint: CGPoint(x: nearLeft, y: bottomY + frontEdgeH)
            )
        )

        // Warm maple top & bottom edge binding
        var topBinding = Path()
        topBinding.move(to: CGPoint(x: farLeft, y: topY))
        topBinding.addLine(to: CGPoint(x: farRight, y: topY))
        context.stroke(topBinding, with: .color(GuitarTheme.mapleEdge.opacity(0.92)), lineWidth: 2.4)

        var bottomBinding = Path()
        bottomBinding.move(to: CGPoint(x: nearLeft, y: bottomY))
        bottomBinding.addLine(to: CGPoint(x: nearRight, y: bottomY))
        context.stroke(bottomBinding, with: .color(GuitarTheme.mapleEdge.opacity(0.95)), lineWidth: 2.8)

        if combo >= 10 {
            let feverColor = combo >= 20 ? GuitarTheme.tangerine : GuitarTheme.starGold
            let pulse = reduceMotion ? 0.85 : (0.62 + 0.36 * abs(sin(now * 5.2)))
            var rails = Path()
            rails.move(to: CGPoint(x: farLeft, y: topY))
            rails.addLine(to: CGPoint(x: nearLeft, y: bottomY))
            rails.move(to: CGPoint(x: farRight, y: topY))
            rails.addLine(to: CGPoint(x: nearRight, y: bottomY))
            rails.move(to: CGPoint(x: farLeft, y: topY))
            rails.addLine(to: CGPoint(x: farRight, y: topY))

            context.stroke(rails, with: .color(feverColor.opacity(0.22 * pulse)), lineWidth: 10)
            context.stroke(rails, with: .color(feverColor.opacity(0.55 * pulse)), lineWidth: 4.5)
            context.stroke(rails, with: .color(feverColor.opacity(0.95 * pulse)), lineWidth: 2.0)
        }

        return BoardSlab(
            farLeft: farLeft,
            farRight: farRight,
            nearLeft: nearLeft,
            nearRight: nearRight,
            topY: topY,
            bottomY: bottomY,
            topPath: topPath
        )
    }

    // MARK: - Sky Band Layout (Bar Labels vs Judgement Pills vs Top HUD)

    /// Highest lifted top-edge Y of a string-1 block (`dTop = -0.07`, `liftHeight = 14`).
    private func highestBlockTopY(proj: HighwayProjection) -> CGFloat {
        proj.laneY(depth: -0.07) - 14 * proj.scale(depth: -0.07)
    }

    /// Y baseline center for "Ô nhịp N" bar labels, kept strictly above string-1 chord caps and below the judgement band.
    private func barLabelCenterY(proj: HighwayProjection) -> CGFloat {
        max(56, highestBlockTopY(proj: proj) - 12)
    }

    // MARK: - Beat & Bar Lines

    private func drawBeatAndBarLines(
        _ context: inout GraphicsContext,
        proj: HighwayProjection,
        visibleBeats: Double,
        slab: BoardSlab,
        resolved: (String, Text) -> GraphicsContext.ResolvedText
    ) {
        let firstBeat = max(0, Int(floor(currentBeat - 1.5)))
        let lastBeat = max(firstBeat, Int(ceil(currentBeat + visibleBeats)))
        let bpb = max(1, Int(beatsPerBar.rounded()))
        let labelY = barLabelCenterY(proj: proj)

        for beatIdx in firstBeat...lastBeat {
            let pFar = proj.point(beat: Double(beatIdx), currentBeat: currentBeat, depth: 0)
            let pNear = proj.point(beat: Double(beatIdx), currentBeat: currentBeat, depth: 1)
            let dy = max(1, pNear.y - pFar.y)
            let tTop = (slab.topY - pFar.y) / dy
            let tBot = (slab.bottomY - pFar.y) / dy
            let xTop = pFar.x + (pNear.x - pFar.x) * tTop
            let xBot = pFar.x + (pNear.x - pFar.x) * tBot
            guard xBot >= slab.nearLeft - 4 && xBot <= slab.nearRight + 4 else { continue }

            let isBar = beatIdx % bpb == 0
            if isBar {
                // Short vertical bar flag-guide below the judgement/HUD band down to the fretboard top binding
                var skyGuide = Path()
                skyGuide.move(to: CGPoint(x: xTop, y: max(48, labelY - 7)))
                skyGuide.addLine(to: CGPoint(x: xTop, y: slab.topY - 2))
                context.stroke(skyGuide, with: .color(Color.white.opacity(0.36)), lineWidth: 1.3)
            }

            var line = Path()
            line.move(to: CGPoint(x: xTop, y: slab.topY))
            line.addLine(to: CGPoint(x: xBot, y: slab.bottomY))
            context.stroke(
                line,
                with: .color(isBar ? GuitarTheme.color(0xC9CED6).opacity(0.54) : Color.white.opacity(0.12)),
                lineWidth: isBar ? 1.8 : 1.0
            )

            if isBar {
                let barNumber = beatIdx / bpb + 1
                let label = resolved(
                    "bar_\(barNumber)",
                    Text("Ô nhịp \(barNumber)")
                        .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(GuitarTheme.ink.opacity(0.72))
                )
                context.draw(label, at: CGPoint(x: xTop + 5, y: labelY), anchor: .leading)
            }
        }
    }

    // MARK: - Strings & Miss Flashes

    private func drawStringsAndFlashes(
        _ context: inout GraphicsContext,
        size: CGSize,
        proj: HighwayProjection,
        slab: BoardSlab
    ) {
        let boardSpanY = max(1, slab.bottomY - slab.topY)
        for string in 1...6 {
            let d = proj.depth(forString: string)
            let y = proj.laneY(depth: d)
            let s = proj.scale(depth: d)
            let uMid = (y - slab.topY) / boardSpanY
            let leftX = slab.farLeft + (slab.nearLeft - slab.farLeft) * uMid
            let rightX = slab.farRight + (slab.nearRight - slab.farRight) * uMid

            let problemRemaining: Double = if let flash = problemStringFlash, flash.string == string, flash.expiresAt > now {
                flash.expiresAt - now
            } else {
                0
            }
            let isProblemString = problemRemaining > 0
            let problemFade = min(1.0, problemRemaining / 0.35)
            let problemPulse = reduceMotion ? 0.88 : (0.72 + 0.28 * abs(sin(now * 8.0)))

            if isProblemString {
                let alpha = 0.32 * problemFade * problemPulse
                let bandHalfH = 8.5 * s
                let y0 = max(slab.topY, y - bandHalfH)
                let y1 = min(slab.bottomY, y + bandHalfH)
                let u0 = (y0 - slab.topY) / boardSpanY
                let u1 = (y1 - slab.topY) / boardSpanY
                var band = Path()
                band.move(to: CGPoint(x: slab.farLeft + (slab.nearLeft - slab.farLeft) * u0, y: y0))
                band.addLine(to: CGPoint(x: slab.farRight + (slab.nearRight - slab.farRight) * u0, y: y0))
                band.addLine(to: CGPoint(x: slab.farRight + (slab.nearRight - slab.farRight) * u1, y: y1))
                band.addLine(to: CGPoint(x: slab.farLeft + (slab.nearLeft - slab.farLeft) * u1, y: y1))
                band.closeSubpath()
                context.fill(band, with: .color(GuitarTheme.pink.opacity(alpha)))
            } else if !reduceMotion, let flashAt = laneFlashes[string], now - flashAt >= 0, now - flashAt < 0.28 {
                let alpha = 0.34 * (1 - (now - flashAt) / 0.28)
                let bandHalfH = 7 * s
                let y0 = max(slab.topY, y - bandHalfH)
                let y1 = min(slab.bottomY, y + bandHalfH)
                let u0 = (y0 - slab.topY) / boardSpanY
                let u1 = (y1 - slab.topY) / boardSpanY
                var band = Path()
                band.move(to: CGPoint(x: slab.farLeft + (slab.nearLeft - slab.farLeft) * u0, y: y0))
                band.addLine(to: CGPoint(x: slab.farRight + (slab.nearRight - slab.farRight) * u0, y: y0))
                band.addLine(to: CGPoint(x: slab.farRight + (slab.nearRight - slab.farRight) * u1, y: y1))
                band.addLine(to: CGPoint(x: slab.farLeft + (slab.nearLeft - slab.farLeft) * u1, y: y1))
                band.closeSubpath()
                context.fill(band, with: .color(GuitarTheme.pink.opacity(alpha)))
            }

            var path = Path()
            let isWound = string >= 4
            let stringColor = isWound
                ? GuitarTheme.color(0xD9A55B).opacity(0.86)
                : Color(white: 0.90).opacity(0.84)
            let thickness: CGFloat = 1.1 + CGFloat(string - 1) * 0.42

            if isProblemString {
                path.move(to: CGPoint(x: leftX, y: y))
                path.addLine(to: CGPoint(x: rightX, y: y))
                context.stroke(path, with: .color(GuitarTheme.pink.opacity(0.46 * problemFade * problemPulse)), lineWidth: thickness + 4.2)
                context.stroke(path, with: .color(GuitarTheme.pink.opacity(0.96 * problemFade)), lineWidth: thickness + 1.4)
                context.stroke(path, with: .color(Color.white.opacity(0.75 * problemFade * problemPulse)), lineWidth: max(1.0, thickness * 0.55))
            } else if !reduceMotion, let hitAt = stringVibrations[string], now - hitAt >= 0, now - hitAt < 0.32 {
                let dt = now - hitAt
                let progress = dt / 0.32
                let decay = (1.0 - progress) * (1.0 - progress)
                let amp = CGFloat(5.4 * decay) * s
                let oscillation = sin(dt * 92.0 + Double(string) * 0.7)
                let steps = 28
                for step in 0...steps {
                    let u = CGFloat(step) / CGFloat(steps)
                    let x = leftX + (rightX - leftX) * u
                    let standing = sin(u * .pi) * 0.82 + sin(u * .pi * 2.0) * 0.30
                    let dy = CGFloat(oscillation) * amp * standing
                    let pt = CGPoint(x: x, y: y + dy)
                    if step == 0 {
                        path.move(to: pt)
                    } else {
                        path.addLine(to: pt)
                    }
                }
                // Always draw the physical string underneath so it never fades to invisible as decay -> 0
                context.stroke(path, with: .color(stringColor), lineWidth: thickness)
                context.stroke(path, with: .color(GuitarTheme.primary.opacity(0.45 * decay)), lineWidth: thickness + 3.2)
                context.stroke(path, with: .color(Color.white.opacity(0.95 * decay)), lineWidth: thickness + 0.6)
            } else {
                path.move(to: CGPoint(x: leftX, y: y))
                path.addLine(to: CGPoint(x: rightX, y: y))
                context.stroke(path, with: .color(stringColor), lineWidth: thickness)
            }
        }
    }

    // MARK: - Hit Line

    private func hitLineEndpoints(proj: HighwayProjection, slab: BoardSlab) -> (top: CGPoint, bottom: CGPoint) {
        let pFar = proj.point(beat: currentBeat, currentBeat: currentBeat, depth: 0)
        let pNear = proj.point(beat: currentBeat, currentBeat: currentBeat, depth: 1)
        let dy = max(1, pNear.y - pFar.y)
        let tTop = (slab.topY - pFar.y) / dy
        let tBot = (slab.bottomY - pFar.y) / dy
        return (
            CGPoint(x: pFar.x + (pNear.x - pFar.x) * tTop, y: slab.topY),
            CGPoint(x: pFar.x + (pNear.x - pFar.x) * tBot, y: slab.bottomY)
        )
    }

    private func drawHitLine(
        _ context: inout GraphicsContext,
        proj: HighwayProjection,
        slab: BoardSlab,
        resolved: (String, Text) -> GraphicsContext.ResolvedText
    ) {
        let endpoints = hitLineEndpoints(proj: proj, slab: slab)
        let pTop = endpoints.top
        let pBottom = endpoints.bottom

        var hitPulse: Double = 0
        if !reduceMotion {
            for (_, hitAt) in stringVibrations {
                let dt = now - hitAt
                if dt >= 0 && dt < 0.18 {
                    hitPulse = max(hitPulse, 1.0 - dt / 0.18)
                }
            }
        }

        var hitPath = Path()
        hitPath.move(to: pTop)
        hitPath.addLine(to: pBottom)

        let outerW: CGFloat = 12 + CGFloat(hitPulse) * 4.5
        let midW: CGFloat = 5.5 + CGFloat(hitPulse) * 1.8
        context.stroke(
            hitPath,
            with: .color(GuitarTheme.primary.opacity(0.24 + 0.16 * hitPulse)),
            style: StrokeStyle(lineWidth: outerW, lineCap: .round)
        )
        context.stroke(
            hitPath,
            with: .color(GuitarTheme.primary.opacity(0.56 + 0.18 * hitPulse)),
            style: StrokeStyle(lineWidth: midW, lineCap: .round)
        )
        context.stroke(
            hitPath,
            with: .color(Color.white.opacity(0.96)),
            style: StrokeStyle(lineWidth: 2.6, lineCap: .round)
        )

        let spanY = max(1, pBottom.y - pTop.y)
        for string in 1...6 {
            let stringY = proj.laneY(string: string)
            let u = (stringY - pTop.y) / spanY
            let stringX = pTop.x + (pBottom.x - pTop.x) * u
            let s = proj.scale(string: string)
            let isProblem = if let flash = problemStringFlash, flash.string == string, flash.expiresAt > now {
                true
            } else {
                false
            }
            let isPlucked = !reduceMotion && (stringVibrations[string].map { now - $0 >= 0 && now - $0 < 0.18 } ?? false)
            if isProblem {
                let pulseR = (reduceMotion ? 1.15 : CGFloat(1.08 + 0.22 * abs(sin(now * 8.0)))) * 6.8 * s
                let haloRect = CGRect(x: stringX - pulseR, y: stringY - pulseR, width: pulseR * 2, height: pulseR * 2)
                context.fill(Path(ellipseIn: haloRect), with: .color(GuitarTheme.pink.opacity(0.28)))
                context.stroke(Path(ellipseIn: haloRect), with: .color(GuitarTheme.pink), lineWidth: 1.8)
                let r: CGFloat = 4.8 * s
                let coreRect = CGRect(x: stringX - r, y: stringY - r, width: r * 2, height: r * 2)
                context.fill(Path(ellipseIn: coreRect), with: .color(GuitarTheme.pink))
                context.stroke(Path(ellipseIn: coreRect), with: .color(.white), lineWidth: 1.4)

                // Crisp D<n> coral marker pill to the left of the hit line
                let tagW: CGFloat = max(28, 30 * s)
                let tagH: CGFloat = max(16, 17 * s)
                let tagCenterX = max(slab.nearLeft + tagW * 0.5 + 8, stringX - tagW * 0.5 - 12 * s)
                let tagRect = CGRect(x: tagCenterX - tagW * 0.5, y: stringY - tagH * 0.5, width: tagW, height: tagH)
                let tagPath = Path(roundedRect: tagRect, cornerRadius: tagH * 0.5)
                context.fill(tagPath, with: .color(GuitarTheme.pink))
                context.stroke(tagPath, with: .color(Color.white.opacity(0.92)), lineWidth: 1.2)
                let tagFont = max(9, Int((10.5 * s).rounded()))
                let tagText = resolved(
                    "prob_str_\(string)_\(tagFont)",
                    Text("D\(string)×")
                        .font(.system(size: CGFloat(tagFont), weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                )
                context.draw(tagText, at: CGPoint(x: tagCenterX, y: stringY))
            } else {
                let r: CGFloat = (isPlucked ? 4.4 : 3.4) * s
                context.fill(
                    Path(ellipseIn: CGRect(x: stringX - r, y: stringY - r, width: r * 2, height: r * 2)),
                    with: .color(isPlucked ? .white : GuitarTheme.primary)
                )
                if isPlucked {
                    context.stroke(
                        Path(ellipseIn: CGRect(x: stringX - r, y: stringY - r, width: r * 2, height: r * 2)),
                        with: .color(GuitarTheme.primary),
                        lineWidth: 1.5
                    )
                }
            }
        }
    }

    // MARK: - Extruded 3D Blocks & Perspective Top-Face Geometry

    private struct SlabTopFace {
        let dTop: CGFloat
        let dBot: CGFloat
        let sTop: CGFloat
        let sBot: CGFloat
        let halfWidth: CGFloat
        let liftHeight: CGFloat
        let pTopBase: CGPoint
        let pBotBase: CGPoint
        let topMid: CGPoint
        let botMid: CGPoint
        let alongDown: CGPoint
        let span: CGFloat

        init(
            proj: HighwayProjection,
            beat: Double,
            currentBeat: Double,
            dTop: CGFloat,
            dBot: CGFloat,
            halfWidth: CGFloat,
            liftHeight: CGFloat
        ) {
            self.dTop = dTop
            self.dBot = dBot
            let sTop = proj.scale(depth: dTop)
            let sBot = proj.scale(depth: dBot)
            self.sTop = sTop
            self.sBot = sBot
            self.halfWidth = halfWidth
            self.liftHeight = liftHeight

            let pTopBase = proj.point(beat: beat, currentBeat: currentBeat, depth: dTop)
            let pBotBase = proj.point(beat: beat, currentBeat: currentBeat, depth: dBot)
            self.pTopBase = pTopBase
            self.pBotBase = pBotBase

            let topMid = CGPoint(x: pTopBase.x, y: pTopBase.y - liftHeight * sTop)
            let botMid = CGPoint(x: pBotBase.x, y: pBotBase.y - liftHeight * sBot)
            self.topMid = topMid
            self.botMid = botMid

            let dx = botMid.x - topMid.x
            let dy = botMid.y - topMid.y
            let len = max(1e-4, hypot(dx, dy))
            self.span = len
            self.alongDown = CGPoint(x: dx / len, y: dy / len)
        }

        func depth(at t: CGFloat) -> CGFloat {
            dTop + (dBot - dTop) * t
        }

        func scale(proj: HighwayProjection, at t: CGFloat) -> CGFloat {
            proj.scale(depth: depth(at: t))
        }

        /// Exact centerline point on the top-face quadrilateral (`topMid -> botMid`),
        /// equidistant from the left and right edges at every perspective slant.
        func centerlinePoint(at t: CGFloat) -> CGPoint {
            CGPoint(
                x: topMid.x + (botMid.x - topMid.x) * t,
                y: topMid.y + (botMid.y - topMid.y) * t
            )
        }

        func slabWidth(proj: HighwayProjection, at t: CGFloat) -> CGFloat {
            2 * halfWidth * scale(proj: proj, at: t)
        }
    }

    private func singleNoteTopFace(proj: HighwayProjection, beat: Double, string: Int) -> SlabTopFace {
        let dCenter = proj.depth(forString: string)
        let dTop = max(-0.07, dCenter - 0.072)
        let dBot = min(1.07, dCenter + 0.072)
        let slotPx = proj.pxPerBeat * CGFloat(max(0.25, minGap))
        let halfW: CGFloat = min(18, max(12, slotPx * 0.36))
        return SlabTopFace(
            proj: proj,
            beat: beat,
            currentBeat: currentBeat,
            dTop: dTop,
            dBot: dBot,
            halfWidth: halfW,
            liftHeight: 13
        )
    }

    private func chordTopFace(proj: HighwayProjection, beat: Double, minS: Int, maxS: Int) -> SlabTopFace {
        let dTop = max(-0.07, proj.depth(forString: minS) - 0.068)
        let dBot = min(1.07, proj.depth(forString: maxS) + 0.068)
        let slotPx = proj.pxPerBeat * CGFloat(max(0.25, minGap))
        let halfW: CGFloat = min(24, max(14, slotPx * 0.42))
        return SlabTopFace(
            proj: proj,
            beat: beat,
            currentBeat: currentBeat,
            dTop: dTop,
            dBot: dBot,
            halfWidth: halfW,
            liftHeight: 14
        )
    }

    /// Two-segment stroked V chevron aligned with `alongDown` (the slab's slanted top-face centerline).
    /// `isDown == true` points along `+alongDown` (toward string 6 / player side: ∨);
    /// `isDown == false` points along `-alongDown` (toward string 1 / top edge: ∧).
    private func chevronPath(
        center: CGPoint,
        alongDown: CGPoint,
        halfSpan: CGFloat,
        halfHeight: CGFloat,
        isDown: Bool
    ) -> Path {
        let perp = CGPoint(x: alongDown.y, y: -alongDown.x)
        let dir = isDown ? alongDown : CGPoint(x: -alongDown.x, y: -alongDown.y)
        let tip = CGPoint(
            x: center.x + dir.x * halfHeight,
            y: center.y + dir.y * halfHeight
        )
        let leftWing = CGPoint(
            x: center.x - perp.x * halfSpan - dir.x * halfHeight,
            y: center.y - perp.y * halfSpan - dir.y * halfHeight
        )
        let rightWing = CGPoint(
            x: center.x + perp.x * halfSpan - dir.x * halfHeight,
            y: center.y + perp.y * halfSpan - dir.y * halfHeight
        )
        var path = Path()
        path.move(to: leftWing)
        path.addLine(to: tip)
        path.addLine(to: rightWing)
        return path
    }

    private func drawBlocks(
        _ context: inout GraphicsContext,
        proj: HighwayProjection,
        visibleBeats: Double,
        resolved: (String, Text) -> GraphicsContext.ResolvedText
    ) {
        for group in groups {
            guard group.beat + group.beats >= currentBeat - 1.5 && group.beat <= currentBeat + visibleBeats else {
                continue
            }
            guard let minS = group.strings.min(), let maxS = group.strings.max() else { continue }

            let grade = groupGrade(for: group)
            let isNextPending = group.index == nextPendingGroupIndex
            let baseColor = laneColors[group.colorIndex % max(1, laneColors.count)]

            let fillColor: Color
            let alpha: Double
            switch grade {
            case .perfect, .good:
                fillColor = GuitarTheme.mint
                let past = max(0, currentBeat - group.beat)
                alpha = max(0.18, 1.0 - past * 0.85)
            case .miss:
                fillColor = .gray
                alpha = 0.40
            case nil:
                fillColor = baseColor
                alpha = 1.0
            }

            if group.isChord {
                drawChordBlock(
                    &context,
                    proj: proj,
                    group: group,
                    minS: minS,
                    maxS: maxS,
                    fillColor: fillColor,
                    alpha: alpha,
                    isNextPending: isNextPending,
                    resolved: resolved
                )
            } else if group.noteIDs.count == 1 {
                drawSingleNoteBlock(
                    &context,
                    proj: proj,
                    beat: group.beat,
                    beats: group.beats,
                    string: minS,
                    label: group.label,
                    fillColor: fillColor,
                    alpha: alpha,
                    isNextPending: isNextPending,
                    grade: grade,
                    resolved: resolved
                )
            } else {
                // Unnamed multi-note group (e.g., bass + melody pinch): separate blocks + centerline connector
                let startCenter = singleNoteTopFace(proj: proj, beat: group.beat, string: minS).centerlinePoint(at: 0.5)
                let endCenter = singleNoteTopFace(proj: proj, beat: group.beat, string: maxS).centerlinePoint(at: 0.5)
                var connector = Path()
                connector.move(to: startCenter)
                connector.addLine(to: endCenter)
                context.stroke(
                    connector,
                    with: .color((isNextPending ? GuitarTheme.mint : Color.white).opacity(0.55 * alpha)),
                    lineWidth: 2.5
                )

                for i in group.strings.indices {
                    let s = group.strings[i]
                    let fret = group.frets[i]
                    drawSingleNoteBlock(
                        &context,
                        proj: proj,
                        beat: group.beat,
                        beats: group.beats,
                        string: s,
                        label: "\(fret)",
                        fillColor: fillColor,
                        alpha: alpha,
                        isNextPending: isNextPending,
                        grade: grade,
                        resolved: resolved
                    )
                }
            }
        }
    }

    private func drawSingleNoteBlock(
        _ context: inout GraphicsContext,
        proj: HighwayProjection,
        beat: Double,
        beats: Double,
        string: Int,
        label: String,
        fillColor: Color,
        alpha: Double,
        isNextPending: Bool,
        grade: HitGrade?,
        resolved: (String, Text) -> GraphicsContext.ResolvedText
    ) {
        let face = singleNoteTopFace(proj: proj, beat: beat, string: string)
        let dMid = face.depth(at: 0.5)
        let sMid = face.scale(proj: proj, at: 0.5)

        if beats > 1.0 {
            let tailBeats = min(beats - 0.15, 2.2)
            let pHead = proj.point(beat: beat, currentBeat: currentBeat, depth: dMid)
            let pTail = proj.point(beat: beat + tailBeats, currentBeat: currentBeat, depth: dMid)
            let headX = min(pTail.x, pHead.x + face.halfWidth * sMid * 0.85)
            let lift = 7 * sMid
            let ribbonH = 9 * sMid
            var tail = Path()
            tail.move(to: CGPoint(x: headX, y: pHead.y - lift - ribbonH / 2))
            tail.addLine(to: CGPoint(x: pTail.x, y: pTail.y - lift - ribbonH / 2))
            tail.addLine(to: CGPoint(x: pTail.x, y: pTail.y - lift + ribbonH / 2))
            tail.addLine(to: CGPoint(x: headX, y: pHead.y - lift + ribbonH / 2))
            tail.closeSubpath()
            context.fill(tail, with: .color(fillColor.opacity(0.32 * alpha)))
        }

        drawExtrudedSlab(
            &context,
            proj: proj,
            face: face,
            fillColor: fillColor,
            alpha: alpha,
            isNextPending: isNextPending
        )

        let labelCenter = face.centerlinePoint(at: 0.5)
        let fontSize = max(13, Int((16 * sMid).rounded()))
        let text = resolved(
            "single_\(label)_\(fontSize)_\(Int((alpha * 10).rounded()))",
            Text(label)
                .font(.system(size: CGFloat(fontSize), weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Color.white.opacity(alpha))
        )
        context.draw(text, at: labelCenter)
    }

    private func chordLabelFontSize(scale: CGFloat, slabWidth: CGFloat, labelCount: Int) -> Int {
        let base = 19.0 * scale
        let fitted: CGFloat
        if labelCount <= 2 {
            fitted = base
        } else if labelCount == 3 {
            fitted = min(base, slabWidth * 0.44)
        } else {
            fitted = min(base, max(10, (slabWidth - 4) / (CGFloat(labelCount) * 0.58)))
        }
        return max(11, Int(fitted.rounded()))
    }

    private func drawChordBlock(
        _ context: inout GraphicsContext,
        proj: HighwayProjection,
        group: HighwayGroup,
        minS: Int,
        maxS: Int,
        fillColor: Color,
        alpha: Double,
        isNextPending: Bool,
        resolved: (String, Text) -> GraphicsContext.ResolvedText
    ) {
        let face = chordTopFace(proj: proj, beat: group.beat, minS: minS, maxS: maxS)

        drawExtrudedSlab(
            &context,
            proj: proj,
            face: face,
            fillColor: fillColor,
            alpha: alpha,
            isNextPending: isNextPending
        )

        if let stroke = group.stroke {
            let isDown = stroke == "d"
            let nameT: CGFloat = face.span < 125 ? 0.30 : 0.33
            let chevronTs: [CGFloat]
            if face.span < 74 {
                chevronTs = [0.70]
            } else if face.span < 125 {
                chevronTs = [0.58, 0.80]
            } else {
                chevronTs = [0.58, 0.77]
            }

            let nameCenter = face.centerlinePoint(at: nameT)
            let sName = face.scale(proj: proj, at: nameT)
            let wName = face.slabWidth(proj: proj, at: nameT)
            let nameSize = chordLabelFontSize(scale: sName, slabWidth: wName, labelCount: group.label.count)
            let nameText = resolved(
                "chord_\(group.label)_\(nameSize)_\(Int((alpha * 10).rounded()))",
                Text(group.label)
                    .font(.system(size: CGFloat(nameSize), weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white.opacity(alpha))
            )
            context.draw(nameText, at: nameCenter)

            let heightCap = face.span * (chevronTs.count == 1 ? 0.13 : 0.082)
            for (idx, t) in chevronTs.enumerated() {
                let chevCenter = face.centerlinePoint(at: t)
                let sChev = face.scale(proj: proj, at: t)
                let slabW = face.slabWidth(proj: proj, at: t)
                // Target >= 40% of slab width for kids & elders: 52% of local perspective slab width
                let chevronWidth = slabW * 0.52
                let halfSpan = chevronWidth * 0.5
                let halfHeight = min(halfSpan * 0.56, max(4.2, heightCap))
                let path = chevronPath(
                    center: chevCenter,
                    alongDown: face.alongDown,
                    halfSpan: halfSpan,
                    halfHeight: halfHeight,
                    isDown: isDown
                )

                let strokeW = max(2.8, 3.6 * sChev)
                let isLeading = chevronTs.count == 1 || (isDown ? idx == chevronTs.count - 1 : idx == 0)
                let fgAlpha = (isLeading ? 1.0 : 0.88) * alpha

                context.stroke(
                    path,
                    with: .color(Color.black.opacity(0.22 * alpha)),
                    style: StrokeStyle(lineWidth: strokeW + 1.5 * sChev, lineCap: .round, lineJoin: .round)
                )
                context.stroke(
                    path,
                    with: .color(Color.white.opacity(fgAlpha)),
                    style: StrokeStyle(lineWidth: strokeW, lineCap: .round, lineJoin: .round)
                )
            }
        } else {
            let nameCenter = face.centerlinePoint(at: 0.5)
            let sMid = face.scale(proj: proj, at: 0.5)
            let wMid = face.slabWidth(proj: proj, at: 0.5)
            let nameSize = chordLabelFontSize(scale: sMid, slabWidth: wMid, labelCount: group.label.count)
            let nameText = resolved(
                "chord_\(group.label)_\(nameSize)_\(Int((alpha * 10).rounded()))",
                Text(group.label)
                    .font(.system(size: CGFloat(nameSize), weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.white.opacity(alpha))
            )
            context.draw(nameText, at: nameCenter)
        }
    }

    private func drawExtrudedSlab(
        _ context: inout GraphicsContext,
        proj: HighwayProjection,
        face: SlabTopFace,
        fillColor: Color,
        alpha: Double,
        isNextPending: Bool
    ) {
        let topCenter = face.pTopBase
        let botCenter = face.pBotBase
        let hwTop = face.halfWidth * face.sTop
        let hwBot = face.halfWidth * face.sBot

        let tl = CGPoint(x: face.topMid.x - hwTop, y: face.topMid.y)
        let tr = CGPoint(x: face.topMid.x + hwTop, y: face.topMid.y)
        let br = CGPoint(x: face.botMid.x + hwBot, y: face.botMid.y)
        let bl = CGPoint(x: face.botMid.x - hwBot, y: face.botMid.y)

        let baseBL = CGPoint(x: botCenter.x - hwBot, y: botCenter.y)
        let baseBR = CGPoint(x: botCenter.x + hwBot, y: botCenter.y)

        // Front extruded face (10–16pt * scale)
        var frontFace = Path()
        frontFace.move(to: bl)
        frontFace.addLine(to: br)
        frontFace.addLine(to: baseBR)
        frontFace.addLine(to: baseBL)
        frontFace.closeSubpath()
        context.fill(frontFace, with: .color(fillColor.opacity(alpha)))
        context.fill(frontFace, with: .color(Color.black.opacity(0.42 * alpha)))

        // Side bevel facing vanishX for extra 3D depth
        if topCenter.x > proj.vanishX + 12 {
            let baseTL = CGPoint(x: topCenter.x - hwTop, y: topCenter.y)
            var leftFace = Path()
            leftFace.move(to: tl)
            leftFace.addLine(to: bl)
            leftFace.addLine(to: baseBL)
            leftFace.addLine(to: baseTL)
            leftFace.closeSubpath()
            context.fill(leftFace, with: .color(fillColor.opacity(alpha)))
            context.fill(leftFace, with: .color(Color.black.opacity(0.28 * alpha)))
        } else if topCenter.x < proj.vanishX - 12 {
            let baseTR = CGPoint(x: topCenter.x + hwTop, y: topCenter.y)
            var rightFace = Path()
            rightFace.move(to: tr)
            rightFace.addLine(to: br)
            rightFace.addLine(to: baseBR)
            rightFace.addLine(to: baseTR)
            rightFace.closeSubpath()
            context.fill(rightFace, with: .color(fillColor.opacity(alpha)))
            context.fill(rightFace, with: .color(Color.black.opacity(0.28 * alpha)))
        }

        // Top face with glossy bevel and subtle chevron highlight
        var topFace = Path()
        topFace.move(to: tl)
        topFace.addLine(to: tr)
        topFace.addLine(to: br)
        topFace.addLine(to: bl)
        topFace.closeSubpath()
        context.fill(topFace, with: .color(fillColor.opacity(alpha)))
        context.fill(topFace, with: .color(Color.white.opacity(0.14 * alpha)))

        // Subtle lighter top highlight stripe for glossy candy-matte feel
        let stripeTL = CGPoint(x: tl.x + 2, y: tl.y + 1)
        let stripeTR = CGPoint(x: tr.x - 2, y: tr.y + 1)
        let stripeMidL = CGPoint(x: tl.x + (bl.x - tl.x) * 0.24, y: tl.y + (bl.y - tl.y) * 0.24)
        let stripeMidR = CGPoint(x: tr.x + (br.x - tr.x) * 0.24, y: tr.y + (br.y - tr.y) * 0.24)
        var gloss = Path()
        gloss.move(to: stripeTL)
        gloss.addLine(to: stripeTR)
        gloss.addLine(to: stripeMidR)
        gloss.addLine(to: stripeMidL)
        gloss.closeSubpath()
        context.fill(gloss, with: .color(Color.white.opacity(0.18 * alpha)))

        if isNextPending {
            context.stroke(topFace, with: .color(GuitarTheme.starGold.opacity(0.45)), lineWidth: 6.5)
            context.stroke(topFace, with: .color(Color.white.opacity(0.95)), lineWidth: 2.2)
        } else {
            context.stroke(topFace, with: .color(Color.white.opacity(0.28 * alpha)), lineWidth: 1.2)
        }
    }

    // MARK: - Bouncing Ball & Future Arcs

    private struct GroupHitSpec {
        let dTop: CGFloat
        let dBot: CGFloat
        let lift: CGFloat

        static func interpolated(_ a: GroupHitSpec, _ b: GroupHitSpec, t: CGFloat) -> GroupHitSpec {
            GroupHitSpec(
                dTop: a.dTop + (b.dTop - a.dTop) * t,
                dBot: a.dBot + (b.dBot - a.dBot) * t,
                lift: a.lift + (b.lift - a.lift) * t
            )
        }
    }

    private func hitSpec(for group: HighwayGroup, proj: HighwayProjection) -> GroupHitSpec {
        guard let minS = group.strings.min(), let maxS = group.strings.max() else {
            return GroupHitSpec(dTop: 0.43, dBot: 0.57, lift: 13)
        }
        if group.isChord {
            return GroupHitSpec(
                dTop: max(-0.07, proj.depth(forString: minS) - 0.068),
                dBot: min(1.07, proj.depth(forString: maxS) + 0.068),
                lift: 14
            )
        } else {
            return GroupHitSpec(
                dTop: max(-0.07, proj.depth(forString: minS) - 0.072),
                dBot: min(1.07, proj.depth(forString: maxS) + 0.072),
                lift: 13
            )
        }
    }

    /// Exact top-face center point `(topMid + botMid) / 2` where the bouncing ball lands on a block.
    private func hitSurfaceCenter(beat: Double, spec: GroupHitSpec, proj: HighwayProjection) -> (point: CGPoint, scale: CGFloat) {
        let pTop = proj.point(beat: beat, currentBeat: currentBeat, depth: spec.dTop)
        let pBot = proj.point(beat: beat, currentBeat: currentBeat, depth: spec.dBot)
        let sTop = proj.scale(depth: spec.dTop)
        let sBot = proj.scale(depth: spec.dBot)
        let topMidY = pTop.y - spec.lift * sTop
        let botMidY = pBot.y - spec.lift * sBot
        return (
            CGPoint(x: (pTop.x + pBot.x) * 0.5, y: (topMidY + botMidY) * 0.5),
            (sTop + sBot) * 0.5
        )
    }

    private func drawFutureArcsAndBall(_ context: inout GraphicsContext, proj: HighwayProjection) {
        guard !groups.isEmpty else { return }
        let phase = BounceBall.phase(currentBeat: currentBeat, beats: groupBeats)
        let contactLiftFactor: CGFloat = 0.68

        // Dotted future arcs: include remaining portion of the active hop plus the next 3 hops
        if !reduceMotion {
            let firstHop = phase.from >= 0 && phase.from < phase.to ? phase.from : max(0, phase.to)
            let endIdx = min(groups.count - 1, max(0, phase.to) + 3)
            if firstHop < endIdx {
                for idx in firstHop..<endIdx {
                    let g0 = groups[idx]
                    let g1 = groups[idx + 1]
                    let spec0 = hitSpec(for: g0, proj: proj)
                    let spec1 = hitSpec(for: g1, proj: proj)
                    let gap = max(0.25, g1.beat - g0.beat)
                    let arc = BounceBall.arcHeight(gapBeats: gap, pxPerBeat: proj.pxPerBeat)
                    let isActiveHop = (idx == phase.from && phase.from < phase.to)

                    let steps = 8
                    for step in 1..<steps {
                        let u = Double(step) / Double(steps)
                        if isActiveHop && u <= phase.t + 0.08 { continue }
                        let beat = g0.beat + (g1.beat - g0.beat) * u
                        let spec = GroupHitSpec.interpolated(spec0, spec1, t: CGFloat(u))
                        let surf = hitSurfaceCenter(beat: beat, spec: spec, proj: proj)
                        let ballR: CGFloat = 11.5 * surf.scale
                        let y = max(12, surf.point.y - ballR * contactLiftFactor - BounceBall.height(t: u, arc: arc))
                        let r: CGFloat = 2.6 * surf.scale
                        let hopDistance = max(0, idx - max(0, phase.to))
                        let opacity = max(0.35, 0.88 - Double(hopDistance) * 0.16)
                        context.fill(
                            Path(ellipseIn: CGRect(x: surf.point.x - r * 1.2, y: y - r * 1.2, width: r * 2.4, height: r * 2.4)),
                            with: .color(Color.black.opacity(0.14 * opacity))
                        )
                        context.fill(
                            Path(ellipseIn: CGRect(x: surf.point.x - r, y: y - r, width: r * 2, height: r * 2)),
                            with: .color(.white.opacity(opacity))
                        )
                    }
                }
            }
        }

        // Ball surface point, perspective scale, and bounce offset
        let ballSpec: GroupHitSpec
        let bounceOffset: CGFloat
        let isWaitingAtPending = !isPaused && isPausedOrWaiting

        if reduceMotion {
            let targetIdx = nextPendingGroupIndex ?? max(0, phase.to)
            let target = groups[min(groups.count - 1, max(0, targetIdx))]
            ballSpec = hitSpec(for: target, proj: proj)
            bounceOffset = 0
        } else if isWaitingAtPending {
            let targetIdx = nextPendingGroupIndex ?? max(0, phase.to)
            let target = groups[min(groups.count - 1, max(0, targetIdx))]
            ballSpec = hitSpec(for: target, proj: proj)
            bounceOffset = CGFloat(abs(sin(now * 3.8)) * 9.0)
        } else if phase.from < 0 {
            ballSpec = hitSpec(for: groups[0], proj: proj)
            let arc = BounceBall.arcHeight(gapBeats: max(0.5, groups[0].beat), pxPerBeat: proj.pxPerBeat) * 0.65
            bounceOffset = BounceBall.height(t: phase.t, arc: arc)
        } else if phase.from == phase.to {
            ballSpec = hitSpec(for: groups[phase.from], proj: proj)
            bounceOffset = 0
        } else {
            let g0 = groups[phase.from]
            let g1 = groups[phase.to]
            let spec0 = hitSpec(for: g0, proj: proj)
            let spec1 = hitSpec(for: g1, proj: proj)
            ballSpec = GroupHitSpec.interpolated(spec0, spec1, t: CGFloat(phase.t))
            let gap = max(0.25, g1.beat - g0.beat)
            let arc = BounceBall.arcHeight(gapBeats: gap, pxPerBeat: proj.pxPerBeat)
            bounceOffset = BounceBall.height(t: phase.t, arc: arc)
        }

        let ballSurface = hitSurfaceCenter(beat: currentBeat, spec: ballSpec, proj: proj)
        let ballScale = ballSurface.scale
        let baseTopY = ballSurface.point.y
        let ballX = ballSurface.point.x
        let ballRadius: CGFloat = 11.5 * ballScale
        let ballY = max(ballRadius + 6, baseTopY - bounceOffset - ballRadius * contactLiftFactor)

        // Shadow ellipse centered on the exact top-face landing point
        let shadowScale = max(0.45, 1.0 - bounceOffset / 150.0)
        let shadowW = 24 * ballScale * shadowScale
        let shadowH = 7 * ballScale * shadowScale
        let shadowRect = CGRect(x: ballX - shadowW / 2, y: baseTopY - shadowH / 2, width: shadowW, height: shadowH)
        context.fill(Path(ellipseIn: shadowRect), with: .color(.black.opacity(0.42 * Double(shadowScale))))

        // Crisp white Simply-Guitar bouncing ball + subtle sunlit halo
        let outerGlowR = ballRadius * 1.65
        context.fill(
            Path(ellipseIn: CGRect(x: ballX - outerGlowR, y: ballY - outerGlowR, width: outerGlowR * 2, height: outerGlowR * 2)),
            with: .color(Color.white.opacity(0.34))
        )

        let ballRect = CGRect(x: ballX - ballRadius, y: ballY - ballRadius, width: ballRadius * 2, height: ballRadius * 2)
        context.fill(
            Path(ellipseIn: ballRect),
            with: .radialGradient(
                Gradient(colors: [.white, GuitarTheme.color(0xEFFAF2)]),
                center: CGPoint(x: ballX - ballRadius * 0.25, y: ballY - ballRadius * 0.25),
                startRadius: 1,
                endRadius: ballRadius * 1.2
            )
        )
        context.stroke(Path(ellipseIn: ballRect), with: .color(GuitarTheme.ink.opacity(0.22)), lineWidth: 1.5)
    }

    // MARK: - Bottom Mini-map

    private func drawMinimap(_ context: inout GraphicsContext, size: CGSize, slab: BoardSlab) {
        let padX: CGFloat = 20
        let w = max(40, size.width - padX * 2)
        let barH: CGFloat = 10
        let slabBottom = slab.bottomY + 12
        let preferredY = size.height * 0.945 - barH / 2
        let barY = min(size.height - barH - 6, max(slabBottom + 4, preferredY))
        let bgRect = CGRect(x: padX, y: barY, width: w, height: barH)
        context.fill(Path(roundedRect: bgRect, cornerRadius: 5), with: .color(GuitarTheme.background.opacity(0.75)))

        let denom = max(1.0, totalBeats)
        let progress = min(1.0, max(0.0, currentBeat / denom))
        let fillW = w * CGFloat(progress)
        if fillW >= 1 {
            let fillRect = CGRect(x: padX, y: barY, width: fillW, height: barH)
            context.fill(Path(roundedRect: fillRect, cornerRadius: 5), with: .color(GuitarTheme.primary.opacity(0.45)))
        }

        let tickW = min(4.0, max(2.0, (w / CGFloat(max(1, groups.count))) * 0.62))
        for group in groups {
            let frac = min(1.0, max(0.0, group.beat / denom))
            let segX = padX + w * CGFloat(frac)
            let grade = groupGrade(for: group)
            let color: Color
            switch grade {
            case .perfect, .good: color = GuitarTheme.mint
            case .miss: color = .gray.opacity(0.55)
            case nil: color = laneColors[group.colorIndex % max(1, laneColors.count)]
            }
            let tick = CGRect(x: segX - tickW / 2, y: barY - 2, width: tickW, height: barH + 4)
            context.fill(Path(roundedRect: tick, cornerRadius: tickW / 2), with: .color(color))
        }

        let cursorX = padX + w * CGFloat(progress)
        let cursor = CGRect(x: cursorX - 3, y: barY - 4, width: 6, height: barH + 8)
        context.fill(Path(roundedRect: cursor, cornerRadius: 3), with: .color(.white))
    }

    // MARK: - Projected Particles & Judgements

    private func drawParticlesAndJudgements(
        _ context: inout GraphicsContext,
        size: CGSize,
        proj: HighwayProjection,
        slab: BoardSlab,
        resolved: (String, Text) -> GraphicsContext.ResolvedText
    ) {
        guard !reduceMotion else { return }

        let hitEndpoints = hitLineEndpoints(proj: proj, slab: slab)
        let hitSpanY = max(1, hitEndpoints.bottom.y - hitEndpoints.top.y)

        for p in particles {
            let dt = now - p.createdAt
            guard dt >= 0 && dt < 0.6 else { continue }
            let progress = dt / 0.6
            let stringY = proj.laneY(string: p.string)
            let u = (stringY - hitEndpoints.top.y) / hitSpanY
            let hitXAtString = hitEndpoints.top.x + (hitEndpoints.bottom.x - hitEndpoints.top.x) * u
            let s = proj.scale(string: p.string)
            let lift = 10 * s
            let px = hitXAtString + p.velocity.x * CGFloat(dt) * s
            let py = (stringY - lift) + p.velocity.y * CGFloat(dt) * s + CGFloat(120 * dt * dt)
            let r = CGFloat(4.5 * (1 - progress)) * s
            context.fill(
                Path(ellipseIn: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)),
                with: .color(p.color.opacity(1 - progress))
            )
        }

        // Render only the latest active judgement pill in a dedicated sky tier strictly
        // between the top HUD floor and the "Ô nhịp N" bar label row — zero overlap with either.
        if let j = judgements.last(where: { now - $0.createdAt >= 0 && now - $0.createdAt < 0.7 }) {
            let dt = now - j.createdAt
            let fadeProgress = max(0, (dt - 0.30) / 0.40)
            let alpha = 1.0 - fadeProgress * fadeProgress

            let pillW: CGFloat = 82
            let pillH: CGFloat = size.height < 460 ? 24 : 26
            let halfH = pillH * 0.5
            let hudFloorY: CGFloat = size.height < 500 ? 52 : 80
            let barLabelTopY = barLabelCenterY(proj: proj) - 8

            let minCenterY = hudFloorY + halfH + 2
            let maxCenterY = max(minCenterY, barLabelTopY - halfH - 4)
            let startY = min(maxCenterY, barLabelTopY - halfH - (size.height < 500 ? 5 : 14))
            let drift: CGFloat = size.height < 500 ? 9 : 14
            let y = max(minCenterY, startY - CGFloat(dt / 0.7) * drift)
            let x = max(72 + pillW * 0.5, min(size.width - 180, hitEndpoints.top.x + 20))

            let bg = CGRect(x: x - pillW * 0.5, y: y - halfH, width: pillW, height: pillH)
            let pillPath = Path(roundedRect: bg, cornerRadius: halfH)
            context.fill(pillPath, with: .color(Color.white.opacity(0.96 * alpha)))
            context.stroke(pillPath, with: .color(j.color.opacity(0.38 * alpha)), lineWidth: 1.5)
            let label = resolved(
                "judge_\(j.text)_\(Int((alpha * 10).rounded()))",
                Text(j.text)
                    .font(.system(.subheadline, design: .rounded, weight: .heavy))
                    .foregroundStyle(j.color.opacity(alpha))
            )
            context.draw(label, at: CGPoint(x: x, y: y))
        }
    }

    // MARK: - Helpers

    private func groupGrade(for group: HighwayGroup) -> HitGrade? {
        guard let firstID = group.noteIDs.first else { return nil }
        return results[firstID]
    }
}
