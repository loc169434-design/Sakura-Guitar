import Foundation
import Observation

@MainActor
@Observable
final class VoiceTutor {
    static let shared = VoiceTutor()
    var isEnabled: Bool { UserDefaults.standard.object(forKey: "tutor.voiceEnabled") as? Bool ?? true }
    private(set) var isSpeaking = false

    func say(_ text: String, interrupt: Bool = true) {}
    func stop() {}
}
