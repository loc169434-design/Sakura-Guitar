import Foundation
import CoreGraphics

/// Image evidence supplements missing beam detections. It only returns a result when a long
/// horizontal stroke meets a real stem; ordinary staff lines and nearby text do not qualify.
nonisolated struct OMRBeamReader: Sendable {
    let ink: [UInt8]
    let width: Int
    let height: Int

    private struct Stem {
        let x: Int
        let tip: Int
        let direction: Int
        let length: Int
    }

    struct Link {
        let left: MusicSymbol
        let right: MusicSymbol
        let start: CGPoint
        let end: CGPoint

        func crosses(_ symbol: MusicSymbol, spacing: Double) -> Bool {
            let x = symbol.rect.midX
            guard x > start.x + 0.30 * spacing, x < end.x - 0.30 * spacing else { return false }
            let y = start.y + (x - start.x) * (end.y - start.y) / (end.x - start.x)
            return abs(symbol.rect.midY - y) < 0.55 * spacing
        }
    }

    private func black(_ x: Int, _ y: Int) -> Bool {
        x >= 0 && x < width && y >= 0 && y < height && ink[y * width + x] == 1
    }

    private func stems(_ head: MusicSymbol, spacing s: Double) -> [Stem] {
        var stems: [Stem] = []
        let cy = Int(head.rect.midY.rounded())
        for direction in [-1, 1] {
            let side = Double(-direction)
            let lo = Int((head.rect.midX + side * 0.30 * s).rounded())
            let hi = Int((head.rect.midX + side * 0.90 * s).rounded())
            for x in min(lo, hi)...max(lo, hi) {
                var last = -1
                for distance in 0...Int(8 * s) {
                    if black(x, cy + direction * distance) { last = distance }
                    if distance - last >= 2 { break }
                }
                if last >= Int((2.35 * s).rounded()), last < Int((7.8 * s).rounded()) {
                    stems.append(Stem(x: x, tip: cy + direction * last, direction: direction, length: last))
                }
            }
        }
        return stems
    }

    func links(heads: [MusicSymbol], spacing: Double) -> [Link] {
        let ordered = heads.filter { $0.kind == .noteheadBlack }.sorted { $0.rect.midX < $1.rect.midX }
        let tips = ordered.map { stems($0, spacing: spacing) }
        var links: [Link] = []
        for i in ordered.indices {
            for j in (i + 1)..<ordered.count {
                let distance = ordered[j].rect.midX - ordered[i].rect.midX
                if distance > 10 * spacing { break }
                if distance < 1.5 * spacing { continue }
                var match: Link?
                for a in tips[i] {
                    for b in tips[j] {
                        if let offset = linked(a, b, spacing: spacing) {
                            match = Link(left: ordered[i], right: ordered[j],
                                         start: CGPoint(x: a.x, y: a.tip + offset),
                                         end: CGPoint(x: b.x, y: b.tip + offset))
                            break
                        }
                    }
                    if match != nil { break }
                }
                if let match { links.append(match) }
            }
        }
        return links
    }

    private func linked(_ a: Stem, _ b: Stem, spacing: Double) -> Int? {
        let length = b.x - a.x
        guard a.direction == b.direction, Double(length) >= 1.4 * spacing,
              Double(abs(a.tip - b.tip)) <= 0.38 * Double(length) else { return nil }
        let margin = max(2, Int((0.35 * spacing).rounded()))
        let start = a.x + margin, end = b.x - margin
        guard start <= end else { return nil }
        let slope = Double(b.tip - a.tip) / Double(length)
        let samples = Double(end - start + 1)
        for offset in -1...1 {
            var connected = 0, distinct = 0
            for x in start...end {
                let y = a.tip + Int((Double(x - a.x) * slope).rounded()) + offset
                if black(x, y) {
                    connected += 1
                    if !black(a.x - margin, y) && !black(b.x + margin, y) { distinct += 1 }
                }
            }
            if Double(connected) >= 0.76 * samples, Double(distinct) >= 0.26 * samples { return offset }
        }
        return nil
    }

    func matchesStem(_ symbol: MusicSymbol, heads: [MusicSymbol], spacing: Double) -> Bool {
        let tips = heads.filter { $0.kind == .noteheadBlack }.flatMap { stems($0, spacing: spacing) }
        guard !tips.isEmpty else { return true }
        return tips.contains { stem in
            symbol.rect.maxY >= Double(stem.tip) - 1.7 * spacing
                && symbol.rect.minY <= Double(stem.tip) + 1.7 * spacing
        }
    }

    func beamCount(heads: [MusicSymbol], staff: OMRStaff) -> Int? {
        let s = staff.spacing
        var result = 0
        for head in heads where head.kind == .noteheadBlack {
            let stems = stems(head, spacing: s)
            // Antialiasing can put the apparent end of a stem on either of two columns.
            for stem in stems.sorted(by: { $0.length > $1.length }).prefix(3) {
                for side in [-1, 1] {
                    var bands = 0, previous = false, close = false
                    for distance in -Int(1.6 * s)...Int(1.6 * s) {
                        let y = stem.tip + distance
                        let linePosition = (Double(y) - staff.top) / s
                        let onStaffLine = abs(linePosition - linePosition.rounded()) * s <= Double(staff.thickness) / 2
                        var beam = false
                        if !onStaffLine {
                            let samples = max(1, Int(0.35 * s))...max(2, Int(1.65 * s))
                            let coverage = samples.filter { black(stem.x + side * $0, y) }.count
                            beam = Double(coverage) / Double(samples.count) >= 0.85
                        }
                        if beam {
                            if !previous { bands += 1 }
                            if abs(Double(distance)) <= s { close = true }
                        }
                        if !onStaffLine { previous = beam }
                    }
                    // Count each side independently: a sloping single beam crosses the left
                    // and right samples at different heights, but is still only one beam.
                    if close || bands >= 2 { result = max(result, min(2, bands)) }
                }
            }
        }
        return result == 0 ? nil : result
    }
}
