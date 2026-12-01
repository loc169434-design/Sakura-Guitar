import Accelerate
import Foundation

struct PitchReading: Equatable {
    let frequency: Double
    let confidence: Double
}

enum PitchDetector {
    /// YIN with a fixed comparison window and interpolation around the selected period.
    static func estimate(_ samples: [Float], sampleRate: Double) -> PitchReading? {
        guard sampleRate.isFinite, sampleRate >= 4_000 else { return nil }
        let minLag = Int(sampleRate / 1_250)
        let maxLag = Int(sampleRate / 65)
        let window = samples.count - maxLag - 1
        guard window >= maxLag * 2 else { return nil }
        var power: Float = 0
        vDSP_measqv(samples, 1, &power, vDSP_Length(samples.count))
        guard power > 0.000_004 else { return nil }

        var difference = [Float](repeating: 1, count: maxLag + 2)
        var scratch = [Float](repeating: 0, count: window)
        samples.withUnsafeBufferPointer { input in
            guard let start = input.baseAddress else { return }
            var cumulative: Float = 0
            for lag in 1...maxLag + 1 {
                vDSP_vsub(start, 1, start + lag, 1, &scratch, 1, vDSP_Length(window))
                var sum: Float = 0
                vDSP_svesq(scratch, 1, &sum, vDSP_Length(window))
                cumulative += sum
                if cumulative > 0 { difference[lag] = sum * Float(lag) / cumulative }
            }
        }

        guard let lag = (minLag...maxLag).first(where: {
            difference[$0] < 0.13 && difference[$0] <= difference[$0 - 1] && difference[$0] <= difference[$0 + 1]
        }) else { return nil }
        let left = Double(difference[lag - 1])
        let middle = Double(difference[lag])
        let right = Double(difference[lag + 1])
        let curvature = left - 2 * middle + right
        let correction = curvature > 0 ? 0.5 * (left - right) / curvature : 0
        return PitchReading(frequency: sampleRate / (Double(lag) + correction), confidence: 1 - middle)
    }
}
