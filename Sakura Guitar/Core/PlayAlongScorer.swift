import Foundation

struct PlayNote: Identifiable, Equatable {
    let id: Int
    let beat: Double
    let beats: Double
    let string: Int
    let fret: Int
    let finger: Int?
    let midi: Int
    let chordID: Int?
    let stroke: String?
}

struct PlayChordGroup: Equatable {
    let id: Int
    let name: String
    let beat: Double
    let stroke: String?
    let noteIDs: [Int]
    let pitchClasses: Set<Int>
}

struct PlayTrack: Equatable {
    let notes: [PlayNote]
    let tempo: Int
    let beatsPerBar: Double
    let totalBeats: Double
    let chords: [Int: PlayChordGroup]

    init(lesson: GuitarLesson) {
        self.tempo = lesson.tempo
        self.beatsPerBar = Double(lesson.meter[0]) * 4.0 / Double(lesson.meter[1])
        let tpb = Double(lesson.ticksPerBeat)

        var builtNotes: [PlayNote] = []
        var builtChords: [Int: PlayChordGroup] = [:]
        var nextID = 0
        var maxBeat = beatsPerBar

        for (eventIdx, event) in lesson.events.enumerated() {
            let beat = Double(event.startTick) / tpb
            let beats = Double(event.durationTick) / tpb
            maxBeat = max(maxBeat, beat + beats)

            let isChordGroup = event.notes.filter { !$0.isMuted }.count > 1
            let groupID = isChordGroup ? eventIdx : nil
            var groupNoteIDs: [Int] = []
            var pitchClasses: Set<Int> = []

            for note in event.notes where !note.isMuted {
                let midi = note.midi(in: lesson.tuningMidiByStringFromSixToOne)
                let playNote = PlayNote(
                    id: nextID,
                    beat: beat,
                    beats: beats,
                    string: note.string,
                    fret: note.fret,
                    finger: note.finger,
                    midi: midi,
                    chordID: groupID,
                    stroke: event.stroke
                )
                builtNotes.append(playNote)
                groupNoteIDs.append(nextID)
                pitchClasses.insert((midi % 12 + 12) % 12)
                nextID += 1
            }

            if isChordGroup {
                builtChords[eventIdx] = PlayChordGroup(
                    id: eventIdx,
                    name: event.chord ?? "",
                    beat: beat,
                    stroke: event.stroke,
                    noteIDs: groupNoteIDs,
                    pitchClasses: pitchClasses
                )
            }
        }

        self.notes = builtNotes
        self.totalBeats = maxBeat
        self.chords = builtChords
    }

    private init(
        notes: [PlayNote],
        tempo: Int,
        beatsPerBar: Double,
        totalBeats: Double,
        chords: [Int: PlayChordGroup]
    ) {
        self.notes = notes
        self.tempo = tempo
        self.beatsPerBar = beatsPerBar
        self.totalBeats = totalBeats
        self.chords = chords
    }

    var barCount: Int {
        max(1, Int(ceil((totalBeats - 1e-6) / max(1e-6, beatsPerBar))))
    }

    func guidedPhraseRanges(barsPerPhrase: Int = 2) -> [ClosedRange<Int>] {
        let totalBars = barCount
        let step = max(1, barsPerPhrase)
        var ranges: [ClosedRange<Int>] = []
        var start = 0
        while start < totalBars {
            let end = min(totalBars - 1, start + step - 1)
            ranges.append(start...end)
            start += step
        }
        return ranges
    }

    func sliced(bars: ClosedRange<Int>) -> PlayTrack {
        let clampedLower = max(0, bars.lowerBound)
        let clampedUpper = max(clampedLower, bars.upperBound)
        let startBeat = Double(clampedLower) * beatsPerBar
        let endBeat = Double(clampedUpper + 1) * beatsPerBar

        let keptNotes: [PlayNote] = notes.compactMap { note in
            guard note.beat >= startBeat - 1e-6 && note.beat < endBeat - 1e-6 else { return nil }
            return PlayNote(
                id: note.id,
                beat: max(0, note.beat - startBeat),
                beats: note.beats,
                string: note.string,
                fret: note.fret,
                finger: note.finger,
                midi: note.midi,
                chordID: note.chordID,
                stroke: note.stroke
            )
        }
        let keptIDs = Set(keptNotes.map(\.id))

        var keptChords: [Int: PlayChordGroup] = [:]
        for (id, group) in chords {
            guard group.beat >= startBeat - 1e-6 && group.beat < endBeat - 1e-6 else { continue }
            let filteredIDs = group.noteIDs.filter { keptIDs.contains($0) }
            guard !filteredIDs.isEmpty else { continue }
            keptChords[id] = PlayChordGroup(
                id: group.id,
                name: group.name,
                beat: max(0, group.beat - startBeat),
                stroke: group.stroke,
                noteIDs: filteredIDs,
                pitchClasses: group.pitchClasses
            )
        }

        return PlayTrack(
            notes: keptNotes,
            tempo: tempo,
            beatsPerBar: beatsPerBar,
            totalBeats: max(beatsPerBar, endBeat - startBeat),
            chords: keptChords
        )
    }
}

enum HitGrade: Equatable {
    case perfect, good, miss
}

struct PlayAlongResult: Equatable {
    let perfect: Int
    let good: Int
    let miss: Int
    let total: Int
    let maxCombo: Int
    let accuracy: Double
    let stars: Int
    let meanOffsetMs: Double
    let matchedStrumDirections: Int
    let checkedStrumDirections: Int

    init(
        perfect: Int,
        good: Int,
        miss: Int,
        total: Int,
        maxCombo: Int,
        accuracy: Double,
        stars: Int,
        meanOffsetMs: Double = 0,
        matchedStrumDirections: Int = 0,
        checkedStrumDirections: Int = 0
    ) {
        self.perfect = perfect
        self.good = good
        self.miss = miss
        self.total = total
        self.maxCombo = maxCombo
        self.accuracy = accuracy
        self.stars = stars
        self.meanOffsetMs = meanOffsetMs
        self.matchedStrumDirections = matchedStrumDirections
        self.checkedStrumDirections = checkedStrumDirections
    }
}

struct PlayAlongScorer {
    let track: PlayTrack
    var speed: Double = 1.0
    var waitMode: Bool = false
    var capoFret: Int = 0

    private(set) var results: [Int: HitGrade] = [:]
    private(set) var combo = 0
    private(set) var maxCombo = 0
    private(set) var lastTimingOffsetMs: Double?
    private(set) var matchedStrumDirections = 0
    private(set) var checkedStrumDirections = 0
    private(set) var lastStrumDirectionMatched: Bool?
    private var offsetSamplesMs: [Double] = []

    init(track: PlayTrack, speed: Double = 1.0, waitMode: Bool = false, capoFret: Int = 0) {
        self.track = track
        self.speed = speed
        self.waitMode = waitMode
        self.capoFret = capoFret
    }

    func songTime(forBeat beat: Double) -> Double {
        beat * 60.0 / (Double(track.tempo) * max(0.25, speed))
    }

    var nextPendingBeat: Double? {
        track.notes.first { results[$0.id] == nil }?.beat
    }

    var nextPendingNotes: [PlayNote] {
        guard let beat = nextPendingBeat else { return [] }
        return track.notes.filter { results[$0.id] == nil && abs($0.beat - beat) < 1e-6 }
    }

    var isFinished: Bool {
        !track.notes.isEmpty && results.count == track.notes.count
    }

    var summary: PlayAlongResult {
        let perfect = results.values.filter { $0 == .perfect }.count
        let good = results.values.filter { $0 == .good }.count
        let miss = results.values.filter { $0 == .miss }.count
        let total = max(1, track.notes.count)
        let accuracy = (Double(perfect) + 0.7 * Double(good)) / Double(total)
        let stars = accuracy >= 0.9 ? 3 : (accuracy >= 0.75 ? 2 : (accuracy >= 0.5 ? 1 : 0))
        let meanOffsetMs = offsetSamplesMs.isEmpty
            ? 0.0
            : offsetSamplesMs.reduce(0, +) / Double(offsetSamplesMs.count)
        return PlayAlongResult(
            perfect: perfect,
            good: good,
            miss: miss,
            total: track.notes.count,
            maxCombo: maxCombo,
            accuracy: accuracy,
            stars: stars,
            meanOffsetMs: meanOffsetMs,
            matchedStrumDirections: matchedStrumDirections,
            checkedStrumDirections: checkedStrumDirections
        )
    }

    @discardableResult
    mutating func input(
        time: Double,
        midi: Int?,
        isOnset: Bool,
        chroma: [Float]? = nil,
        strumDirection: StrumDirection? = nil,
        synthetic: Bool = false
    ) -> (hitNoteIDs: [Int], grade: HitGrade)? {
        guard isOnset, time.isFinite else { return nil }
        var visitedChords: Set<Int> = []
        let shift = max(0, min(12, capoFret))

        for note in track.notes where results[note.id] == nil {
            let targetTime = songTime(forBeat: note.beat)
            if targetTime - 0.15 > time + 1e-9 { break }
            guard time + 1e-9 >= targetTime - 0.15 && time <= targetTime + 0.25 + 1e-9 else { continue }

            let dt = abs(time - targetTime)
            let offsetMs = (time - targetTime) * 1000.0
            let grade: HitGrade = dt < 0.08 ? .perfect : .good

            if let chordID = note.chordID {
                guard !visitedChords.contains(chordID), let group = track.chords[chordID] else { continue }
                visitedChords.insert(chordID)
                let expectedPCs = Hand3DPoseEngine.transposedPitchClasses(group.pitchClasses, capoFret: shift)
                guard synthetic || AttemptGate.hasChordEvidence(chroma: chroma, pitchClasses: expectedPCs) else { continue }
                if let expectedStroke = group.stroke?.lowercased(),
                   (expectedStroke == "d" || expectedStroke == "u"),
                   let strumDirection, strumDirection != .unknown {
                    checkedStrumDirections += 1
                    let dirOk = (expectedStroke == "d" && strumDirection == .down)
                        || (expectedStroke == "u" && strumDirection == .up)
                    if dirOk { matchedStrumDirections += 1 }
                    lastStrumDirectionMatched = dirOk
                }
                for nid in group.noteIDs {
                    results[nid] = grade
                }
                combo += 1
                maxCombo = max(maxCombo, combo)
                lastTimingOffsetMs = offsetMs
                offsetSamplesMs.append(offsetMs)
                return (group.noteIDs, grade)
            } else {
                guard let midi, midi == note.midi + shift else { continue }
                results[note.id] = grade
                combo += 1
                maxCombo = max(maxCombo, combo)
                lastTimingOffsetMs = offsetMs
                offsetSamplesMs.append(offsetMs)
                return ([note.id], grade)
            }
        }
        return nil
    }

    /// Demo events carry their own synthetic evidence and never use microphone state.
    @discardableResult
    mutating func demoInput(for note: PlayNote, time: Double) -> (hitNoteIDs: [Int], grade: HitGrade)? {
        let shift = max(0, min(12, capoFret))
        let group = note.chordID.flatMap { track.chords[$0] }
        var chroma: [Float]?
        if let group {
            var bins = [Float](repeating: 0, count: 12)
            for pc in Hand3DPoseEngine.transposedPitchClasses(group.pitchClasses, capoFret: shift) {
                bins[pc] = 1
            }
            chroma = bins
        }
        return input(time: time, midi: note.midi + shift, isOnset: true, chroma: chroma,
                     strumDirection: StrumDirection.fromStroke(group?.stroke ?? note.stroke), synthetic: true)
    }

    @discardableResult
    mutating func advance(to time: Double) -> [PlayNote] {
        guard !waitMode else { return [] }
        var missed: [PlayNote] = []
        for note in track.notes where results[note.id] == nil {
            let targetTime = songTime(forBeat: note.beat)
            if targetTime + 0.25 < time {
                results[note.id] = .miss
                combo = 0
                missed.append(note)
            }
        }
        return missed
    }
}
