package com.locnguyen.sakuraguitar

import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.GuitarLesson
import com.locnguyen.sakuraguitar.core.model.GuitarNote
import com.locnguyen.sakuraguitar.core.model.TabEvent
import com.locnguyen.sakuraguitar.core.model.TabTechnique
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TabTechniqueTest {
    @Test fun sharedFixture() {
        val relative = "shared/fixtures/phase26/tab-techniques-v3.json"
        val file = listOf(File(relative), File("../$relative"), File("../../$relative"))
            .firstOrNull { it.isFile } ?: error("Missing TAB fixture")
        val json = file.readText()
        val lesson = Curriculum.loadFromJson(json).lessons.single()
        assertTrue(lesson.isValid)
        assertEquals(TabTechnique.values().toSet(), lesson.events.flatMap { it.notes }.mapNotNull { it.technique }.toSet())
        assertTrue(lesson.events[5].notes.single().isMuted)
        assertFalse(lesson.events[6].notes.single().isMuted)
        assertEquals("p", lesson.events[6].notes.single().pluck)
        val unknown = Curriculum.loadFromJson(json.replace("hammerOn", "unknown"))
        assertEquals(listOf("tab-techniques"), unknown.invalidLessonIds)
    }

    @Test fun validationAndLongScores() {
        fun event(tick: Int, fret: Int, technique: TabTechnique? = null) =
            TabEvent(tick, 240, listOf(GuitarNote(1, fret, technique = technique)))
        fun lesson(events: List<TabEvent>, version: Int = 3) = GuitarLesson(
            id = "test", title = "Test", track = "Fingerstyle", detail = "", coaching = "",
            tempo = 80, ticksPerBeat = 480, meter = listOf(4, 4),
            tuningMidiByStringFromSixToOne = listOf(40, 45, 50, 55, 59, 64),
            events = events, schemaVersion = version
        )
        assertFalse(lesson(listOf(event(0, 5, TabTechnique.HAMMER_ON))).isValid)
        assertFalse(lesson(listOf(event(0, 5), event(240, 3, TabTechnique.HAMMER_ON))).isValid)
        assertFalse(lesson(listOf(event(0, 5), event(240, 7, TabTechnique.PULL_OFF))).isValid)
        assertFalse(lesson(listOf(event(0, 5), event(240, 7, TabTechnique.HAMMER_ON)), 2).isValid)
        val events = (0 until 1600).map { event(it * 240, 0) }
        val longLesson = lesson(events)
        assertTrue(longLesson.isValid)
        assertEquals(200, longLesson.barCount)
        assertEquals(8, longLesson.eventsInBar(199).size)
        assertFalse(lesson(events + event(1600 * 240, 0)).isValid)
    }
}
