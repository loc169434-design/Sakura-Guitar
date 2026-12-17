import Accelerate
import Foundation

/// Detects overlapping acoustic guitar pitches using the compact model trained by Tools/train_coach.py.
final class CoachAudioModel {
    private struct Weights: Decodable {
        struct Layer: Decodable {
            let weights: [[Float]]
            let biases: [Float]
        }

        let schemaVersion: Int
        let threshold: Float
        let bands: [Int]
        let layers: [Layer]

        var isValid: Bool {
            guard schemaVersion == 1, (0.5...1).contains(threshold), bands.count == 97,
                  bands.allSatisfy({ (0..<1_024).contains($0) }),
                  bands == bands.sorted(), layers.count == 3 else { return false }
            let dimensions = [96, 64, 24, 1]
            return layers.enumerated().allSatisfy { index, layer in
                layer.biases.count == dimensions[index + 1] &&
                    layer.weights.count == layer.biases.count &&
                    layer.weights.allSatisfy { $0.count == dimensions[index] && $0.allSatisfy(\.isFinite) } &&
                    layer.biases.allSatisfy(\.isFinite)
            }
        }
    }

    private static let frames = 840
    private static let logFFTSize: vDSP_Length = 11
    private static let fftSize = 1 << Int(logFFTSize)
    private static let window = (0..<frames).map { index in
        Float(0.5 - 0.5 * cos(2 * Double.pi * Double(index) / Double(frames - 1)))
    }

    private let weights: Weights
    private let transform: FFTSetup

    init?(url: URL) {
        guard let data = try? Data(contentsOf: url),
              let weights = try? JSONDecoder().decode(Weights.self, from: data),
              weights.isValid,
              let transform = vDSP_create_fftsetup(Self.logFFTSize, FFTRadix(kFFTRadix2)) else { return nil }
        self.weights = weights
        self.transform = transform
    }

    deinit { vDSP_destroy_fftsetup(transform) }

    func hearsOverlap(_ samples: [Float]) -> Bool {
        isOverlap(overlapProbability(samples))
    }

    /// Reuse the probability computed for this analysis window.
    func isOverlap(_ probability: Float?) -> Bool {
        probability.map { $0 >= weights.threshold } ?? false
    }

    func overlapProbability(_ samples: [Float]) -> Float? {
        guard samples.count >= 2 else { return nil }
        var power: Float = 0
        vDSP_measqv(samples, 1, &power, vDSP_Length(samples.count))
        guard power > 0.000_004 else { return nil }

        var real = [Float](repeating: 0, count: Self.fftSize)
        var imaginary = real
        let scale = Float(samples.count - 1) / Float(Self.frames - 1)
        for index in 0..<Self.frames {
            let position = Float(index) * scale
            let left = min(Int(position), samples.count - 1)
            let right = min(left + 1, samples.count - 1)
            let value = samples[left] + (samples[right] - samples[left]) * (position - Float(left))
            real[index] = value * Self.window[index]
        }

        var energies = [Float](repeating: 0, count: Self.fftSize / 2)
        real.withUnsafeMutableBufferPointer { real in
            imaginary.withUnsafeMutableBufferPointer { imaginary in
                guard let re = real.baseAddress, let im = imaginary.baseAddress else { return }
                var spectrum = DSPSplitComplex(realp: re, imagp: im)
                vDSP_fft_zip(transform, &spectrum, 1, Self.logFFTSize, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&spectrum, 1, &energies, 1, vDSP_Length(energies.count))
            }
        }

        let peaks = zip(weights.bands, weights.bands.dropFirst()).map { lo, hi in
            energies[lo..<max(lo + 1, hi)].max() ?? 0
        }
        let peak = max(peaks.max() ?? 0, 0.000_000_000_1)
        var values = peaks.map { log1p(20 * sqrt($0 / peak)) / log1p(Float(20)) }
        for (index, layer) in weights.layers.enumerated() {
            let previous = values
            let isOutput = index == weights.layers.count - 1
            values = zip(layer.weights, layer.biases).map { row, bias in
                var dot: Float = 0
                vDSP_dotpr(row, 1, previous, 1, &dot, vDSP_Length(row.count))
                return isOutput ? 1 / (1 + exp(-(dot + bias))) : max(0, dot + bias)
            }
        }
        return values.first
    }
}
