import Foundation

enum GuitarPracticePattern: String, CaseIterable, Identifiable {
    case surf, bolero, waltz, disco, fox, ballad, spider

    var id: Self { self }
    var title: String {
        switch self {
        case .surf: "Slow Surf"
        case .bolero: "Bolero"
        case .waltz: "Waltz"
        case .disco: "Disco"
        case .fox: "Fox"
        case .ballad: "Ballad"
        case .spider: "Spider Walk"
        }
    }

    var meter: String { self == .surf ? "6/8" : self == .waltz ? "3/4" : "4/4" }
    var steps: String {
        switch self {
        case .surf: "D..DU."
        case .bolero: "D.UDX.U."
        case .waltz: "D.D.D."
        case .disco: "D.XUD.XU"
        case .fox: "D.UDD.U."
        case .ballad: "D.DU.UDU"
        case .spider: String(repeating: "1234", count: 6)
        }
    }

    func clock(bpm: Int) -> GuitarPracticeClock {
        GuitarPracticeClock(bpm: bpm, steps: steps.count, beatsPerStep: self == .spider ? 1 : 0.5)
    }

    func spiderPosition(at step: Int) -> (string: Int, fret: Int)? {
        guard self == .spider, (0..<24).contains(step) else { return nil }
        return (6 - step / 4, step % 4 + 1)
    }

    func render(bpm: Int, capo: Int, reference: Int, instrument: GuitarInstrument, tuning: Tuning) -> [Float] {
        let clock = clock(bpm: bpm)
        let actions = Array(steps)
        var result = [Float](repeating: 0, count: clock.frames)
        var chords: [Character: [Float]] = [:]
        for (index, action) in actions.enumerated() where action != "." {
            if Task.isCancelled { return [] }
            let start = clock.start(index)
            let next = ((index + 1)..<actions.count).first { actions[$0] != "." } ?? actions.count
            let available = clock.start(next) - start
            let pcm: [Float]
            if let position = spiderPosition(at: index) {
                let midi = tuning.midi(for: position.string) + position.fret + capo
                pcm = PracticeSound.guitar(midi: midi, reference: reference,
                                           length: Double(available) / PracticeSound.rate, instrument: instrument)
            } else if let cached = chords[action] {
                pcm = cached
            } else {
                let sound = action == "X" ? GuitarPracticeSound.mute() :
                    PracticeSound.chord(frets: [0, 2, 2, 0, 0, 0],
                                        tuning: tuning.pitches.map { $0 + capo },
                                        stroke: action == "U" ? "u" : "d", length: 1.65,
                                        instrument: instrument, reference: reference)
                chords[action] = sound
                pcm = sound
            }
            let count = min(available, pcm.count)
            for frame in 0..<count {
                result[start + frame] = pcm[frame] * min(1, Float(count - frame) / 128)
            }
        }
        return result
    }
}

struct GuitarPracticeClock {
    let frames: Int
    let steps: Int

    init(bpm: Int, steps: Int, beatsPerStep: Double) {
        self.steps = max(1, steps)
        frames = max(1, Int((PracticeSound.rate * 60 * beatsPerStep * Double(max(1, steps)) /
                             Double(min(160, max(50, bpm)))).rounded()))
    }

    func start(_ step: Int) -> Int { Int((Double(frames) * Double(step) / Double(steps)).rounded()) }

    func stepAt(_ position: Int) -> Int {
        let frame = ((position % frames) + frames) % frames
        return (0..<steps).reversed().first { frame >= start($0) } ?? 0
    }

    func step(atElapsed seconds: Double) -> Int {
        guard seconds.isFinite else { return 0 }
        let position = Int((seconds * PracticeSound.rate).rounded(.down))
        return stepAt(position)
    }
}

enum GuitarPracticeSound {
    private static let cachedMute: [Float] = {
        var random = SplitMix64(seed: 44_100)
        var previous = 0.0
        return (0..<3308).map { frame in
            let sample = Double(random.next() >> 11) / Double(UInt64(1) << 53) - 0.5
            let value = (sample - previous) * 0.62 * exp(-Double(frame) / 580)
            previous = sample
            return Float(value)
        }
    }()

    static func mute() -> [Float] { cachedMute }
}
