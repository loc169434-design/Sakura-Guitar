import Foundation
import CoreGraphics

/// Các lớp ký hiệu model nhận ra — khớp tên nhãn của `Tools/OMRDataGen`.
nonisolated enum MusicSymbolKind: String, CaseIterable, Sendable {
    case noteheadBlack = "notehead_black", noteheadHalf = "notehead_half", noteheadWhole = "notehead_whole"
    case restWhole = "rest_whole", restHalf = "rest_half", restQuarter = "rest_quarter"
    case rest8th = "rest_8th", rest16th = "rest_16th"
    case flag8th = "flag_8th", flag16th = "flag_16th", beam, beam16th = "beam_16th"
    case sharp, flat, natural, dot
    case clefG = "clef_g", clefF = "clef_f", timeSignature = "time_signature", barline

    var isNotehead: Bool { [.noteheadBlack, .noteheadHalf, .noteheadWhole].contains(self) }
    var isRest: Bool { [.restWhole, .restHalf, .restQuarter, .rest8th, .rest16th].contains(self) }
    var isAccidental: Bool { [.sharp, .flat, .natural].contains(self) }
}

/// Một ký hiệu tìm thấy. `rect` tính bằng pixel trên ảnh trang, gốc trên-trái.
nonisolated struct MusicSymbol: Equatable, Sendable {
    let kind: MusicSymbolKind
    let rect: CGRect
    let confidence: Double
}

/// Ráp các ký hiệu của một khuông thành nốt: cao độ theo vị trí dòng kẻ, trường độ theo loại đầu nốt +
/// cờ/gạch nối + chấm dôi, dấu hoá theo dấu ngay bên trái, hoá biểu, và dấu hoá giữ đến hết ô nhịp.
nonisolated enum OMRSymbolAssembler {
    struct Result: Sendable {
        var notes: [ScannedNote] = []
        var warnings: [String] = []
        /// Khoá đọc được từ ảnh (nil nếu không thấy khoá).
        var detectedBass: Bool?
    }

    static func detectedBass(symbols: [MusicSymbol], staff: OMRStaff) -> Bool? {
        symbols.filter {
            ($0.kind == .clefG || $0.kind == .clefF) && $0.confidence >= 0.5
                && $0.rect.midX < Double(staff.left) + 6 * staff.spacing
                && abs($0.rect.midY - (staff.top + 2 * staff.spacing)) < 4 * staff.spacing
        }.max(by: { $0.confidence < $1.confidence }).map { $0.kind == .clefF }
    }

    static func assemble(symbols all: [MusicSymbol], staff: OMRStaff, boundaries: [Double], defaultBass: Bool,
                         beatsPerMeasure: Double, measureOffset: Int, pageSize: CGSize, leftHand: Bool, beamReader: OMRBeamReader? = nil, tieReader: OMRTieReader? = nil,
                         notePixels: OMRNotePixels? = nil) -> Result {
        var result = Result()
        let s = staff.spacing
        // Hộp đầu nốt hơi dẹt (dòng kẻ phụ cắt ngang) vẫn nhận nếu đứng cùng cột với một đầu nốt chuẩn của hợp âm.
        let normalHeads = all.filter { $0.kind.isNotehead && plausibleHeadShape($0, spacing: s) }
        func chordMember(_ head: MusicSymbol) -> Bool {
            plausibleHeadShape(head, spacing: s, relaxed: true) && normalHeads.contains {
                $0 != head && abs($0.rect.midX - head.rect.midX) < 0.6 * s && abs($0.rect.midY - head.rect.midY) < 4 * s
                    && abs($0.rect.midY - head.rect.midY) > 0.4 * s
            }
        }
        let symbols = all.filter {
            let position = ($0.rect.midY - staff.top) * 2 / s
            guard $0.rect.midX >= Double(staff.left), $0.rect.midX <= Double(staff.right),
                  position > -12, position < 20 else { return false }
            if $0.kind.isNotehead {
                let limits = notePixels == nil ? -6.0...14.0 : -10.0...18.0
                return limits.contains(position)
                    && $0.confidence >= ($0.kind == .noteheadBlack ? 0.35 : 0.55)
                    && (plausibleHeadShape($0, spacing: s) || chordMember($0))
            }
            if $0.kind.isAccidental || $0.kind.isRest { return position >= -6 && position <= 14 }
            return true
        }

        // Khoá: ký hiệu khoá gần đầu khuông
        let clefs = symbols.filter { $0.kind == .clefG || $0.kind == .clefF }.sorted { $0.rect.minX < $1.rect.minX }
        result.detectedBass = detectedBass(symbols: symbols, staff: staff)
        let bass = result.detectedBass ?? defaultBass
        let topStep = bass ? 26 : 38

        func step(atY y: Double) -> Int { topStep - Int(((y - staff.top) * 2 / s).rounded()) }

        let contentLeft = clefs.first.map { $0.rect.maxX + 0.5 * s } ?? Double(staff.left)
        var heads: [MusicSymbol] = []
        for head in symbols.filter({ $0.kind.isNotehead && $0.rect.midX > contentLeft }).sorted(by: { $0.confidence > $1.confidence }) {
            // Use staff spacing as well as box overlap: a narrow, shifted duplicate can otherwise
            // become a second onset. A neighbouring chord pitch is at least half a space away.
            if !heads.contains(where: { abs($0.rect.midX - head.rect.midX) < 0.95 * s
                && abs($0.rect.midY - head.rect.midY) < 0.45 * s }) {
                heads.append(head)
            }
        }
        let firstHeadX: Double = heads.map { Double($0.rect.minX) }.min() ?? .infinity

        // Hoá biểu: dấu thăng/giáng đứng trước nốt đầu tiên, không sát một đầu nốt nào
        var keyAlter: [Int: Int] = [:]   // chữ nốt (0 = C … 6 = B) -> ±1
        let clefRight: Double = clefs.first.map { Double($0.rect.maxX) } ?? Double(staff.left)
        let keySymbols = symbols.filter {
            ($0.kind == .sharp || $0.kind == .flat) && $0.rect.minX >= clefRight - s
                && $0.rect.maxX < firstHeadX - 1.5 * s
        }.sorted { $0.rect.midX < $1.rect.midX }
        // A predicted bounding-box center can drift by half a staff step. Read conventional
        // signatures in order (F C G D A E B / B E A D G C F), validating their vertical positions.
        let sharpSteps = [38, 35, 39, 36, 33, 37, 34].map { bass ? $0 - 14 : $0 }
        let flatSteps = [34, 37, 33, 36, 32, 35, 31].map { bass ? $0 - 14 : $0 }
        for (index, acc) in keySymbols.prefix(7).enumerated() {
            let measured = step(atY: acc.rect.midY)
            let expected = (acc.kind == .sharp ? sharpSteps : flatSteps)[index]
            let conventional = keySymbols.allSatisfy { $0.kind == acc.kind } && abs(measured - expected) <= 1
            let letter = (((conventional ? expected : measured) % 7) + 7) % 7
            keyAlter[letter] = acc.kind == .sharp ? 1 : -1
        }

        for measure in 0..<max(0, boundaries.count - 1) {
            let lo = boundaries[measure], hi = boundaries[measure + 1]
            let inMeasure = symbols.filter { $0.rect.midX >= lo && $0.rect.midX < hi }
            let rawHeads = heads.filter { $0.rect.midX >= lo && $0.rect.midX < hi }.sorted { $0.rect.midX < $1.rect.midX }
            let links = beamReader?.links(heads: rawHeads, spacing: s) ?? []
            let measureHeads = rawHeads.filter { head in
                guard head.confidence < 0.80,
                      !links.contains(where: { $0.left == head || $0.right == head }) else { return true }
                return !links.contains { $0.crosses(head, spacing: s) }
            }
            let rests = inMeasure.filter { $0.kind.isRest && $0.rect.midX > contentLeft }

            // Gom đầu nốt cùng cột thành hợp âm
            var chords: [[MusicSymbol]] = []
            for head in measureHeads {
                if let last = chords.last?.last, abs(head.rect.midX - last.rect.midX) < 0.7 * s {
                    chords[chords.count - 1].append(head)
                } else {
                    chords.append([head])
                }
            }

            enum Item { case chord([MusicSymbol]), rest(Double) }
            var items: [(x: Double, item: Item)] = []
            var chordDurations: [Double] = []
            for chord in chords {
                let center = chord.reduce(0.0) { $0 + Double($1.rect.midX) } / Double(chord.count)
                items.append((x: center, item: .chord(chord)))
                chordDurations.append(chordDuration(chord, x: center, symbols: inMeasure, spacing: s, staff: staff, beamReader: beamReader, links: links))
            }
            // Model đôi khi trả hai nhãn khác nhau cho cùng một dấu lặng (vd lặng trắng + lặng móc đơn).
            // Gộp các dấu lặng chồng nhau thành một chỗ, rồi chọn độ dài khiến ô nhịp đủ phách nhất.
            let slots = restSlots(rests)
            let restDurations = chooseRestDurations(slots, inMeasure: inMeasure, spacing: s,
                                                    notesTotal: chordDurations.reduce(0, +), beats: beatsPerMeasure,
                                                    onlyItem: chords.isEmpty && slots.count == 1)
            for (slot, d) in zip(slots, restDurations) {
                items.append((x: slot.map { Double($0.rect.midX) }.reduce(0, +) / Double(slot.count), item: .rest(d)))
            }
            items.sort { $0.x < $1.x }
            var chordIndex = 0

            var cursor = 0.0
            var previousChord: [(step: Int, accidental: Int, box: CGRect)] = []
            var measureAlter: [Int: Int] = [:]   // bậc âm -> dấu hoá tạm thời trong ô
            for (_, item) in items {
                switch item {
                case .rest(let d):
                    cursor += d
                    previousChord = []

                case .chord(let chord):
                    let duration = chordDurations[chordIndex]
                    chordIndex += 1
                    var currentChord: [(step: Int, accidental: Int, box: CGRect)] = []
                    for head in chord {
                        let st = notePixels.map { topStep - $0.staffStep(head.rect, staff: staff) } ?? step(atY: head.rect.midY)
                        let letter = ((st % 7) + 7) % 7
                        if let acc = inMeasure.first(where: { $0.kind.isAccidental
                            && $0.rect.maxX <= head.rect.minX + 0.3 * s && $0.rect.maxX > head.rect.minX - 2.2 * s
                            && abs($0.rect.midY - head.rect.midY) < 0.9 * s }) {
                            measureAlter[st] = acc.kind == .sharp ? 1 : acc.kind == .flat ? -1 : 0
                        }
                        let accidental = measureAlter[st] ?? keyAlter[letter] ?? 0
                        let box = ScanBox(x: max(0, head.rect.minX) / pageSize.width, y: max(0, head.rect.minY) / pageSize.height,
                                          width: min(head.rect.width, pageSize.width - head.rect.minX) / pageSize.width,
                                          height: min(head.rect.height, pageSize.height - head.rect.minY) / pageSize.height)
                        let tied = previousChord.contains {
                            $0.step == st && $0.accidental == accidental
                                && tieReader?.connects($0.box, head.rect, spacing: s) == true
                        }
                        currentChord.append((st, accidental, head.rect))
                        result.notes.append(ScannedNote(step: st, accidental: accidental, measure: measureOffset + measure,
                                                        beat: (cursor * 4).rounded() / 4, duration: duration,
                                                        leftHand: leftHand, box: box.isValid ? box : nil, tiedFromPrevious: tied ? true : nil))
                    }
                    previousChord = currentChord
                    cursor += duration
                }
            }
            if cursor > beatsPerMeasure + 1e-6 {
                result.warnings.append("Ô \(measureOffset + measure + 1): tổng trường độ vượt nhịp.")
            }
        }
        return result
    }

    /// Đầu nốt in thật cao ≈ 1 khoảng dòng kẻ, rộng ≈ 1,2–1,7. Hộp dẹt, quá hẹp hay quá dài thường là
    /// chữ "Ped.", dấu ✱, gạch nối hay chữ lời bài hát bị model nhận nhầm thành đầu nốt.
    static func plausibleHeadShape(_ head: MusicSymbol, spacing s: Double, relaxed: Bool = false) -> Bool {
        let w = Double(head.rect.width) / s, h = Double(head.rect.height) / s
        // Nốt trắng/tròn rỗng ruột nên hộp thường dẹt hơn nốt đen.
        let minHeight = relaxed ? 0.6 : (head.kind == .noteheadBlack ? 0.75 : 0.6)
        // Hộp hẹp (dấu hoá sát bên che bớt) chỉ nhận khi model rất chắc.
        let minWidth = head.confidence >= 0.75 ? 0.65 : 0.8
        return h >= minHeight && h <= 1.6 && w >= minWidth && w <= (head.kind == .noteheadWhole ? 2.2 : 1.85)
    }

    /// Gom dấu lặng chồng nhau (cùng chỗ, khác nhãn) thành từng chỗ, mỗi chỗ là danh sách ứng viên.
    static func restSlots(_ rests: [MusicSymbol]) -> [[MusicSymbol]] {
        var slots: [[MusicSymbol]] = []
        for rest in rests.sorted(by: { $0.rect.midX < $1.rect.midX }) {
            if let i = slots.firstIndex(where: { slot in slot.contains { other in
                let overlap = other.rect.intersection(rest.rect)
                let smaller = min(other.rect.width * other.rect.height, rest.rect.width * rest.rect.height)
                return !overlap.isNull && overlap.width * overlap.height > 0.3 * smaller
            } }) {
                slots[i].append(rest)
            } else {
                slots.append([rest])
            }
        }
        return slots
    }

    private static func restValue(_ kind: MusicSymbolKind, beats: Double, onlyItem: Bool) -> Double {
        switch kind {
        case .restWhole: onlyItem ? beats : 4
        case .restHalf: 2
        case .restQuarter: 1
        case .rest8th: 0.5
        default: 0.25
        }
    }

    /// Chọn độ dài mỗi chỗ lặng: chỗ có một nhãn giữ nguyên; chỗ có nhiều nhãn chọn nhãn làm tổng ô
    /// gần đúng số phách nhất (hoà thì lấy nhãn tin cậy cao hơn).
    static func chooseRestDurations(_ slots: [[MusicSymbol]], inMeasure: [MusicSymbol], spacing s: Double,
                                    notesTotal: Double, beats: Double, onlyItem: Bool) -> [Double] {
        func value(_ r: MusicSymbol) -> Double {
            var d = restValue(r.kind, beats: beats, onlyItem: onlyItem)
            if hasDot(near: r.rect, in: inMeasure, spacing: s) { d *= 1.5 }
            return d
        }
        var chosen = slots.map { slot in value(slot.max { $0.confidence < $1.confidence }!) }
        for (i, slot) in slots.enumerated() where Set(slot.map(\.kind)).count > 1 {
            let others = notesTotal + chosen.enumerated().filter { $0.offset != i }.map(\.element).reduce(0, +)
            let best = slot.min { a, b in
                let ea = abs(others + value(a) - beats), eb = abs(others + value(b) - beats)
                return abs(ea - eb) < 1e-6 ? a.confidence > b.confidence : ea < eb
            }!
            chosen[i] = value(best)
        }
        return chosen
    }

    /// Trường độ hợp âm: loại đầu nốt, rồi cờ/gạch nối gần thân nốt, rồi chấm dôi.
    private static func chordDuration(_ chord: [MusicSymbol], x: Double, symbols: [MusicSymbol], spacing s: Double, staff: OMRStaff, beamReader: OMRBeamReader?, links: [OMRBeamReader.Link]) -> Double {
        let top = chord.map(\.rect.minY).min()!, bottom = chord.map(\.rect.maxY).max()!
        var base: Double
        if chord.contains(where: { $0.kind == .noteheadWhole }) { base = 4 }
        else if chord.contains(where: { $0.kind == .noteheadHalf }) { base = 2 }
        else {
            base = 1
            // Cờ/gạch nối nằm trong phạm vi thân nốt (≈ 3,5 khoảng dòng kẻ trên hoặc dưới đầu nốt)
            let near = symbols.filter { sym in
                guard [.flag16th, .beam16th, .flag8th, .beam].contains(sym.kind) else { return false }
                return sym.rect.minX < x + 1.6 * s && sym.rect.maxX > x - 1.2 * s
                    && sym.rect.maxY > top - 4.5 * s && sym.rect.minY < bottom + 4.5 * s
                    && (beamReader?.matchesStem(sym, heads: chord, spacing: s) ?? true)
            }
            if let count = beamReader?.beamCount(heads: chord, staff: staff) { base = count >= 2 ? 0.25 : 0.5 }
            else if near.contains(where: { $0.kind == .flag16th || $0.kind == .beam16th }) { base = 0.25 }
            else if links.contains(where: { chord.contains($0.left) || chord.contains($0.right) })
                || near.contains(where: { $0.kind == .flag8th || $0.kind == .beam }) { base = 0.5 }
        }
        if chord.contains(where: { hasDot(near: $0.rect, in: symbols, spacing: s) }) { base *= 1.5 }
        return base
    }

    private static func hasDot(near rect: CGRect, in symbols: [MusicSymbol], spacing s: Double) -> Bool {
        symbols.contains { $0.kind == .dot && $0.rect.minX > rect.maxX - 0.2 * s && $0.rect.minX < rect.maxX + 1.4 * s
            && abs($0.rect.midY - rect.midY) < 0.9 * s }
    }
}
