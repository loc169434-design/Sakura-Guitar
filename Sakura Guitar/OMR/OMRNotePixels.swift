import CoreGraphics

nonisolated struct OMRNotePixels: Sendable {
    let raster: OMRRaster
    let threshold: UInt8

    private func dark(_ x: Int, _ y: Int, level: UInt8) -> Bool {
        (0..<raster.width).contains(x) && (0..<raster.height).contains(y)
            && raster.pixels[y * raster.width + x] < level
    }

    func hasHeadInk(_ head: MusicSymbol, spacing: Double) -> Bool {
        let rect = head.rect
        let left = Int((rect.midX - 0.42 * rect.width).rounded())
        let right = Int((rect.midX + 0.42 * rect.width).rounded())
        let wing = max(2, Int((0.55 * spacing).rounded()))
        let required = max(2, Int((0.22 * spacing).rounded()))
        let third = max(1, (right - left) / 3)
        let supported = (Int(rect.minY.rounded())...Int(rect.maxY.rounded())).filter { y in
            let outside = (2...(wing + 1)).filter { dark(left - $0, y, level: 220) }.count
                + (2...(wing + 1)).filter { dark(right + $0, y, level: 220) }.count
            guard Double(outside) < 1.5 * Double(wing) else { return false }
            let solid = (left...right).filter { dark($0, y, level: threshold) }.count
            if Double(solid) >= 0.55 * Double(right - left + 1) { return true }
            return head.kind != .noteheadBlack
                && (left...(left + third)).contains { dark($0, y, level: threshold) }
                && ((right - third)...right).contains { dark($0, y, level: threshold) }
        }.count
        return supported >= required
    }

    /// Ledger lines between the staff and the head can disambiguate the owner in a grand staff.
    func ledgersBetween(_ rect: CGRect, staff: OMRStaff) -> Bool {
        let step = Int(((rect.midY - staff.top) * 2 / staff.spacing).rounded())
        let ledgers: [Int]
        if step < -2 { ledgers = Array(stride(from: -2, through: step + 1, by: -2)) }
        else if step > 10 { ledgers = Array(stride(from: 10, through: step - 1, by: 2)) }
        else { return true }
        let left = Int((rect.midX - 0.8 * staff.spacing).rounded())
        let right = Int((rect.midX + 0.8 * staff.spacing).rounded())
        return ledgers.allSatisfy { ledger in
            let row = Int((staff.top + Double(ledger) * staff.spacing / 2).rounded())
            return ((row - 1)...(row + 1)).contains { y in
                Double((left...right).filter { dark($0, y, level: threshold) }.count) >= 0.6 * Double(right - left + 1)
            }
        }
    }

    func staffStep(_ rect: CGRect, staff: OMRStaff) -> Int {
        let center = Int(rect.midX.rounded())
        let spacing = staff.spacing
        let reach = Int((4 * spacing).rounded())
        let gap = Int((1.5 * spacing).rounded())
        let radius = max(1, Int((0.25 * spacing).rounded()))
        let top = line(at: staff.top, x: center, radius: radius, flank: gap...reach)
        let bottom = line(at: staff.top + 4 * spacing, x: center, radius: radius, flank: gap...reach)
        let localSpacing = top.flatMap { t in bottom.map { ($0 - t) / 4 } } ?? spacing
        let origin = top ?? staff.top
        let local = (rect.midY - origin) * 2 / localSpacing
        let nominal = (rect.midY - staff.top) * 2 / spacing
        let ledgerStep = Int((local / 2).rounded()) * 2
        if abs(local - local.rounded()) > 0.25, !(0...8).contains(ledgerStep) {
            let row = Int((origin + Double(ledgerStep) * localSpacing / 2).rounded())
            let flank = Int((0.65 * spacing).rounded())...Int(spacing.rounded())
            let ledger = ((row - radius)...(row + radius)).filter { y in
                flank.filter { dark(center - $0, y, level: 220) }.count * 2 >= flank.count
                    && flank.filter { dark(center + $0, y, level: 220) }.count * 2 >= flank.count
            }
            if !ledger.isEmpty {
                let core = Int((rect.midX - 0.38 * rect.width).rounded())...Int((rect.midX + 0.38 * rect.width).rounded())
                let rows = (Int(rect.minY.rounded())...Int(rect.maxY.rounded())).filter { y in
                    !ledger.contains(y) && Double(core.filter { dark($0, y, level: threshold) }.count) >= 0.55 * Double(core.count)
                }
                let y = rows.isEmpty ? rect.midY : Double(rows.reduce(0, +)) / Double(rows.count)
                let ledgerY = Double(ledger.reduce(0, +)) / Double(ledger.count)
                return ledgerStep + Int(((y - ledgerY) * 2 / localSpacing).rounded())
            }
        }
        return Int((abs(local - nominal) <= 0.55 ? local : nominal).rounded())
    }

    private func line(at expected: Double, x: Int, radius: Int, flank: ClosedRange<Int>) -> Double? {
        let center = Int(expected.rounded())
        let rows = ((center - radius)...(center + radius)).map { y in
            (y, flank.filter { dark(x - $0, y, level: 210) }.count + flank.filter { dark(x + $0, y, level: 210) }.count)
        }
        guard let peak = rows.map({ $0.1 }).max(), Double(peak) >= 0.65 * Double(flank.count) else { return nil }
        let strong = rows.filter { Double($0.1) >= 0.78 * Double(peak) }
        return Double(strong.reduce(0) { $0 + $1.0 }) / Double(strong.count)
    }
}
