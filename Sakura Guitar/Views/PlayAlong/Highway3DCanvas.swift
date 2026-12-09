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
    let combo: Int
    let particles: [PlayAlongParticle]
    let judgements: [PlayAlongJudgement]
    let laneColors: [Color]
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
        combo: Int = 0,
        particles: [PlayAlongParticle],
        judgements: [PlayAlongJudgement],
        laneColors: [Color],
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
        self.combo = combo
        self.particles = particles
        self.judgements = judgements
        self.laneColors = laneColors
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
            drawHitLine(&context, proj: proj)
            drawBlocks(&context, proj: proj, visibleBeats: visibleBeats, resolved: resolved)
            drawFutureArcsAndBall(&context, proj: proj)
            if showMinimap {
                drawMinimap(&context, size: size)
            }
            drawParticlesAndJudgements(&context, proj: proj, resolved: resolved)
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

        for beatIdx in firstBeat...lastBeat {
            let pFar = proj.point(beat: Double(beatIdx), currentBeat: currentBeat, depth: 0)
            let pNear = proj.point(beat: Double(beatIdx), currentBeat: currentBeat, depth: 1)
            guard pNear.x >= slab.nearLeft - 4 && pNear.x <= slab.nearRight + 4 else { continue }

            let isBar = beatIdx % bpb == 0
            if isBar {
                // Faint vertical bar guide lines in the sunny sky
                var skyGuide = Path()
                skyGuide.move(to: CGPoint(x: pFar.x, y: 18))
                skyGuide.addLine(to: CGPoint(x: pFar.x, y: slab.topY - 2))
                context.stroke(skyGuide, with: .color(Color.white.opacity(0.32)), lineWidth: 1.2)
            }

            var line = Path()
            line.move(to: CGPoint(x: pFar.x, y: slab.topY))
            line.addLine(to: CGPoint(x: pNear.x, y: slab.bottomY))
            context.stroke(
                line,
                with: .color(isBar ? GuitarTheme.color(0xC9CED6).opacity(0.52) : Color.white.opacity(0.12)),
                lineWidth: isBar ? 1.8 : 1.0
            )

            if isBar {
                let barNumber = beatIdx / bpb + 1
                let label = resolved(
                    "bar_\(barNumber)",
                    Text("Ô nhịp \(barNumber)")
                        .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(GuitarTheme.ink.opacity(0.68))
                )
                context.draw(label, at: CGPoint(x: pFar.x + 28, y: max(14, slab.topY - 22)))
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
        for string in 1...6 {
            let d = proj.depth(forString: string)
            let y = proj.laneY(depth: d)
            let s = proj.scale(depth: d)
            let leftX = proj.vanishX + (slab.nearLeft - proj.vanishX) * s
            let rightX = proj.vanishX + (slab.nearRight - proj.vanishX) * s

            if !reduceMotion, let flashAt = laneFlashes[string], now - flashAt < 0.28 {
                let alpha = 0.34 * (1 - (now - flashAt) / 0.28)
                let bandH = 14 * s
                let rect = CGRect(x: leftX, y: y - bandH / 2, width: rightX - leftX, height: bandH)
                context.fill(Path(rect), with: .color(GuitarTheme.pink.opacity(alpha)))
            }

            var path = Path()
            let isWound = string >= 4
            let stringColor = isWound
                ? GuitarTheme.color(0xD9A55B).opacity(0.86)
                : Color(white: 0.90).opacity(0.84)
            let thickness: CGFloat = 1.1 + CGFloat(string - 1) * 0.42

            if !reduceMotion, let hitAt = stringVibrations[string], now - hitAt >= 0, now - hitAt < 0.32 {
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

    private func drawHitLine(_ context: inout GraphicsContext, proj: HighwayProjection) {
        let pTop = proj.point(beat: currentBeat, currentBeat: currentBeat, depth: -0.05)
        let pBottom = proj.point(beat: currentBeat, currentBeat: currentBeat, depth: 1.05)

        var hitPath = Path()
        hitPath.move(to: pTop)
        hitPath.addLine(to: pBottom)

        context.stroke(hitPath, with: .color(GuitarTheme.primary.opacity(0.24)), lineWidth: 12)
        context.stroke(hitPath, with: .color(GuitarTheme.primary.opacity(0.55)), lineWidth: 5.5)
        context.stroke(hitPath, with: .color(Color.white.opacity(0.95)), lineWidth: 2.6)

        for string in 1...6 {
            let p = proj.point(beat: currentBeat, currentBeat: currentBeat, string: string)
            let r: CGFloat = 3.4 * proj.scale(string: string)
            context.fill(
                Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                with: .color(GuitarTheme.primary)
            )
        }
    }

    // MARK: - Extruded 3D Blocks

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
                // Unnamed multi-note group (e.g., bass + melody pinch): separate blocks + connector
                let pStart = proj.point(beat: group.beat, currentBeat: currentBeat, string: minS)
                let pEnd = proj.point(beat: group.beat, currentBeat: currentBeat, string: maxS)
                let liftStart = 13 * proj.scale(string: minS)
                let liftEnd = 13 * proj.scale(string: maxS)
                var connector = Path()
                connector.move(to: CGPoint(x: pStart.x, y: pStart.y - liftStart))
                connector.addLine(to: CGPoint(x: pEnd.x, y: pEnd.y - liftEnd))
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
        let dCenter = proj.depth(forString: string)
        let dTop = max(-0.07, dCenter - 0.072)
        let dBot = min(1.07, dCenter + 0.072)
        let slotPx = proj.pxPerBeat * CGFloat(max(0.25, minGap))
        let halfW: CGFloat = min(18, max(12, slotPx * 0.36))

        if beats > 1.0 {
            let tailBeats = min(beats - 0.15, 2.2)
            let pHead = proj.point(beat: beat, currentBeat: currentBeat, depth: dCenter)
            let pTail = proj.point(beat: beat + tailBeats, currentBeat: currentBeat, depth: dCenter)
            let lift = 7 * proj.scale(depth: dCenter)
            let ribbonH = 9 * proj.scale(depth: dCenter)
            var tail = Path()
            tail.move(to: CGPoint(x: pHead.x, y: pHead.y - lift - ribbonH / 2))
            tail.addLine(to: CGPoint(x: pTail.x, y: pTail.y - lift - ribbonH / 2))
            tail.addLine(to: CGPoint(x: pTail.x, y: pTail.y - lift + ribbonH / 2))
            tail.addLine(to: CGPoint(x: pHead.x, y: pHead.y - lift + ribbonH / 2))
            tail.closeSubpath()
            context.fill(tail, with: .color(fillColor.opacity(0.32 * alpha)))
        }

        drawExtrudedSlab(
            &context,
            proj: proj,
            beat: beat,
            dTop: dTop,
            dBot: dBot,
            halfWidth: halfW,
            liftHeight: 13,
            fillColor: fillColor,
            alpha: alpha,
            isNextPending: isNextPending
        )

        let center = proj.point(beat: beat, currentBeat: currentBeat, depth: dCenter)
        let s = proj.scale(depth: dCenter)
        let topY = center.y - 13 * s
        let textColor = Color.white.opacity(alpha)
        let fontSize = max(14, Int((15 * s).rounded()))
        let text = resolved(
            "single_\(label)_\(fontSize)_\(Int((alpha * 10).rounded()))",
            Text(label)
                .font(.system(size: CGFloat(fontSize), weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(textColor)
        )
        context.draw(text, at: CGPoint(x: center.x, y: topY))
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
        let dTop = max(-0.07, proj.depth(forString: minS) - 0.068)
        let dBot = min(1.07, proj.depth(forString: maxS) + 0.068)
        let slotPx = proj.pxPerBeat * CGFloat(max(0.25, minGap))
        let halfW: CGFloat = min(24, max(14, slotPx * 0.42))

        drawExtrudedSlab(
            &context,
            proj: proj,
            beat: group.beat,
            dTop: dTop,
            dBot: dBot,
            halfWidth: halfW,
            liftHeight: 14,
            fillColor: fillColor,
            alpha: alpha,
            isNextPending: isNextPending
        )

        let dMid = (dTop + dBot) / 2
        let midPt = proj.point(beat: group.beat, currentBeat: currentBeat, depth: dMid)
        let sMid = proj.scale(depth: dMid)
        let topFaceCenterY = midPt.y - 14 * sMid

        let nameSize = max(16, Int((18 * sMid).rounded()))
        let nameKey = "chord_\(group.label)_\(nameSize)_\(Int((alpha * 10).rounded()))"
        let nameText = resolved(
            nameKey,
            Text(group.label)
                .font(.system(size: CGFloat(nameSize), weight: .heavy, design: .rounded))
                .foregroundStyle(Color.white.opacity(alpha))
        )

        if let stroke = group.stroke {
            let chevron = stroke == "d" ? "∨" : "∧"
            let chevSize = Int((13 * sMid).rounded())
            let chevText = resolved(
                "chev_\(chevron)_\(chevSize)_\(Int((alpha * 10).rounded()))",
                Text(chevron)
                    .font(.system(size: CGFloat(chevSize), weight: .heavy))
                    .foregroundStyle(Color.white.opacity(0.95 * alpha))
            )
            let pTop = proj.point(beat: group.beat, currentBeat: currentBeat, depth: dTop)
            let pBot = proj.point(beat: group.beat, currentBeat: currentBeat, depth: dBot)
            let topLiftY = pTop.y - 14 * proj.scale(depth: dTop)
            let botLiftY = pBot.y - 14 * proj.scale(depth: dBot)
            let span = max(28, botLiftY - topLiftY)

            context.draw(nameText, at: CGPoint(x: midPt.x, y: topFaceCenterY - span * 0.14))
            for idx in 0..<2 {
                let offset = span * (0.12 + CGFloat(idx) * 0.16)
                context.draw(chevText, at: CGPoint(x: midPt.x, y: topFaceCenterY + offset))
            }
        } else {
            context.draw(nameText, at: CGPoint(x: midPt.x, y: topFaceCenterY))
        }
    }

    private func drawExtrudedSlab(
        _ context: inout GraphicsContext,
        proj: HighwayProjection,
        beat: Double,
        dTop: CGFloat,
        dBot: CGFloat,
        halfWidth: CGFloat,
        liftHeight: CGFloat,
        fillColor: Color,
        alpha: Double,
        isNextPending: Bool
    ) {
        let topCenter = proj.point(beat: beat, currentBeat: currentBeat, depth: dTop)
        let botCenter = proj.point(beat: beat, currentBeat: currentBeat, depth: dBot)
        let sTop = proj.scale(depth: dTop)
        let sBot = proj.scale(depth: dBot)

        let hwTop = halfWidth * sTop
        let hwBot = halfWidth * sBot
        let liftTop = liftHeight * sTop
        let liftBot = liftHeight * sBot

        let tl = CGPoint(x: topCenter.x - hwTop, y: topCenter.y - liftTop)
        let tr = CGPoint(x: topCenter.x + hwTop, y: topCenter.y - liftTop)
        let br = CGPoint(x: botCenter.x + hwBot, y: botCenter.y - liftBot)
        let bl = CGPoint(x: botCenter.x - hwBot, y: botCenter.y - liftBot)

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

    private func drawFutureArcsAndBall(_ context: inout GraphicsContext, proj: HighwayProjection) {
        guard !groups.isEmpty else { return }
        let phase = BounceBall.phase(currentBeat: currentBeat, beats: groupBeats)

        func groupDepth(_ group: HighwayGroup) -> CGFloat {
            guard let minS = group.strings.min(), let maxS = group.strings.max() else { return 0.5 }
            let midString = (CGFloat(minS) + CGFloat(maxS)) / 2.0
            return (midString - 1.0) / 5.0
        }

        func topFaceY(depth: CGFloat) -> CGFloat {
            proj.laneY(depth: depth) - 14 * proj.scale(depth: depth)
        }

        // Dotted future arcs for the next 3 hops
        if !reduceMotion {
            let startIdx = max(0, phase.to)
            let endIdx = min(groups.count - 1, startIdx + 3)
            if startIdx < endIdx {
                for idx in startIdx..<endIdx {
                    let g0 = groups[idx]
                    let g1 = groups[idx + 1]
                    let d0 = groupDepth(g0)
                    let d1 = groupDepth(g1)
                    let gap = max(0.25, g1.beat - g0.beat)
                    let arc = BounceBall.arcHeight(gapBeats: gap, pxPerBeat: proj.pxPerBeat)

                    let steps = 8
                    for step in 1..<steps {
                        let u = Double(step) / Double(steps)
                        let beat = g0.beat + (g1.beat - g0.beat) * u
                        let d = d0 + (d1 - d0) * CGFloat(u)
                        let pt = proj.point(beat: beat, currentBeat: currentBeat, depth: d)
                        let s = proj.scale(depth: d)
                        let y = max(12, topFaceY(depth: d) - BounceBall.height(t: u, arc: arc))
                        let r: CGFloat = 2.6 * s
                        let opacity = max(0.35, 0.88 - Double(idx - startIdx) * 0.16)
                        context.fill(
                            Path(ellipseIn: CGRect(x: pt.x - r * 1.2, y: y - r * 1.2, width: r * 2.4, height: r * 2.4)),
                            with: .color(Color.black.opacity(0.14 * opacity))
                        )
                        context.fill(
                            Path(ellipseIn: CGRect(x: pt.x - r, y: y - r, width: r * 2, height: r * 2)),
                            with: .color(.white.opacity(opacity))
                        )
                    }
                }
            }
        }

        // Ball X, Depth, Height
        let ballDepth: CGFloat
        let bounceOffset: CGFloat

        if reduceMotion {
            let targetIdx = nextPendingGroupIndex ?? max(0, phase.to)
            let target = groups[min(groups.count - 1, max(0, targetIdx))]
            ballDepth = groupDepth(target)
            bounceOffset = 0
        } else if isPausedOrWaiting {
            let targetIdx = nextPendingGroupIndex ?? max(0, phase.to)
            let target = groups[min(groups.count - 1, max(0, targetIdx))]
            ballDepth = groupDepth(target)
            bounceOffset = CGFloat(abs(sin(now * 3.8)) * 10.0)
        } else if phase.from < 0 {
            ballDepth = groupDepth(groups[0])
            let arc = BounceBall.arcHeight(gapBeats: max(0.5, groups[0].beat), pxPerBeat: proj.pxPerBeat) * 0.65
            bounceOffset = BounceBall.height(t: phase.t, arc: arc)
        } else if phase.from == phase.to {
            ballDepth = groupDepth(groups[phase.from])
            bounceOffset = 0
        } else {
            let g0 = groups[phase.from]
            let g1 = groups[phase.to]
            let d0 = groupDepth(g0)
            let d1 = groupDepth(g1)
            ballDepth = d0 + (d1 - d0) * CGFloat(phase.t)
            let gap = max(0.25, g1.beat - g0.beat)
            let arc = BounceBall.arcHeight(gapBeats: gap, pxPerBeat: proj.pxPerBeat)
            bounceOffset = BounceBall.height(t: phase.t, arc: arc)
        }

        let ballSurfacePt = proj.point(beat: currentBeat, currentBeat: currentBeat, depth: ballDepth)
        let ballScale = proj.scale(depth: ballDepth)
        let baseTopY = topFaceY(depth: ballDepth)
        let ballX = ballSurfacePt.x
        let ballRadius: CGFloat = 11.5 * ballScale
        let ballY = max(ballRadius + 6, baseTopY - bounceOffset - ballRadius * 0.5)

        // Shadow ellipse on top plane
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

    private func drawMinimap(_ context: inout GraphicsContext, size: CGSize) {
        let padX: CGFloat = 20
        let w = max(40, size.width - padX * 2)
        let barH: CGFloat = 10
        let slabBottom = size.height * 0.88 + 23
        let preferredY = size.height * 0.945 - barH / 2
        let barY = min(size.height - barH - 6, max(slabBottom + 4, preferredY))
        let bgRect = CGRect(x: padX, y: barY, width: w, height: barH)
        context.fill(Path(roundedRect: bgRect, cornerRadius: 5), with: .color(GuitarTheme.background.opacity(0.75)))

        let denom = max(1.0, totalBeats)
        let progress = min(1.0, max(0.0, currentBeat / denom))
        let fillRect = CGRect(x: padX, y: barY, width: w * CGFloat(progress), height: barH)
        context.fill(Path(roundedRect: fillRect, cornerRadius: 5), with: .color(GuitarTheme.primary.opacity(0.45)))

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
            let tick = CGRect(x: segX - 2, y: barY - 2, width: 4, height: barH + 4)
            context.fill(Path(roundedRect: tick, cornerRadius: 2), with: .color(color))
        }

        let cursorX = padX + w * CGFloat(progress)
        let cursor = CGRect(x: cursorX - 3, y: barY - 4, width: 6, height: barH + 8)
        context.fill(Path(roundedRect: cursor, cornerRadius: 3), with: .color(.white))
    }

    // MARK: - Projected Particles & Judgements

    private func drawParticlesAndJudgements(
        _ context: inout GraphicsContext,
        proj: HighwayProjection,
        resolved: (String, Text) -> GraphicsContext.ResolvedText
    ) {
        guard !reduceMotion else { return }

        for p in particles {
            let dt = now - p.createdAt
            guard dt >= 0 && dt < 0.6 else { continue }
            let progress = dt / 0.6
            let origin = proj.point(beat: currentBeat, currentBeat: currentBeat, string: p.string)
            let s = proj.scale(string: p.string)
            let lift = 13 * s
            let px = origin.x + p.velocity.x * CGFloat(dt) * s
            let py = (origin.y - lift) + p.velocity.y * CGFloat(dt) * s + CGFloat(120 * dt * dt)
            let r = CGFloat(4.5 * (1 - progress)) * s
            context.fill(
                Path(ellipseIn: CGRect(x: px - r, y: py - r, width: r * 2, height: r * 2)),
                with: .color(p.color.opacity(1 - progress))
            )
        }

        for j in judgements {
            let dt = now - j.createdAt
            guard dt >= 0 && dt < 0.7 else { continue }
            let alpha = 1 - dt / 0.7
            let origin = proj.point(beat: currentBeat, currentBeat: currentBeat, string: j.string)
            let s = proj.scale(string: j.string)
            let x = origin.x + 48 * s
            let skyRowY = proj.laneY(depth: 0) - 24
            let y = max(24, min(skyRowY, origin.y - 26 * s) - CGFloat(dt * 20))
            let bg = CGRect(x: x - 38, y: y - 13, width: 76, height: 26)
            let pillPath = Path(roundedRect: bg, cornerRadius: 13)
            context.fill(pillPath, with: .color(Color.white.opacity(0.94 * alpha)))
            context.stroke(pillPath, with: .color(GuitarTheme.ink.opacity(0.12 * alpha)), lineWidth: 1)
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
