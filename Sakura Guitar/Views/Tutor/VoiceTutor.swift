import AVFoundation
import Foundation
import Observation

@MainActor
@Observable
final class VoiceTutor {
    static let shared = VoiceTutor()

    var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "tutor.voiceEnabled") as? Bool ?? true
    }

    var rate: Double {
        guard let stored = UserDefaults.standard.object(forKey: "tutor.rate") as? Double else {
            return 0.5
        }
        return min(0.6, max(0.4, stored))
    }

    var hasTutorVoice: Bool { Self.resolveTutorVoice() != nil }

    private(set) var isSpeaking = false

    @ObservationIgnored private let synthesizer = AVSpeechSynthesizer()
    @ObservationIgnored private let delegateProxy = SynthesizerDelegate()
    @ObservationIgnored private weak var observedAudio: GuitarAudio?
    @ObservationIgnored private weak var currentUtterance: AVSpeechUtterance?
    @ObservationIgnored private var didActivateDuckSession = false

    private init() {
        delegateProxy.onStart = { [weak self] utterance in
            Task { @MainActor in
                guard let self else { return }
                self.currentUtterance = utterance
                self.isSpeaking = true
            }
        }
        delegateProxy.onFinish = { [weak self] utterance in
            Task { @MainActor in
                guard let self else { return }
                if self.currentUtterance === utterance || !self.synthesizer.isSpeaking {
                    self.currentUtterance = nil
                    self.isSpeaking = false
                    self.deactivateAudioSessionIfPossible()
                }
            }
        }
        synthesizer.delegate = delegateProxy
    }

    func bind(audio: GuitarAudio) {
        observedAudio = audio
    }

    func say(_ text: String, interrupt: Bool = true) {
        guard isEnabled else { return }
        guard !isGuitarAudioListening else { return }

        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        guard let voice = Self.resolveTutorVoice() else { return }

        configureAudioSessionIfNeeded()

        if interrupt, synthesizer.isSpeaking || isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let utterance = AVSpeechUtterance(string: trimmed)
        utterance.voice = voice
        utterance.rate = Float(rate)
        utterance.pitchMultiplier = 1.0
        currentUtterance = utterance
        isSpeaking = true
        synthesizer.speak(utterance)
    }

    func stop() {
        currentUtterance = nil
        if synthesizer.isSpeaking || isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        isSpeaking = false
        deactivateAudioSessionIfPossible()
    }

    private var isGuitarAudioListening: Bool {
        if let audio = observedAudio, (audio.mode == .listening || audio.mode == .requesting) {
            return true
        }
        return AVAudioSession.sharedInstance().category == .record
    }

    private func configureAudioSessionIfNeeded() {
        let session = AVAudioSession.sharedInstance()
        guard session.category != .record else { return }
        if session.category != .playAndRecord {
            if let audio = observedAudio, (audio.mode == .playing || audio.mode == .preparing) {
                try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers, .duckOthers])
            } else {
                try? session.setCategory(.playback, mode: .spokenAudio, options: [.mixWithOthers, .duckOthers])
            }
            didActivateDuckSession = true
        }
        try? session.setActive(true)
    }

    private func deactivateAudioSessionIfPossible() {
        guard didActivateDuckSession else { return }
        didActivateDuckSession = false
        let session = AVAudioSession.sharedInstance()
        guard session.category != .record, session.category != .playAndRecord else { return }
        if let audio = observedAudio, audio.mode != .idle {
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            return
        }
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }

    private static func resolveTutorVoice() -> AVSpeechSynthesisVoice? {
        let language = Locale.preferredLanguages.first?
            .split(separator: "-")
            .first
            .map(String.init)?
            .lowercased()
        if language == "vi" {
            return bestVoice(prefix: "vi")
        }
        return bestVoice(prefix: "en")
    }

    private static func bestVoice(prefix: String) -> AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.lowercased().hasPrefix(prefix) }
            .max { lhs, rhs in
                if lhs.quality.rawValue != rhs.quality.rawValue {
                    return lhs.quality.rawValue < rhs.quality.rawValue
                }
                let preferredCode = prefix == "vi" ? "vi-VN" : "en-US"
                let lhsExact = lhs.language.caseInsensitiveCompare(preferredCode) == .orderedSame
                let rhsExact = rhs.language.caseInsensitiveCompare(preferredCode) == .orderedSame
                if lhsExact != rhsExact { return !lhsExact && rhsExact }
                return lhs.name > rhs.name
            }
    }
}

private final class SynthesizerDelegate: NSObject, AVSpeechSynthesizerDelegate, @unchecked Sendable {
    var onStart: ((AVSpeechUtterance) -> Void)?
    var onFinish: ((AVSpeechUtterance) -> Void)?

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        onStart?(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        onFinish?(utterance)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        onFinish?(utterance)
    }
}
