package com.loctandev.sakuraguitar.core.progression

import com.loctandev.sakuraguitar.core.audio.ChordRecognizer

/** Allows evidence from one attack to be evaluated until it is scored or expires. */
class AttemptGate {
    private var notBefore: Double? = null
    private var sessionId: Long? = null
    private var consumedAttackId: Long? = null

    fun begin(notBefore: Double) {
        this.notBefore = notBefore
        sessionId = null
        consumedAttackId = null
    }

    fun invalidate() {
        notBefore = null
        sessionId = null
        consumedAttackId = null
    }

    fun canEvaluate(
        sessionId: Long, attackId: Long?, attackTime: Double?,
        captureTime: Double, discontinuity: Boolean
    ): Boolean {
        val start = notBefore ?: return false
        if (attackId == null || attackTime == null || !attackTime.isFinite() || !captureTime.isFinite() ||
            attackTime < start || captureTime < attackTime || captureTime - attackTime > MAXIMUM_EVIDENCE_DELAY
        ) return false
        if (this.sessionId != null && this.sessionId != sessionId) return false
        if (this.sessionId == null) this.sessionId = sessionId
        if (discontinuity) return false
        if (consumedAttackId?.let { attackId <= it } == true) return false
        return true
    }

    fun consume(attackId: Long) {
        consumedAttackId = maxOf(consumedAttackId ?: attackId, attackId)
    }

    companion object {
        const val MAXIMUM_EVIDENCE_DELAY = 0.30

        /** A single MIDI reading cannot establish a chord. */
        fun hasChordEvidence(chroma: List<Float>?, pitchClasses: Set<Int>): Boolean {
            if (chroma == null || chroma.size != 12 || pitchClasses.size < 2 ||
                pitchClasses.any { it !in 0..11 } || chroma.any { !it.isFinite() || it < 0f }
            ) return false
            val peak = chroma.maxOrNull() ?: return false
            if (peak <= 0f) return false
            val required = maxOf(2, (pitchClasses.size * 3 + 3) / 4)
            val present = pitchClasses.count { chroma[it] >= peak * 0.30f }
            return present >= required && ChordRecognizer.score(chroma, pitchClasses) >= 0.60f
        }
    }
}

enum class TrainerTransition { ESTABLISHED, SWITCHED }

/** Counts transitions only after the first chord has been established. */
class TrainerTransitionGate {
    private val attempts = AttemptGate()
    private var previousPitchClasses: Set<Int>? = null

    fun begin(notBefore: Double) {
        attempts.begin(notBefore)
        previousPitchClasses = null
    }

    fun invalidate() {
        attempts.invalidate()
        previousPitchClasses = null
    }

    fun evaluate(
        sessionId: Long, attackId: Long?, attackTime: Double?,
        captureTime: Double, discontinuity: Boolean,
        chroma: List<Float>?, target: Set<Int>
    ): TrainerTransition? {
        if (!attempts.canEvaluate(sessionId, attackId, attackTime, captureTime, discontinuity) ||
            attackId == null || chroma == null || !AttemptGate.hasChordEvidence(chroma, target)
        ) return null
        val previous = previousPitchClasses
        if (previous != null && previous != target &&
            ChordRecognizer.score(chroma, target) - ChordRecognizer.score(chroma, previous) < 0.08f
        ) return null
        val result = if (previous == null) TrainerTransition.ESTABLISHED else TrainerTransition.SWITCHED
        previousPitchClasses = target
        attempts.consume(attackId)
        return result
    }

    companion object {
        fun recordKey(chords: List<String>): String {
            val names = if (chords.size == 2) chords.sorted() else chords
            return (if (names.size == 2) "pair:" else "sequence:") + names.joinToString("|")
        }
    }
}
