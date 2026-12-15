import Accelerate
import Foundation

enum StrumDirection: String, Equatable, Sendable {
    case down = "d"
    case up = "u"
    case unknown = ""

    static func fromStroke(_ stroke: String?) -> StrumDirection? {
        switch stroke?.lowercased() {
        case "d": return .down
        case "u": return .up
        default: return nil
        }
    }
}

struct ChromaFrame: Equatable, Sendable {
    let bins: [Float]
    let detectedStroke: String?
    let confidence: Float
}

enum ChordRecognizer {
    private static let midiLow = 40
    private static let midiHigh = 76

    static func analyze(samples: [Float], sampleRate: Double, reference: Int = 440) -> ChromaFrame? {
        guard sampleRate.isFinite, sampleRate >= 4_000, samples.count >= 256 else { return nil }

        var power: Float = 0
        vDSP_measqv(samples, 1, &power, vDSP_Length(samples.count))
        guard power.isFinite, power > 0.000_004 else { return nil }

        // Locate onset so long buffers don't skip past initial strum transient
        var peak: Float = 0
        vDSP_maxmgv(samples, 1, &peak, vDSP_Length(samples.count))
        guard peak > 0.002 else { return nil }

        let onsetThreshold = peak * 0.05
        var onset = 0
        for i in samples.indices where abs(samples[i]) >= onsetThreshold {
            onset = i
            break
        }
        if samples.count - onset < 256 { onset = 0 }

        let maxAnalysisFrames = Int((sampleRate * 0.28).rounded())
        let analysisEnd = min(samples.count, onset + max(256, maxAnalysisFrames))
        let slice = Array(samples[onset..<analysisEnd])

        guard let mag = magnitudeSpectrum(slice, minFFTSize: 4_096, maxFFTSize: 16_384) else {
            return nil
        }

        let fftSize = mag.count * 2
        let hzPerBin = sampleRate / Double(fftSize)
        let noteCount = midiHigh - midiLow + 1
        var noteEnergy = [Double](repeating: 0, count: noteCount)

        for idx in 0..<noteCount {
            let midi = midiLow + idx
            let freq = Pitch.frequency(midi, reference: reference)
            let lowHz = freq * pow(2.0, -0.42 / 12.0)
            let highHz = freq * pow(2.0, 0.42 / 12.0)
            let binLo = max(1, Int(floor(lowHz / hzPerBin)))
            let binHi = min(mag.count - 1, Int(ceil(highHz / hzPerBin)))
            guard binLo <= binHi else { continue }
            var localMax: Double = 0
            for b in binLo...binHi {
                let m = Double(mag[b])
                if m > localMax { localMax = m }
            }
            noteEnergy[idx] = localMax
        }

        // Overtone suppression (octave, 3rd harmonic +19st, 4th +24st, 5th +28st)
        var cleaned = noteEnergy
        let harmonics: [(offset: Int, weight: Double)] = [
            (12, 0.55),
            (19, 0.62),
            (24, 0.35),
            (28, 0.35),
        ]
        for idx in 0..<noteCount {
            let base = cleaned[idx]
            guard base > 0 else { continue }
            for (offset, weight) in harmonics {
                let target = idx + offset
                if target < noteCount {
                    cleaned[target] = max(0.0, cleaned[target] - weight * base)
                }
            }
        }

        // Reject flat/noise-like spectra using spectral peakiness across MIDI 40..76
        let sortedEnergy = cleaned.sorted(by: >)
        let totalEnergy = sortedEnergy.reduce(0, +)
        guard totalEnergy > 1e-6 else { return nil }
        let topMean = sortedEnergy.prefix(4).reduce(0, +) / 4.0
        let medianEnergy = sortedEnergy[noteCount / 2]
        guard medianEnergy == 0 ? topMean > 0.01 : (topMean / medianEnergy) > 2.2 else {
            return nil
        }

        // Fold fundamental-weighted energies into 12 pitch classes (C = 0 ... B = 11)
        var bins = [Float](repeating: 0, count: 12)
        for idx in 0..<noteCount {
            let midi = midiLow + idx
            let pc = (midi % 12 + 12) % 12
            let e = pow(cleaned[idx], 0.85)
            bins[pc] += Float(e)
        }

        var sumSq: Float = 0
        vDSP_svesq(bins, 1, &sumSq, 12)
        let norm = sqrt(sumSq)
        guard norm > 1e-6 else { return nil }
        var invNorm = 1.0 / norm
        vDSP_vsmul(bins, 1, &invNorm, &bins, 1, 12)

        // Check pitch-class concentration (white noise spreads evenly across 12 bins ~ 0.289 each)
        let sortedBins = bins.sorted(by: >)
        let top4Energy = sortedBins.prefix(4).reduce(Float(0)) { $0 + $1 * $1 }
        guard top4Energy > 0.56, sortedBins[0] > 0.32 else { return nil }

        let stroke = detectStroke(samples: samples, onset: onset, sampleRate: sampleRate)
        let confidence = min(1.0, max(0.0, (top4Energy - 0.50) / 0.45))
        return ChromaFrame(bins: bins, detectedStroke: stroke, confidence: confidence)
    }

    static func pitchClasses(frets: [Int?], tuning: [Int] = Tuning.standard.pitches) -> Set<Int> {
        var result = Set<Int>()
        for (index, fret) in frets.enumerated() where index < tuning.count {
            guard let fret, fret >= 0 else { continue }
            let midi = tuning[index] + fret
            result.insert((midi % 12 + 12) % 12)
        }
        return result
    }

    static func score(chroma: [Float], pitchClasses: Set<Int>) -> Float {
        guard chroma.count == 12, !pitchClasses.isEmpty else { return 0 }
        var normSq: Float = 0
        vDSP_svesq(chroma, 1, &normSq, 12)
        let norm = sqrt(normSq)
        guard norm > 1e-6 else { return 0 }

        var matchedSum: Float = 0
        var minTone: Float = 1.0
        for pc in pitchClasses where (0..<12).contains(pc) {
            let val = max(0, chroma[pc]) / norm
            matchedSum += val
            if val < minTone { minTone = val }
        }
        let templateNorm = sqrt(Float(pitchClasses.count))
        let cosine = matchedSum / templateNorm
        let expectedTone = 1.0 / templateNorm
        let coverage = min(1.0, minTone / (0.35 * expectedTone))
        let combined = cosine * (0.55 + 0.45 * coverage)
        return min(1.0, max(0.0, combined))
    }

    static func matches(chroma: [Float], pitchClasses: Set<Int>, threshold: Float = 0.50) -> (matched: Bool, score: Float) {
        let s = score(chroma: chroma, pitchClasses: pitchClasses)
        return (s >= threshold, s)
    }

    static func bestMatch(
        chroma: [Float],
        candidates: [(name: String, pitchClasses: Set<Int>)],
        threshold: Float = 0.50
    ) -> (name: String, score: Float)? {
        var best: (name: String, score: Float)?
        for candidate in candidates {
            let s = score(chroma: chroma, pitchClasses: candidate.pitchClasses)
            if s >= threshold, best == nil || s > best!.score {
                best = (candidate.name, s)
            }
        }
        return best
    }

    private static func detectStroke(samples: [Float], onset: Int, sampleRate: Double) -> String? {
        let subLen = Int((sampleRate * 0.028).rounded())
        guard subLen >= 64, samples.count - onset >= subLen * 2 else { return nil }

        let sub1 = Array(samples[onset..<(onset + subLen)])
        let sub2 = Array(samples[(onset + subLen)..<(onset + subLen * 2)])

        guard let mag1 = magnitudeSpectrum(sub1, minFFTSize: 1_024, maxFFTSize: 4_096),
              let mag2 = magnitudeSpectrum(sub2, minFFTSize: 1_024, maxFFTSize: 4_096) else {
            return nil
        }

        let hzPerBin1 = sampleRate / Double(mag1.count * 2)
        let hzPerBin2 = sampleRate / Double(mag2.count * 2)

        func bandEnergies(_ mag: [Float], hzPerBin: Double) -> (low: Double, high: Double) {
            let lowLo = max(1, Int(floor(70.0 / hzPerBin)))
            let lowHi = min(mag.count - 1, Int(ceil(185.0 / hzPerBin)))
            let highLo = max(1, Int(floor(245.0 / hzPerBin)))
            let highHi = min(mag.count - 1, Int(ceil(2_200.0 / hzPerBin)))
            var lowE = 0.0
            if lowLo <= lowHi {
                for b in lowLo...lowHi { lowE += Double(mag[b] * mag[b]) }
            }
            var highE = 0.0
            if highLo <= highHi {
                for b in highLo...highHi { highE += Double(mag[b] * mag[b]) }
            }
            return (lowE, highE)
        }

        let e1 = bandEnergies(mag1, hzPerBin: hzPerBin1)
        let e2 = bandEnergies(mag2, hzPerBin: hzPerBin2)
        guard (e1.low + e1.high) > 1e-6, (e2.low + e2.high) > 1e-6 else { return nil }
        let eps = 1e-6
        let logOdds1 = log((e1.high + eps) / (e1.low + eps))
        let logOdds2 = log((e2.high + eps) / (e2.low + eps))
        let slope = logOdds2 - logOdds1
        if slope > 0.25 { return "d" }
        if slope < -0.25 { return "u" }
        return nil
    }

    private static func magnitudeSpectrum(_ input: [Float], minFFTSize: Int, maxFFTSize: Int) -> [Float]? {
        let count = input.count
        guard count >= 64 else { return nil }

        var fftSize = minFFTSize
        while fftSize < count * 2 && fftSize < maxFFTSize {
            fftSize *= 2
        }
        fftSize = min(maxFFTSize, max(minFFTSize, fftSize))

        var windowed = [Float](repeating: 0, count: count)
        var hann = [Float](repeating: 0, count: count)
        vDSP_hann_window(&hann, vDSP_Length(count), Int32(vDSP_HANN_NORM))
        vDSP_vmul(input, 1, hann, 1, &windowed, 1, vDSP_Length(count))

        var padded = [Float](repeating: 0, count: fftSize)
        let copyCount = min(count, fftSize)
        for i in 0..<copyCount { padded[i] = windowed[i] }

        let halfN = fftSize / 2
        let log2n = vDSP_Length(log2(Double(fftSize)))
        guard let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return nil }
        defer { vDSP_destroy_fftsetup(setup) }

        var realp = [Float](repeating: 0, count: halfN)
        var imagp = [Float](repeating: 0, count: halfN)
        var magnitudes = [Float](repeating: 0, count: halfN)

        realp.withUnsafeMutableBufferPointer { realBuf in
            imagp.withUnsafeMutableBufferPointer { imagBuf in
                var split = DSPSplitComplex(realp: realBuf.baseAddress!, imagp: imagBuf.baseAddress!)
                padded.withUnsafeBufferPointer { padBuf in
                    padBuf.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { complexPtr in
                        vDSP_ctoz(complexPtr, 2, &split, 1, vDSP_Length(halfN))
                    }
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvabs(&split, 1, &magnitudes, 1, vDSP_Length(halfN))
                magnitudes[0] = abs(realBuf[0])
            }
        }
        return magnitudes
    }
}
