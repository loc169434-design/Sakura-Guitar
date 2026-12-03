import CoreGraphics
import Foundation

struct HighwayGroup: Equatable {
    let index: Int
    let beat: Double
    let beats: Double
    let strings: [Int]
    let frets: [Int]
    let noteIDs: [Int]
    let label: String
    let isChord: Bool
    let stroke: String?
    let colorIndex: Int
}

enum HighwayLayout {
    static func colorIndex(forChordName name: String) -> Int {
        name.unicodeScalars.map { Int($0.value) }.reduce(0, +) % 6
    }

    static func groups(from track: PlayTrack) -> [HighwayGroup] {
        var chordBuckets: [Int: [PlayNote]] = [:]
        var rawGroups: [(chordID: Int?, notes: [PlayNote])] = []

        for note in track.notes {
            if let chordID = note.chordID {
                chordBuckets[chordID, default: []].append(note)
            } else {
                rawGroups.append((nil, [note]))
            }
        }

        for (chordID, notes) in chordBuckets {
            rawGroups.append((chordID, notes))
        }

        let prepared = rawGroups.compactMap { entry -> (sortKey: (Double, Int, Int, Int), group: (chordID: Int?, notes: [PlayNote]))? in
            let sortedNotes = entry.notes.sorted {
                if $0.string != $1.string { return $0.string < $1.string }
                return $0.id < $1.id
            }
            guard let first = sortedNotes.first else { return nil }
            let sortKey = (first.beat, entry.chordID ?? Int.max, first.string, first.id)
            return (sortKey, (entry.chordID, sortedNotes))
        }
        .sorted { a, b in
            if a.sortKey.0 != b.sortKey.0 { return a.sortKey.0 < b.sortKey.0 }
            if a.sortKey.1 != b.sortKey.1 { return a.sortKey.1 < b.sortKey.1 }
            if a.sortKey.2 != b.sortKey.2 { return a.sortKey.2 < b.sortKey.2 }
            return a.sortKey.3 < b.sortKey.3
        }

        return prepared.enumerated().map { idx, item in
            let chordID = item.group.chordID
            let notes = item.group.notes
            let first = notes[0]
            let chordGroup = chordID.flatMap { track.chords[$0] }
            let chordName = chordGroup?.name ?? ""
            let isChord = !chordName.isEmpty
            let label: String
            if isChord {
                label = chordName
            } else if notes.count == 1 {
                label = "\(first.fret)"
            } else {
                label = ""
            }
            let colorIdx = isChord
                ? colorIndex(forChordName: chordName)
                : max(0, min(5, first.string - 1))

            return HighwayGroup(
                index: idx,
                beat: first.beat,
                beats: notes.map(\.beats).max() ?? first.beats,
                strings: notes.map(\.string),
                frets: notes.map(\.fret),
                noteIDs: notes.map(\.id),
                label: label,
                isChord: isChord,
                stroke: notes.compactMap(\.stroke).first ?? chordGroup?.stroke,
                colorIndex: colorIdx
            )
        }
    }
}

struct HighwayProjection {
    let size: CGSize
    let hitXFraction: CGFloat
    let boardTop: CGFloat
    let boardBottom: CGFloat
    let farScale: CGFloat
    let pxPerBeat: CGFloat
    let vanishX: CGFloat

    init(
        size: CGSize,
        hitXFraction: CGFloat = 0.26,
        boardTop: CGFloat = 0.30,
        boardBottom: CGFloat = 0.84,
        farScale: CGFloat = 0.74,
        pxPerBeat: CGFloat,
        vanishX: CGFloat? = nil
    ) {
        self.size = size
        self.hitXFraction = hitXFraction
        self.boardTop = boardTop
        self.boardBottom = boardBottom
        self.farScale = farScale
        self.pxPerBeat = pxPerBeat
        self.vanishX = vanishX ?? (size.width / 2)
    }

    var hitX: CGFloat {
        size.width * hitXFraction
    }

    func depth(forString s: Int) -> CGFloat {
        CGFloat(s - 1) / 5.0
    }

    func scale(depth d: CGFloat) -> CGFloat {
        farScale + (1 - farScale) * d
    }

    func laneY(depth d: CGFloat) -> CGFloat {
        let top = size.height * boardTop
        let h = size.height * (boardBottom - boardTop)
        return top + h * (farScale * d + (1 - farScale) * d * d)
    }

    func laneY(string s: Int) -> CGFloat {
        laneY(depth: depth(forString: s))
    }

    func scale(string s: Int) -> CGFloat {
        scale(depth: depth(forString: s))
    }

    func point(beat: Double, currentBeat: Double, depth d: CGFloat) -> CGPoint {
        let worldX = hitX + CGFloat(beat - currentBeat) * pxPerBeat
        let s = scale(depth: d)
        let x = vanishX + (worldX - vanishX) * s
        let y = laneY(depth: d)
        return CGPoint(x: x, y: y)
    }

    func point(beat: Double, currentBeat: Double, string s: Int) -> CGPoint {
        point(beat: beat, currentBeat: currentBeat, depth: depth(forString: s))
    }
}

enum BounceBall {
    static func phase(currentBeat: Double, beats: [Double]) -> (from: Int, to: Int, t: Double) {
        guard !beats.isEmpty else { return (-1, -1, 0) }
        let last = beats.count - 1
        if currentBeat < beats[0] {
            let t: Double
            if beats[0] > 0 && currentBeat > 0 {
                t = min(1.0, max(0.0, currentBeat / beats[0]))
            } else {
                t = 0.0
            }
            return (-1, 0, t)
        }
        if currentBeat >= beats[last] {
            return (last, last, 1.0)
        }
        for i in 0..<last {
            if currentBeat >= beats[i] && currentBeat < beats[i + 1] {
                let span = beats[i + 1] - beats[i]
                let t = span > 0 ? (currentBeat - beats[i]) / span : 0.0
                return (i, i + 1, t)
            }
        }
        return (last, last, 1.0)
    }

    static func arcHeight(gapBeats: Double, pxPerBeat: CGFloat) -> CGFloat {
        min(120, max(28, CGFloat(gapBeats) * pxPerBeat * 0.35))
    }

    static func height(t: Double, arc: CGFloat) -> CGFloat {
        let clamped = min(1.0, max(0.0, t))
        return CGFloat(4.0 * clamped * (1.0 - clamped)) * arc
    }
}
