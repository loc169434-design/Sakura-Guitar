import Foundation

/// Allows evidence from one attack to be evaluated until it is scored or expires.
struct AttemptGate {
    static let maximumEvidenceDelay = 0.30
    var isActive: Bool { notBefore != nil }
    private var notBefore: Double?
    private var sessionID: Int64?
    private var consumedAttackID: Int64?

    mutating func begin(notBefore: Double) {
        self.notBefore = notBefore
        sessionID = nil
        consumedAttackID = nil
    }

    mutating func invalidate() {
        notBefore = nil
        sessionID = nil
        consumedAttackID = nil
    }

    mutating func canEvaluate(
        sessionID: Int64, attackID: Int64?, attackTime: Double?,
        captureTime: Double, discontinuity: Bool
    ) -> Bool {
        guard let notBefore, let attackID, let attackTime,
              attackTime.isFinite, captureTime.isFinite,
              attackTime >= notBefore, captureTime >= attackTime,
              captureTime - attackTime <= Self.maximumEvidenceDelay else { return false }
        if let bound = self.sessionID, bound != sessionID { return false }
        if self.sessionID == nil { self.sessionID = sessionID }
        if discontinuity { return false }
        if let consumedAttackID, attackID <= consumedAttackID { return false }
        return true
    }

    mutating func consume(attackID: Int64) {
        consumedAttackID = max(consumedAttackID ?? attackID, attackID)
    }

    /// Chroma must contain several distinct target tones. A single MIDI reading
    /// cannot establish a chord.
    static func hasChordEvidence(chroma: [Float]?, pitchClasses: Set<Int>) -> Bool {
        guard let chroma, chroma.count == 12, pitchClasses.count >= 2,
              pitchClasses.allSatisfy({ (0..<12).contains($0) }),
              chroma.allSatisfy({ $0.isFinite && $0 >= 0 }),
              let peak = chroma.max(), peak > 0 else { return false }
        let required = max(2, (pitchClasses.count * 3 + 3) / 4)
        let present = pitchClasses.filter { chroma[$0] >= peak * 0.30 }.count
        return present >= required && ChordRecognizer.score(chroma: chroma, pitchClasses: pitchClasses) >= 0.60
    }
}

enum TrainerTransition: Equatable {
    case established
    case switched
}

/// Counts transitions only after the first chord has been established.
struct TrainerTransitionGate {
    private var attempts = AttemptGate()
    private var previousPitchClasses: Set<Int>?

    mutating func begin(notBefore: Double) {
        attempts.begin(notBefore: notBefore)
        previousPitchClasses = nil
    }

    mutating func invalidate() {
        attempts.invalidate()
        previousPitchClasses = nil
    }

    mutating func evaluate(
        sessionID: Int64, attackID: Int64?, attackTime: Double?,
        captureTime: Double, discontinuity: Bool,
        chroma: [Float]?, target: Set<Int>
    ) -> TrainerTransition? {
        guard attempts.canEvaluate(sessionID: sessionID, attackID: attackID, attackTime: attackTime,
                                   captureTime: captureTime, discontinuity: discontinuity),
              let attackID, let chroma,
              AttemptGate.hasChordEvidence(chroma: chroma, pitchClasses: target) else { return nil }
        if let previousPitchClasses, previousPitchClasses != target {
            let targetScore = ChordRecognizer.score(chroma: chroma, pitchClasses: target)
            let previousScore = ChordRecognizer.score(chroma: chroma, pitchClasses: previousPitchClasses)
            guard targetScore - previousScore >= 0.08 else { return nil }
        }
        let result: TrainerTransition = previousPitchClasses == nil ? .established : .switched
        previousPitchClasses = target
        attempts.consume(attackID: attackID)
        return result
    }

    static func recordKey(chords: [String]) -> String {
        let names = chords.count == 2 ? chords.sorted() : chords
        return (names.count == 2 ? "pair:" : "sequence:") + names.joined(separator: "|")
    }
}
