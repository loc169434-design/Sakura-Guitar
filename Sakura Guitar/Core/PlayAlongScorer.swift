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

            let isChordGroup = event.notes.count > 1
            let groupID = isChordGroup ? eventIdx : nil
            var groupNoteIDs: [Int] = []
            var pitchClasses: Set<Int> = []

            for note in event.notes {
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
}

struct PlayAlongScorer {
    let track: PlayTrack
    var speed: Double = 1.0
    var waitMode: Bool = false

    private(set) var results: [Int: HitGrade] = [:]
    private(set) var combo = 0
    private(set) var maxCombo = 0

    init(track: PlayTrack, speed: Double = 1.0, waitMode: Bool = false) {
        self.track = track
        self.speed = speed
        self.waitMode = waitMode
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
        return PlayAlongResult(
            perfect: perfect,
            good: good,
            miss: miss,
            total: track.notes.count,
            maxCombo: maxCombo,
            accuracy: accuracy,
            stars: stars
        )
    }

    @discardableResult
    mutating func input(time: Double, midi: Int?, isOnset: Bool) -> (hitNoteIDs: [Int], grade: HitGrade)? {
        var visitedChords: Set<Int> = []

        for note in track.notes where results[note.id] == nil {
            let targetTime = songTime(forBeat: note.beat)
            if targetTime - 0.15 > time { break }
            guard time >= targetTime - 0.15 && time <= targetTime + 0.25 else { continue }

            let dt = abs(time - targetTime)
            let grade: HitGrade = dt < 0.08 ? .perfect : .good

            if let chordID = note.chordID {
                guard !visitedChords.contains(chordID), let group = track.chords[chordID] else { continue }
                visitedChords.insert(chordID)
                guard isOnset else { continue }
                if let midi {
                    let pc = (midi % 12 + 12) % 12
                    guard group.pitchClasses.contains(pc) else { continue }
                }
                for nid in group.noteIDs {
                    results[nid] = grade
                }
                combo += 1
                maxCombo = max(maxCombo, combo)
                return (group.noteIDs, grade)
            } else {
                guard let midi, midi == note.midi else { continue }
                results[note.id] = grade
                combo += 1
                maxCombo = max(maxCombo, combo)
                return ([note.id], grade)
            }
        }
        return nil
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
