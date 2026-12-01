import Foundation

struct PracticeSound {
    static let rate = 44_100.0
    let samples: [Float]
    let window: Range<Int>
    let ticksPerSecond: Double

    static func guitar(midi: Int, reference: Int, length: Double, instrument: GuitarInstrument = .acoustic) -> [Float] {
        let pitch = Pitch.frequency(midi, reference: reference)
        let amplitudes = instrument.harmonics
        let harmonicSum = amplitudes.reduce(0, +)
        let baseStep = 2 * Double.pi * pitch / rate
        let steps = amplitudes.indices.map { baseStep * Double($0 + 1) }
        let decay = amplitudes.indices.map { exp(-(instrument.decayBase + Double($0) * instrument.decaySlope) / rate) }
        var partials = amplitudes
        return (0..<Int(length * rate)).map { frame in
            let attack = min(1, Double(frame) / instrument.attackFrames)
            let release = min(1, (length * rate - Double(frame)) / 440)
            var sample = 0.0
            for harmonic in steps.indices {
                sample += sin(Double(frame) * steps[harmonic]) * partials[harmonic]
                partials[harmonic] *= decay[harmonic]
            }
            return Float(sample * (0.72 / harmonicSum) * attack * release)
        }
    }

    static func render(lesson: GuitarLesson, tempo: Int, window: Range<Int>, metronome: Bool, instrument: GuitarInstrument = .acoustic) -> Self {
        let ticksPerSecond = Double(lesson.ticksPerBeat * tempo) / 60
        let framesPerTick = rate / ticksPerSecond
        var samples = [Float](repeating: 0, count: Int((Double(window.count) * framesPerTick).rounded()))
        var tones: [Int: [Float]] = [:]

        func mix(_ sound: [Float], start: Int, duration: Int, gain: Float) {
            let count = min(sound.count, duration, samples.count - start)
            guard count > 0, start >= 0 else { return }
            for frame in 0..<count {
                let fade = min(1, Float(count - frame) / 220)
                samples[start + frame] += sound[frame] * gain * fade
            }
        }

        for event in lesson.events where window.contains(event.startTick) {
            if Task.isCancelled { break }
            let start = Int((Double(event.startTick - window.lowerBound) * framesPerTick).rounded())
            // Fingerstyle bass can ring under later events until the same string is played again.
            for note in event.notes {
                let midi = note.midi(in: lesson.tuningMidiByStringFromSixToOne)
                if tones[midi] == nil { tones[midi] = guitar(midi: midi, reference: 440, length: 1.8, instrument: instrument) }
                let next = lesson.events.first {
                    $0.startTick > event.startTick && $0.notes.contains { $0.string == note.string }
                }?.startTick ?? window.upperBound
                let strum = event.chord == nil ? 0 : (event.stroke == "u" ? (note.string - 1) : (6 - note.string)) * Int(rate * 0.006)
                let endTick = lesson.track == .fingerstyle ? next : event.startTick + event.durationTick
                let duration = Int(Double(endTick - event.startTick) * framesPerTick) - strum
                mix(tones[midi] ?? [], start: start + strum, duration: duration, gain: 0.74 / sqrt(Float(event.notes.count)))
            }
        }

        if metronome {
            let pulse = lesson.ticksPerBeat * 4 / lesson.meter[1]
            let clicks = [880.0, 1_320.0].map { hz in
                (0..<1_100).map { i -> Float in
                    let t = Double(i) / rate
                    return Float(sin(2 * .pi * hz * t) * exp(-230 * t) * min(1, Double(i) / 32))
                }
            }
            for tick in stride(from: window.lowerBound, to: window.upperBound, by: pulse) {
                let start = Int((Double(tick - window.lowerBound) * framesPerTick).rounded())
                mix(clicks[tick % lesson.ticksPerBar == 0 ? 1 : 0], start: start, duration: 1_100, gain: 0.22)
            }
        }
        return Self(samples: samples, window: window, ticksPerSecond: ticksPerSecond)
    }
}
