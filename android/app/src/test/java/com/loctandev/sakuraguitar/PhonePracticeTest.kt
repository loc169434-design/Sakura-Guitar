package com.loctandev.sakuraguitar

import com.loctandev.sakuraguitar.core.audio.*
import com.loctandev.sakuraguitar.core.model.*
import com.loctandev.sakuraguitar.core.progression.*
import com.loctandev.sakuraguitar.feature.tuner.TunerIntent
import com.loctandev.sakuraguitar.feature.tuner.TunerViewModel
import org.junit.Assert.*
import org.junit.Test
import java.io.File

class PhonePracticeTest {
    @Test fun translationsKeepProgressAndNotes() {
        val assets = File("src/main/assets")
        val base = File(assets, "guitar-curriculum.json").readText()
        val vi = Curriculum.loadFromJson(base)
        val en = Curriculum.loadFromJson(base, File(assets, "guitar-curriculum-en.json").readText())
        assertEquals(65, en.lessons.size)
        assertTrue(en.invalidLessonIds.isEmpty())
        assertEquals(vi.lessons.map { it.id }, en.lessons.map { it.id })
        assertEquals(vi.lessons.map { it.events }, en.lessons.map { it.events })
        assertEquals(vi.chords.map { it.frets }, en.chords.map { it.frets })
        assertEquals(CourseProgression.allSubLessons(vi).map { it.id }, CourseProgression.allSubLessons(en).map { it.id })
        assertEquals("Six Open Strings", en.lesson("open-strings-01")?.title)
        assertEquals(0, WarmupEngine.dailyReviewOverview(vi, emptySet(), emptyMap(), emptyMap(), 1).dueCount)
    }

    @Test fun tunerDoesNotPoolDifferentStrings() {
        val tuner = TunerViewModel()
        fun play(string: Int) {
            val frequency = Pitch.frequency(GuitarTuning.STANDARD.midi(string), 440)
            tuner.handleIntent(TunerIntent.OnPitchReading(PitchReading(frequency, 1.0)))
        }
        repeat(4) { play(6) }
        play(5)
        assertTrue(tuner.uiState.value.tunedStrings.isEmpty())
        repeat(4) { play(5) }
        assertEquals(setOf(5), tuner.uiState.value.tunedStrings)
        tuner.handleIntent(TunerIntent.SyncExternalConfig(GuitarInstrument.ACOUSTIC, 445))
        assertTrue(tuner.uiState.value.tunedStrings.isEmpty())
        assertFalse(tuner.uiState.value.isSignalPresent)
    }

    @Test fun sixPatternsAndSpiderStayOnSampleClock() {
        assertEquals(7, PracticePattern.entries.size)
        for (pattern in PracticePattern.entries) {
            val clock = pattern.clock(120)
            assertEquals(clock.frames, clock.start(clock.steps))
            for (i in 0 until clock.steps) {
                assertEquals(i, clock.stepAt(clock.start(i).toLong() + clock.frames * 100L))
            }
            val audio = RhythmPractice.render(pattern, 120, 2, 445, GuitarInstrument.ACOUSTIC, GuitarTuning.DROP_D)
            assertEquals(clock.frames, audio.size)
            assertTrue(audio.any { it != 0f } && audio.all { it.isFinite() })
        }
        assertEquals(88_200, PracticePattern.BOLERO.clock(120).frames)
        assertEquals(66_150, PracticePattern.WALTZ.clock(120).frames)
    }
}
