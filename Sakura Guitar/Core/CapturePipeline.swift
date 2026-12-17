import Foundation

/// A frame and its attack use the monotonic clock of the recording device, in seconds.
struct CaptureAnalysisFrame: Equatable, Sendable {
    let sessionId: Int64
    let sampleIndex: Int64
    let captureTime: Double
    let referenceA4: Int
    let reading: PitchReading?
    let chroma: ChromaFrame?
    let overlapProbability: Float?
    let attackId: Int64?
    let attackSampleIndex: Int64?
    let attackTime: Double?
    let discontinuity: Bool
}

/// Streaming, causal windowed-sinc resampler. The symmetric FIR has a delay of
/// RADIUS input samples. Integer phase accumulation preserves partial blocks.
final class CaptureResampler {
    static let outputRate = 12_000
    static let radius = 96
    private static let taps = radius * 2 + 1
    private static let beta = 8.6

    let inputRate: Int
    private let phaseCount: Int
    private let kernels: [[Float]]
    private var history = [Float](repeating: 0, count: CaptureResampler.taps)
    private var historyHead = 0
    private var inputIndex: Int64 = 0
    private var nextInputIndex: Int64 = 0
    private var phase = 0
    private var outputIndex: Int64 = 0

    init(inputRate: Int) {
        precondition((8_000...192_000).contains(inputRate))
        self.inputRate = inputRate
        var x = inputRate
        var y = Self.outputRate
        while y != 0 { (x, y) = (y, x % y) }
        phaseCount = min(1024, Self.outputRate / x)
        let cutoff = min(5_400.0, Double(inputRate) * 0.45) / Double(inputRate)
        let denominator = Self.besselI0(Self.beta)
        let phases = phaseCount
        kernels = (0..<phases).map { p in
            let fraction = Double(p) / Double(phases)
            var kernel = [Float](repeating: 0, count: Self.taps)
            var sum = 0.0
            for k in kernel.indices {
                let distance = Double(Self.radius - k) - fraction
                let ratio = distance / Double(Self.radius)
                let window = abs(ratio) > 1 ? 0 :
                    Self.besselI0(Self.beta * sqrt(max(0, 1 - ratio * ratio))) / denominator
                let sinc = abs(distance) < 1e-12 ? 2 * cutoff :
                    sin(2 * Double.pi * cutoff * distance) / (Double.pi * distance)
                let value = sinc * window
                kernel[k] = Float(value)
                sum += value
            }
            for k in kernel.indices { kernel[k] = Float(Double(kernel[k]) / sum) }
            return kernel
        }
    }

    private static func besselI0(_ x: Double) -> Double {
        let z = x * x / 4
        var term = 1.0
        var sum = 1.0
        for k in 1...40 {
            term *= z / Double(k * k)
            sum += term
            if term < sum * 1e-15 { break }
        }
        return sum
    }

    /// Start a new contiguous interval at an absolute input sample index.
    func reset(startIndex: Int64 = 0) {
        precondition(startIndex >= 0)
        history = [Float](repeating: 0, count: Self.taps)
        historyHead = 0
        inputIndex = startIndex
        let rate = Int64(Self.outputRate)
        outputIndex = (startIndex * rate + Int64(inputRate) - 1) / Int64(inputRate)
        let numerator = outputIndex * Int64(inputRate)
        nextInputIndex = numerator / rate
        phase = Int(numerator % rate)
    }

    func process(_ samples: [Float], count: Int? = nil, emit: (Float, Int64) -> Void) {
        let count = count ?? samples.count
        precondition((0...samples.count).contains(count))
        for i in 0..<count {
            history[historyHead] = samples[i]
            while nextInputIndex == inputIndex {
                let kernel = kernels[phase * phaseCount / Self.outputRate]
                var value: Float = 0
                var cursor = historyHead
                for k in 0..<Self.taps {
                    value += history[cursor] * kernel[k]
                    cursor -= 1
                    if cursor < 0 { cursor = Self.taps - 1 }
                }
                emit(value, outputIndex)
                outputIndex += 1
                phase += inputRate
                nextInputIndex += Int64(phase / Self.outputRate)
                phase %= Self.outputRate
            }
            historyHead += 1
            if historyHead == Self.taps { historyHead = 0 }
            inputIndex += 1
        }
    }
}

/// Runs only on the analysis worker. Windows are in 12 kHz samples and are
/// clipped at the latest attack. The input clock origin is monotonic seconds.
final class CapturePipeline {
    static let rate = CaptureResampler.outputRate
    static let modelWindow = 840
    static let chromaWindow = 3_120
    private static let step = 540
    private static let envelope = 120

    struct Window {
        let sampleIndex: Int64
        let captureTime: Double
        let pitchSamples: [Float]
        let chromaSamples: [Float]
        let attackId: Int64?
        let attackSampleIndex: Int64?
        let attackTime: Double?
        let discontinuity: Bool
    }

    private let inputRate: Int
    private let sessionId: Int64
    private let resampler: CaptureResampler
    private var ring = [Float](repeating: 0, count: CapturePipeline.chromaWindow)
    private var head = 0
    private var count = 0
    private var sinceAnalysis = 0
    private var envelopeCount = 0
    private var envelopePower: Float = 0
    private var previousRms: Float = 0
    private var noiseFloor: Float = 0.005
    private var attackId: Int64 = 0
    private var attackIndex: Int64?
    private var origin = 0.0
    private var pendingDiscontinuity = true
    private var firstAttackIndex: Int64 = 0

    init(inputRate: Int, sessionId: Int64) {
        self.inputRate = inputRate
        self.sessionId = sessionId
        self.resampler = CaptureResampler(inputRate: inputRate)
    }

    func reset(inputStart: Int64, clockOrigin: Double) {
        resampler.reset(startIndex: inputStart)
        head = 0
        count = 0
        sinceAnalysis = 0
        envelopeCount = 0
        envelopePower = 0
        previousRms = 0
        noiseFloor = 0.005
        attackIndex = nil
        origin = clockOrigin
        pendingDiscontinuity = true
        firstAttackIndex = inputStart == 0 ? 0 :
            (inputStart * Int64(Self.rate) + Int64(inputRate) - 1) / Int64(inputRate) + Int64(2 * Self.envelope)
    }

    private func time(_ index: Int64) -> Double {
        origin + Double(index) / Double(Self.rate) - Double(CaptureResampler.radius) / Double(inputRate)
    }

    private func tail(_ size: Int) -> [Float] {
        let start = (head - size + ring.count) % ring.count
        return (0..<size).map { ring[(start + $0) % ring.count] }
    }

    func process(_ samples: [Float], count: Int? = nil, emit: (Window) -> Void) {
        resampler.process(samples, count: count) { sample, index in
            ring[head] = sample
            head = (head + 1) % ring.count
            if self.count < ring.count { self.count += 1 }
            sinceAnalysis += 1
            envelopePower += sample * sample
            envelopeCount += 1
            if envelopeCount == Self.envelope {
                let rms = sqrt(envelopePower / Float(Self.envelope))
                let threshold = max(Float(0.012), noiseFloor * 3)
                if rms < threshold { noiseFloor = noiseFloor * 0.98 + rms * 0.02 }
                let blockStart = index - Int64(Self.envelope) + 1
                if blockStart >= firstAttackIndex && rms > threshold && rms > max(previousRms * 1.65, previousRms + 0.006) &&
                    (attackIndex == nil || blockStart - attackIndex! >= Int64(Self.rate) * 12 / 100) {
                    attackId += 1
                    attackIndex = blockStart
                }
                previousRms = rms
                envelopeCount = 0
                envelopePower = 0
            }
            if self.count >= Self.modelWindow && sinceAnalysis >= Self.step {
                let available = attackIndex.map { min(self.count, Int(index - $0 + 1)) } ?? self.count
                if available >= Self.modelWindow {
                    sinceAnalysis = 0
                    emit(Window(sampleIndex: index, captureTime: time(index),
                                pitchSamples: tail(Self.modelWindow), chromaSamples: tail(available),
                                attackId: attackIndex == nil ? nil : attackId,
                                attackSampleIndex: attackIndex, attackTime: attackIndex.map(time),
                                discontinuity: pendingDiscontinuity))
                    pendingDiscontinuity = false
                }
            }
        }
    }

    func frame(_ window: Window, referenceA4: Int, reading: PitchReading?,
               chroma: ChromaFrame?, overlap: Float?) -> CaptureAnalysisFrame {
        CaptureAnalysisFrame(sessionId: sessionId, sampleIndex: window.sampleIndex,
                             captureTime: window.captureTime, referenceA4: referenceA4,
                             reading: reading, chroma: chroma, overlapProbability: overlap,
                             attackId: window.attackId, attackSampleIndex: window.attackSampleIndex,
                             attackTime: window.attackTime, discontinuity: window.discontinuity)
    }
}
