import AVFoundation
import Foundation
import Observation
import OSLog
import QuartzCore

private final class PitchCapture: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.sakuraguitar.pitch", qos: .userInitiated)
    private let slots = DispatchSemaphore(value: 2)
    private var samples: [Float] = []
    private var recentBuffer: [Float] = []
    private var previousRms: Float = 0
    private var noiseFloor: Float = 0.005
    private var framesSinceAnalysis = 0
    private let checkOverlap: Bool
    private let model: CoachAudioModel?
    private let receive: @Sendable (PitchReading?, ChromaFrame?, Bool, Float?, Float, StrumDirection?, [Float], Double) -> Void

    init(
        checkOverlap: Bool,
        receive: @escaping @Sendable (PitchReading?, ChromaFrame?, Bool, Float?, Float, StrumDirection?, [Float], Double) -> Void
    ) {
        self.checkOverlap = checkOverlap
        self.model = Bundle.main.url(forResource: "coach-model", withExtension: "json")
            .flatMap(CoachAudioModel.init(url:))
        self.receive = receive
    }

    func consume(_ buffer: AVAudioPCMBuffer) {
        guard let channel = buffer.floatChannelData?[0], slots.wait(timeout: .now()) == .success else { return }
        let frames = Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
        let rate = buffer.format.sampleRate
        queue.async {
            defer { self.slots.signal() }
            let stride = max(1, Int((rate / 12_000).rounded(.down)))
            let effectiveRate = rate / Double(stride)
            let window = Int(effectiveRate * 0.070)
            let recentWindow = max(window, Int(effectiveRate * 0.28))
            // Use an average across each decimation group to attenuate upper partials.
            for index in Swift.stride(from: 0, to: frames.count - stride + 1, by: stride) {
                let sample = frames[index..<(index + stride)].reduce(0, +) / Float(stride)
                self.samples.append(sample)
                self.recentBuffer.append(sample)
                self.framesSinceAnalysis += 1
            }
            if self.samples.count > window { self.samples.removeFirst(self.samples.count - window) }
            if self.recentBuffer.count > recentWindow { self.recentBuffer.removeFirst(self.recentBuffer.count - recentWindow) }
            guard self.samples.count == window, self.framesSinceAnalysis >= Int(effectiveRate * 0.045) else { return }
            self.framesSinceAnalysis = 0
            let meanSq = self.samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(self.samples.count)
            let rms = sqrt(meanSq)
            let overlapProb = self.model?.overlapProbability(self.samples)
            let overlap = self.checkOverlap ? (self.model?.hearsOverlap(self.samples) ?? false) : false
            let reading = overlap ? nil : PitchDetector.estimate(self.samples, sampleRate: effectiveRate)
            let chordWindow = self.recentBuffer.count >= 256 ? self.recentBuffer : self.samples
            let chroma = ChordRecognizer.analyze(samples: chordWindow, sampleRate: effectiveRate)
            let detectedStrum = StrumDirection.fromStroke(chroma?.detectedStroke)
            self.receive(reading, chroma, overlap, overlapProb, rms, detectedStrum, chordWindow, effectiveRate)
        }
    }
}

@MainActor
@Observable
final class GuitarAudio {
    enum Mode { case idle, requesting, listening, preparing, playing }
    private(set) var mode: Mode = .idle
    private(set) var reading: PitchReading?
    private(set) var chroma: ChromaFrame?
    private(set) var hearsOverlap = false
    private(set) var lastOverlapProbability: Float?
    private(set) var recentSamples: [Float] = []
    private(set) var recentSampleRate: Double = PracticeSound.rate
    var sampleRate: Double { recentSampleRate }
    private(set) var level: Float = 0
    private(set) var onsets = 0
    private(set) var lastOnsetTime: TimeInterval?
    private(set) var lastStrumDirection: StrumDirection?
    private(set) var tick: Int?
    private(set) var error: String?
    private(set) var permissionDenied = false

    private static let logger = Logger(subsystem: "com.locnguyen.Sakura-Guitar", category: "Audio")

    static var storedReferenceA4: Int {
        let val = UserDefaults.standard.integer(forKey: "guitar.referenceA4")
        return (435...445).contains(val) ? val : 440
    }

    @ObservationIgnored private var engine: AVAudioEngine?
    @ObservationIgnored private var overlayPlayers: [AVAudioPlayerNode] = []
    @ObservationIgnored private var nextOverlayIndex = 0
    @ObservationIgnored private var hasTap = false
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var analysisHistory: [PitchReading] = []
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var resumeAfterPlayback = false
    @ObservationIgnored private var noiseFloor: Float = 0.005
    @ObservationIgnored private var previousRms: Float = 0
    @ObservationIgnored private var lastOnsetTimestamp: TimeInterval = 0

    func listen(checkOverlap: Bool = false) {
        VoiceTutor.shared.stop()
        stop()
        let token = generation
        mode = .requesting
        work = Task {
            let allowed = await AVAudioApplication.requestRecordPermission()
            guard generation == token else { return }
            guard allowed else {
                fail("Hãy bật micro trong Cài đặt để đo cao độ.", permissionDenied: true)
                return
            }
            do {
                let session = AVAudioSession.sharedInstance()
                guard session.availableCategories.contains(.record) else { throw AudioError.noInput }
                try session.setCategory(.record, mode: .measurement)
                try session.setActive(true)
                guard session.isInputAvailable else { throw AudioError.noInput }
                let engine = AVAudioEngine()
                let input = engine.inputNode
                let format = input.outputFormat(forBus: 0)
                guard format.sampleRate > 0, format.channelCount > 0 else { throw AudioError.noInput }
                let capture = PitchCapture(checkOverlap: checkOverlap) { [weak self] result, chroma, overlap, overlapProb, rms, strumDir, recentBuf, effRate in
                    guard let self else { return }
                    Task { @MainActor in
                        guard self.generation == token else { return }
                        if let strumDir, strumDir != .unknown {
                            self.lastStrumDirection = strumDir
                        }
                        self.recentSamples = recentBuf
                        self.recentSampleRate = effRate
                        self.lastOverlapProbability = overlapProb
                        self.processLevel(rms)
                        self.hearsOverlap = overlap
                        self.chroma = chroma
                        self.accept(result)
                    }
                }
                self.engine = engine
                input.installTap(onBus: 0, bufferSize: 2_048, format: format) { buffer, _ in
                    capture.consume(buffer)
                }
                hasTap = true
                engine.prepare()
                try engine.start()
                mode = .listening
            } catch AudioError.noInput {
                fail("Thiết bị chưa có đầu vào micro. Bạn vẫn có thể nghe âm mẫu.")
            } catch {
                Self.logger.error("Starting microphone failed: \(error.localizedDescription, privacy: .public)")
                fail("Không mở được micro. Thử lại hoặc dùng âm mẫu.")
            }
        }
    }

    private func processLevel(_ rms: Float) {
        level = rms
        let threshold = max(0.015, noiseFloor * 3)
        if rms < threshold {
            noiseFloor = noiseFloor * 0.95 + rms * 0.05
        }
        let now = CACurrentMediaTime()
        if rms > threshold && previousRms < 0.6 * threshold && (now - lastOnsetTimestamp) > 0.12 {
            lastOnsetTimestamp = now
            lastOnsetTime = now
            onsets += 1
        }
        previousRms = rms
    }

    private func accept(_ result: PitchReading?) {
        guard let result else {
            analysisHistory.removeAll(keepingCapacity: true)
            reading = nil
            return
        }
        if let last = analysisHistory.last, abs(Pitch.cents(result.frequency, from: last.frequency)) > 40 {
            analysisHistory.removeAll(keepingCapacity: true)
            reading = nil
        }
        analysisHistory.append(result)
        if analysisHistory.count > 3 { analysisHistory.removeFirst() }
        guard analysisHistory.count >= 2 else { return }
        let average = analysisHistory.reduce(0) { $0 + $1.frequency } / Double(analysisHistory.count)
        reading = PitchReading(frequency: average, confidence: result.confidence)
    }

    func reference(midi: Int, a4: Int, instrument: GuitarInstrument = .acoustic, resumeListening: Bool = false) {
        prepare(loop: false, hasTimeline: false) {
            PracticeSound(samples: PracticeSound.guitar(midi: midi, reference: a4, length: 1.35, instrument: instrument),
                          window: 0..<1, ticksPerSecond: 1)
        }
        resumeAfterPlayback = resumeListening
    }

    func play(_ lesson: GuitarLesson, tempo: Int, window: Range<Int>, loop: Bool, metronome: Bool, instrument: GuitarInstrument = .acoustic) {
        prepare(loop: loop, hasTimeline: true) {
            PracticeSound.render(lesson: lesson, tempo: tempo, window: window, metronome: metronome, instrument: instrument)
        }
    }

    func playSamples(_ samples: [Float], loop: Bool = false) {
        guard !samples.isEmpty else {
            stop()
            return
        }
        prepare(loop: loop, hasTimeline: false) {
            PracticeSound(samples: samples, window: 0..<1, ticksPerSecond: 1)
        }
    }

    /// Plays one-shot note samples alongside an active looping backing track without interrupting `mode == .playing`.
    func playOverlaySamples(_ samples: [Float]) {
        guard !samples.isEmpty else { return }
        if mode == .playing,
           let engine,
           engine.isRunning,
           !overlayPlayers.isEmpty,
           let format = AVAudioFormat(standardFormatWithSampleRate: PracticeSound.rate, channels: 1),
           let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
           let channel = buffer.floatChannelData?[0] {
            buffer.frameLength = AVAudioFrameCount(samples.count)
            samples.withUnsafeBufferPointer { source in
                if let base = source.baseAddress { channel.update(from: base, count: source.count) }
            }
            let node = overlayPlayers[nextOverlayIndex % overlayPlayers.count]
            nextOverlayIndex = (nextOverlayIndex + 1) % overlayPlayers.count
            node.stop()
            node.scheduleBuffer(buffer, at: nil, options: [])
            node.play()
            return
        }
        playSamples(samples, loop: false)
    }

    private func prepare(loop: Bool, hasTimeline: Bool, render: @escaping @Sendable () -> PracticeSound) {
        stop()
        let token = generation
        mode = .preparing
        work = Task {
            let worker = Task.detached(priority: .userInitiated, operation: render)
            let sound = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard generation == token else { return }
            do {
                try start(sound, loop: loop, hasTimeline: hasTimeline, token: token)
            } catch {
                Self.logger.error("Starting playback failed: \(error.localizedDescription, privacy: .public)")
                fail("Không phát được âm thanh. Hãy thử lại.")
            }
        }
    }

    private func start(_ sound: PracticeSound, loop: Bool, hasTimeline: Bool, token: UUID) throws {
        guard let format = AVAudioFormat(standardFormatWithSampleRate: PracticeSound.rate, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sound.samples.count)),
              let channel = buffer.floatChannelData?[0] else { throw AudioError.unavailable }
        buffer.frameLength = AVAudioFrameCount(sound.samples.count)
        sound.samples.withUnsafeBufferPointer { source in
            if let base = source.baseAddress { channel.update(from: base, count: source.count) }
        }
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
        try session.setActive(true)
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        let reverb = AVAudioUnitReverb()
        reverb.loadFactoryPreset(.smallRoom)
        reverb.wetDryMix = 10
        let auxPlayers = (0..<3).map { _ in AVAudioPlayerNode() }
        self.engine = engine
        self.overlayPlayers = auxPlayers
        self.nextOverlayIndex = 0
        engine.attach(player)
        engine.attach(reverb)
        engine.connect(player, to: reverb, format: format)
        engine.connect(reverb, to: engine.mainMixerNode, format: nil)
        for aux in auxPlayers {
            engine.attach(aux)
            engine.connect(aux, to: engine.mainMixerNode, format: format)
        }
        try engine.start()
        player.scheduleBuffer(buffer, at: nil, options: loop ? .loops : [], completionCallbackType: .dataPlayedBack) { [weak self] _ in
            guard !loop, let self else { return }
            Task { @MainActor in
                if self.generation == token {
                    let resume = self.resumeAfterPlayback
                    self.stop()
                    if resume { self.listen() }
                }
            }
        }
        player.play()
        mode = .playing
        guard hasTimeline else { return }
        tick = sound.window.lowerBound
        work = Task {
            while generation == token && !Task.isCancelled {
                if let renderTime = player.lastRenderTime,
                   let time = player.playerTime(forNodeTime: renderTime), time.sampleTime >= 0 {
                    let frame = Int(time.sampleTime)
                    let position = loop ? frame % sound.samples.count : frame
                    let offset = Int(Double(position) / time.sampleRate * sound.ticksPerSecond)
                    tick = min(sound.window.upperBound - 1, sound.window.lowerBound + offset)
                }
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
    }

    func stop(clearError: Bool = true) {
        generation = UUID()
        resumeAfterPlayback = false
        work?.cancel()
        work = nil
        if hasTap { engine?.inputNode.removeTap(onBus: 0) }
        hasTap = false
        for aux in overlayPlayers { aux.stop() }
        overlayPlayers.removeAll()
        nextOverlayIndex = 0
        engine?.stop()
        engine = nil
        if mode != .idle { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        mode = .idle
        if clearError {
            error = nil
            permissionDenied = false
        }
        tick = nil
        reading = nil
        chroma = nil
        hearsOverlap = false
        lastOverlapProbability = nil
        recentSamples = []
        recentSampleRate = PracticeSound.rate
        level = 0
        onsets = 0
        lastOnsetTime = nil
        lastStrumDirection = nil
        noiseFloor = 0.005
        previousRms = 0
        lastOnsetTimestamp = 0
        analysisHistory.removeAll(keepingCapacity: true)
    }

    private func fail(_ message: String, permissionDenied: Bool = false) {
        self.permissionDenied = permissionDenied
        self.error = message
        stop(clearError: false)
    }

    private enum AudioError: Error { case noInput, unavailable }
}
