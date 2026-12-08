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
        reduceMotion: Bool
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
        self.groupBeats = groups.map(\.beat)
    }

    var body: some View {
        Canvas { context, size in
            guard size.width > 20, size.height > 40 else { return }

            let pxPerBeat = min(size.width / 1.4, max(82, size.width / 4.4, 28 / max(0.25, minGap)))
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
            drawMinimap(&context, size: size)
            drawParticlesAndJudgements(&context, proj: proj, resolved: resolved)
        }
    }

    // MARK: - Sky & Stars

    private func drawSkyAndStars(_ context: inout GraphicsContext, size: CGSize, proj: HighwayProjection) {
        let skyRect = CGRect(origin: .zero, size: size)
        context.fill(
            Path(skyRect),
            with: .linearGradient(
                Gradient(colors: [
                    GuitarTheme.color(0x0B061D),
                    GuitarTheme.color(0x1C1044),
                    GuitarTheme.color(0x11092B),
                ]),
                startPoint: .zero,
                endPoint: CGPoint(x: 0, y: size.height)
            )
        )

        let horizonY = size.height * proj.boardTop
        let horizonGlow = CGRect(x: 0, y: horizonY - 40, width: size.width, height: 80)
        context.fill(
            Path(horizonGlow),
            with: .linearGradient(
                Gradient(colors: [.clear, GuitarTheme.primary.opacity(0.24), .clear]),
                startPoint: CGPoint(x: 0, y: horizonGlow.minY),
                endPoint: CGPoint(x: 0, y: horizonGlow.maxY)
            )
        )

        let driftBase = reduceMotion ? 0 : now
        for i in 0..<28 {
            let fx = CGFloat((i * 73 + 19) % 100) / 100.0
            let fy = CGFloat((i * 41 + 7) % 100) / 100.0
            let speed = 0.008 + CGFloat(i % 4) * 0.004
            let shiftedX = (fx - CGFloat(driftBase) * speed).truncatingRemainder(dividingBy: 1.0)
            let x = (shiftedX < 0 ? shiftedX + 1.0 : shiftedX) * size.width
            let y = 10 + fy * max(20, horizonY - 22)
            let radius: CGFloat = i % 5 == 0 ? 1.8 : 1.1
            let twinkle = reduceMotion ? 0.55 : (0.35 + 0.45 * abs(sin(now * (0.9 + Double(i % 3) * 0.4) + Double(i))))
            context.fill(
                Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                with: .color(Color.white.opacity(twinkle * 0.65))
            )
        }
    }

    // MARK: - Fretboard Slab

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
                    GuitarTheme.color(0x281A52),
                    GuitarTheme.color(0x1E1240),
                ]),
                startPoint: CGPoint(x: proj.vanishX, y: topY),
                endPoint: CGPoint(x: proj.vanishX, y: bottomY)
            )
        )

        // Darker extruded front edge of fretboard
        let frontEdgeH: CGFloat = 11
        let frontRect = CGRect(x: nearLeft, y: bottomY, width: nearRight - nearLeft, height: frontEdgeH)
        context.fill(
            Path(frontRect),
            with: .linearGradient(
                Gradient(colors: [GuitarTheme.color(0x140B30), GuitarTheme.color(0x0B051B)]),
                startPoint: CGPoint(x: nearLeft, y: bottomY),
                endPoint: CGPoint(x: nearLeft, y: bottomY + frontEdgeH)
            )
        )

        context.stroke(topPath, with: .color(.white.opacity(0.14)), lineWidth: 1.2)

        if combo >= 10 {
            let feverColor = combo >= 20 ? GuitarTheme.pink : GuitarTheme.gold
            let pulse = reduceMotion ? 0.8 : (0.58 + 0.38 * abs(sin(now * 5.2)))
            var rails = Path()
            rails.move(to: CGPoint(x: farLeft, y: topY))
            rails.addLine(to: CGPoint(x: nearLeft, y: bottomY))
            rails.move(to: CGPoint(x: farRight, y: topY))
            rails.addLine(to: CGPoint(x: nearRight, y: bottomY))
            rails.move(to: CGPoint(x: farLeft, y: topY))
            rails.addLine(to: CGPoint(x: farRight, y: topY))

            context.stroke(rails, with: .color(feverColor.opacity(0.16 * pulse)), lineWidth: 10)
            context.stroke(rails, with: .color(feverColor.opacity(0.42 * pulse)), lineWidth: 4.5)
            context.stroke(rails, with: .color(feverColor.opacity(0.88 * pulse)), lineWidth: 1.8)
        }

        var bevel = Path()
        bevel.move(to: CGPoint(x: nearLeft, y: bottomY))
        bevel.addLine(to: CGPoint(x: nearRight, y: bottomY))
        context.stroke(bevel, with: .color(.white.opacity(0.22)), lineWidth: 1.5)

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
            var line = Path()
            line.move(to: CGPoint(x: pFar.x, y: slab.topY))
            line.addLine(to: CGPoint(x: pNear.x, y: slab.bottomY))
            context.stroke(
                line,
                with: .color(.white.opacity(isBar ? 0.28 : 0.08)),
                lineWidth: isBar ? 1.6 : 1.0
            )

            if isBar {
                let barNumber = beatIdx / bpb + 1
                let label = resolved(
                    "bar_\(barNumber)",
                    Text("\(barNumber)")
                        .font(.system(size: 11, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.58))
                )
                context.draw(label, at: CGPoint(x: pFar.x + 8, y: slab.topY - 10))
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
                context.fill(Path(rect), with: .color(Color.red.opacity(alpha)))
            }

            var path = Path()
            let isWound = string >= 4
            let stringColor = isWound
                ? GuitarTheme.gold.opacity(0.76)
                : Color(white: 0.88).opacity(0.72)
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
                context.stroke(path, with: .color(GuitarTheme.mint.opacity(0.45 * decay)), lineWidth: thickness + 3.2)
                context.stroke(path, with: .color(Color.white.opacity(0.92 * decay)), lineWidth: thickness + 0.5)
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

        context.stroke(hitPath, with: .color(GuitarTheme.mint.opacity(0.20)), lineWidth: 12)
        context.stroke(hitPath, with: .color(GuitarTheme.mint.opacity(0.45)), lineWidth: 6)
        context.stroke(hitPath, with: .color(GuitarTheme.mint), lineWidth: 2.8)

        for string in 1...6 {
            let p = proj.point(beat: currentBeat, currentBeat: currentBeat, string: string)
            let r: CGFloat = 3.2 * proj.scale(string: string)
            context.fill(
                Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)),
                with: .color(GuitarTheme.mint.opacity(0.85))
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
        let textColor = (grade == .perfect || grade == .good ? GuitarTheme.onMint : Color.white).opacity(alpha)
        let fontSize = Int((14 * s).rounded())
        let text = resolved(
            "single_\(label)_\(fontSize)_\(grade == .perfect || grade == .good ? "m" : "w")_\(Int((alpha * 10).rounded()))",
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
        let halfW: CGFloat = min(22, max(13, slotPx * 0.40))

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

        let nameSize = Int((16 * sMid).rounded())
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

        // Top face (lighter)
        var topFace = Path()
        topFace.move(to: tl)
        topFace.addLine(to: tr)
        topFace.addLine(to: br)
        topFace.addLine(to: bl)
        topFace.closeSubpath()
        context.fill(topFace, with: .color(fillColor.opacity(alpha)))
        context.fill(topFace, with: .color(Color.white.opacity(0.16 * alpha)))

        if isNextPending {
            context.stroke(topFace, with: .color(GuitarTheme.mint.opacity(0.32)), lineWidth: 7)
            context.stroke(topFace, with: .color(GuitarTheme.mint.opacity(0.70)), lineWidth: 3.5)
            context.stroke(topFace, with: .color(.white.opacity(0.95)), lineWidth: 1.8)
        } else {
            context.stroke(topFace, with: .color(.white.opacity(0.22 * alpha)), lineWidth: 1)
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
                        let opacity = max(0.18, 0.55 - Double(idx - startIdx) * 0.14)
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

        // Glowing white ball
        let outerGlowR = ballRadius * 1.9
        let innerGlowR = ballRadius * 1.4
        context.fill(
            Path(ellipseIn: CGRect(x: ballX - outerGlowR, y: ballY - outerGlowR, width: outerGlowR * 2, height: outerGlowR * 2)),
            with: .color(GuitarTheme.mint.opacity(0.18))
        )
        context.fill(
            Path(ellipseIn: CGRect(x: ballX - innerGlowR, y: ballY - innerGlowR, width: innerGlowR * 2, height: innerGlowR * 2)),
            with: .color(GuitarTheme.mint.opacity(0.34))
        )

        let ballRect = CGRect(x: ballX - ballRadius, y: ballY - ballRadius, width: ballRadius * 2, height: ballRadius * 2)
        context.fill(
            Path(ellipseIn: ballRect),
            with: .radialGradient(
                Gradient(colors: [.white, GuitarTheme.color(0xD8FFF0)]),
                center: CGPoint(x: ballX - ballRadius * 0.25, y: ballY - ballRadius * 0.25),
                startRadius: 1,
                endRadius: ballRadius * 1.2
            )
        )
        context.stroke(Path(ellipseIn: ballRect), with: .color(GuitarTheme.mint.opacity(0.8)), lineWidth: 1.5)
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
            let y = max(proj.laneY(depth: 0.10), origin.y - 24 * s - CGFloat(dt * 24))
            let bg = CGRect(x: x - 38, y: y - 13, width: 76, height: 26)
            context.fill(
                Path(roundedRect: bg, cornerRadius: 13),
                with: .color(GuitarTheme.background.opacity(0.84 * alpha))
            )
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
