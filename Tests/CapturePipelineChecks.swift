import Foundation

enum CapturePipelineChecks {
    private struct Fixture: Decodable {
        struct ModelCase: Decodable {
            let tonesHz: [Double]
            let harmonic: Double
            let probability: Double
        }
        let inputRates: [Int]
        let chunks: [Int]
        let referenceA4: [Int]
        let openMidi: [Int]
        let centOffsets: [Double]
        let stopbandHz: [Int]
        let modelCases: [ModelCase]
    }

    static func run() {
        let fixtureURL = URL(fileURLWithPath: "shared/fixtures/phase26/capture.json")
        let fixture = try! JSONDecoder().decode(Fixture.self, from: Data(contentsOf: fixtureURL))
        for rate in fixture.inputRates {
            let input = (0..<(rate / 5)).map { index -> Float in
                let t = Double(index) / Double(rate)
                return Float(0.2 * sin(2 * .pi * 110 * t) + 0.1 * sin(2 * .pi * 987 * t))
            }
            let resampler = CaptureResampler(inputRate: rate)
            func convert(_ chunks: [Int]) -> [Float] {
                resampler.reset()
                var result: [Float] = []
                var cursor = 0
                var part = 0
                while cursor < input.count {
                    let end = min(input.count, cursor + chunks[part % chunks.count])
                    resampler.process(Array(input[cursor..<end])) { value, index in
                        precondition(index == Int64(result.count))
                        result.append(value)
                    }
                    cursor = end
                    part += 1
                }
                return result
            }
            let baseline = convert([input.count])
            for size in fixture.chunks + [0] {
                let result = convert(size == 0 ? [31, 2048, 3, 127, 511] : [size])
                precondition(result.count == baseline.count)
                precondition(zip(result, baseline).allSatisfy { abs($0 - $1) <= 0.000_01 })
            }
            // Check clock phase after ten minutes at an absolute input index.
            let start = Int64(rate * 600 + 17)
            resampler.reset(startIndex: start)
            var next = (start * 12_000 + Int64(rate) - 1) / Int64(rate)
            resampler.process([Float](repeating: 0, count: 4096)) { _, index in
                precondition(index == next)
                next += 1
            }
            let end = start + 4096
            precondition(next == (end * 12_000 + Int64(rate) - 1) / Int64(rate))

            for frequency in fixture.stopbandHz {
                let signal = (0..<(rate / 10)).map { Float(sin(2 * .pi * Double(frequency) * Double($0) / Double(rate))) }
                resampler.reset()
                var power = 0.0
                var count = 0
                resampler.process(signal) { value, index in
                    if index > 200 {
                        power += Double(value * value)
                        count += 1
                    }
                }
                let attenuation = 20 * log10(max(1e-12, sqrt(power / Double(count)) * sqrt(2)))
                precondition(attenuation < -60, "Stopband at \(frequency) Hz: \(attenuation) dB")
            }
        }

        for a4 in fixture.referenceA4 {
            for midi in fixture.openMidi {
                for cents in fixture.centOffsets {
                    let frequency = Double(a4) * pow(2, (Double(midi - 69) + cents / 100) / 12)
                    let samples = (0..<840).map { index -> Float in
                        let phase = 2 * Double.pi * frequency * Double(index) / 12_000
                        return Float(0.2 * (sin(phase) + 0.55 * sin(2 * phase)))
                    }
                    guard let pitch = PitchDetector.estimate(samples, sampleRate: 12_000) else {
                        preconditionFailure("Missing pitch for MIDI \(midi)")
                    }
                    precondition(abs(1200 * log2(pitch.frequency / frequency)) <= 5)
                }
            }
        }
        precondition(PitchDetector.estimate([Float](repeating: 0, count: 840), sampleRate: 12_000) == nil)

        let model = CoachAudioModel(url: URL(fileURLWithPath: "Sakura Guitar/Resources/coach-model.json"))!
        for test in fixture.modelCases {
            let samples = (0..<840).map { index -> Float in
                let sum = test.tonesHz.reduce(0.0) { partial, frequency in
                    let phase = 2 * Double.pi * frequency * Double(index) / 12_000
                    return partial + sin(phase) + test.harmonic * sin(2 * phase)
                }
                return Float(0.25 * sum / Double(test.tonesHz.count))
            }
            precondition(abs((model.overlapProbability(samples) ?? -1) - Float(test.probability)) <= 0.001)
        }
        precondition(model.overlapProbability([Float](repeating: 0, count: 840)) == nil)
        checkAttacks()
    }

    private static func checkAttacks() {
        let rate = 48_000
        let samples = (0..<(rate * 7 / 10)).map { index -> Float in
            let t = Double(index) / Double(rate)
            let onset = t < 0.04 ? nil : (t < 0.36 ? 0.04 : 0.36)
            guard let onset else { return 0 }
            let elapsed = t - onset
            return Float(0.25 * exp(-elapsed / 0.16) * sin(2 * .pi * 110 * elapsed))
        }
        let pipeline = CapturePipeline(inputRate: rate, sessionId: 7)
        pipeline.reset(inputStart: 0, clockOrigin: 100)
        var attacks: [Int64: Double] = [:]
        var first = true
        pipeline.process(samples) { window in
            precondition(window.discontinuity == first)
            first = false
            if let id = window.attackId, let time = window.attackTime { attacks[id] = time }
            precondition(window.pitchSamples.count == 840)
            precondition(window.chromaSamples.count <= 3_120)
        }
        let times = attacks.values.sorted()
        precondition(times.count == 2, "Expected two attacks, got \(times)")
        precondition(abs(times[0] - 100.04) < 0.02 && abs(times[1] - 100.36) < 0.02)
        pipeline.reset(inputStart: Int64(samples.count), clockOrigin: 100)
        var gapSeen = false
        pipeline.process(samples) { window in
            if !gapSeen { precondition(window.discontinuity); gapSeen = true }
        }
        precondition(gapSeen)
    }
}
