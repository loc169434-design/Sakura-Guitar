import Accelerate
import Foundation

enum AudioDSPChecks {
    static func run(_ curriculum: Curriculum) {
        // 0. Bundled Studio Acoustic & Classical Sample Bank
        guard let bank = AcousticSampleBank.shared else {
            preconditionFailure("Expected bundled AcousticSampleBank to load")
        }
        precondition(bank.acousticZoneCount == 17, "Expected 17 acoustic zones, got \(bank.acousticZoneCount)")
        precondition(bank.classicalZoneCount == 17, "Expected 17 classical zones, got \(bank.classicalZoneCount)")
        precondition(bank.squeakZoneCount == 6, "Expected 6 squeak zones, got \(bank.squeakZoneCount)")
        precondition(bank.zoneCount == 40, "Expected 40 studio zones, got \(bank.zoneCount)")

        // 1. Studio guitar pitch accuracy (< 8 cents) across all 6 open strings & both instruments
        for instrument in GuitarInstrument.allCases {
            for midi in Tuning.standard.pitches {
                let samples = PracticeSound.guitar(midi: midi, reference: 440, length: 0.5, instrument: instrument)
                precondition(samples.count == Int(0.5 * PracticeSound.rate))
                precondition(samples.allSatisfy { $0.isFinite && abs($0) <= 0.75 })
                let steady = Array(samples[5_000..<14_000])
                guard let reading = PitchDetector.estimate(steady, sampleRate: PracticeSound.rate) else {
                    preconditionFailure("PitchDetector returned nil for \(instrument) MIDI \(midi)")
                }
                let target = Pitch.frequency(midi, reference: 440)
                let errCents = abs(Pitch.cents(reading.frequency, from: target))
                precondition(errCents < 8.0, "\(instrument) MIDI \(midi) pitch error \(errCents) cents >= 8")
            }
        }

        // 2. Acoustic has brighter spectral centroid than Classical
        let acousticA = PracticeSound.guitar(midi: 45, reference: 440, length: 0.4, instrument: .acoustic)
        let classicalA = PracticeSound.guitar(midi: 45, reference: 440, length: 0.4, instrument: .classical)
        let acousticCentroid = spectralCentroid(Array(acousticA[0..<4_096]), sampleRate: PracticeSound.rate)
        let classicalCentroid = spectralCentroid(Array(classicalA[0..<4_096]), sampleRate: PracticeSound.rate)
        precondition(
            acousticCentroid > classicalCentroid,
            "Expected acoustic centroid (\(acousticCentroid)) > classical centroid (\(classicalCentroid))"
        )

        // 3. Polyphonic ChordRecognizer across 8 open chords + contrasting rejections
        let targetNames = ["Em", "Am", "C", "G", "D", "Dm", "E", "A"]
        let chordByName = Dictionary(uniqueKeysWithValues: curriculum.chords.map { ($0.name, $0) })
        let candidates: [(name: String, pitchClasses: Set<Int>)] = targetNames.compactMap { name in
            guard let shape = chordByName[name] else { return nil }
            return (name, ChordRecognizer.pitchClasses(frets: shape.frets))
        }
        precondition(candidates.count == targetNames.count, "Missing open chords in curriculum")

        for (name, pcs) in candidates {
            let shape = chordByName[name]!
            let chordAudio = PracticeSound.chord(frets: shape.frets, stroke: "d", length: 1.2, instrument: .acoustic)
            guard let frame = ChordRecognizer.analyze(samples: chordAudio, sampleRate: PracticeSound.rate) else {
                preconditionFailure("ChordRecognizer returned nil for \(name)")
            }
            precondition(frame.bins.count == 12)
            let norm = sqrt(frame.bins.reduce(Float(0)) { $0 + $1 * $1 })
            precondition(abs(norm - 1.0) < 1e-4, "Chroma not L2-normalized for \(name): \(norm)")

            let match = ChordRecognizer.matches(chroma: frame.bins, pitchClasses: pcs)
            precondition(match.matched, "ChordRecognizer failed to match \(name) (score=\(match.score))")

            let best = ChordRecognizer.bestMatch(chroma: frame.bins, candidates: candidates)
            precondition(best?.name == name, "Expected bestMatch \(name), got \(best?.name ?? "nil") (score=\(best?.score ?? 0))")
        }

        // Contrasting rejections: Em vs D, C vs E
        let emAudio = PracticeSound.chord(frets: chordByName["Em"]!.frets, stroke: "d")
        let emFrame = ChordRecognizer.analyze(samples: emAudio, sampleRate: PracticeSound.rate)!
        let dPCs = ChordRecognizer.pitchClasses(frets: chordByName["D"]!.frets)
        let emVsD = ChordRecognizer.matches(chroma: emFrame.bins, pitchClasses: dPCs)
        precondition(!emVsD.matched, "Em incorrectly matched D (score=\(emVsD.score))")

        let cAudio = PracticeSound.chord(frets: chordByName["C"]!.frets, stroke: "d")
        let cFrame = ChordRecognizer.analyze(samples: cAudio, sampleRate: PracticeSound.rate)!
        let ePCs = ChordRecognizer.pitchClasses(frets: chordByName["E"]!.frets)
        let cVsE = ChordRecognizer.matches(chroma: cFrame.bins, pitchClasses: ePCs)
        precondition(!cVsE.matched, "C incorrectly matched E (score=\(cVsE.score))")

        // Also check 12 kHz decimated window (matching PitchCapture buffer format)
        let stride12k = 4
        let cAudio12k = stride(from: 0, to: min(cAudio.count, 3_600) - stride12k + 1, by: stride12k).map { idx in
            cAudio[idx..<(idx + stride12k)].reduce(0, +) / Float(stride12k)
        }
        let cFrame12k = ChordRecognizer.analyze(samples: cAudio12k, sampleRate: PracticeSound.rate / Double(stride12k))
        precondition(cFrame12k != nil && ChordRecognizer.matches(chroma: cFrame12k!.bins, pitchClasses: ChordRecognizer.pitchClasses(frets: chordByName["C"]!.frets)).matched)

        // Silence & noise rejection
        precondition(ChordRecognizer.analyze(samples: [Float](repeating: 0, count: 4_096), sampleRate: PracticeSound.rate) == nil)
        var rng = SplitMix64(seed: 777)
        let whiteNoise = (0..<4_096).map { _ -> Float in
            Float(Double(rng.next() >> 11) / Double(1 << 53) * 2.0 - 1.0) * 0.2
        }
        precondition(ChordRecognizer.analyze(samples: whiteNoise, sampleRate: PracticeSound.rate) == nil)

        // 4. Downstroke ("d") vs Upstroke ("u") detection
        for name in ["Em", "Am", "C", "G"] {
            let frets = chordByName[name]!.frets
            let downAudio = PracticeSound.chord(frets: frets, stroke: "d", length: 0.6)
            let upAudio = PracticeSound.chord(frets: frets, stroke: "u", length: 0.6)
            let downFrame = ChordRecognizer.analyze(samples: downAudio, sampleRate: PracticeSound.rate)
            let upFrame = ChordRecognizer.analyze(samples: upAudio, sampleRate: PracticeSound.rate)
            precondition(downFrame?.detectedStroke == "d", "Expected downstroke 'd' for \(name), got \(downFrame?.detectedStroke ?? "nil")")
            precondition(upFrame?.detectedStroke == "u", "Expected upstroke 'u' for \(name), got \(upFrame?.detectedStroke ?? "nil")")
        }

        // 5. Interval, metronomeLoop, and backingLoop API checks
        let melodic = PracticeSound.interval(firstMidi: 48, secondMidi: 55, harmonic: false)
        let harmonic = PracticeSound.interval(firstMidi: 48, secondMidi: 55, harmonic: true)
        precondition(melodic.contains { abs($0) > 0.05 } && melodic.allSatisfy { $0.isFinite && abs($0) <= 0.80 })
        precondition(harmonic.contains { abs($0) > 0.05 } && harmonic.allSatisfy { $0.isFinite && abs($0) <= 0.80 })

        let clickBar = PracticeSound.metronomeLoop(tempo: 120, beatsPerBar: 4, subdivision: 2, accentFirst: true)
        precondition(clickBar.count == 88_200 && clickBar.contains { abs($0) > 0.2 } && clickBar.allSatisfy(\.isFinite))

        precondition(BackingGroove.allCases.count == 5)
        let progFrets = [chordByName["C"]!.frets, chordByName["G"]!.frets, chordByName["Am"]!.frets, chordByName["Em"]!.frets]
        for groove in BackingGroove.allCases {
            let loop = PracticeSound.backingLoop(chordsFrets: progFrets, groove: groove, tempo: 100)
            precondition(!loop.isEmpty && loop.contains { abs($0) > 0.05 } && loop.allSatisfy { $0.isFinite && abs($0) <= 0.90 })
        }

        // 6. Fret-Slide String Squeak checks ("tiếng két két chuyển dây")
        let cFrets = chordByName["C"]!.frets
        let gFrets = chordByName["G"]!.frets
        let cToGSqueak = PracticeSound.fretSlide(fromFrets: cFrets, toFrets: gFrets, instrument: .acoustic)
        let squeakPeak = cToGSqueak.map(abs).max() ?? 0
        precondition(!cToGSqueak.isEmpty && cToGSqueak.allSatisfy(\.isFinite), "Expected non-empty acoustic C->G fret squeak")
        precondition((0.08...0.30).contains(squeakPeak), "Expected squeak peak in 0.08...0.30, got \(squeakPeak)")

        let sameChordSqueak = PracticeSound.fretSlide(fromFrets: cFrets, toFrets: cFrets, instrument: .acoustic)
        precondition(sameChordSqueak.isEmpty, "Same-chord shift should not produce fret squeak")

        let nylonTrebleOnly = PracticeSound.fretSlide(
            fromFrets: [nil, nil, nil, nil, nil, 1],
            toFrets: [nil, nil, nil, nil, nil, 5],
            instrument: .classical
        )
        precondition(nylonTrebleOnly.isEmpty, "Classical nylon treble-only shift should not squeak")

        let classicalBassShift = PracticeSound.fretSlide(
            fromFrets: [1, nil, nil, nil, nil, nil],
            toFrets: [5, nil, nil, nil, nil, nil],
            instrument: .classical
        )
        precondition(!classicalBassShift.isEmpty && classicalBassShift.allSatisfy(\.isFinite), "Classical wound bass shift should produce subtle squeak")

        let rawG = PracticeSound.chord(frets: gFrets, instrument: .acoustic)
        let slideG = PracticeSound.chordWithSlide(fromFrets: cFrets, toFrets: gFrets, instrument: .acoustic)
        precondition(slideG.count > rawG.count && slideG.allSatisfy(\.isFinite), "chordWithSlide should prepend slide lead-in")
    }

    private static func spectralCentroid(_ samples: [Float], sampleRate: Double) -> Double {
        let n = 4_096
        let halfN = n / 2
        let log2n = vDSP_Length(log2(Double(n)))
        guard samples.count >= n, let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return 0 }
        defer { vDSP_destroy_fftsetup(setup) }

        var windowed = [Float](repeating: 0, count: n)
        var hann = [Float](repeating: 0, count: n)
        vDSP_hann_window(&hann, vDSP_Length(n), Int32(vDSP_HANN_NORM))
        vDSP_vmul(samples, 1, hann, 1, &windowed, 1, vDSP_Length(n))

        var realp = [Float](repeating: 0, count: halfN)
        var imagp = [Float](repeating: 0, count: halfN)
        var mags = [Float](repeating: 0, count: halfN)
        realp.withUnsafeMutableBufferPointer { rBuf in
            imagp.withUnsafeMutableBufferPointer { iBuf in
                var split = DSPSplitComplex(realp: rBuf.baseAddress!, imagp: iBuf.baseAddress!)
                windowed.withUnsafeBufferPointer { wBuf in
                    wBuf.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { ptr in
                        vDSP_ctoz(ptr, 2, &split, 1, vDSP_Length(halfN))
                    }
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvabs(&split, 1, &mags, 1, vDSP_Length(halfN))
            }
        }
        let hzPerBin = sampleRate / Double(n)
        var num = 0.0
        var den = 0.0
        for bin in 1..<halfN {
            let m = Double(mags[bin])
            num += (Double(bin) * hzPerBin) * m
            den += m
        }
        return den > 0 ? num / den : 0
    }
}
