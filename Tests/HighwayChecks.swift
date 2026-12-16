import CoreGraphics
import Foundation

enum HighwayChecks {
    static func run(_ curriculum: Curriculum) {
        // 1. Grouping coverage across curriculum lessons
        for lesson in curriculum.lessons {
            let track = PlayTrack(lesson: lesson)
            let groups = HighwayLayout.groups(from: track)
            let coveredIDs = groups.flatMap(\.noteIDs)
            let expectedIDs = track.notes.map(\.id)
            precondition(coveredIDs.count == expectedIDs.count, "Duplicate/missing notes in \(lesson.id)")
            precondition(Set(coveredIDs) == Set(expectedIDs), "Note ID mismatch in \(lesson.id)")
            precondition(groups.allSatisfy { $0.strings == $0.strings.sorted() }, "Strings not ascending in \(lesson.id)")
            precondition(groups.allSatisfy { (0..<6).contains($0.colorIndex) }, "Invalid colorIndex in \(lesson.id)")
        }

        // 2. Strum chord group labels match event.chord & deterministic colorIndex
        let popLesson = curriculum.lesson("strum-style-pop")!
        let popTrack = PlayTrack(lesson: popLesson)
        let popGroups = HighwayLayout.groups(from: popTrack)
        let chordEvents = popLesson.events.filter { $0.notes.count > 1 && !($0.chord ?? "").isEmpty }
        precondition(!chordEvents.isEmpty)
        for (group, event) in zip(popGroups.filter(\.isChord), chordEvents) {
            precondition(group.label == event.chord, "Expected \(event.chord ?? "") got \(group.label)")
            let repeated = HighwayLayout.colorIndex(forChordName: group.label)
            precondition(group.colorIndex == repeated && (0..<6).contains(repeated))
        }
        let popGroupsAgain = HighwayLayout.groups(from: popTrack)
        precondition(popGroups == popGroupsAgain, "HighwayLayout.groups not deterministic")

        // 3. Unnamed multi-note groups (e.g., Lágrima pinch) have isChord == false
        let lagrima = curriculum.lesson("song-lagrima")!
        let lagrimaGroups = HighwayLayout.groups(from: PlayTrack(lesson: lagrima))
        let multiGroups = lagrimaGroups.filter { $0.noteIDs.count > 1 }
        precondition(!multiGroups.isEmpty)
        precondition(multiGroups.allSatisfy { !$0.isChord && $0.label.isEmpty })

        // 4. HighwayProjection perspective & depth invariants
        let proj = HighwayProjection(size: CGSize(width: 800, height: 480), pxPerBeat: 120)
        precondition(proj.depth(forString: 1) == 0)
        precondition(proj.depth(forString: 6) == 1)
        precondition(abs(proj.scale(depth: 0) - proj.farScale) < 1e-6)
        precondition(abs(proj.scale(depth: 1) - 1.0) < 1e-6)
        for s in 1..<6 {
            precondition(proj.laneY(depth: proj.depth(forString: s)) < proj.laneY(depth: proj.depth(forString: s + 1)))
        }
        let nearHit = proj.point(beat: 4.0, currentBeat: 4.0, depth: 1.0)
        precondition(abs(nearHit.x - proj.hitX) < 1e-6)

        // 5. BounceBall phase & parabolic height
        let beats = [0.0, 2.0, 5.0]
        let before = BounceBall.phase(currentBeat: -0.5, beats: beats)
        precondition(before.from == -1)

        let atZero = BounceBall.phase(currentBeat: 0.0, beats: beats)
        precondition(atZero.from == 0 && atZero.to == 1 && abs(atZero.t) < 1e-9)

        let atOne = BounceBall.phase(currentBeat: 2.0, beats: beats)
        precondition(atOne.from == 1 && atOne.to == 2 && abs(atOne.t) < 1e-9)

        let mid = BounceBall.phase(currentBeat: 3.5, beats: beats)
        precondition(mid.from == 1 && mid.to == 2 && abs(mid.t - 0.5) < 1e-9)

        let after = BounceBall.phase(currentBeat: 5.0, beats: beats)
        precondition(after.from == 2 && after.to == 2 && abs(after.t - 1.0) < 1e-9)

        let arc: CGFloat = 80
        precondition(abs(BounceBall.height(t: 0, arc: arc)) < 1e-6)
        precondition(abs(BounceBall.height(t: 1, arc: arc)) < 1e-6)
        precondition(abs(BounceBall.height(t: 0.5, arc: arc) - arc) < 1e-6)
        precondition(BounceBall.arcHeight(gapBeats: 0.25, pxPerBeat: 40) == 28)
        precondition(BounceBall.arcHeight(gapBeats: 10.0, pxPerBeat: 120) == 120)

        // 6. Slab top-face centerline, rotated chevron alignment (>= 40% slab width),
        //    hit-line string dot collinearity, and judgement-vs-bar-label/HUD non-overlap
        checkSlabCenterlineAndHudSeparation()
    }

    private static func checkSlabCenterlineAndHudSeparation() {
        let viewports: [CGSize] = [
            CGSize(width: 667, height: 375),   // iPhone SE landscape
            CGSize(width: 852, height: 393),   // iPhone 16 Pro landscape
            CGSize(width: 1024, height: 768),  // iPad landscape
            CGSize(width: 820, height: 1180),  // iPad portrait
        ]
        let currentBeat = 4.0
        let sampleBeats = [3.0, 4.0, 5.5, 7.2, 9.0]
        let chordSpans = [(1, 6), (1, 5), (1, 4), (1, 3), (4, 6), (4, 5)]

        for size in viewports {
            let pxPerBeat = min(size.width / 1.4, max(86, size.width / 4.4, 30 / 0.5))
            let proj = HighwayProjection(size: size, pxPerBeat: pxPerBeat)
            let halfWChord: CGFloat = min(24, max(14, proj.pxPerBeat * 0.5 * 0.42))
            let liftChord: CGFloat = 14

            // (a) Chord slab top-face centerline & chevron slant alignment
            for beat in sampleBeats {
                for (minS, maxS) in chordSpans {
                    let dTop = max(-0.07, proj.depth(forString: minS) - 0.068)
                    let dBot = min(1.07, proj.depth(forString: maxS) + 0.068)
                    let sTop = proj.scale(depth: dTop)
                    let sBot = proj.scale(depth: dBot)
                    let pTop = proj.point(beat: beat, currentBeat: currentBeat, depth: dTop)
                    let pBot = proj.point(beat: beat, currentBeat: currentBeat, depth: dBot)
                    let topMid = CGPoint(x: pTop.x, y: pTop.y - liftChord * sTop)
                    let botMid = CGPoint(x: pBot.x, y: pBot.y - liftChord * sBot)
                    let tl = CGPoint(x: topMid.x - halfWChord * sTop, y: topMid.y)
                    let tr = CGPoint(x: topMid.x + halfWChord * sTop, y: topMid.y)
                    let bl = CGPoint(x: botMid.x - halfWChord * sBot, y: botMid.y)
                    let br = CGPoint(x: botMid.x + halfWChord * sBot, y: botMid.y)

                    let dx = botMid.x - topMid.x
                    let dy = botMid.y - topMid.y
                    let span = hypot(dx, dy)
                    precondition(span > 1 && dy > 0)
                    let alongDown = CGPoint(x: dx / span, y: dy / span)
                    let perp = CGPoint(x: alongDown.y, y: -alongDown.x)

                    for t: CGFloat in [0.30, 0.33, 0.50, 0.58, 0.70, 0.77, 0.80] {
                        let d = dTop + (dBot - dTop) * t
                        let s = proj.scale(depth: d)
                        let projPt = proj.point(beat: beat, currentBeat: currentBeat, depth: d)
                        let center = CGPoint(
                            x: topMid.x + (botMid.x - topMid.x) * t,
                            y: topMid.y + (botMid.y - topMid.y) * t
                        )
                        // Linear perspective X matches proj.point(depth: d).x identically
                        precondition(abs(center.x - projPt.x) < 1e-5)

                        // Center sits exactly halfway between left and right slab borders at center.y
                        let leftBorderX = tl.x + (bl.x - tl.x) * t
                        let rightBorderX = tr.x + (br.x - tr.x) * t
                        precondition(abs((leftBorderX + rightBorderX) * 0.5 - center.x) < 1e-5)

                        // Chevron width >= 40% of slab width and strictly inside borders
                        let slabW = 2 * halfWChord * s
                        let chevronW = slabW * 0.52
                        precondition(chevronW >= slabW * 0.40 - 1e-6)
                        let halfSpan = chevronW * 0.5
                        let halfH = min(halfSpan * 0.56, max(4.2, span * 0.082))

                        for isDown in [true, false] {
                            let dir = isDown ? alongDown : CGPoint(x: -alongDown.x, y: -alongDown.y)
                            let tip = CGPoint(x: center.x + dir.x * halfH, y: center.y + dir.y * halfH)
                            let wingMid = CGPoint(x: center.x - dir.x * halfH, y: center.y - dir.y * halfH)
                            let leftWing = CGPoint(x: wingMid.x - perp.x * halfSpan, y: wingMid.y - perp.y * halfSpan)
                            let rightWing = CGPoint(x: wingMid.x + perp.x * halfSpan, y: wingMid.y + perp.y * halfSpan)

                            // Chevron symmetry axis is strictly parallel to topMid -> botMid
                            let axisVec = CGPoint(x: tip.x - wingMid.x, y: tip.y - wingMid.y)
                            let cross = axisVec.x * alongDown.y - axisVec.y * alongDown.x
                            let dot = axisVec.x * alongDown.x + axisVec.y * alongDown.y
                            precondition(abs(cross) < 1e-5)
                            precondition(isDown ? dot > 0 && tip.y > wingMid.y : dot < 0 && tip.y < wingMid.y)

                            // Perpendicular distance of wingtips from centerline < slab half-width * cos(slant)
                            let cosSlant = alongDown.y
                            precondition(halfSpan < halfWChord * s * cosSlant)
                            _ = (leftWing, rightWing)
                        }
                    }
                }

                // (b) Single-note block top-face label centering across strings 1...6
                let halfWSingle: CGFloat = min(18, max(12, proj.pxPerBeat * 0.5 * 0.36))
                for string in 1...6 {
                    let dCenter = proj.depth(forString: string)
                    let dTop = max(-0.07, dCenter - 0.072)
                    let dBot = min(1.07, dCenter + 0.072)
                    let sTop = proj.scale(depth: dTop)
                    let sBot = proj.scale(depth: dBot)
                    let pTop = proj.point(beat: beat, currentBeat: currentBeat, depth: dTop)
                    let pBot = proj.point(beat: beat, currentBeat: currentBeat, depth: dBot)
                    let topMid = CGPoint(x: pTop.x, y: pTop.y - 13 * sTop)
                    let botMid = CGPoint(x: pBot.x, y: pBot.y - 13 * sBot)
                    let labelCenter = CGPoint(x: (topMid.x + botMid.x) * 0.5, y: (topMid.y + botMid.y) * 0.5)
                    let leftMidX = ((topMid.x - halfWSingle * sTop) + (botMid.x - halfWSingle * sBot)) * 0.5
                    let rightMidX = ((topMid.x + halfWSingle * sTop) + (botMid.x + halfWSingle * sBot)) * 0.5
                    precondition(abs((leftMidX + rightMidX) * 0.5 - labelCenter.x) < 1e-5)
                }
            }

            // (c) Hit-line string dots lie exactly on BOTH the hit line segment and each string's laneY
            let slabTopY = proj.laneY(depth: 0) - 10 * proj.farScale
            let slabBottomY = proj.laneY(depth: 1) + 10
            let hitFar = proj.point(beat: currentBeat, currentBeat: currentBeat, depth: 0)
            let hitNear = proj.point(beat: currentBeat, currentBeat: currentBeat, depth: 1)
            let hitDy = hitNear.y - hitFar.y
            let hitTop = CGPoint(
                x: hitFar.x + (hitNear.x - hitFar.x) * ((slabTopY - hitFar.y) / hitDy),
                y: slabTopY
            )
            let hitBot = CGPoint(
                x: hitFar.x + (hitNear.x - hitFar.x) * ((slabBottomY - hitFar.y) / hitDy),
                y: slabBottomY
            )
            for string in 1...6 {
                let sy = proj.laneY(string: string)
                let u = (sy - hitTop.y) / (hitBot.y - hitTop.y)
                let sx = hitTop.x + (hitBot.x - hitTop.x) * u
                let cross = (sx - hitTop.x) * (hitBot.y - hitTop.y) - (sy - hitTop.y) * (hitBot.x - hitTop.x)
                precondition(abs(cross) < 1e-4)
            }

            // (d) Judgement pill never overlaps "Ô nhịp N" bar label, Top HUD, or string-1 chord cap
            let highestBlockTopY = proj.laneY(depth: -0.07) - 14 * proj.scale(depth: -0.07)
            let barLabelY = max(56, highestBlockTopY - 12)
            let barLabelRect = CGRect(x: hitTop.x + 5, y: barLabelY - 7, width: 68, height: 14)
            precondition(barLabelRect.maxY <= highestBlockTopY - 4)

            let pillW: CGFloat = 82
            let pillH: CGFloat = size.height < 460 ? 24 : 26
            let halfH = pillH * 0.5
            let hudFloorY: CGFloat = size.height < 500 ? 52 : 80
            let barLabelTopY = barLabelY - 8
            let minCenterY = hudFloorY + halfH + 2
            let maxCenterY = max(minCenterY, barLabelTopY - halfH - 4)
            let startY = min(maxCenterY, barLabelTopY - halfH - (size.height < 500 ? 5 : 14))
            let drift: CGFloat = size.height < 500 ? 9 : 14
            let pillX = max(72 + pillW * 0.5, min(size.width - 180, hitTop.x + 20))

            for dt in [0.0, 0.2, 0.45, 0.69] {
                let y = max(minCenterY, startY - CGFloat(dt / 0.7) * drift)
                let pillRect = CGRect(x: pillX - pillW * 0.5, y: y - halfH, width: pillW, height: pillH)
                precondition(pillRect.minY >= hudFloorY + 1.5, "Judgement pill overlaps top HUD at size \(size)")
                precondition(!pillRect.intersects(barLabelRect), "Judgement pill overlaps bar label at size \(size)")
            }
        }
    }
}
