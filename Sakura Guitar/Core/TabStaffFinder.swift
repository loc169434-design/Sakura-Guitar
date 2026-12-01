import Foundation
import CoreGraphics

/// Detected 6-line guitar TAB staff in normalized (top-left origin, dark-on-light) image coordinates.
struct TabStaff: Equatable, Sendable {
    let lineYs: [Double] // 6 lines from top (string 1 / high E) to bottom (string 6 / low E) at referenceX
    let spacing: Double
    let left: Int
    let right: Int
    let slope: Double
    let referenceX: Double

    init(lineYs: [Double], spacing: Double, left: Int, right: Int, slope: Double = 0.0, referenceX: Double = 0.0) {
        self.lineYs = lineYs
        self.spacing = spacing
        self.left = left
        self.right = right
        self.slope = slope
        self.referenceX = referenceX
    }

    var top: Double { lineYs.first ?? 0 }
    var bottom: Double { lineYs.last ?? 0 }
    var centerY: Double { (top + bottom) / 2.0 }

    /// 11*s square-tile strip crop height matching TabOMRDataGen and TabSymbolDetector.
    func cropRect(imageWidth: Int, imageHeight: Int) -> CGRect {
        let maxTilt = abs(slope) * Double(imageWidth) * 0.5
        let cropHeight = max(16.0, spacing * 11.0 + maxTilt * 1.5)
        let minY = (centerY - cropHeight / 2.0).rounded(.down)
        return CGRect(x: 0, y: minY, width: Double(imageWidth), height: cropHeight)
            .intersection(CGRect(x: 0, y: 0, width: Double(imageWidth), height: Double(imageHeight)))
    }

    /// Maps a top-down (x, y) coordinate to guitar string 1 (top) ... 6 (bottom), or nil if outside tolerance.
    func stringIndex(forTopDownY y: Double, atX x: Double? = nil, toleranceFactor: Double = 0.72) -> Int? {
        guard lineYs.count == 6 else { return nil }
        let yShift = x.map { slope * ($0 - referenceX) } ?? 0.0
        var bestIdx = 0
        var bestDist = Double.greatestFiniteMagnitude
        for (i, ly) in lineYs.enumerated() {
            let d = abs(y - (ly + yShift))
            if d < bestDist {
                bestDist = d
                bestIdx = i
            }
        }
        return bestDist <= spacing * toleranceFactor ? (bestIdx + 1) : nil
    }
}

/// Grayscale page raster normalized so dark ink (< 128) sits on bright paper (>= 160).
struct TabPageRaster: @unchecked Sendable {
    let width: Int
    let height: Int
    let pixels: [UInt8]
    let wasInverted: Bool
    let normalizedCGImage: CGImage

    init?(cgImage: CGImage, maxDimension: Int = 2200) {
        let srcW = cgImage.width
        let srcH = cgImage.height
        guard srcW >= 32, srcH >= 32 else { return nil }

        let longest = max(srcW, srcH)
        let scale = longest > maxDimension ? Double(maxDimension) / Double(longest) : 1.0
        let w = max(32, Int((Double(srcW) * scale).rounded()))
        let h = max(32, Int((Double(srcH) * scale).rounded()))

        var buf = [UInt8](repeating: 255, count: w * h)
        let graySpace = CGColorSpaceCreateDeviceGray()
        let ok = buf.withUnsafeMutableBytes { raw -> Bool in
            guard let ptr = raw.baseAddress,
                  let ctx = CGContext(
                      data: ptr,
                      width: w,
                      height: h,
                      bitsPerComponent: 8,
                      bytesPerRow: w,
                      space: graySpace,
                      bitmapInfo: CGImageAlphaInfo.none.rawValue
                  ) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }

        var sum: Int = 0
        for p in buf { sum += Int(p) }
        let meanLum = Double(sum) / Double(buf.count)
        let inverted = meanLum < 110.0
        if inverted {
            for i in buf.indices {
                buf[i] = 255 &- buf[i]
            }
        }

        var outCG: CGImage?
        buf.withUnsafeMutableBytes { raw in
            if let ptr = raw.baseAddress,
               let ctx = CGContext(
                   data: ptr,
                   width: w,
                   height: h,
                   bitsPerComponent: 8,
                   bytesPerRow: w,
                   space: graySpace,
                   bitmapInfo: CGImageAlphaInfo.none.rawValue
               ) {
                outCG = ctx.makeImage()
            }
        }
        guard let normalizedCGImage = outCG else { return nil }

        self.width = w
        self.height = h
        self.pixels = buf
        self.wasInverted = inverted
        self.normalizedCGImage = normalizedCGImage
    }

    /// Extracts an H = 11 * spacing strip centered vertically on the 6-line staff, padding paper-white if near edges.
    func staffStripCrop(for staff: TabStaff) -> (image: CGImage, origin: CGPoint)? {
        let s = staff.spacing
        let x0 = max(0, Int((Double(staff.left) - 2.0 * s).rounded(.down)))
        let x1 = min(width, Int((Double(staff.right) + 2.0 * s).rounded(.up)))
        let cropW = x1 - x0
        let cropH = max(32, Int((s * 11.0).rounded()))
        let y0 = Int((staff.centerY - Double(cropH) / 2.0).rounded(.down))
        guard cropW >= 32 else { return nil }

        let fill: UInt8 = 248
        var buf = [UInt8](repeating: fill, count: cropW * cropH)
        for dy in 0..<cropH {
            let sy = y0 + dy
            guard sy >= 0, sy < height else { continue }
            let srcStart = sy * width + x0
            let dstStart = dy * cropW
            buf.replaceSubrange(dstStart..<(dstStart + cropW), with: pixels[srcStart..<(srcStart + cropW)])
        }
        guard let provider = CGDataProvider(data: Data(buf) as CFData),
              let cg = CGImage(
                  width: cropW,
                  height: cropH,
                  bitsPerComponent: 8,
                  bitsPerPixel: 8,
                  bytesPerRow: cropW,
                  space: CGColorSpaceCreateDeviceGray(),
                  bitmapInfo: CGBitmapInfo(rawValue: 0),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: false,
                  intent: .defaultIntent
              ) else { return nil }
        return (cg, CGPoint(x: x0, y: y0))
    }
}

enum TabStaffFinder {
    /// Finds all 6-line guitar TAB staffs in a normalized grayscale raster.
    /// Uses a dual-sided horizontal valley filter + multi-slope shear projection so shaded/tinted/tilted pages work uniformly.
    static func findStaffs(in raster: TabPageRaster) -> [TabStaff] {
        let w = raster.width
        let h = raster.height
        guard w >= 64, h >= 48 else { return [] }

        let refX = Double(w) * 0.5
        let probeOffset = 4

        // A pixel is part of a thin horizontal staff line if BOTH sides above & below (at +-3..5px) are notably brighter.
        var isValley = [UInt8](repeating: 0, count: w * h)
        raster.pixels.withUnsafeBufferPointer { buf in
            for y in probeOffset..<(h - probeOffset) {
                let rowStart = y * w
                let rUpA = (y - 3) * w
                let rUpB = (y - 5 >= 0 ? y - 5 : y - 4) * w
                let rDnA = (y + 3) * w
                let rDnB = (y + 5 < h ? y + 5 : y + 4) * w
                for x in 0..<w {
                    let p = Int(buf[rowStart + x])
                    let above = max(Int(buf[rUpA + x]), Int(buf[rUpB + x]))
                    let below = max(Int(buf[rDnA + x]), Int(buf[rDnB + x]))
                    if above - p >= 9 && below - p >= 9 {
                        isValley[rowStart + x] = 1
                    }
                }
            }
        }

        // Fast multi-slope sweep across subsampled columns to find page tilt angle.
        let sampleCols = min(220, w)
        let colStep = max(1, w / sampleCols)
        var slopes: [Double] = []
        var sVal = -0.028
        while sVal <= 0.0285 {
            slopes.append(sVal)
            sVal += 0.0035
        }

        var bestSlope = 0.0
        var bestEnergy = -1.0
        isValley.withUnsafeBufferPointer { darkBuf in
            for slope in slopes {
                var energy = 0.0
                for y in 0..<h {
                    var count = 0
                    var sampled = 0
                    var x = 0
                    while x < w {
                        let sy = y + Int((Double(x) - refX) * slope)
                        if sy >= 0 && sy < h {
                            count += Int(darkBuf[sy * w + x])
                        }
                        sampled += 1
                        x += colStep
                    }
                    let frac = Double(count) / Double(max(1, sampled))
                    if frac >= 0.28 {
                        energy += frac * frac
                    }
                }
                if energy > bestEnergy {
                    bestEnergy = energy
                    bestSlope = slope
                }
            }
        }

        // Full-width row scan along bestSlope (allowing +-1px rounding jitter).
        struct CandidateRow {
            let y: Int
            let count: Int
            let left: Int
            let right: Int
        }

        let minDarkCount = max(24, Int(Double(w) * 0.25))
        let minRunRequired = max(8, w / 30)
        var rowHits = [CandidateRow?](repeating: nil, count: h)
        let shearOffsets: [Int] = (0..<w).map { x in
            Int(((Double(x) - refX) * bestSlope).rounded())
        }

        isValley.withUnsafeBufferPointer { darkBuf in
            for y in 0..<h {
                var count = 0
                var firstX = -1
                var lastX = -1
                var maxRun = 0
                var run = 0
                for x in 0..<w {
                    let sy = y + shearOffsets[x]
                    var hit = false
                    if sy >= 0 && sy < h {
                        if darkBuf[sy * w + x] != 0 {
                            hit = true
                        } else if sy > 0 && darkBuf[(sy - 1) * w + x] != 0 {
                            hit = true
                        } else if sy + 1 < h && darkBuf[(sy + 1) * w + x] != 0 {
                            hit = true
                        }
                    }
                    if hit {
                        count += 1
                        if firstX < 0 { firstX = x }
                        lastX = x
                        run += 1
                        if run > maxRun { maxRun = run }
                    } else {
                        run = 0
                    }
                }
                if count >= minDarkCount && maxRun >= minRunRequired {
                    rowHits[y] = CandidateRow(y: y, count: count, left: firstX, right: lastX)
                }
            }
        }

        let rawRows = rowHits.compactMap { $0 }
        guard rawRows.count >= 6 else { return [] }

        struct DetectedLine {
            let y: Double
            let left: Int
            let right: Int
        }

        let mergeGap = max(2, min(5, h / 200))
        var lines: [DetectedLine] = []
        var grpStart = 0
        while grpStart < rawRows.count {
            var grpEnd = grpStart
            while grpEnd + 1 < rawRows.count && rawRows[grpEnd + 1].y - rawRows[grpEnd].y <= mergeGap {
                grpEnd += 1
            }
            var weightSum = 0.0
            var ySum = 0.0
            var minL = w
            var maxR = 0
            for k in grpStart...grpEnd {
                let r = rawRows[k]
                let weight = Double(r.count)
                ySum += Double(r.y) * weight
                weightSum += weight
                minL = min(minL, r.left)
                maxR = max(maxR, r.right)
            }
            lines.append(DetectedLine(y: ySum / max(1.0, weightSum), left: minL, right: maxR))
            grpStart = grpEnd + 1
        }
        guard lines.count >= 6 else { return [] }

        var results: [TabStaff] = []
        var i = 0
        let minSpacing = 6.0
        let maxSpacing = max(40.0, Double(h) / 5.5)

        while i + 5 < lines.count {
            let group = Array(lines[i..<(i + 6)])
            let gaps = (0..<5).map { group[$0 + 1].y - group[$0].y }
            guard let minG = gaps.min(), let maxG = gaps.max(),
                  minG >= minSpacing, maxG <= maxSpacing,
                  maxG / minG <= 1.35 else {
                i += 1
                continue
            }

            let widths = group.map { Double($0.right - $0.left) }
            let minW = widths.min() ?? 0
            let maxW = widths.max() ?? 1
            guard minW >= Double(w) * 0.25, maxW / max(1.0, minW) <= 1.45 else {
                i += 1
                continue
            }

            let sortedGaps = gaps.sorted()
            let spacing = sortedGaps[2]

            if i + 6 < lines.count {
                let extraGap = lines[i + 6].y - group[5].y
                if abs(extraGap - spacing) <= spacing * 0.25 {
                    i += 1
                    continue
                }
            }

            let left = group.map(\.left).min() ?? 0
            let right = group.map(\.right).max() ?? w - 1
            results.append(TabStaff(
                lineYs: group.map(\.y),
                spacing: spacing,
                left: left,
                right: right,
                slope: bestSlope,
                referenceX: refX
            ))
            i += 6
        }

        return results
    }
}
