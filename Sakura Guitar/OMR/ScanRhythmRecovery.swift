import Foundation

/// Uses the printed spacing and repeated measures to repair 4/4 rhythm and propose missing notes.
nonisolated enum ScanRhythmRecovery {
    struct ReviewSuggestion {
        let note: ScannedNote
        let reason: String
        var related: [ScannedNote] = []
    }

    static func reviewSuggestion(for note: ScannedNote, in score: ScannedScore) -> ReviewSuggestion? {
        if let witness = note.suggestedFromMeasure, !score.hasInvalidRhythm(note) {
            return ReviewSuggestion(note: note, reason: "Mẫu lặp ở ô \(witness + 1), cùng tay.")
        }
        guard score.hasInvalidRhythm(note), note.tiedFromPrevious != true, note.duration > 0,
              (-7...67).contains(note.step), (-1...1).contains(note.accidental),
              (0...127).contains(note.midi), let box = note.box, box.isValid else { return nil }
        if let suggestion = spacedChordSuggestion(for: note, in: score) { return suggestion }
        if let suggestion = alignedHandSuggestion(for: note, in: score) { return suggestion }
        var recovered = score
        _ = recover(&recovered)
        if let candidate = recovered.notes.first(where: { $0.id == note.id }), candidate != note,
           !score.hasInvalidRhythm(candidate) {
            return ReviewSuggestion(note: candidate, reason: "Khớp mẫu nhịp lặp hoặc vị trí của tay còn lại.")
        }

        // Chỉ đề xuất nốt cuối khi có một nốt ngay trước đó, cùng khuông,
        // và trường độ còn lại bằng đúng trường độ nhận từ ảnh.
        let group = score.notes.filter { $0.id != note.id && $0.measure == note.measure
            && $0.pageIndex == note.pageIndex && $0.leftHand == note.leftHand }
        let chord = group.filter { $0.beat == note.beat && $0.duration == note.duration
            && $0.box.map { abs($0.x - box.x) <= 0.005 } == true }
        let earlier = group.filter { other in !chord.contains(where: { $0.id == other.id }) }
        guard !earlier.isEmpty, earlier.allSatisfy({ other in
            guard let anchor = other.box, anchor.isValid else { return false }
            return other.suggestedFromMeasure == nil && !score.hasInvalidRhythm(other)
                && anchor.x + anchor.width / 2 < box.x + box.width / 2
        }), let end = earlier.map({ $0.beat + $0.duration }).max() else { return nil }
        var candidate = note
        let reason: String
        if abs(end + note.duration - score.beatsPerMeasure) <= 1e-6,
           note.beat > end, note.beat - end <= 0.5 + 1e-6 {
            candidate.beat = end
            reason = "Nối sau nốt trước, giữ cao độ và trường độ đọc từ ảnh."
        } else {
            let remaining = score.beatsPerMeasure - note.beat
            guard note.beat >= end - 1e-6, [0.25, 0.5, 0.75, 1.0, 1.5, 2.0].contains(remaining),
                  remaining < note.duration, note.duration - remaining <= 0.5 + 1e-6 else { return nil }
            candidate.duration = remaining
            reason = "Rút trường độ nốt cuối vừa đủ phần còn lại của ô. Cao độ và tay giữ theo ảnh."
        }
        let related = chord.map { other in
            var updated = other
            updated.beat = candidate.beat
            updated.duration = candidate.duration
            return updated
        }
        guard !score.hasInvalidRhythm(candidate), related.allSatisfy({ !score.hasInvalidRhythm($0) }) else { return nil }
        return ReviewSuggestion(note: candidate, reason: reason, related: related)
    }

    private static func spacedChordSuggestion(for note: ScannedNote, in score: ScannedScore) -> ReviewSuggestion? {
        let group = score.notes.filter { $0.measure == note.measure && $0.pageIndex == note.pageIndex && $0.leftHand == note.leftHand }
        guard group.allSatisfy({ $0.box?.isValid == true && $0.suggestedFromMeasure == nil
            && $0.tiedFromPrevious != true && $0.beat.isFinite && $0.duration.isFinite
            && $0.beat >= 0 && $0.duration > 0 }) else { return nil }
        let onsets = Dictionary(grouping: group, by: \.beat).sorted { $0.key < $1.key }
        let count = onsets.count
        guard (4...16).contains(count), onsets.first?.key == 0 else { return nil }
        let duration = score.beatsPerMeasure / Double(count)
        guard [0.25, 0.5, 0.75, 1, 1.5, 2].contains(duration) else { return nil }
        let rows = onsets.map(\.value)
        guard rows.filter({ $0.contains { $0.duration == duration } }).count * 2 >= count else { return nil }
        let positions = rows.map { row in
            row.compactMap(\.box).map { $0.x + $0.width / 2 }
        }
        let centers = positions.map { $0.reduce(0, +) / Double($0.count) }
        guard let line = fit(Array(0..<count), centers), line.spacing > 0.006,
              positions.enumerated().allSatisfy({ index, xs in
                  xs.allSatisfy { abs($0 - line.at(index)) <= 0.24 * line.spacing }
              }) else { return nil }
        let updates = rows.enumerated().flatMap { index, chord in
            chord.compactMap { old -> ScannedNote? in
                let beat = Double(index) * duration
                if old.beat == beat, old.duration == duration { return nil }
                var changed = old
                changed.beat = beat
                changed.duration = duration
                return changed
            }
        }
        guard let candidate = updates.first(where: { $0.id == note.id }),
              updates.allSatisfy({ !score.hasInvalidRhythm($0) }) else { return nil }
        return ReviewSuggestion(note: candidate, reason: "Các nhóm nốt cùng khuông cách đều trên ảnh và vừa đủ một ô.",
                                related: updates.filter { $0.id != note.id })
    }

    private static func alignedHandSuggestion(for note: ScannedNote, in score: ScannedScore) -> ReviewSuggestion? {
        struct Onset {
            let beat: Double
            let x: Double
            let notes: [ScannedNote]
        }
        func onsets(left: Bool) -> [Onset]? {
            let group = score.notes.filter { $0.measure == note.measure && $0.pageIndex == note.pageIndex && $0.leftHand == left }
            guard group.allSatisfy({ $0.box?.isValid == true && $0.suggestedFromMeasure == nil
                && $0.tiedFromPrevious != true && $0.beat.isFinite && $0.duration.isFinite
                && $0.beat >= 0 && $0.duration > 0 }) else { return nil }
            let rows = Dictionary(grouping: group, by: \.beat).map { beat, notes in
                let xs = notes.compactMap(\.box).map { $0.x + $0.width / 2 }
                return Onset(beat: beat, x: xs.reduce(0, +) / Double(xs.count), notes: notes)
            }.sorted { $0.beat < $1.beat }
            guard rows.count >= 4, zip(rows, rows.dropFirst()).allSatisfy({ $1.x - $0.x > 0.002 }) else { return nil }
            return rows
        }
        guard let target = onsets(left: note.leftHand), let other = onsets(left: !note.leftHand),
              other.allSatisfy({ row in row.notes.allSatisfy { !score.hasInvalidRhythm($0) } }),
              zip(other, other.dropFirst()).allSatisfy({ earlier, later in
                  earlier.notes.contains { abs($0.beat + $0.duration - later.beat) < 1e-6 }
              }) else { return nil }
        let matches: [(index: Int, witness: Onset)] = target.enumerated().compactMap { index, row in
            guard let closest = other.indices.min(by: { abs(other[$0].x - row.x) < abs(other[$1].x - row.x) })
            else { return nil }
            let distance = min(closest > 0 ? other[closest].x - other[closest - 1].x : .infinity,
                               closest + 1 < other.count ? other[closest + 1].x - other[closest].x : .infinity)
            guard abs(other[closest].x - row.x) <= min(0.004, distance * 0.24) else { return nil }
            return (index, other[closest])
        }
        guard matches.count >= max(3, (target.count + 2) / 3),
              zip(matches, matches.dropFirst()).allSatisfy({ $0.witness.beat < $1.witness.beat }) else { return nil }

        let known = Dictionary(uniqueKeysWithValues: matches.map { ($0.index, $0.witness.beat) })
        let estimates = target.enumerated().map { index, row -> Double? in
            if let exact = known[index] { return exact }
            if let previous = matches.last(where: { $0.index < index }),
               let next = matches.first(where: { $0.index > index }) {
                let position = (row.x - target[previous.index].x) / (target[next.index].x - target[previous.index].x)
                let estimate = previous.witness.beat + position * (next.witness.beat - previous.witness.beat)
                let snapped = (estimate * 4).rounded() / 4
                return abs(estimate - snapped) <= 0.1 ? snapped : nil
            }
            return !row.notes.contains(where: score.hasInvalidRhythm) ? row.beat : nil
        }
        // Dừng ở nhóm chưa định được nhịp. Các cột trước đó vẫn có thể cho gợi ý nếu
        // chính nốt đang xem có cột đối chiếu và trường độ của nhóm cuối không bị ép đoán.
        let mapped = estimates.prefix { $0 != nil }.compactMap { $0 }
        guard let selectedIndex = target.firstIndex(where: { $0.notes.contains(where: { $0.id == note.id }) }),
              selectedIndex < mapped.count,
              mapped.count == target.count || known[selectedIndex] != nil,
              zip(mapped, mapped.dropFirst()).allSatisfy({ $0 < $1 }) else { return nil }

        var updates: [ScannedNote] = []
        for (index, row) in target.prefix(mapped.count).enumerated() {
            let start = mapped[index]
            let atUnknownBoundary = index + 1 == mapped.count && mapped.count < target.count
            let nextTime = index + 1 < mapped.count ? mapped[index + 1]
                : atUnknownBoundary ? other.first(where: { $0.beat > start })?.beat ?? score.beatsPerMeasure
                : score.beatsPerMeasure
            let available = nextTime - start
            for old in row.notes {
                if atUnknownBoundary, old.duration > available + 1e-6 { return nil }
                let duration = min(old.duration, available)
                guard old.duration - duration <= 0.75 + 1e-6 else { return nil }
                if old.beat == start && old.duration == duration { continue }
                var changed = old
                changed.beat = start
                changed.duration = duration
                guard !score.hasInvalidRhythm(changed) else { return nil }
                updates.append(changed)
            }
        }
        guard let candidate = updates.first(where: { $0.id == note.id }) else { return nil }
        return ReviewSuggestion(note: candidate, reason: "Căn theo các cột nốt trùng với tay còn lại trên ảnh.",
                                related: updates.filter { $0.id != note.id })
    }

    struct Result: Sendable {
        var retimed = 0
        var suggested = 0
    }

    private struct Location: Hashable {
        let page: Int
        let measure: Int
        let left: Bool
    }

    private struct Pitch: Hashable {
        let step: Int
        let accidental: Int
    }

    private struct Pattern: Hashable {
        let left: Bool
        let pitches: [Pitch]
    }

    private struct Passage {
        let location: Location
        let notes: [ScannedNote]
        let boxes: [ScanBox]
        var x: [Double] { boxes.map { $0.x + $0.width / 2 } }
        var pitches: [Pitch] { notes.map { Pitch(step: $0.step, accidental: $0.accidental) } }
        var pattern: Pattern { Pattern(left: location.left, pitches: pitches) }
        var overflows: Bool { notes.contains { $0.beat + $0.duration > 4.000001 } }
        var contiguous: Bool {
            notes.first?.beat == 0 && zip(notes, notes.dropFirst()).allSatisfy { $0.beat + $0.duration == $1.beat }
        }
    }

    private struct Line {
        let origin: Double
        let spacing: Double
        func at(_ index: Int) -> Double { origin + Double(index) * spacing }
    }

    private struct Match {
        let slots: [Int]
        let pitches: [Pitch]
        let line: Line
        let witness: Passage
    }

    static func recover(_ score: inout ScannedScore) -> Result {
        guard score.numerator == 4, score.denominator == 4, score.notes.count <= ScannedScore.noteLimit else { return Result() }
        let grouped = Dictionary(grouping: score.notes) { Location(page: $0.pageIndex, measure: $0.measure, left: $0.leftHand) }
        let ties = Set(score.notes.filter { $0.tiedFromPrevious == true }.flatMap { note in
            [note.measure, note.measure - 1].map { Location(page: note.pageIndex, measure: $0, left: note.leftHand) }
        })
        let passages: [Passage] = grouped.compactMap { location, notes in
            guard !ties.contains(location), (4...8).contains(notes.count),
                  (0..<score.pageCount).contains(location.page), (0...999).contains(location.measure),
                  notes.allSatisfy({ $0.suggestedFromMeasure == nil && $0.box?.isValid == true
                      && (-7...67).contains($0.step) && (-1...1).contains($0.accidental) && (0...127).contains($0.midi)
                      && $0.beat.isFinite && $0.beat >= 0 && [0.5, 0.75, 1, 1.5, 2].contains($0.duration) }) else { return nil }
            let anchors: [(ScannedNote, ScanBox)] = notes.compactMap { note in note.box.map { (note, $0) } }
            let pairs = anchors.sorted { a, b in
                let ax = a.1.x + a.1.width / 2
                let bx = b.1.x + b.1.width / 2
                return ax < bx
            }
            return Passage(location: location, notes: pairs.map { $0.0 }, boxes: pairs.map { $0.1 })
        }.sorted { ($0.location.measure, $0.location.page, $0.location.left ? 1 : 0)
            < ($1.location.measure, $1.location.page, $1.location.left ? 1 : 0) }

        let slots = Array(0..<8)
        let even = passages.filter { $0.notes.count >= 6 && $0.notes.allSatisfy { $0.duration == 0.5 || $0.duration == 1 } }
        let grids = even.filter { $0.notes.count == 8 && grid($0, slots) != nil }
        let references = Dictionary(grouping: grids.filter { $0.notes.filter { $0.duration == 0.5 }.count >= 3 }, by: \.pattern)
        let complete = Dictionary(grouping: passages.filter {
            $0.contiguous && $0.notes.last.map { $0.beat + $0.duration == 4 } == true
        }, by: \.pattern)
        var changes: [UUID: ScannedNote] = [:]
        var additions: [ScannedNote] = []
        var gaps: [String] = []

        func retime(_ note: ScannedNote, beat: Double, duration: Double) {
            guard note.beat != beat || note.duration != duration else { return }
            var changed = note
            changed.beat = beat
            changed.duration = duration
            changes[note.id] = changed
        }

        for p in grids where p.overflows {
            let candidates = references[p.pattern, default: []]
            let witnesses = Set(candidates.map(\.location.measure)).subtracting([p.location.measure])
            let strong = candidates.contains { $0.location == p.location }
            if witnesses.count >= 2 || (strong && (!witnesses.isEmpty || p.contiguous)) {
                for (note, slot) in zip(p.notes, slots) { retime(note, beat: Double(slot) / 2, duration: 0.5) }
            }
        }
        let gridsByLocation = Dictionary(uniqueKeysWithValues: grids.map { ($0.location, $0) })
        for p in grids where p.overflows && p.notes.allSatisfy({ $0.duration == 0.5 && changes[$0.id] == nil }) {
            let opposite = Location(page: p.location.page, measure: p.location.measure, left: !p.location.left)
            guard let other = gridsByLocation[opposite], let line = grid(other, slots),
                  other.notes.enumerated().allSatisfy({
                      let note = changes[$0.element.id] ?? $0.element
                      return note.duration == 0.5 && note.beat == Double($0.offset) / 2
                  }), zip(p.x, slots).allSatisfy({ abs($0 - line.at($1)) <= 0.23 * line.spacing })
            else { continue }
            for (note, slot) in zip(p.notes, slots) { retime(note, beat: Double(slot) / 2, duration: 0.5) }
        }

        for p in passages where p.notes.count < 8 && p.overflows {
            let matches = complete[p.pattern, default: []].filter { layoutMatches(p.x, $0.x) }
            guard Set(matches.map(\.location.measure)).count >= 2, let first = matches.first,
                  matches.allSatisfy({ zip($0.notes, first.notes).allSatisfy { $0.beat == $1.beat && $0.duration == $1.duration } })
            else { continue }
            for (note, witness) in zip(p.notes, first.notes) { retime(note, beat: witness.beat, duration: witness.duration) }
        }

        let slotOptions = Dictionary(grouping: (0..<256).filter { (6...7).contains($0.nonzeroBitCount) }, by: \.nonzeroBitCount)
        for p in even where p.notes.count < 8 && !p.notes.contains(where: { changes[$0.id] != nil }) {
            var matches: [Match] = []
            for (pattern, witnesses) in references where pattern.left == p.location.left {
                guard Set(witnesses.map(\.location.measure)).count >= 2, let witness = witnesses.min(by: {
                    abs($0.location.measure - p.location.measure) < abs($1.location.measure - p.location.measure)
                }) else { continue }
                for mask in slotOptions[p.notes.count, default: []] {
                    let visible = slots.filter { mask & (1 << $0) != 0 }
                    if visible.map({ pattern.pitches[$0] }) == p.pitches, let line = grid(p, visible) {
                        matches.append(Match(slots: visible, pitches: pattern.pitches, line: line, witness: witness))
                    }
                    if matches.count > 1 { break }
                }
                if matches.count > 1 { break }
            }

            if matches.count == 1, let match = matches.first {
                let proposed = missingNotes(p, match: match, slots: slots, existing: score.notes)
                guard proposed.count == 8 - p.notes.count,
                      score.notes.count + additions.count + proposed.count <= ScannedScore.noteLimit else { continue }
                for (note, slot) in zip(p.notes, match.slots) { retime(note, beat: Double(slot) / 2, duration: 0.5) }
                additions += proposed
            } else if p.overflows {
                let opposite = Location(page: p.location.page, measure: p.location.measure, left: !p.location.left)
                guard let other = gridsByLocation[opposite], let line = grid(other, slots),
                      other.notes.enumerated().allSatisfy({
                          let note = changes[$0.element.id] ?? $0.element
                          return note.duration == 0.5 && note.beat == Double($0.offset) / 2
                      }) else { continue }
                let positions = p.x
                let visible = positions.map { x in slots.min { abs(x - line.at($0)) < abs(x - line.at($1)) } ?? 0 }
                guard zip(visible, visible.dropFirst()).allSatisfy({ $0 < $1 }),
                      zip(positions, visible).allSatisfy({ abs($0 - line.at($1)) <= 0.23 * line.spacing }) else { continue }
                for (note, slot) in zip(p.notes, visible) { retime(note, beat: Double(slot) / 2, duration: 0.5) }
                let hand = p.location.left ? "tay trái" : "tay phải"
                gaps.append("Ô \(p.location.measure + 1) · \(hand) · Còn \(8 - visible.count) vị trí chưa rõ cao độ.")
            }
        }

        guard !changes.isEmpty || !additions.isEmpty else { return Result() }
        score.notes = (score.notes.map { changes[$0.id] ?? $0 } + additions).sorted {
            ($0.measure, $0.beat, $0.leftHand ? 1 : 0, $0.step) < ($1.measure, $1.beat, $1.leftHand ? 1 : 0, $1.step)
        }
        for warning in gaps where !score.warnings.contains(warning) { score.warnings.append(warning) }
        return Result(retimed: changes.count, suggested: additions.count)
    }

    private static func missingNotes(_ passage: Passage, match: Match, slots: [Int], existing: [ScannedNote]) -> [ScannedNote] {
        let steps = passage.notes.map(\.step)
        let y = passage.boxes.map { $0.y + $0.height / 2 }
        let pitchLine = fit(steps, y).flatMap { line in
            (-0.018 ... -0.001).contains(line.spacing)
                && zip(steps, y).allSatisfy { abs($1 - line.at($0)) <= -1.6 * line.spacing } ? line : nil
        }
        let width = passage.boxes.map(\.width).reduce(0, +) / Double(y.count)
        let height = passage.boxes.map(\.height).reduce(0, +) / Double(y.count)
        return slots.filter { !match.slots.contains($0) }.compactMap { slot in
            let pitch = match.pitches[slot]
            guard let centerY = steps.firstIndex(of: pitch.step).map({ y[$0] }) ?? pitchLine?.at(pitch.step) else { return nil }
            let centerX = match.line.at(slot)
            let box = ScanBox(x: centerX - width / 2, y: centerY - height / 2, width: width, height: height)
            let location = passage.location
            guard box.isValid, !existing.contains(where: { note in
                guard note.pageIndex == location.page, note.leftHand == location.left, note.measure != location.measure,
                      let other = note.box else { return false }
                return abs(other.x + other.width / 2 - centerX) < width && abs(other.y + other.height / 2 - centerY) < 2 * height
            }) else { return nil }
            return ScannedNote(step: pitch.step, accidental: pitch.accidental, measure: location.measure,
                               beat: Double(slot) / 2, duration: 0.5, leftHand: location.left, box: box,
                               sourcePage: location.page, suggestedFromMeasure: match.witness.location.measure)
        }
    }

    private static func layoutMatches(_ a: [Double], _ b: [Double]) -> Bool {
        guard let ax = a.first, let bx = b.first, let endA = a.last, let endB = b.last,
              endA > ax, endB > bx else { return false }
        return zip(a, b).allSatisfy { abs(($0 - ax) / (endA - ax) - ($1 - bx) / (endB - bx)) < 0.085 }
    }

    private static func grid(_ passage: Passage, _ slots: [Int]) -> Line? {
        let positions = passage.x
        guard let line = fit(slots, positions), line.spacing >= 0.006,
              zip(positions, slots).allSatisfy({ abs($0 - line.at($1)) <= 0.23 * line.spacing }) else { return nil }
        return line
    }

    private static func fit(_ positions: [Int], _ values: [Double]) -> Line? {
        let count = Double(positions.count)
        let center = positions.map(Double.init).reduce(0, +) / count
        let mean = values.reduce(0, +) / count
        let offsets = positions.map { Double($0) - center }
        let variance = offsets.reduce(0) { $0 + $1 * $1 }
        guard variance > 0 else { return nil }
        let spacing = zip(offsets, values).reduce(0) { $0 + $1.0 * ($1.1 - mean) } / variance
        return Line(origin: mean - spacing * center, spacing: spacing)
    }
}
