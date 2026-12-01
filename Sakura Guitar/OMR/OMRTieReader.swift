import CoreGraphics

/// Checks for a continuous curved stroke between adjacent notes of the same pitch.
nonisolated struct OMRTieReader: Sendable {
    let ink: [UInt8]
    let width: Int
    let height: Int

    private struct Sample {
        let x: Int
        let base: Double
        let fraction: Double
        let arc: Double
    }

    func connects(_ left: CGRect, _ right: CGRect, spacing: Double) -> Bool {
        let span = right.midX - left.midX
        guard (2.5 * spacing...21 * spacing).contains(span),
              abs(left.midY - right.midY) <= 0.45 * spacing else { return false }
        let margin = Int((0.32 * spacing).rounded())
        let start = Int(left.midX.rounded()) + margin
        let end = Int(right.midX.rounded()) - margin
        guard start < end else { return false }
        let samples = stride(from: start, through: end, by: max(1, (end - start) / 80)).map { x in
            let t = min(1, max(0, (Double(x) - left.midX) / span))
            return Sample(x: x, base: left.midY + (right.midY - left.midY) * t, fraction: t, arc: 4 * t * (1 - t))
        }
        let increment = max(1, Int(0.15 * spacing))
        let tolerance = max(1, Int((0.16 * spacing).rounded()))
        let offsets = [0] + (1...tolerance).flatMap { [-$0, $0] }
        for side in [-1.0, 1.0] {
            for gap in stride(from: max(1, Int((0.16 * spacing).rounded())), through: Int((0.8 * spacing).rounded()), by: increment) {
                for rise in stride(from: Int((0.5 * spacing).rounded()), through: Int((2.2 * spacing).rounded()), by: increment) {
                    if followsCurve(samples, side: side, gap: Double(gap), rise: Double(rise),
                                    offsets: offsets, minimumCurvature: max(1.7, 0.28 * spacing)) { return true }
                }
            }
        }
        return false
    }

    private func followsCurve(_ samples: [Sample], side: Double, gap: Double, rise: Double,
                              offsets: [Int], minimumCurvature: Double) -> Bool {
        var matches = 0
        var misses = 0
        var middleSum = 0.0
        var edgeSum = 0.0
        var middleCount = 0
        var edgeCount = 0
        for sample in samples {
            let y = Int((sample.base + side * (gap + rise * sample.arc)).rounded())
            if let offset = offsets.first(where: { offset in
                let row = y + offset
                return (0..<width).contains(sample.x) && (0..<height).contains(row) && ink[row * width + sample.x] == 1
            }) {
                let deviation = Double(y + offset) - sample.base
                matches += 1
                misses = 0
                if (0.35...0.65).contains(sample.fraction) { middleSum += deviation; middleCount += 1 }
                if sample.fraction < 0.18 || sample.fraction > 0.82 { edgeSum += deviation; edgeCount += 1 }
            } else {
                misses += 1
                if misses > max(2, samples.count / 12) { return false }
            }
        }
        guard Double(matches) >= 0.94 * Double(samples.count), middleCount > 0, edgeCount > 0 else { return false }
        // A straight staff line can fit a shallow curve within tolerance, but the ink itself must bend.
        return side * (middleSum / Double(middleCount) - edgeSum / Double(edgeCount)) >= minimumCurvature
    }
}
