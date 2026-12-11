import Foundation

final class AcousticSampleBank: @unchecked Sendable {
    struct Zone: Equatable {
        let instrument: UInt8
        let keyLow: UInt8
        let keyHigh: UInt8
        let loopMode: UInt8
        let sampleRate: UInt32
        let pcmOffset: UInt32
        let frameCount: UInt32
        let loopStart: UInt32
        let loopEnd: UInt32
        let rootMidi: Float
        let decaySec: Float
        let gainScale: Float
        let attackOffset: Int
    }

    private struct Biquad {
        let b0: Double
        let b1: Double
        let b2: Double
        let a1: Double
        let a2: Double
        private var z1 = 0.0
        private var z2 = 0.0

        static func peaking(freq: Double, q: Double, gainDb: Double, sampleRate: Double) -> Biquad {
            let a = pow(10.0, gainDb / 40.0)
            let w0 = 2.0 * Double.pi * freq / sampleRate
            let alpha = sin(w0) / (2.0 * q)
            let cosW0 = cos(w0)
            let a0 = 1.0 + alpha / a
            return Biquad(
                b0: (1.0 + alpha * a) / a0,
                b1: (-2.0 * cosW0) / a0,
                b2: (1.0 - alpha * a) / a0,
                a1: (-2.0 * cosW0) / a0,
                a2: (1.0 - alpha / a) / a0
            )
        }

        mutating func process(_ x: Double) -> Double {
            let y = b0 * x + z1
            z1 = b1 * x - a1 * y + z2
            z2 = b2 * x - a2 * y
            return y
        }
    }

    // Calibrated fine pitch corrections (semitones) measured against A4=440Hz PitchDetector across all 22 SF2 zones
    private static let calibratedRootOffsetSemitones: [Double] = [
        // Acoustic steel (z0..z9)
        0.207, 0.118, 0.116, 0.105, 0.156, 0.030, 0.065, 0.026, 0.053, 0.048,
        // Classical nylon (z10..z21)
        0.045, 0.014, 0.032, 0.028, 0.049, 0.049, 0.082, -0.028, 0.060, -0.004, 0.025, 0.025,
    ]

    let zones: [Zone]
    let pcm: [Float]

    var zoneCount: Int { zones.count }
    var acousticZoneCount: Int { zones.filter { $0.instrument == 0 }.count }
    var classicalZoneCount: Int { zones.filter { $0.instrument == 1 }.count }

    private static let lock = NSLock()
    private static var cached: AcousticSampleBank?
    private static var didAttemptLoad = false

    static var shared: AcousticSampleBank? {
        lock.lock()
        if didAttemptLoad {
            let result = cached
            lock.unlock()
            return result
        }
        lock.unlock()

        let loaded = try? loadBundled()

        lock.lock()
        if !didAttemptLoad {
            cached = loaded
            didAttemptLoad = true
        }
        let result = cached
        lock.unlock()
        return result
    }

    init(data: Data) throws {
        guard data.count >= 16,
              data[0] == 0x53, data[1] == 0x47, data[2] == 0x41, data[3] == 0x42 else {
            throw CocoaError(.fileReadCorruptFile)
        }

        func readUInt16(_ offset: Int) -> UInt16 {
            UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
        }

        func readUInt32(_ offset: Int) -> UInt32 {
            UInt32(data[offset])
                | (UInt32(data[offset + 1]) << 8)
                | (UInt32(data[offset + 2]) << 16)
                | (UInt32(data[offset + 3]) << 24)
        }

        func readFloat(_ offset: Int) -> Float {
            Float(bitPattern: readUInt32(offset))
        }

        let version = readUInt16(4)
        let zCount = Int(readUInt16(6))
        let pcmFrames = Int(readUInt32(8))
        guard version == 1, zCount > 0, pcmFrames > 0 else {
            throw CocoaError(.fileReadCorruptFile)
        }

        let tableOffset = 16
        let pcmByteOffset = tableOffset + zCount * 36
        guard pcmByteOffset + pcmFrames * 2 <= data.count else {
            throw CocoaError(.fileReadCorruptFile)
        }

        var parsedZones: [Zone] = []
        parsedZones.reserveCapacity(zCount)
        for i in 0..<zCount {
            let base = tableOffset + i * 36
            let pcmOffset = readUInt32(base + 8)
            let frameCount = readUInt32(base + 12)
            let sampleRate = readUInt32(base + 4)
            let loopStart = readUInt32(base + 16)
            guard Int(pcmOffset) + Int(frameCount) <= pcmFrames else {
                throw CocoaError(.fileReadCorruptFile)
            }
            let zone = Zone(
                instrument: data[base],
                keyLow: data[base + 1],
                keyHigh: data[base + 2],
                loopMode: data[base + 3],
                sampleRate: sampleRate,
                pcmOffset: pcmOffset,
                frameCount: frameCount,
                loopStart: loopStart,
                loopEnd: readUInt32(base + 20),
                rootMidi: readFloat(base + 24),
                decaySec: readFloat(base + 28),
                gainScale: readFloat(base + 32),
                attackOffset: 0
            )
            parsedZones.append(zone)
        }

        var floatSamples = [Float](repeating: 0, count: pcmFrames)
        let scale: Float = 1.0 / 32768.0
        for i in 0..<pcmFrames {
            let raw = Int16(bitPattern: readUInt16(pcmByteOffset + i * 2))
            floatSamples[i] = Float(raw) * scale
        }

        // Trim leading near-silent air before each sample's pluck transient (~2 ms lead-in before 45% peak)
        self.zones = parsedZones.enumerated().map { i, z in
            let off = Int(z.pcmOffset)
            let cnt = Int(z.frameCount)
            let limit = min(cnt, max(1, Int(z.loopStart)))
            var peak: Float = 0
            for idx in 0..<cnt {
                let a = abs(floatSamples[off + idx])
                if a > peak { peak = a }
            }
            let thresh = peak * 0.10
            var firstHit = 0
            for idx in 0..<limit {
                if abs(floatSamples[off + idx]) >= thresh {
                    firstHit = idx
                    break
                }
            }
            let leadIn = max(0, Int((0.001 * Double(z.sampleRate)).rounded()))
            let trim = max(0, min(limit - 8, firstHit - leadIn))
            let fineOffset = i < Self.calibratedRootOffsetSemitones.count
                ? Float(Self.calibratedRootOffsetSemitones[i])
                : 0
            return Zone(
                instrument: z.instrument,
                keyLow: z.keyLow,
                keyHigh: z.keyHigh,
                loopMode: z.loopMode,
                sampleRate: z.sampleRate,
                pcmOffset: z.pcmOffset,
                frameCount: z.frameCount,
                loopStart: z.loopStart,
                loopEnd: z.loopEnd,
                rootMidi: z.rootMidi + fineOffset,
                decaySec: z.decaySec,
                gainScale: z.gainScale,
                attackOffset: trim
            )
        }
        self.pcm = floatSamples
    }

    func renderNote(
        midi: Int,
        reference: Int,
        length: Double,
        instrument: GuitarInstrument,
        sampleRate: Double = PracticeSound.rate
    ) -> [Float]? {
        let totalFrames = Int((length * sampleRate).rounded())
        guard totalFrames > 0 else { return [] }

        let instId: UInt8 = instrument == .acoustic ? 0 : 1
        let lookupKey = max(0, min(108, midi))

        guard let zone = selectZone(instrument: instId, key: lookupKey) else {
            return nil
        }

        let offset = Int(zone.pcmOffset)
        let frameCount = Int(zone.frameCount)
        guard frameCount > 1 else { return nil }

        let loopStart = max(0, min(frameCount - 2, Int(zone.loopStart)))
        let loopEnd = max(loopStart + 1, min(frameCount, Int(zone.loopEnd)))
        let hasLoop = zone.loopMode == 1 && loopEnd > loopStart + 8
        let loopLen = max(1, loopEnd - loopStart)

        let targetHz = max(35.0, min(sampleRate * 0.42, Pitch.frequency(midi, reference: reference)))
        let rootHz = 440.0 * pow(2.0, (Double(zone.rootMidi) - 69.0) / 12.0)
        let step = (Double(zone.sampleRate) / sampleRate) * (targetHz / rootHz)

        let effectiveTau = max(0.25, Double(zone.decaySec) * pow(2.0, -Double(max(0, midi - 52)) / 28.0))
        var airBody = Biquad.peaking(freq: 105.0, q: 2.2, gainDb: 1.6, sampleRate: sampleRate)
        var topWood = Biquad.peaking(freq: 220.0, q: 2.0, gainDb: 1.2, sampleRate: sampleRate)
        var sparkle = Biquad.peaking(
            freq: instrument == .acoustic ? 3_100.0 : 2_600.0,
            q: 1.4,
            gainDb: instrument == .acoustic ? 1.8 : -1.8,
            sampleRate: sampleRate
        )

        let gain = Double(zone.gainScale) * 0.62
        var output = [Double](repeating: 0, count: totalFrames)
        var pos = Double(zone.attackOffset)
        var inLoop = false
        var loopEntryFrame: Int?
        var peak = 0.0

        @inline(__always)
        func sampleAt(_ relIdx: Int, wrapInLoop: Bool) -> Double {
            if wrapInLoop {
                let delta = relIdx - loopStart
                let wrapped = loopStart + ((delta % loopLen) + loopLen) % loopLen
                return Double(pcm[offset + wrapped])
            }
            let clamped = max(0, min(frameCount - 1, relIdx))
            return Double(pcm[offset + clamped])
        }

        for frame in 0..<totalFrames {
            if hasLoop && pos >= Double(loopEnd) {
                if !inLoop {
                    inLoop = true
                    loopEntryFrame = frame
                }
                pos = Double(loopStart) + (pos - Double(loopStart)).truncatingRemainder(dividingBy: Double(loopLen))
            } else if !hasLoop && pos >= Double(frameCount - 1) {
                break
            }

            let idx = Int(floor(pos))
            let t = pos - Double(idx)
            let t2 = t * t
            let t3 = t2 * t

            let y0 = sampleAt(idx - 1, wrapInLoop: inLoop)
            let y1 = sampleAt(idx, wrapInLoop: inLoop)
            let y2 = sampleAt(idx + 1, wrapInLoop: inLoop)
            let y3 = sampleAt(idx + 2, wrapInLoop: inLoop)

            let interp = 0.5 * (
                (2.0 * y1)
                    + (-y0 + y2) * t
                    + (2.0 * y0 - 5.0 * y1 + 4.0 * y2 - y3) * t2
                    + (-y0 + 3.0 * y1 - 3.0 * y2 + y3) * t3
            )

            var env = min(1.0, Double(frame + 1) / 20.0)
            if inLoop, let entry = loopEntryFrame {
                let loopTimeSec = Double(frame - entry) / sampleRate
                env *= exp(-loopTimeSec / effectiveTau)
            }
            let release = min(1.0, Double(totalFrames - frame) / 480.0)
            env *= release

            var polished = airBody.process(interp * env * gain)
            polished = topWood.process(polished)
            polished = sparkle.process(polished)

            output[frame] = polished
            let a = abs(polished)
            if a > peak { peak = a }

            pos += step
        }

        let norm = peak > 0.72 ? (0.72 / peak) : 1.0
        return output.map { Float($0 * norm) }
    }

    private func selectZone(instrument: UInt8, key: Int) -> Zone? {
        if let exact = zones.first(where: { $0.instrument == instrument && Int($0.keyLow) <= key && key <= Int($0.keyHigh) }) {
            return exact
        }
        let matching = zones.filter { $0.instrument == instrument }
        return matching.min { a, b in
            let distA = key < Int(a.keyLow) ? (Int(a.keyLow) - key) : max(0, key - Int(a.keyHigh))
            let distB = key < Int(b.keyLow) ? (Int(b.keyLow) - key) : max(0, key - Int(b.keyHigh))
            return distA < distB
        }
    }

    private static func loadBundled() throws -> AcousticSampleBank {
        guard let url = resolveBankURL() else {
            throw CocoaError(.fileNoSuchFile)
        }
        let data = try Data(contentsOf: url)
        return try AcousticSampleBank(data: data)
    }

    private static func resolveBankURL() -> URL? {
        if let bundleURL = Bundle.main.url(forResource: "acoustic-guitar-bank", withExtension: "bin") {
            return bundleURL
        }
        let fm = FileManager.default
        let cwdCandidate = URL(fileURLWithPath: fm.currentDirectoryPath)
            .appendingPathComponent("Sakura Guitar/Resources/acoustic-guitar-bank.bin")
        if fm.fileExists(atPath: cwdCandidate.path) {
            return cwdCandidate
        }
        let fileDir = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let oneUpCandidate = fileDir
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/acoustic-guitar-bank.bin")
        if fm.fileExists(atPath: oneUpCandidate.path) {
            return oneUpCandidate
        }
        let twoUpCandidate = fileDir
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/acoustic-guitar-bank.bin")
        if fm.fileExists(atPath: twoUpCandidate.path) {
            return twoUpCandidate
        }
        return nil
    }
}
