import Foundation

enum FretMapper {
    static func firstPosition(
        midi: Int,
        tuning: [Int] = Tuning.standard.pitches
    ) -> (string: Int, fret: Int)? {
        guard tuning.count == 6 else { return nil }
        var candidates: [(string: Int, fret: Int)] = []
        for string in 1...6 {
            let fret = midi - tuning[6 - string]
            if (0...20).contains(fret) {
                candidates.append((string, fret))
            }
        }
        guard !candidates.isEmpty else { return nil }
        let openOrFirst = candidates.filter { $0.fret <= 4 }
        let pool = openOrFirst.isEmpty ? candidates : openOrFirst
        return pool.min { lhs, rhs in
            if lhs.fret != rhs.fret { return lhs.fret < rhs.fret }
            return lhs.string < rhs.string
        }
    }

    /// Maps a sequence of sheet-music pitch events into ergonomic guitar TAB positions via Viterbi dynamic programming.
    static func tab(
        notes: [(startTick: Int, durationTick: Int, midis: [Int])],
        tuning: [Int] = Tuning.standard.pitches,
        preferOpen: Bool = true
    ) -> [TabEvent] {
        guard tuning.count == 6, !notes.isEmpty else { return [] }
        let minPitch = tuning[0]
        let maxPitch = tuning[5] + 20

        func normalizedPitch(_ raw: Int) -> Int {
            var p = raw
            while p < minPitch { p += 12 }
            while p > maxPitch { p -= 12 }
            return p
        }

        func positions(for midi: Int) -> [(string: Int, fret: Int)] {
            let target = normalizedPitch(midi)
            var result: [(string: Int, fret: Int)] = []
            for s in 1...6 {
                let f = target - tuning[6 - s]
                if (0...20).contains(f) {
                    result.append((s, f))
                }
            }
            if result.isEmpty, let fallback = firstPosition(midi: target, tuning: tuning) {
                return [fallback]
            }
            return result
        }

        typealias Voicing = [(string: Int, fret: Int)]

        func nodeCost(_ v: Voicing) -> Double {
            var cost = 0.0
            let fretted = v.map(\.fret).filter { $0 > 0 }
            let span = (fretted.max() ?? 0) - (fretted.min() ?? 0)
            if span > 4 {
                cost += Double(span - 4) * 18.0
            } else {
                cost += Double(span) * 0.9
            }
            for (_, f) in v {
                if f == 0 {
                    cost += preferOpen ? -1.4 : 0.6
                } else {
                    cost += 0.45 * Double(f) + (f > 5 ? 0.55 * Double(f - 5) : 0.0)
                }
            }
            return cost
        }

        func candidates(for midis: [Int]) -> [Voicing] {
            let unique = Array(Set(midis.map(normalizedPitch))).sorted()
            guard !unique.isEmpty else { return [] }
            if unique.count == 1 {
                return positions(for: unique[0]).map { [$0] }.sorted { nodeCost($0) < nodeCost($1) }
            }
            let capped = Array(unique.prefix(6))
            let options = capped.map { positions(for: $0) }
            var results: [Voicing] = []

            func backtrack(_ idx: Int, _ usedStrings: Set<Int>, _ current: Voicing) {
                if results.count >= 64 && idx < capped.count { return }
                if idx == capped.count {
                    results.append(current.sorted { $0.string < $1.string })
                    return
                }
                for opt in options[idx] where !usedStrings.contains(opt.string) {
                    var nextUsed = usedStrings
                    nextUsed.insert(opt.string)
                    backtrack(idx + 1, nextUsed, current + [opt])
                }
            }

            backtrack(0, [], [])
            if results.isEmpty {
                // Fallback greedy distinct-string placement if exact multi-note voicing cannot share strings
                var used = Set<Int>()
                var fallback: Voicing = []
                for m in capped {
                    if let opt = positions(for: m).first(where: { !used.contains($0.string) }) {
                        used.insert(opt.string)
                        fallback.append(opt)
                    }
                }
                return fallback.isEmpty ? [] : [fallback.sorted { $0.string < $1.string }]
            }
            return Array(results.sorted { nodeCost($0) < nodeCost($1) }.prefix(12))
        }

        func meanNeckPosition(_ v: Voicing) -> Double {
            let fretted = v.map(\.fret).filter { $0 > 0 }
            guard !fretted.isEmpty else { return 0.0 }
            return Double(fretted.reduce(0, +)) / Double(fretted.count)
        }

        func transitionCost(from prev: Voicing, to curr: Voicing) -> Double {
            let shift = abs(meanNeckPosition(curr) - meanNeckPosition(prev)) * 1.15
            if prev.count == 1, curr.count == 1 {
                let p = prev[0], c = curr[0]
                let strJump = max(0, abs(p.string - c.string) - 1)
                let repeatBonus = (p.string == c.string && p.fret == c.fret) ? -0.6 : 0.0
                return shift + Double(strJump) * 0.35 + repeatBonus
            }
            return shift
        }

        // Build states per event
        let eventStates: [[Voicing]] = notes.map { ev in
            let cands = candidates(for: ev.midis)
            return cands
        }

        // Viterbi DP forward pass
        var dp: [[Double]] = []
        var back: [[Int]] = []
        for (i, states) in eventStates.enumerated() {
            if states.isEmpty {
                dp.append([0])
                back.append([0])
                continue
            }
            if i == 0 || dp[i - 1].isEmpty || eventStates[i - 1].isEmpty {
                dp.append(states.map { nodeCost($0) })
                back.append([Int](repeating: 0, count: states.count))
            } else {
                let prevStates = eventStates[i - 1]
                let prevCosts = dp[i - 1]
                var currCosts = [Double](repeating: Double.greatestFiniteMagnitude, count: states.count)
                var currBack = [Int](repeating: 0, count: states.count)
                for (cIdx, cState) in states.enumerated() {
                    let nCost = nodeCost(cState)
                    for (pIdx, pState) in prevStates.enumerated() {
                        let total = prevCosts[pIdx] + transitionCost(from: pState, to: cState) + nCost
                        if total < currCosts[cIdx] {
                            currCosts[cIdx] = total
                            currBack[cIdx] = pIdx
                        }
                    }
                }
                dp.append(currCosts)
                back.append(currBack)
            }
        }

        // Backtrack
        var chosen: [Voicing] = Array(repeating: [], count: notes.count)
        if let lastCosts = dp.last, !lastCosts.isEmpty {
            var idx = lastCosts.indices.min(by: { lastCosts[$0] < lastCosts[$1] }) ?? 0
            for t in stride(from: notes.count - 1, through: 0, by: -1) {
                if idx < eventStates[t].count {
                    chosen[t] = eventStates[t][idx]
                }
                if t > 0 && idx < back[t].count {
                    idx = back[t][idx]
                }
            }
        }

        return notes.enumerated().compactMap { i, ev in
            let voicing = chosen[i]
            guard !voicing.isEmpty else { return nil }
            let guitarNotes = voicing.map { GuitarNote(string: $0.string, fret: $0.fret, finger: nil, pluck: nil) }
            return TabEvent(startTick: ev.startTick, durationTick: max(1, ev.durationTick), notes: guitarNotes, chord: nil)
        }
    }
}
