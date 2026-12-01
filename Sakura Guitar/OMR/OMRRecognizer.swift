import Foundation
import CoreGraphics

/// Bộ nhận dạng hình học, không tải ảnh ra mạng và không cần model ML.
/// Chỉ nhận đầu nốt trên khuông in rõ; clef/nhịp do người dùng chọn, nhịp và dấu hoá phải kiểm tra.
nonisolated struct OMRRaster: Sendable {
    let width: Int
    let height: Int
    var pixels: [UInt8] // gray, hàng trên cùng trước

    init(width: Int, height: Int, pixels: [UInt8]) throws {
        guard width >= 32, height >= 32, width <= 2400, height <= 2400,
              pixels.count == width * height else { throw ScanScoreError.invalid("Ảnh không hợp lệ hoặc kích thước quá lớn.") }
        self.width = width
        self.height = height
        self.pixels = pixels
    }
}

nonisolated struct OMRStaff: Equatable, Sendable {
    let top: Double
    let spacing: Double
    let left: Int
    let right: Int
    let thickness: Int
}

nonisolated struct OMRDetection: Sendable {
    let raster: OMRRaster
    let staffs: [OMRStaff]
    let score: ScannedScore
}

nonisolated enum OMRRecognizer {
    private struct Head {
        var x: Double
        var y: Double
        var duration: Double
        var score: Double
    }

    /// `detector`: model ký hiệu (nếu app có `MusicSymbols.mlmodel`). Không có hoặc model không thấy nốt
    /// trên một khuông thì khuông đó dùng cách hình học cũ.
    static func recognize(_ raster: OMRRaster, mode: ScanStaffMode, numerator: Int = 4, denominator: Int = 4,
                          detector: (any MusicSymbolDetecting)? = CoreMLSymbolDetector.shared) throws -> OMRDetection {
        try Task.checkCancellation()
        guard (1...12).contains(numerator), [2, 4, 8, 16].contains(denominator) else {
            throw ScanScoreError.invalid("Hãy chọn số chỉ nhịp hợp lệ.")
        }
        let threshold = otsu(raster.pixels)
        let (adjusted, staffs) = try locateStaffs(raster, threshold: max(threshold, 220))
        let binary = adjusted.pixels.map { UInt8($0 < threshold ? 1 : 0) }
        guard !staffs.isEmpty else {
            throw ScanScoreError.invalid("Chưa tìm được 5 dòng khuông rõ. Hãy cắt sát phần nhạc, đặt ảnh thẳng và đủ sáng, hoặc dùng camera quét tài liệu.")
        }
        guard staffs.count <= 32 else { throw ScanScoreError.invalid("Ảnh quá nhiều khuông; hãy cắt một phần bản nhạc.") }
        var score = ScannedScore(mode: mode, staffCount: staffs.count)
        score.numerator = numerator
        score.denominator = denominator
        score.warnings = [
            "Đây là bản nháp nhận dạng: hãy so với ảnh trước khi lưu.",
            "Khoá và số chỉ nhịp dùng lựa chọn của bạn. Chưa tự đọc dấu hoá, dấu nghỉ, chấm dôi, cờ/gạch móc và dấu nối; trường độ chỉ là gợi ý."
        ]
        let beats = score.beatsPerMeasure
        var measureOffset = 0
        var usedModel = false
        var meterMarks: Set<Int> = []
        // Detect once per crop before grouping: a page can contain solo staffs or an incomplete piano pair.
        let notePixels = OMRNotePixels(raster: adjusted, threshold: threshold)
        var staffSymbols: [[MusicSymbol]] = []
        for staff in staffs {
            try Task.checkCancellation()
            var symbols: [MusicSymbol] = []
            if let detector, let crop = adjusted.staffCrop(staff) {
                do {
                    symbols = try detector.detect(in: crop.image).map {
                        MusicSymbol(kind: $0.kind, rect: $0.rect.offsetBy(dx: crop.origin.x, dy: crop.origin.y),
                                    confidence: $0.confidence)
                    }
                } catch {
                    try Task.checkCancellation()
                }
            }
            staffSymbols.append(symbols.filter { symbol in
                // Adjacent crops overlap. Assign musical anchors to the nearest staff only.
                guard symbol.kind.isNotehead || symbol.kind.isRest || symbol.kind.isAccidental
                        || symbol.kind == .clefG || symbol.kind == .clefF else { return true }
                let nearest = staffs.sorted { staffDistance(symbol.rect.midY, to: $0) < staffDistance(symbol.rect.midY, to: $1) }
                let owner = symbol.kind.isNotehead
                    ? nearest.prefix(2).first { notePixels.ledgersBetween(symbol.rect, staff: $0) } ?? nearest.first
                    : nearest.first
                guard owner == staff else { return false }
                return !symbol.kind.isNotehead || (notePixels.hasHeadInk(symbol, spacing: staff.spacing)
                    && hasLedgerSupport(x: symbol.rect.midX, y: symbol.rect.midY, staff: staff,
                                        ink: binary, width: adjusted.width, height: adjusted.height))
            })
        }
        let clefs = zip(staffSymbols, staffs).map { OMRSymbolAssembler.detectedBass(symbols: $0.0, staff: $0.1) }
        let groups = staffGroups(staffs, mode: mode, clefs: clefs)
        if mode == .piano, groups.contains(where: { $0.count == 1 }) {
            score.warnings.append("Có khuông đứng riêng hoặc cặp piano bị cắt; hãy kiểm tra khoá và tay của các nốt.")
        }
        let beamReader = OMRBeamReader(ink: binary, width: adjusted.width, height: adjusted.height)
        let tieReader = OMRTieReader(ink: binary, width: adjusted.width, height: adjusted.height)
        for indices in groups {
            try Task.checkCancellation()
            let group = indices.map { staffs[$0] }
            let boundaries = measureBoundaries(binary, width: adjusted.width, group: group,
                                               symbols: indices.map { staffSymbols[$0] })
            for (localIndex, staff) in group.enumerated() {
                let staffIndex = indices[localIndex]
                let bass = clefs[staffIndex] ?? (mode == .bass || (mode == .piano && localIndex == 1))
                let symbols = staffSymbols[staffIndex]
                for mark in symbols where mark.kind == .timeSignature && mark.confidence >= 0.5 {
                    if let measure = (0..<(boundaries.count - 1)).first(where: {
                        let x = mark.rect.midX
                        return x >= boundaries[$0] && x < boundaries[$0 + 1]
                            && x - boundaries[$0] <= 6 * staff.spacing
                    }) {
                        meterMarks.insert(measureOffset + measure)
                    }
                }
                if !symbols.isEmpty {
                    let assembled = OMRSymbolAssembler.assemble(
                        symbols: symbols, staff: staff, boundaries: boundaries, defaultBass: bass,
                        beatsPerMeasure: beats, measureOffset: measureOffset,
                        pageSize: CGSize(width: adjusted.width, height: adjusted.height), leftHand: bass,
                        beamReader: beamReader, tieReader: tieReader, notePixels: notePixels)
                    if !assembled.notes.isEmpty {
                        score.notes += assembled.notes
                        usedModel = true
                        continue
                    }
                }
                let spacing = staff.spacing
                let heads = try findHeads(binary, width: adjusted.width, height: adjusted.height, staff: staff).filter { head in
                    staffs.min(by: { staffDistance(head.y, to: $0) < staffDistance(head.y, to: $1) }) == staff
                        && hasLedgerSupport(x: head.x, y: head.y, staff: staff, ink: binary, width: adjusted.width, height: adjusted.height)
                }
                for measure in 0..<(boundaries.count - 1) {
                    let inside = heads.filter { $0.x >= boundaries[measure] && $0.x < boundaries[measure + 1] }.sorted { $0.x < $1.x }
                    var cursor = 0.0
                    var previousX = -Double.infinity
                    var chordStart = 0.0
                    var chordDuration = 0.0
                    for head in inside {
                        if head.x - previousX > spacing * 0.7 {
                            if previousX.isFinite { cursor = chordStart + chordDuration }
                            chordStart = cursor
                            chordDuration = head.duration
                        } else { chordDuration = max(chordDuration, head.duration) }
                        previousX = head.x
                        let step = (bass ? 26 : 38) - Int(((head.y - staff.top) * 2 / spacing).rounded())
                        let box = ScanBox(x: (head.x - spacing * 0.85) / Double(adjusted.width),
                                          y: (head.y - spacing * 0.65) / Double(adjusted.height),
                                          width: spacing * 1.7 / Double(adjusted.width), height: spacing * 1.3 / Double(adjusted.height))
                        score.notes.append(ScannedNote(step: step, measure: measureOffset + measure, beat: chordStart,
                                                       duration: head.duration, leftHand: bass, box: box))
                    }
                }
            }
            measureOffset += boundaries.count - 1
        }
        if usedModel {
            score.warnings[1] = "Đã đọc bằng model: dấu hoá, hoá biểu, dấu lặng, chấm dôi, cờ và gạch nối. Hãy nghe thử để kiểm tra; khoá và số chỉ nhịp vẫn theo lựa chọn của bạn nếu ảnh không rõ."
        }
        normalizeMeterChanges(&score, measureCount: &measureOffset, marks: meterMarks)
        guard !score.notes.isEmpty else {
            throw ScanScoreError.invalid("Đã tìm thấy khuông nhưng chưa nhận được đầu nốt rõ. Hãy thử ảnh cắt gần hơn, nhạc in nốt đơn và ảnh không bị mờ.")
        }
        guard score.notes.count <= ScannedScore.noteLimit, measureOffset <= 1000 else {
            throw ScanScoreError.invalid("Bản nhạc quá dài; hãy chọn ít trang hoặc cắt ảnh nhỏ hơn.")
        }
        score.notes.sort { ($0.measure, $0.beat, $0.leftHand ? 1 : 0, $0.step) < ($1.measure, $1.beat, $1.leftHand ? 1 : 0, $1.step) }
        score.measureCountHint = measureOffset
        return OMRDetection(raster: adjusted, staffs: staffs, score: score)
    }

    /// Song uses a fixed meter. If a printed meter mark and at least two complete bars
    /// agree, subdivide longer printed bars and carry sustained notes across the new boundary.
    static func normalizeMeterChanges(_ score: inout ScannedScore, measureCount: inout Int, marks: Set<Int>) {
        let unit = score.beatsPerMeasure
        let starts = marks.filter { $0 > 0 && $0 < measureCount }.sorted()
        guard !starts.isEmpty, unit > 0, unit.isFinite else { return }
        let notesByMeasure = Dictionary(grouping: score.notes, by: \.measure)
        var factors = Array(repeating: 1, count: measureCount)
        for (index, start) in starts.enumerated() {
            let end = index + 1 < starts.count ? starts[index + 1] : measureCount
            let lengths = (start..<end).compactMap { measure in
                notesByMeasure[measure]?.map { $0.beat + $0.duration }.max()
            }
            guard lengths.count >= 2 else { continue }
            let ratio = lengths.sorted()[lengths.count / 2] / unit
            let rounded = ratio.rounded()
            guard (2...4).contains(rounded), abs(ratio - rounded) <= 0.15,
                  lengths.filter({ abs($0 - rounded * unit) < 1e-6 }).count >= 2 else { continue }
            let factor = Int(rounded)
            for m in start..<end { factors[m] = factor }
            score.warnings.append("Từ ô in \(start + 1), mỗi ô được chia thành \(factor) ô để giữ thời điểm phát.")
        }
        guard factors.contains(where: { $0 > 1 }) else { return }
        var startsAt = [0]
        for factor in factors { startsAt.append(startsAt[startsAt.count - 1] + factor) }
        score.notes = score.notes.flatMap { original -> [ScannedNote] in
            let factor = factors[original.measure]
            var note = original
            note.measure = startsAt[original.measure]
            guard factor > 1, note.beat >= 0, note.duration > 0,
                  note.beat + note.duration <= Double(factor) * unit + 1e-6 else { return [note] }
            let part = Int(note.beat / unit)
            note.measure += part
            note.beat -= Double(part) * unit
            var remaining = note.duration - (unit - note.beat)
            guard remaining > 1e-6 else { return [note] }
            note.duration = unit - note.beat
            var segments = [note]
            while remaining > 1e-6 {
                note.id = UUID()
                note.measure += 1
                note.beat = 0
                note.duration = min(unit, remaining)
                note.box = nil
                note.tiedFromPrevious = true
                segments.append(note)
                remaining -= note.duration
            }
            return segments
        }
        measureCount = startsAt[measureCount]
    }

    /// Notes beyond the first outer space need a ledger line. Lyrics between rows often look
    /// like hollow heads, but lack the horizontal stroke extending beyond the head.
    private static func hasLedgerSupport(x: Double, y: Double, staff: OMRStaff, ink: [UInt8], width: Int, height: Int) -> Bool {
        let grid = Int(((y - staff.top) * 2 / staff.spacing).rounded())
        guard grid <= -2 || grid >= 10 else { return true }
        let ledger = grid < 0 ? -((-grid) / 2) * 2 : (grid / 2) * 2
        let row = Int((staff.top + Double(ledger) * staff.spacing / 2).rounded())
        let left = max(0, Int((x - staff.spacing).rounded()))
        let right = min(width - 1, Int((x + staff.spacing).rounded()))
        guard left < right else { return false }
        let firstRow = max(0, row - 1), lastRow = min(height - 1, row + 1)
        guard firstRow <= lastRow else { return false }
        for yy in firstRow...lastRow {
            let coverage = (left...right).reduce(0) { $0 + Int(ink[yy * width + $1]) }
            if Double(coverage) / Double(right - left + 1) >= 0.75 { return true }
        }
        return false
    }

    private static func staffDistance(_ y: Double, to staff: OMRStaff) -> Double {
        abs(y - (staff.top + 2 * staff.spacing)) / staff.spacing
    }

    /// Clefs take precedence over alternating rows; geometry is a fallback when a clef is unreadable.
    static func staffGroups(_ staffs: [OMRStaff], mode: ScanStaffMode, clefs: [Bool?]) -> [[Int]] {
        var groups: [[Int]] = []
        var index = 0
        while index < staffs.count {
            var group = [index]
            if mode == .piano, index + 1 < staffs.count {
                let upper = clefs[index], lower = clefs[index + 1]
                let explicitPair = upper == false && lower == true
                let close = staffs[index + 1].top - staffs[index].top <= 14 * max(staffs[index].spacing, staffs[index + 1].spacing)
                let compatible = upper != true && lower != false
                if explicitPair || (compatible && close) {
                    group.append(index + 1)
                    index += 1
                }
            }
            groups.append(group)
            index += 1
        }
        return groups
    }

    static func otsu(_ pixels: [UInt8]) -> UInt8 {
        var histogram = [Int](repeating: 0, count: 256)
        for pixel in pixels { histogram[Int(pixel)] += 1 }
        let total = pixels.count
        let sum = (0..<256).reduce(0.0) { $0 + Double($1 * histogram[$1]) }
        var background = 0
        var backgroundSum = 0.0
        var bestVariance = -1.0
        var threshold = 128
        for i in 0..<255 {
            background += histogram[i]
            backgroundSum += Double(i * histogram[i])
            let foreground = total - background
            guard background > 0, foreground > 0 else { continue }
            let difference = backgroundSum / Double(background) - (sum - backgroundSum) / Double(foreground)
            let variance = Double(background) * Double(foreground) * difference * difference
            if variance > bestVariance { bestVariance = variance; threshold = i }
        }
        return UInt8(min(210, max(60, threshold + 1)))
    }

    private static func deskew(_ image: OMRRaster, threshold: UInt8) throws -> OMRRaster {
        let scale = max(1, image.width / 600)
        let w = image.width / scale
        let h = image.height / scale
        var ink: [(Int, Int)] = []
        for y in 0..<h {
            for x in 0..<w where image.pixels[y * scale * image.width + x * scale] < threshold { ink.append((x, y)) }
        }
        guard ink.count > w else { return image }
        var bestSlope = 0.0
        var bestScore = -1.0
        for angle in -12...12 {
            try Task.checkCancellation()
            let slope = tan(Double(angle) * 0.5 * .pi / 180)
            var rows = [Int](repeating: 0, count: h + w / 3 + 2)
            let margin = w / 6
            for (x, y) in ink {
                let row = y - Int((slope * Double(x - w / 2)).rounded()) + margin
                if row >= 0, row < rows.count { rows[row] += 1 }
            }
            let score = rows.reduce(0.0) { $0 + Double($1 * $1) }
            if score > bestScore { bestScore = score; bestSlope = slope }
        }
        guard abs(bestSlope) > 0.002 else { return image }
        var pixels = [UInt8](repeating: 255, count: image.pixels.count)
        for x in 0..<image.width {
            let shift = Int((bestSlope * Double(x - image.width / 2)).rounded())
            for y in 0..<image.height {
                let sourceY = y + shift
                if sourceY >= 0, sourceY < image.height { pixels[y * image.width + x] = image.pixels[sourceY * image.width + x] }
            }
        }
        return try OMRRaster(width: image.width, height: image.height, pixels: pixels)
    }

    static func locateStaffs(_ image: OMRRaster, threshold: UInt8) throws -> (OMRRaster, [OMRStaff]) {
        let straightened = try deskew(image, threshold: threshold)
        let normal = findStaffs(staffMask(straightened, threshold: threshold), width: image.width, height: image.height)
        var result = (straightened, normal)
        // On browser screenshots, antialiasing can fill the gaps on a 5–7 px grid.
        // Contrast two rows away restores the separate lines and ignores large ad backgrounds.
        // Try the original angle as well, since page chrome can bias the deskew estimate.
        let candidates = straightened.pixels == image.pixels ? [image] : [image, straightened]
        for candidate in candidates {
            try Task.checkCancellation()
            let compact = findStaffs(compactStaffMask(candidate), width: image.width, height: image.height,
                                     maximumSpacing: 8)
            if compact.count > result.1.count, compact.count >= 2 {
                let median = compact.map(\.spacing).sorted()[compact.count / 2]
                // Require repeated staves of the same scale before displacing the normal geometry.
                if compact.allSatisfy({ abs($0.spacing - median) <= 1 }) {
                    result = (candidate, compact)
                }
            }
        }
        return result
    }

    private static func compactStaffMask(_ image: OMRRaster) -> [UInt8] {
        let width = image.width
        var mask = [UInt8](repeating: 0, count: image.pixels.count)
        for index in (2 * width)..<(image.pixels.count - 2 * width) {
            let value = image.pixels[index]
            let neighbor = max(image.pixels[index - 2 * width], image.pixels[index + 2 * width])
            if value < 240, Int(neighbor) - Int(value) >= 18 { mask[index] = 1 }
        }
        return mask
    }

    /// Retain very pale rasterized lines only when they contrast with a neighbouring row.
    private static func staffMask(_ image: OMRRaster, threshold: UInt8) -> [UInt8] {
        var mask = image.pixels.map { UInt8($0 < threshold ? 1 : 0) }
        for y in 1..<(image.height - 1) {
            for x in 0..<image.width {
                let index = y * image.width + x
                let value = image.pixels[index]
                if value < 250, Int(max(image.pixels[index - image.width], image.pixels[index + image.width])) - Int(value) >= 6 {
                    mask[index] = 1
                }
            }
        }
        return mask
    }

    static func findStaffs(_ ink: [UInt8], width: Int, height: Int, maximumSpacing: Double = 60) -> [OMRStaff] {
        struct Line { let y: Double; let thickness: Int; let left: Int; let right: Int }
        var rows: [(y: Int, left: Int, right: Int, covered: Int)] = []
        let minimumRun = max(24, width / 10)
        for y in 0..<height {
            var run = 0
            var start = 0
            var lastInk = 0
            var gaps = 0
            var left = width
            var right = 0
            var covered = 0
            // JPEG can punch one or two white pixels through an otherwise continuous line.
            for x in 0..<(width + 3) {
                if x < width, ink[y * width + x] == 1 {
                    if run == 0 { start = x }
                    run += 1
                    lastInk = x
                    gaps = 0
                } else {
                    gaps += 1
                    if gaps > 2 {
                        if run >= minimumRun { left = min(left, start); right = max(right, lastInk); covered += run }
                        run = 0
                    }
                }
            }
            if covered >= width / 5 { rows.append((y, left, right, covered)) }
        }
        var lines: [Line] = []
        var i = 0
        while i < rows.count {
            let start = i
            while i + 1 < rows.count, rows[i + 1].y == rows[i].y + 1 { i += 1 }
            let band = rows[start...i]
            if let peak = band.max(by: { $0.covered < $1.covered }) {
                let strong = band.filter { Double($0.covered) >= Double(peak.covered) * 0.6 }
                if let first = strong.first, let last = strong.last {
                    lines.append(Line(y: Double(first.y + last.y) / 2, thickness: last.y - first.y + 1,
                                      left: peak.left, right: peak.right))
                }
            }
            i += 1
        }
        var staffs: [OMRStaff] = []
        var candidates: [(matched: [Int], gap: Double, error: Double)] = []
        for first in lines.indices {
            // Fit spacing over all four intervals, rather than multiplying the rounded first interval.
            for last in lines.indices where last >= first + 4 {
                let gap = (lines[last].y - lines[first].y) / 4
                guard gap >= 4 else { continue }
                if gap > maximumSpacing { break }
                var matched = [first]
                var error = 0.0
                for offset in 1...3 {
                    let expected = lines[first].y + Double(offset) * gap
                    if let found = ((first + 1)..<last).min(by: {
                        abs(lines[$0].y - expected) < abs(lines[$1].y - expected)
                    }), abs(lines[found].y - expected) <= max(1.5, gap * 0.15) {
                        matched.append(found)
                        error += abs(lines[found].y - expected) / gap
                    }
                }
                matched.append(last)
                guard matched.count == 5, Set(matched).count == 5 else { continue }
                let left = matched.map { lines[$0].left }.sorted()[2]
                let right = matched.map { lines[$0].right }.sorted()[2]
                guard right - left > width / 4,
                      matched.allSatisfy({ lines[$0].thickness <= max(3, Int((gap * 0.58).rounded())) }) else { continue }
                // Prefer consecutive lines, so a multiple of the true spacing cannot skip a staff.
                error += Double(last - first - 4)
                candidates.append((matched, gap, error))
            }
        }
        var consumed = Set<Int>()
        for candidate in candidates.sorted(by: {
            if $0.error != $1.error { return $0.error < $1.error }
            return $0.gap < $1.gap
        }) {
            guard candidate.matched.allSatisfy({ !consumed.contains($0) }) else { continue }
            let top = lines[candidate.matched[0]].y
            let bottom = top + candidate.gap * 4
            guard !staffs.contains(where: { top < $0.top + 4 * $0.spacing && bottom > $0.top }) else { continue }
            staffs.append(OMRStaff(top: top, spacing: candidate.gap,
                                   left: candidate.matched.map { lines[$0].left }.sorted()[2],
                                   right: candidate.matched.map { lines[$0].right }.sorted()[2],
                                   thickness: candidate.matched.map { lines[$0].thickness }.max() ?? 1))
            consumed.formUnion(candidate.matched)
        }
        return staffs.sorted { $0.top < $1.top }
    }

    static func measureBoundaries(_ ink: [UInt8], width: Int, group: [OMRStaff], symbols: [[MusicSymbol]]) -> [Double] {
        let staff = group[0]
        let spacing = staff.spacing
        let staffBars = zip(group, symbols).map { barlines(ink, width: width, staff: $0, symbols: $1) }
        let allBars = staffBars.flatMap { $0 }
        func interior(_ x: Double) -> Bool {
            x > Double(staff.left) + 3 * spacing && x < Double(staff.right) - spacing
        }
        var candidates = allBars.filter(interior)
        if group.count == 2 {
            let top = Int((staff.top + 4 * spacing).rounded())
            let bottom = Int(group[1].top.rounded())
            let shared = candidates.filter { x in
                if staffBars.allSatisfy({ $0.contains { abs($0 - x) <= 0.7 * spacing } }) { return true }
                guard top < bottom else { return false }
                let column = Int(x.rounded())
                return ((column - 2)...(column + 2)).contains { column in
                    guard (0..<width).contains(column) else { return false }
                    let coverage = (top...bottom).reduce(0) { $0 + Int(ink[$1 * width + column]) }
                    return Double(coverage) >= 0.72 * Double(bottom - top + 1)
                }
            }
            if !shared.isEmpty { candidates = shared }
        }
        let bars = mergePositions(candidates.sorted(), distance: spacing)
        if let last = bars.last, Double(staff.right) - last < 2.5 * spacing,
           !symbols.joined().contains(where: { ($0.kind.isNotehead || $0.kind.isRest)
               && $0.rect.midX > last && $0.rect.midX <= Double(staff.right) }) {
            return [Double(staff.left)] + bars
        }
        return [Double(staff.left)] + bars + [Double(staff.right)]
    }

    static func barlines(_ ink: [UInt8], width: Int, staff: OMRStaff, symbols: [MusicSymbol] = []) -> [Double] {
        let top = Int(staff.top)
        let bottom = Int(staff.top + staff.spacing * 4)
        var positions: [Double] = []
        for x in staff.left...staff.right {
            let count = (top...bottom).reduce(0) { $0 + Int(ink[$1 * width + x]) }
            if Double(count) / Double(bottom - top + 1) >= 0.96 { positions.append(Double(x)) }
        }
        let excluded = symbols.filter { symbol in
            guard symbol.confidence >= 0.5 else { return false }
            return symbol.kind == .clefG || symbol.kind == .clefF || symbol.kind == .timeSignature
                || symbol.kind.isAccidental || (symbol.kind.isNotehead && symbol.confidence >= 0.6)
        }
        let spaces = (top...bottom).filter { row in
            let position = (Double(row) - staff.top) / staff.spacing
            return abs(position - position.rounded()) * staff.spacing > Double(staff.thickness) / 2 + 0.75
        }
        return mergePositions(positions, distance: max(2, staff.spacing * 0.6)).filter { x in
            // A bar is isolated between staff lines, or has another continuous line beside it
            // (double/repeat bar). Meter digits have short sideways/diagonal strokes instead.
            let offset = max(2, Int((staff.spacing * 0.4).rounded()))
            let left = max(0, Int(x.rounded()) - offset), right = min(width - 1, Int(x.rounded()) + offset)
            if spaces.count >= 6 {
                let sideInk = spaces.filter { ink[$0 * width + left] == 1 || ink[$0 * width + right] == 1 }.count
                let fraction = Double(sideInk) / Double(spaces.count)
                if fraction > 0.16 && fraction < 0.75 { return false }
            }
            // A 4 in the meter and a long note stem can cover all five staff lines too.
            // A confident musical symbol at that column rules out a barline through it.
            return !excluded.contains { x >= $0.rect.minX - staff.spacing * 0.25 && x <= $0.rect.maxX + staff.spacing * 0.25 }
        }
    }

    private static func mergePositions(_ positions: [Double], distance: Double) -> [Double] {
        var groups: [[Double]] = []
        for position in positions {
            if let last = groups.last?.last, position - last < distance { groups[groups.count - 1].append(position) }
            else { groups.append([position]) }
        }
        return groups.map { $0.reduce(0, +) / Double($0.count) }
    }

    private static func findHeads(_ ink: [UInt8], width: Int, height: Int, staff: OMRStaff) throws -> [Head] {
        let s = staff.spacing
        let rx = s * 0.67
        let ry = s * 0.44
        let extent = Int(ceil(s * 1.25))
        let ignoredThickness = Double(staff.thickness) / 2 + 0.25
        var candidates: [Head] = []
        // Noteheads are locked to half-spaces. Sample ±1 px to tolerate rasterisation.
        for grid in -6...14 {
            try Task.checkCancellation()
            let expectedY = staff.top + Double(grid) * s / 2
            for shift in [-1, 0, 1] {
                let cy = Int(expectedY.rounded()) + shift
                guard cy - extent >= 0, cy + extent < height else { continue }
                var core: [(Int, Int)] = [], ring: [(Int, Int)] = [], outside: [(Int, Int)] = []
                for dy in -extent...extent {
                    let y = cy + dy
                    let lineDistance = abs((Double(y) - staff.top) / s - ((Double(y) - staff.top) / s).rounded()) * s
                    if lineDistance <= ignoredThickness { continue }
                    for dx in -extent...extent {
                        let u = (Double(dx) * 0.94 - Double(dy) * 0.34) / rx
                        let v = (Double(dx) * 0.34 + Double(dy) * 0.94) / ry
                        let r = u * u + v * v
                        if r <= 0.35 { core.append((dx, dy)) }
                        else if r >= 0.55, r <= 1.08 { ring.append((dx, dy)) }
                        else if r >= 1.7, r <= 2.6 { outside.append((dx, dy)) }
                    }
                }
                guard !core.isEmpty, !ring.isEmpty, !outside.isEmpty else { continue }
                let left = max(extent, staff.left + Int(s * 3.5))
                let right = min(width - extent - 1, staff.right - Int(s * 0.7))
                guard right > left else { continue }
                for cx in left...right {
                    let coreDensity = Double(core.reduce(0) { $0 + Int(ink[(cy + $1.1) * width + cx + $1.0]) }) / Double(core.count)
                    let filled = coreDensity >= 0.78
                    guard filled || coreDensity <= 0.30 else { continue }
                    let ringDensity = Double(ring.reduce(0) { $0 + Int(ink[(cy + $1.1) * width + cx + $1.0]) }) / Double(ring.count)
                    guard ringDensity >= (filled ? 0.68 : 0.52) else { continue }
                    let background = 1 - Double(outside.reduce(0) { $0 + Int(ink[(cy + $1.1) * width + cx + $1.0]) }) / Double(outside.count)
                    guard background >= 0.72 else { continue }
                    let stem = hasStem(ink, width: width, height: height, x: cx, y: cy, spacing: s)
                    guard !filled || stem else { continue }
                    let quality = ringDensity + background + (filled ? coreDensity : 1 - coreDensity)
                    candidates.append(Head(x: Double(cx), y: Double(cy), duration: filled ? 1 : (stem ? 2 : 4), score: quality))
                }
            }
        }
        var accepted: [Head] = []
        for head in candidates.sorted(by: { $0.score > $1.score }) {
            guard !accepted.contains(where: { abs($0.x - head.x) < s * 0.9 && abs($0.y - head.y) < s * 0.6 }) else { continue }
            accepted.append(head)
        }
        return accepted.sorted { $0.x < $1.x }
    }

    private static func hasStem(_ ink: [UInt8], width: Int, height: Int, x: Int, y: Int, spacing: Double) -> Bool {
        for side in [-1.0, 1.0] {
            let edge = x + Int((side * spacing * 0.56).rounded())
            for dx in -2...2 {
                let column = edge + dx
                guard column >= 0, column < width else { continue }
                for direction in [-1, 1] {
                    var count = 0
                    var gaps = 0
                    for offset in 0...Int(spacing * 3.8) {
                        let row = y + direction * offset
                        guard row >= 0, row < height else { break }
                        if ink[row * width + column] == 1 { count += 1; gaps = 0 }
                        else { gaps += 1; if gaps > 1 { break } }
                    }
                    if Double(count) >= spacing * 1.8 { return true }
                }
            }
        }
        return false
    }
}
