import AVFoundation
import Foundation
import Observation
import OSLog
import QuartzCore
import UIKit

// The audio tap copies into preallocated storage. Analysis runs on a separate queue.
private final class PitchCapture: @unchecked Sendable {
    private static let capacity = 131_072
    private let lock = NSLock()
    private let queue = DispatchQueue(label: "com.sakuraguitar.pitch", qos: .userInitiated)
    private let storage = UnsafeMutablePointer<Float>.allocate(capacity: PitchCapture.capacity)
    private let rate: Int
    private let pipeline: CapturePipeline
    private let model: CoachAudioModel?
    private let checkOverlap: Bool
    private let receive: @Sendable (CaptureAnalysisFrame, Float, Bool, [Float], StrumDirection?) -> Void
    // All fields below are protected by lock.
    private var written: Int64 = 0
    private var epochStart: Int64 = 0
    private var epoch: Int64 = 0
    private var origin = 0.0
    private var lastHardwareEnd: AVAudioFramePosition?
    private var scheduled = false
    private var active = true
    private var lastInputTime = CACurrentMediaTime()
    // Accessed only on the serial analysis queue.
    private var cursor: Int64 = 0
    private var previousEpoch: Int64?

    init(rate: Int, sessionId: Int64, checkOverlap: Bool,
         receive: @escaping @Sendable (CaptureAnalysisFrame, Float, Bool, [Float], StrumDirection?) -> Void) {
        self.rate = rate
        self.checkOverlap = checkOverlap
        self.pipeline = CapturePipeline(inputRate: rate, sessionId: sessionId)
        self.model = Bundle.main.url(forResource: "coach-model", withExtension: "json")
            .flatMap(CoachAudioModel.init(url:))
        self.receive = receive
    }

    deinit { storage.deallocate() }

    func close() {
        lock.lock()
        active = false
        lock.unlock()
    }

    func inputIsStalled() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return CACurrentMediaTime() - lastInputTime > 2
    }

    func consume(_ buffer: AVAudioPCMBuffer, at time: AVAudioTime) {
        guard let channel = buffer.floatChannelData?[0] else { return }
        let count = Int(buffer.frameLength)
        guard count > 0 else { return }
        lock.lock()
        guard active else { lock.unlock(); return }
        lastInputTime = CACurrentMediaTime()
        let gap = time.isSampleTimeValid && lastHardwareEnd != nil && time.sampleTime != lastHardwareEnd
        if written == 0 || gap {
            if gap {
                epoch += 1
                epochStart = written
            }
            let hostSeconds = time.isHostTimeValid ? AVAudioTime.seconds(forHostTime: time.hostTime) : CACurrentMediaTime()
            let firstSampleTime = time.isHostTimeValid ? hostSeconds : hostSeconds - Double(count) / Double(rate)
            origin = firstSampleTime - Double(written) / Double(rate)
        }
        if time.isSampleTimeValid { lastHardwareEnd = time.sampleTime + AVAudioFramePosition(count) }
        for i in 0..<count {
            storage[Int(written % Int64(Self.capacity))] = channel[i]
            written += 1
        }
        let shouldSchedule = !scheduled
        scheduled = true
        lock.unlock()
        if shouldSchedule { queue.async { self.drain() } }
    }

    private struct Chunk {
        let start: Int64
        let count: Int
        let epoch: Int64
        let origin: Double
    }

    private func read(_ cursor: Int64, into buffer: inout [Float]) -> Chunk? {
        lock.lock()
        defer { lock.unlock() }
        guard active else { scheduled = false; return nil }
        let oldest = max(epochStart, written - Int64(Self.capacity))
        let start = max(cursor, oldest)
        let count = Int(min(Int64(buffer.count), written - start))
        guard count > 0 else { scheduled = false; return nil }
        for i in 0..<count { buffer[i] = storage[Int((start + Int64(i)) % Int64(Self.capacity))] }
        return Chunk(start: start, count: count, epoch: epoch, origin: origin)
    }

    private func drain() {
        var buffer = [Float](repeating: 0, count: 1024)
        while let chunk = read(cursor, into: &buffer) {
            if previousEpoch != chunk.epoch || cursor != chunk.start {
                pipeline.reset(inputStart: chunk.start, clockOrigin: chunk.origin)
                previousEpoch = chunk.epoch
            }
            pipeline.process(buffer, count: chunk.count) { window in
                let stored = UserDefaults.standard.integer(forKey: "guitar.referenceA4")
                let reference = (435...445).contains(stored) ? stored : 440
                let probability = model?.overlapProbability(window.pitchSamples)
                let overlap = checkOverlap && (model?.isOverlap(probability) ?? false)
                let reading = overlap ? nil : PitchDetector.estimate(window.pitchSamples, sampleRate: Double(CapturePipeline.rate))
                let chroma = ChordRecognizer.analyze(samples: window.chromaSamples,
                                                      sampleRate: Double(CapturePipeline.rate), reference: reference)
                let rms = sqrt(window.pitchSamples.reduce(Float(0)) { $0 + $1 * $1 } / Float(window.pitchSamples.count))
                let frame = pipeline.frame(window, referenceA4: reference, reading: reading, chroma: chroma, overlap: probability)
                receive(frame, rms, overlap, window.chromaSamples, StrumDirection.fromStroke(chroma?.detectedStroke))
            }
            cursor = chunk.start + Int64(chunk.count)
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
    private(set) var analysisFrame: CaptureAnalysisFrame?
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
    @ObservationIgnored private var capture: PitchCapture?
    @ObservationIgnored private var captureSerial: Int64 = 0
    @ObservationIgnored private var publishedAttack: Int64?
    @ObservationIgnored private var publishedSampleIndex: Int64?
    @ObservationIgnored private var listeningCheckOverlap = false
    @ObservationIgnored private var audioObservers: [NSObjectProtocol] = []
    @ObservationIgnored private var generation = UUID()
    @ObservationIgnored private var analysisHistory: [PitchReading] = []
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var inputMonitor: Task<Void, Never>?
    @ObservationIgnored private var resumeAfterPlayback = false
    init() {
        let center = NotificationCenter.default
        audioObservers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
            let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            guard type == AVAudioSession.InterruptionType.began.rawValue else { return }
            Task { @MainActor [weak self] in self?.inputInterrupted() }
        })
        audioObservers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] notification in
            let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            guard raw == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue ||
                    raw == AVAudioSession.RouteChangeReason.noSuitableRouteForCategory.rawValue else { return }
            Task { @MainActor [weak self] in self?.inputInterrupted() }
        })
        audioObservers.append(center.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.inputInterrupted() }
        })
    }

    deinit {
        for observer in audioObservers { NotificationCenter.default.removeObserver(observer) }
    }

    private func inputInterrupted() {
        guard mode == .listening || mode == .requesting else { return }
        fail(String(localized: "Micro bị gián đoạn. Thử lại hoặc dùng âm mẫu."))
    }

    func listen(checkOverlap: Bool = false) {
        VoiceTutor.shared.stop()
        stop()
        let token = generation
        captureSerial += 1
        let sessionId = captureSerial
        listeningCheckOverlap = checkOverlap
        mode = .requesting
        work = Task {
            let allowed = await AVAudioApplication.requestRecordPermission()
            guard generation == token else { return }
            guard allowed else {
                fail(String(localized: "Hãy bật micro trong Cài đặt để đo cao độ."), permissionDenied: true)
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
                let rate = Int(format.sampleRate.rounded())
                guard (8_000...192_000).contains(rate) else { throw AudioError.noInput }
                let capture = PitchCapture(rate: rate, sessionId: sessionId, checkOverlap: checkOverlap) { [weak self] frame, rms, overlap, recent, strumDir in
                    Task { @MainActor [weak self] in
                        guard let self, self.generation == token, self.mode == .listening,
                              self.publishedSampleIndex.map({ frame.sampleIndex > $0 }) ?? true else { return }
                        self.publishedSampleIndex = frame.sampleIndex
                        if let strumDir, strumDir != .unknown { self.lastStrumDirection = strumDir }
                        self.recentSamples = recent
                        self.recentSampleRate = Double(CapturePipeline.rate)
                        self.lastOverlapProbability = frame.overlapProbability
                        self.level = rms
                        self.hearsOverlap = overlap
                        self.chroma = frame.chroma
                        if let attack = frame.attackId, attack != self.publishedAttack {
                            self.publishedAttack = attack
                            self.lastOnsetTime = frame.attackTime
                            self.onsets += 1
                        }
                        self.accept(frame.reading)
                        self.analysisFrame = frame
                    }
                }
                self.capture = capture
                self.engine = engine
                input.installTap(onBus: 0, bufferSize: 2_048, format: format) { buffer, time in
                    capture.consume(buffer, at: time)
                }
                hasTap = true
                engine.prepare()
                try engine.start()
                mode = .listening
                inputMonitor = Task { [weak self, weak capture] in
                    while !Task.isCancelled {
                        try? await Task.sleep(for: .seconds(1))
                        guard let self, let capture, self.generation == token, self.mode == .listening else { return }
                        if capture.inputIsStalled() {
                            self.inputInterrupted()
                            return
                        }
                    }
                }
            } catch AudioError.noInput {
                fail(String(localized: "Thiết bị chưa có đầu vào micro. Bạn vẫn có thể nghe âm mẫu."))
            } catch {
                Self.logger.error("Starting microphone failed: \(error.localizedDescription, privacy: .public)")
                fail(String(localized: "Không mở được micro. Thử lại hoặc dùng âm mẫu."))
            }
        }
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
                fail(String(localized: "Không phát được âm thanh. Hãy thử lại."))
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
                    if resume { self.listen(checkOverlap: self.listeningCheckOverlap) }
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
        inputMonitor?.cancel()
        inputMonitor = nil
        capture?.close()
        capture = nil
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
        analysisFrame = nil
        publishedAttack = nil
        publishedSampleIndex = nil
        hearsOverlap = false
        lastOverlapProbability = nil
        recentSamples = []
        recentSampleRate = PracticeSound.rate
        level = 0
        onsets = 0
        lastOnsetTime = nil
        lastStrumDirection = nil
        analysisHistory.removeAll(keepingCapacity: true)
    }

    private func fail(_ message: String, permissionDenied: Bool = false) {
        self.permissionDenied = permissionDenied
        self.error = message
        stop(clearError: false)
    }

    private enum AudioError: Error { case noInput, unavailable }
}
