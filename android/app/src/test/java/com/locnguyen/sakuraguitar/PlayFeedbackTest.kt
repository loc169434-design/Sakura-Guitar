package com.locnguyen.sakuraguitar

import com.locnguyen.sakuraguitar.core.audio.StrumDirection
import com.locnguyen.sakuraguitar.core.model.GuitarLesson
import com.locnguyen.sakuraguitar.core.model.GuitarNote
import com.locnguyen.sakuraguitar.core.model.TabEvent
import com.locnguyen.sakuraguitar.core.progression.*
import com.locnguyen.sakuraguitar.feature.playalong.PlayAlongIntent
import com.locnguyen.sakuraguitar.feature.playalong.PlayAlongViewModel
import org.junit.Assert.*
import org.junit.Test

class PlayFeedbackTest {
    private fun lesson(vararg ticks: Int) = GuitarLesson(
        "test", "Test", "", "", "", 60, 32, listOf(4, 4),
        listOf(40, 45, 50, 55, 59, 64),
        ticks.map { TabEvent(it, 2, listOf(GuitarNote(1, 0))) }
    )

    private fun scorer(vararg ticks: Int) = PlayAlongScorer(PlayTrack(lesson(*ticks)))

    @Test fun inclusiveWindowsAndAsymmetricNearMiss() {
        fun grade(ms: Int) = scorer(32).input(1.0 + ms / 1000.0, 64, true)?.grade
        for (ms in listOf(-79, 0, 79)) assertEquals(HitGrade.PERFECT, grade(ms))
        for (ms in listOf(-110, -80, 80, 120, 130)) assertEquals(HitGrade.GOOD, grade(ms))
        for (ms in listOf(-150, -111, 131, 250)) assertEquals(HitGrade.NEAR_MISS, grade(ms))
        assertNull(grade(-151))
        assertNull(grade(251))
    }

    @Test fun fastRepetitionMatchesNearestValidPitchAndConsumesOneTarget() {
        val s = scorer(0, 5, 10)
        assertNull(s.input(0.15625, 65, true))
        assertNull(s.input(0.15625, 64, false))
        assertEquals(listOf(1), s.input(0.15625, 64, true)?.hitNoteIds)
        assertEquals(1, s.results.size)
        assertEquals(HitGrade.PERFECT, s.results[1])
        val mixed = PlayAlongScorer(PlayTrack(lesson(0, 5).copy(events = listOf(
            TabEvent(0, 2, listOf(GuitarNote(1, 0))), TabEvent(5, 2, listOf(GuitarNote(1, 1)))
        ))))
        assertEquals(listOf(0), mixed.input(0.15625, 64, true)?.hitNoteIds)
    }

    @Test fun delayedEvidenceAndSilence() {
        val s = scorer(0, 32)
        val gate = AttemptGate().also { it.begin(0.0) }
        assertTrue(gate.canEvaluate(1, 7, 0.20, 0.49, false))
        assertTrue(s.advance(0.49 - AttemptGate.MAXIMUM_EVIDENCE_DELAY).isEmpty())
        assertEquals(HitGrade.NEAR_MISS, s.input(0.20, 64, true)?.grade)
        gate.consume(7)
        assertFalse(gate.canEvaluate(1, 7, 0.20, 0.49, false))
        assertTrue(s.advance(1.25).isEmpty())
        assertEquals(1, s.advance(1.251).size)
        assertTrue(s.isFinished)
        assertEquals(1, s.summary().miss)
        assertNull(s.summary().smoothness)
        s.reset()
        assertTrue(s.results.isEmpty())
        s.advance(4.0)
        assertEquals(2, s.summary().focusBars.single().count)
        assertNull(s.summary().smoothness)
    }

    @Test fun octavePairRequiresWrittenMidiAndDominantChromaTogether() {
        val octave = TabEvent(0, 32, listOf(GuitarNote(6, 0), GuitarNote(1, 0)))
        val s = PlayAlongScorer(PlayTrack(lesson().copy(events = listOf(octave))), capoFret = 2)
        val bins = List(12) { if (it == 6) 1f else 0f }
        assertNull(s.input(0.0, 42, true))
        assertNull(s.input(0.0, null, true, bins))
        assertNull(s.input(0.0, 54, true, bins))
        assertNull(s.input(0.0, 42, true, bins.reversed()))
        assertEquals(2, s.input(0.0, 42, true, bins)?.hitNoteIds?.size)
        assertEquals(1, s.summary().total)
    }

    @Test fun oneStrumPerChordForHitsMissesDirectionsAndCapo() {
        val chord = listOf(GuitarNote(1, 0), GuitarNote(2, 0), GuitarNote(3, 0))
        val track = PlayTrack(lesson().copy(events = listOf(0, 32, 64).map {
            TabEvent(it, 4, chord, "Em", "d")
        }))
        val s = PlayAlongScorer(track, capoFret = 2)
        val chroma = List(12) { if (it in setOf(6, 1, 9)) 1f else 0f }
        assertNull(s.input(0.0, 66, true))
        assertEquals(3, s.input(0.15, null, true, chroma, StrumDirection.UP)?.hitNoteIds?.size)
        s.input(1.0, null, true, chroma)
        s.advance(3.0)
        val result = s.summary()
        assertEquals(9, s.results.size)
        assertEquals(3, result.total)
        assertEquals(1, result.perfect)
        assertEquals(1, result.nearMiss)
        assertEquals(1, result.miss)
        assertEquals(1, result.checkedStrumDirections)
        assertEquals(0, result.matchedStrumDirections)
        assertEquals(1.7 / 3, result.accuracy, 1e-8)
    }

    @Test fun syncopationIsNotUnevenAndOppositeErrorsDoNotCancel() {
        fun play(offsets: List<Double?>): PlayAlongResult {
            val s = scorer(0, 16, 64, 96, 112)
            s.track.notes.zip(offsets).forEach { (note, offset) ->
                if (offset != null) s.input(note.beat + offset, 64, true)
            }
            s.advance(6.0)
            return s.summary()
        }
        val smooth = play(List(5) { 0.14 })
        assertEquals(100, smooth.smoothness)
        assertEquals(PracticeIssue.LATE, smooth.focusBars.single().issue)
        assertEquals(80, play(listOf(0.0, 0.0, null, 0.0, 0.0)).smoothness)
        assertEquals(0, play(listOf(0.1, -0.1, 0.1, -0.1, 0.1)).smoothness)
    }

    @Test fun waitDemoPauseAndSpeedChangeDoNotInventTiming() {
        val s = scorer(0, 32, 64)
        s.waitMode = true
        s.track.notes.forEach { s.input(it.beat, 64, true) }
        assertNull(s.summary().smoothness)
        assertTrue(s.summary().focusBars.isEmpty())
        assertEquals(3, s.summary().waitHits)
        assertEquals(0, s.summary().perfect)
        s.reset()
        s.waitMode = false
        s.track.notes.forEach { s.demoInput(it, it.beat) }
        assertFalse(s.summary().isScored)
        assertEquals(0, s.summary().total)
        s.reset()
        s.input(0.0, 64, true)
        s.breakTimingSequence()
        s.input(1.0, 64, true)
        s.speed = 0.5
        s.input(4.0, 64, true)
        assertNull(s.summary().smoothness)
        assertEquals(3, s.summary().perfect)
    }

    @Test fun guidedPhrasesKeepOriginalBarsAndOnlyAcceptedTakes() {
        val vm = PlayAlongViewModel(lesson(0, 32, 256, 288), emptyList(), false, true)
        fun take(offset: Double): PlayAlongResult {
            val state = vm.uiState.value
            val s = PlayAlongScorer(state.activeTrack, barOffset = state.activeBarOffset)
            s.track.notes.forEach { s.input(it.beat + offset, 64, true) }
            s.advance(10.0)
            return s.summary()
        }
        assertTrue(vm.handlePhraseOrLoopCompletion(take(0.4)))
        assertEquals(0, vm.uiState.value.guidedPhraseIndex)
        assertTrue(vm.handlePhraseOrLoopCompletion(take(0.0)))
        val last = take(-0.10)
        assertFalse(vm.handlePhraseOrLoopCompletion(last))
        val result = vm.overallResult(last)
        assertEquals(4, result.total)
        assertEquals(3, result.focusBars.single().bar)
        assertEquals(PracticeIssue.EARLY, result.focusBars.single().issue)
        vm.handleIntent(PlayAlongIntent.ToggleDemoAutoPlay)
        assertEquals(0, vm.uiState.value.guidedPhraseIndex)
        assertEquals(2, vm.overallResult(last).total)
    }

    @Test fun focusPrioritizesMostRepeatedProblemsAndLimitsToThree() {
        val s = scorer(0, 128, 256, 384, 416, 448)
        s.advance(20.0)
        assertEquals(listOf(4, 1, 2), s.summary().focusBars.map { it.bar })
    }
}
