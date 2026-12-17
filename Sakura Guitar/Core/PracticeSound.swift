import Foundation

enum BackingGroove: String, CaseIterable, Identifiable {
    case pop, folk, ballad, rumba, blues

    var id: Self { self }

    var title: String {
        switch self {
        case .pop: "Pop"
        case .folk: "Folk"
        case .ballad: "Ballad"
        case .rumba: "Rumba"
        case .blues: "Blues"
        }
    }
}

struct PracticeSound {
    static let rate = 44_100.0
    let samples: [Float]
    let window: Range<Int>
    let ticksPerSecond: Double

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

    static func guitar(midi: Int, reference: Int, length: Double, instrument: GuitarInstrument = .acoustic) -> [Float] {
        if let studio = AcousticSampleBank.shared?.renderNote(
            midi: midi,
            reference: reference,
            length: length,
            instrument: instrument,
            sampleRate: rate
        ) {
            return studio
        }
        let totalFrames = Int((length * rate).rounded())
        guard totalFrames > 0 else { return [] }

        let pitch = max(40.0, min(rate * 0.4, Pitch.frequency(midi, reference: reference)))
        let exactPeriod = rate / pitch
        let w0 = 2.0 * Double.pi * pitch / rate

        // Loop lowpass filters: 2-point weighted average + optional nylon warmth pole
        let lpWeight = instrument == .acoustic ? 0.42 : 0.50
        let nylonPole = instrument == .acoustic ? 0.0 : 0.34

        let phiAvg = atan2(lpWeight * sin(w0), (1.0 - lpWeight) + lpWeight * cos(w0))
        let phiPole = nylonPole > 0 ? atan2(nylonPole * sin(w0), 1.0 - nylonPole * cos(w0)) : 0.0
        let lpDelay = (phiAvg + phiPole) / w0

        let delaySamples = max(2, Int(floor(exactPeriod - lpDelay - 0.5)))
        let fracDelay = max(0.25, exactPeriod - lpDelay - Double(delaySamples))
        let apCoeff = (1.0 - fracDelay) / (1.0 + fracDelay)

        // Deterministic excitation burst shaped by pick-position comb & pluck contour
        let instTag: UInt64 = instrument == .acoustic ? 0xA5A5_5A5A_1234_5678 : 0x5A5A_A5A5_8765_4321
        var rng = SplitMix64(seed: UInt64(bitPattern: Int64(midi)) &* 0x9E37_79B9_7F4A_7C15 ^ instTag)
        var rawNoise = [Double](repeating: 0, count: delaySamples)
        var sum = 0.0
        for i in 0..<delaySamples {
            let u = Double(rng.next() >> 11) / Double(1 << 53)
            let v = u * 2.0 - 1.0
            rawNoise[i] = v
            sum += v
        }
        let mean = sum / Double(delaySamples)
        for i in 0..<delaySamples { rawNoise[i] -= mean }

        // Smooth excitation slightly for warm classical finger pluck
        if instrument == .classical {
            var prev = 0.0
            for i in 0..<delaySamples {
                let s = 0.48 * rawNoise[i] + 0.52 * prev
                prev = rawNoise[i]
                rawNoise[i] = s
            }
        }

        let pickRatio = instrument == .acoustic ? 0.18 : 0.28
        let combDelay = max(1, min(delaySamples - 1, Int((pickRatio * exactPeriod).rounded())))
        var ring = [Double](repeating: 0, count: delaySamples)
        for i in 0..<delaySamples {
            let delayed = i >= combDelay ? rawNoise[i - combDelay] : rawNoise[i + delaySamples - combDelay]
            ring[i] = rawNoise[i] - 0.85 * delayed
        }

        // Per-cycle feedback gain calibrated to guitar sustain
        let decayPerSec = instrument == .acoustic ? 1.55 : 2.15
        let cycleGain = exp(-decayPerSec / pitch)

        var airBody = Biquad.peaking(freq: 102.0, q: 3.4, gainDb: instrument == .acoustic ? 4.8 : 5.6, sampleRate: rate)
        var topWood = Biquad.peaking(freq: 215.0, q: 2.8, gainDb: instrument == .acoustic ? 3.6 : 4.2, sampleRate: rate)
        var presence = Biquad.peaking(
            freq: instrument == .acoustic ? 2_500.0 : 1_850.0,
            q: 1.6,
            gainDb: instrument == .acoustic ? 3.5 : -3.8,
            sampleRate: rate
        )

        var output = [Double](repeating: 0, count: totalFrames)
        var readIdx = 0
        var prevSample = ring[delaySamples - 1]
        var poleState = 0.0
        var prevApIn = 0.0
        var prevApOut = 0.0
        let attackFrames = instrument == .acoustic ? 24.0 : 96.0
        var peak = 0.0

        for frame in 0..<totalFrames {
            let current = ring[readIdx]
            let avg = (1.0 - lpWeight) * current + lpWeight * prevSample
            prevSample = current

            let filtered: Double
            if nylonPole > 0 {
                poleState = (1.0 - nylonPole) * avg + nylonPole * poleState
                filtered = poleState
            } else {
                filtered = avg
            }

            let apOut = apCoeff * filtered + prevApIn - apCoeff * prevApOut
            prevApIn = filtered
            prevApOut = apOut

            ring[readIdx] = apOut * cycleGain
            readIdx += 1
            if readIdx == delaySamples { readIdx = 0 }

            var body = airBody.process(current)
            body = topWood.process(body)
            body = presence.process(body)

            let attack = min(1.0, Double(frame + 1) / attackFrames)
            let release = min(1.0, Double(totalFrames - frame) / 440.0)
            let sample = body * attack * release
            output[frame] = sample
            let absVal = abs(sample)
            if absVal > peak { peak = absVal }
        }

        let norm: Double = peak > 1e-9 ? (0.70 / peak) : 0.0
        return output.map { Float($0 * norm) }
    }

    static func chord(
        frets: [Int?],
        tuning: [Int] = Tuning.standard.pitches,
        stroke: String = "d",
        length: Double = 1.6,
        instrument: GuitarInstrument = .acoustic,
        reference: Int = 440
    ) -> [Float] {
        let totalFrames = Int((length * rate).rounded())
        guard totalFrames > 0 else { return [] }

        let activeStrings: [(stringIndex: Int, midi: Int)] = frets.enumerated().compactMap { idx, fret in
            guard idx < tuning.count, let fret, fret >= 0 else { return nil }
            return (idx, tuning[idx] + fret)
        }
        guard !activeStrings.isEmpty else { return [Float](repeating: 0, count: totalFrames) }

        let isUp = stroke.lowercased() == "u"
        let ordered = isUp ? activeStrings.reversed() : Array(activeStrings)
        let baseStepMs = 8.5
        let totalSpanMs = min(37.0, Double(max(0, ordered.count - 1)) * baseStepMs)
        let followGapMs = ordered.count > 2 ? (totalSpanMs - baseStepMs) / Double(ordered.count - 2) : baseStepMs
        let bassBrushFrames = Int((0.022 * rate).rounded())
        var buffer = [Float](repeating: 0, count: totalFrames)
        let baseGain = 0.72 / sqrt(Float(ordered.count))

        for (step, entry) in ordered.enumerated() {
            let startSec: Double
            if isUp {
                startSec = Double(step) * baseStepMs * 0.001
            } else if step == 0 {
                startSec = 0.0
            } else {
                startSec = (baseStepMs + Double(step - 1) * followGapMs) * 0.001
            }
            let start = Int((startSec * rate).rounded())
            guard start < totalFrames else { continue }
            let noteLen = Double(totalFrames - start) / rate
            let noteSamples = guitar(midi: entry.midi, reference: reference, length: noteLen, instrument: instrument)
            let count = min(noteSamples.count, totalFrames - start)
            // Downstrokes soften upper-harmonic pick click on initial bass strings while accentuating treble follow-through
            let posFrac = ordered.count > 1 ? Float(step) / Float(ordered.count - 1) : 0.5
            let tilt: Float = isUp ? (0.94 + 0.16 * posFrac) : (0.86 + 0.42 * posFrac)
            let gain = baseGain * tilt
            var midCut = Biquad.peaking(freq: 420.0, q: 0.65, gainDb: -12.0, sampleRate: rate)
            var hiCut = Biquad.peaking(freq: 1_150.0, q: 0.70, gainDb: -12.0, sampleRate: rate)
            for frame in 0..<count {
                var s = Double(noteSamples[frame])
                if !isUp && step < 2 && frame < bassBrushFrames {
                    let shaped = hiCut.process(midCut.process(s))
                    let w = 1.0 - Double(frame) / Double(bassBrushFrames)
                    s = shaped * w + s * (1.0 - w)
                }
                buffer[start + frame] += Float(s) * gain
            }
        }

        var peak: Float = 0
        for s in buffer {
            let a = abs(s)
            if a > peak { peak = a }
        }
        if peak > 0.85 {
            let scale = 0.85 / peak
            for i in buffer.indices { buffer[i] *= scale }
        }
        return buffer
    }

    static func fretSlide(
        fromFrets: [Int?]?,
        toFrets: [Int?],
        instrument: GuitarInstrument = .acoustic,
        seed: Int = 0
    ) -> [Float] {
        AcousticSampleBank.shared?.renderFretSqueak(
            fromFrets: fromFrets,
            toFrets: toFrets,
            instrument: instrument,
            seed: seed,
            sampleRate: rate
        ) ?? []
    }

    static func chordWithSlide(
        fromFrets: [Int?]?,
        toFrets: [Int?],
        tuning: [Int] = Tuning.standard.pitches,
        stroke: String = "d",
        length: Double = 1.6,
        instrument: GuitarInstrument = .acoustic,
        seed: Int = 0,
        reference: Int = 440
    ) -> [Float] {
        let chordAudio = chord(
            frets: toFrets,
            tuning: tuning,
            stroke: stroke,
            length: length,
            instrument: instrument,
            reference: reference
        )
        let slide = fretSlide(fromFrets: fromFrets, toFrets: toFrets, instrument: instrument, seed: seed)
        guard !slide.isEmpty else { return chordAudio }

        let overlap = min(slide.count, Int((0.022 * rate).rounded()))
        let leadIn = max(0, slide.count - overlap)
        var out = [Float](repeating: 0, count: leadIn + chordAudio.count)
        for i in slide.indices {
            out[i] += slide[i]
        }
        for i in chordAudio.indices {
            out[leadIn + i] += chordAudio[i]
        }
        return peakLimit(out, maxPeak: 0.88)
    }

    static func interval(
        firstMidi: Int,
        secondMidi: Int,
        harmonic: Bool = false,
        instrument: GuitarInstrument = .acoustic
    ) -> [Float] {
        if harmonic {
            let length = 1.5
            let totalFrames = Int((length * rate).rounded())
            var buffer = [Float](repeating: 0, count: totalFrames)
            let s1 = guitar(midi: firstMidi, reference: 440, length: length, instrument: instrument)
            let s2 = guitar(midi: secondMidi, reference: 440, length: length, instrument: instrument)
            let offset = Int((0.012 * rate).rounded())
            for i in 0..<min(s1.count, totalFrames) { buffer[i] += s1[i] * 0.55 }
            for i in 0..<min(s2.count, max(0, totalFrames - offset)) { buffer[offset + i] += s2[i] * 0.55 }
            return peakLimit(buffer, maxPeak: 0.75)
        } else {
            let noteLen = 0.85
            let gapFrames = Int((0.72 * rate).rounded())
            let s1 = guitar(midi: firstMidi, reference: 440, length: noteLen, instrument: instrument)
            let s2 = guitar(midi: secondMidi, reference: 440, length: 0.95, instrument: instrument)
            let totalFrames = max(s1.count, gapFrames + s2.count)
            var buffer = [Float](repeating: 0, count: totalFrames)
            for i in s1.indices { buffer[i] += s1[i] * 0.85 }
            for i in s2.indices { buffer[gapFrames + i] += s2[i] * 0.85 }
            return peakLimit(buffer, maxPeak: 0.75)
        }
    }

    static func metronomeLoop(tempo: Int, beatsPerBar: Int, subdivision: Int, accentFirst: Bool) -> [Float] {
        let safeTempo = max(30, min(260, tempo))
        let safeBeats = max(1, min(12, beatsPerBar))
        let safeSub = max(1, min(6, subdivision))
        let barSeconds = Double(safeBeats) * 60.0 / Double(safeTempo)
        let totalFrames = max(1, Int((barSeconds * rate).rounded()))
        var buffer = [Float](repeating: 0, count: totalFrames)

        func woodblockClick(freq: Double, amp: Float) -> [Float] {
            let clickFrames = Int((0.036 * rate).rounded())
            return (0..<clickFrames).map { i -> Float in
                let t = Double(i) / rate
                let env = exp(-125.0 * t) * min(1.0, Double(i + 1) / 16.0)
                let tone = 0.75 * sin(2.0 * .pi * freq * t) + 0.25 * sin(2.0 * .pi * (freq * 1.52) * t)
                return Float(tone * env) * amp
            }
        }

        let accentClick = woodblockClick(freq: 1_560.0, amp: 0.85)
        let beatClick = woodblockClick(freq: 1_040.0, amp: 0.62)
        let subClick = woodblockClick(freq: 780.0, amp: 0.34)

        let totalTicks = safeBeats * safeSub
        let framesPerTick = Double(totalFrames) / Double(totalTicks)
        for tick in 0..<totalTicks {
            let start = Int((Double(tick) * framesPerTick).rounded())
            let isBeat = tick % safeSub == 0
            let click: [Float]
            if tick == 0 && accentFirst {
                click = accentClick
            } else if isBeat {
                click = beatClick
            } else {
                click = subClick
            }
            let count = min(click.count, totalFrames - start)
            for i in 0..<count {
                buffer[start + i] += click[i]
            }
        }
        return peakLimit(buffer, maxPeak: 0.90)
    }

    static func backingLoop(
        chordsFrets: [[Int?]],
        groove: BackingGroove,
        tempo: Int,
        instrument: GuitarInstrument = .acoustic
    ) -> [Float] {
        guard !chordsFrets.isEmpty else { return [] }
        let safeTempo = max(40, min(220, tempo))
        let beatSeconds = 60.0 / Double(safeTempo)
        let beatsPerBar = 4.0
        let barFrames = Int((beatsPerBar * beatSeconds * rate).rounded())
        let totalFrames = max(1, barFrames * chordsFrets.count)
        var buffer = [Float](repeating: 0, count: totalFrames)
        var tones: [Int: [Float]] = [:]

        func noteSound(midi: Int) -> [Float] {
            if let cached = tones[midi] { return cached }
            let generated = guitar(midi: midi, reference: 440, length: 1.4, instrument: instrument)
            tones[midi] = generated
            return generated
        }

        func mixNote(midi: Int, start: Int, maxDuration: Int, gain: Float) {
            let sound = noteSound(midi: midi)
            let count = min(sound.count, maxDuration, totalFrames - start)
            guard count > 0, start >= 0 else { return }
            let fadeFrames = min(220, count)
            for frame in 0..<count {
                let tailFade = frame >= count - fadeFrames ? Float(count - frame) / Float(fadeFrames) : 1.0
                buffer[start + frame] += sound[frame] * gain * tailFade
            }
        }

        let tuning = Tuning.standard.pitches
        let stagger = Int((0.008 * rate).rounded())

        func mixStrum(midis: [Int], start: Int, duration: Int, up: Bool, gain: Float) {
            let ordered = up ? midis.reversed() : Array(midis)
            let perNote = gain / sqrt(Float(max(1, ordered.count)))
            for (i, midi) in ordered.enumerated() {
                mixNote(midi: midi, start: start + i * stagger, maxDuration: max(1, duration - i * stagger), gain: perNote)
            }
        }

        let framesPerBeat = Double(barFrames) / beatsPerBar

        for (barIndex, frets) in chordsFrets.enumerated() {
            let barStart = barIndex * barFrames
            let activeMidis: [Int] = frets.enumerated().compactMap { idx, fret in
                guard idx < tuning.count, let fret, fret >= 0 else { return nil }
                return tuning[idx] + fret
            }
            guard !activeMidis.isEmpty else { continue }
            let bassMidi = activeMidis[0]
            let highMidis = activeMidis.count >= 3 ? Array(activeMidis.suffix(3)) : activeMidis

            switch groove {
            case .pop:
                let hits: [(beat: Double, dur: Double, up: Bool, gain: Float)] = [
                    (0.0, 1.0, false, 0.72),
                    (1.0, 0.9, false, 0.62),
                    (2.0, 0.5, true, 0.52),
                    (2.5, 0.5, true, 0.58),
                    (3.0, 0.5, false, 0.64),
                    (3.5, 0.5, true, 0.50),
                ]
                for h in hits {
                    let s = barStart + Int((h.beat * framesPerBeat).rounded())
                    let d = Int((h.dur * framesPerBeat).rounded())
                    mixStrum(midis: activeMidis, start: s, duration: d, up: h.up, gain: h.gain)
                }

            case .folk:
                mixNote(midi: bassMidi, start: barStart, maxDuration: Int((1.5 * framesPerBeat).rounded()), gain: 0.72)
                let hits: [(beat: Double, dur: Double, up: Bool, gain: Float)] = [
                    (1.0, 0.9, false, 0.60),
                    (1.5, 0.5, true, 0.46),
                    (2.0, 0.9, false, 0.65),
                    (3.0, 0.5, false, 0.58),
                    (3.5, 0.5, true, 0.48),
                ]
                for h in hits {
                    let s = barStart + Int((h.beat * framesPerBeat).rounded())
                    let d = Int((h.dur * framesPerBeat).rounded())
                    mixStrum(midis: highMidis, start: s, duration: d, up: h.up, gain: h.gain)
                }

            case .ballad:
                // 8th-note fingerpicked arpeggio
                let pickOrder = [0, min(1, activeMidis.count - 1), max(0, activeMidis.count - 2), activeMidis.count - 1,
                                 max(0, activeMidis.count - 2), min(2, activeMidis.count - 1), max(0, activeMidis.count - 2), activeMidis.count - 1]
                for step in 0..<8 {
                    let s = barStart + Int((Double(step) * 0.5 * framesPerBeat).rounded())
                    let d = Int((1.2 * framesPerBeat).rounded())
                    let midi = activeMidis[pickOrder[step]]
                    mixNote(midi: midi, start: s, maxDuration: d, gain: step == 0 ? 0.68 : 0.54)
                }

            case .rumba:
                let hits: [(beat: Double, dur: Double, up: Bool, gain: Float)] = [
                    (0.0, 0.75, false, 0.76),
                    (0.75, 0.75, true, 0.56),
                    (1.5, 0.5, false, 0.70),
                    (2.0, 0.75, true, 0.54),
                    (2.75, 0.75, false, 0.66),
                    (3.5, 0.5, true, 0.54),
                ]
                for h in hits {
                    let s = barStart + Int((h.beat * framesPerBeat).rounded())
                    let d = Int((h.dur * framesPerBeat).rounded())
                    mixStrum(midis: activeMidis, start: s, duration: d, up: h.up, gain: h.gain)
                }

            case .blues:
                // Swung shuffle chug
                let hits: [(beat: Double, dur: Double, up: Bool, gain: Float)] = [
                    (0.0, 0.66, false, 0.74),
                    (0.66, 0.34, true, 0.50),
                    (1.0, 0.66, false, 0.66),
                    (1.66, 0.34, true, 0.48),
                    (2.0, 0.66, false, 0.74),
                    (2.66, 0.34, true, 0.50),
                    (3.0, 0.66, false, 0.66),
                    (3.66, 0.34, true, 0.52),
                ]
                for h in hits {
                    let s = barStart + Int((h.beat * framesPerBeat).rounded())
                    let d = Int((h.dur * framesPerBeat).rounded())
                    mixStrum(midis: Array(activeMidis.prefix(4)), start: s, duration: d, up: h.up, gain: h.gain)
                }
            }

            // Mix real fret-slide squeak across the final ~95 ms before transitioning into the next bar's chord
            let nextFrets = chordsFrets[(barIndex + 1) % chordsFrets.count]
            let slide = fretSlide(fromFrets: frets, toFrets: nextFrets, instrument: instrument, seed: barIndex)
            if !slide.isEmpty {
                let barEnd = barStart + barFrames
                let leadWindow = min(slide.count, Int((0.095 * rate).rounded()))
                let slideStart = barEnd - leadWindow
                for i in slide.indices {
                    let dst = slideStart + i
                    if dst >= 0 && dst < totalFrames {
                        buffer[dst] += slide[i]
                    }
                }
            }
        }

        // Smooth edge fade for seamless looping
        let loopFade = min(128, totalFrames / 8)
        for i in 0..<loopFade {
            let ramp = Float(i) / Float(max(1, loopFade))
            buffer[i] *= ramp
            buffer[totalFrames - 1 - i] *= ramp
        }

        return peakLimit(buffer, maxPeak: 0.85)
    }

    private static func peakLimit(_ samples: [Float], maxPeak: Float) -> [Float] {
        var peak: Float = 0
        for s in samples {
            let a = abs(s)
            if a > peak { peak = a }
        }
        guard peak > maxPeak, peak > 0 else { return samples }
        let scale = maxPeak / peak
        return samples.map { $0 * scale }
    }

    private static func fretsArray(for event: TabEvent) -> [Int?] {
        var frets = [Int?](repeating: nil, count: 6)
        for note in event.notes where (1...6).contains(note.string) && !note.isMuted {
            frets[6 - note.string] = note.fret
        }
        return frets
    }

    static func render(lesson: GuitarLesson, tempo: Int, window: Range<Int>, metronome: Bool, instrument: GuitarInstrument = .acoustic) -> Self {
        let ticksPerSecond = Double(lesson.ticksPerBeat * tempo) / 60
        let framesPerTick = rate / ticksPerSecond
        var samples = [Float](repeating: 0, count: Int((Double(window.count) * framesPerTick).rounded()))
        var tones: [Int: [Float]] = [:]
        var previousFrettedGrip: [Int?]?
        // Sorted onset lists let each string find its next attack in linear time.
        var stringOnsets = Array(repeating: [Int](), count: 6)
        for event in lesson.events {
            for note in event.notes where (1...6).contains(note.string) {
                stringOnsets[note.string - 1].append(event.startTick)
            }
        }
        var onsetCursor = Array(repeating: 0, count: 6)
        let mutedSound = GuitarPracticeSound.mute()

        func mix(_ sound: [Float], start: Int, duration: Int, gain: Float) {
            let count = min(sound.count, duration, samples.count - start)
            guard count > 0, start >= 0 else { return }
            for frame in 0..<count {
                let fade = min(1, Float(count - frame) / 220)
                samples[start + frame] += sound[frame] * gain * fade
            }
        }

        let endOffset = Int((0.014 * rate).rounded())
        for (eventIdx, event) in lesson.events.enumerated() where window.contains(event.startTick) {
            if Task.isCancelled { break }
            let start = Int((Double(event.startTick - window.lowerBound) * framesPerTick).rounded())

            let currentGrip = fretsArray(for: event)
            if let prev = previousFrettedGrip {
                let slide = fretSlide(fromFrets: prev, toFrets: currentGrip, instrument: instrument, seed: eventIdx)
                if !slide.isEmpty {
                    let slideStart = start + endOffset - slide.count
                    for i in slide.indices {
                        let dst = slideStart + i
                        if dst >= 0 && dst < samples.count {
                            samples[dst] += slide[i]
                        }
                    }
                }
            }
            if currentGrip.contains(where: { ($0 ?? 0) > 0 }) {
                previousFrettedGrip = currentGrip
            }

            // Fingerstyle bass can ring under later events until the same string is played again.
            for note in event.notes {
                let stringIndex = note.string - 1
                while onsetCursor[stringIndex] < stringOnsets[stringIndex].count &&
                        stringOnsets[stringIndex][onsetCursor[stringIndex]] <= event.startTick {
                    onsetCursor[stringIndex] += 1
                }
                let next = onsetCursor[stringIndex] < stringOnsets[stringIndex].count
                    ? stringOnsets[stringIndex][onsetCursor[stringIndex]] : window.upperBound
                let tone: [Float]
                if note.isMuted {
                    tone = mutedSound
                } else {
                    let midi = note.midi(in: lesson.tuningMidiByStringFromSixToOne)
                    if tones[midi] == nil { tones[midi] = guitar(midi: midi, reference: 440, length: 1.8, instrument: instrument) }
                    tone = tones[midi] ?? []
                }
                let strum = event.chord == nil ? 0 : (event.stroke == "u" ? (note.string - 1) : (6 - note.string)) * Int(rate * 0.006)
                let endTick = lesson.track == .fingerstyle ? next : event.startTick + event.durationTick
                let duration = Int(Double(endTick - event.startTick) * framesPerTick) - strum
                let gain = 0.64 / sqrt(Float(event.notes.count))
                mix(tone, start: start + strum, duration: duration, gain: gain)
                if note.technique == .slap {
                    mix(mutedSound, start: start + strum, duration: duration, gain: gain * 0.45)
                }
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
