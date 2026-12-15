package com.locnguyen.sakuraguitar

import com.locnguyen.sakuraguitar.core.audio.AcousticSampleBank
import com.locnguyen.sakuraguitar.core.audio.ChordRecognizer
import com.locnguyen.sakuraguitar.core.audio.GuitarTuning
import com.locnguyen.sakuraguitar.core.audio.PitchDetector
import com.locnguyen.sakuraguitar.core.audio.PracticeSound
import com.locnguyen.sakuraguitar.core.model.Curriculum
import com.locnguyen.sakuraguitar.core.model.GuitarInstrument
import com.locnguyen.sakuraguitar.core.model.Hand3DPoseEngine
import com.locnguyen.sakuraguitar.core.model.Pitch
import com.locnguyen.sakuraguitar.core.progression.CourseProgression
import com.locnguyen.sakuraguitar.core.progression.GrayscalePageRaster
import com.locnguyen.sakuraguitar.core.progression.HeartsState
import com.locnguyen.sakuraguitar.core.progression.HitGrade
import com.locnguyen.sakuraguitar.core.progression.LessonArtwork
import com.locnguyen.sakuraguitar.core.progression.OmrScanMode
import com.locnguyen.sakuraguitar.core.progression.PlacementModel
import com.locnguyen.sakuraguitar.core.progression.PlayAlongScorer
import com.locnguyen.sakuraguitar.core.progression.PlayTrack
import com.locnguyen.sakuraguitar.core.progression.ReviewModel
import com.locnguyen.sakuraguitar.core.progression.StarProgressStore
import com.locnguyen.sakuraguitar.core.progression.TabOmrScanner
import com.locnguyen.sakuraguitar.core.progression.WarmupEngine
import com.locnguyen.sakuraguitar.core.progression.WarmupItemStats
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.BeforeClass
import org.junit.Test
import java.io.File
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin

class CoreParityTest {

    companion object {
        private lateinit var assetsDir: File
        private lateinit var curriculum: Curriculum
        private lateinit var sampleBank: AcousticSampleBank

        @JvmStatic
        @BeforeClass
        fun setUpClass() {
            val candidates = listOf(
                File("src/main/assets"),
                File("app/src/main/assets"),
                File("android/app/src/main/assets")
            )
            assetsDir = candidates.firstOrNull { File(it, "guitar-curriculum.json").exists() }
                ?: error("Could not locate synced Android assets directory from ${File(".").absolutePath}")

            val curriculumJson = File(assetsDir, "guitar-curriculum.json").readText(Charsets.UTF_8)
            curriculum = Curriculum.loadFromJson(curriculumJson)
            sampleBank = AcousticSampleBank.loadFromFile(File(assetsDir, "acoustic-guitar-bank.bin"))
            AcousticSampleBank.installShared(sampleBank)
        }
    }

    @Test
    fun curriculum_loadFromSyncedJson_parsesAll29SongsChordsUnitsAndPortraits() {
        assertEquals(2, curriculum.schemaVersion)
        assertTrue("Expected zero invalid lessons, got ${curriculum.invalidLessonIds}", curriculum.invalidLessonIds.isEmpty())
        assertEquals(18, curriculum.chords.size)
        assertTrue("Expected >= 62 lessons, got ${curriculum.lessons.size}", curriculum.lessons.size >= 62)
        assertEquals(7, curriculum.units.size)
        assertEquals(18, curriculum.theory.size)
        assertEquals(15, curriculum.drills.size)
        assertEquals(12, curriculum.stages.size)

        // Verify Tết Tây, Tết Việt, and Dân ca songs are all loaded and valid
        val mustHaveIds = listOf(
            "song-radetzky-new-year",
            "song-handel-fireworks",
            "song-auld-lang-syne",
            "strum-newyear-countdown",
            "strum-tet-festival",
            "song-tet-hoi-xuan",
            "song-beo-dat-may-troi",
            "song-trong-com"
        )
        for (id in mustHaveIds) {
            val lesson = curriculum.lesson(id)
            assertNotNull("Expected lesson $id in synced curriculum", lesson)
            assertTrue("Lesson $id must pass validity checks", lesson!!.isValid)
        }

        val creditedSongs = curriculum.lessons.filter { it.credit != null }
        assertEquals("Expected 29 credited public-domain songs", 29, creditedSongs.size)

        val composersDir = File(assetsDir, "composers")
        for (assetName in LessonArtwork.ALL_COMPOSER_ASSETS) {
            val jpgFile = File(composersDir, "$assetName.jpg")
            assertTrue("Missing synced portrait ${jpgFile.path}", jpgFile.exists() && jpgFile.length() > 10_000L)
        }
    }

    @Test
    fun acousticSampleBank_loadFromSyncedBin_parses40ZonesAndRendersStudioAudio() {
        assertEquals(40, sampleBank.zoneCount)
        assertTrue(sampleBank.acousticZoneCount > 0)
        assertTrue(sampleBank.classicalZoneCount > 0)
        assertTrue(sampleBank.squeakZoneCount > 0)

        val acousticNote = sampleBank.renderNote(
            midi = 60,
            reference = 440,
            length = 0.8,
            instrument = GuitarInstrument.ACOUSTIC
        )
        assertNotNull(acousticNote)
        assertTrue(acousticNote!!.size > 30_000)
        assertTrue(acousticNote.any { abs(it) > 0.05f })

        val classicalNote = sampleBank.renderNote(
            midi = 64,
            reference = 440,
            length = 0.8,
            instrument = GuitarInstrument.CLASSICAL
        )
        assertNotNull(classicalNote)
        assertTrue(classicalNote!!.any { abs(it) > 0.05f })

        val cChord = curriculum.chord("C")!!
        val gChord = curriculum.chord("G")!!
        val squeak = sampleBank.renderFretSqueak(
            fromFrets = cChord.frets,
            toFrets = gChord.frets,
            instrument = GuitarInstrument.ACOUSTIC,
            seed = 1
        )
        assertTrue("Expected non-empty wound-string fret slide squeak", squeak.isNotEmpty())
        assertTrue(squeak.any { abs(it) > 0.02f })
    }

    @Test
    fun pitchDetector_yinOnStandardGuitarFrequencies_estimatesAccurately() {
        val sampleRate = 14_700.0
        val frames = 2_048

        for (stringNum in 1..6) {
            val targetMidi = GuitarTuning.STANDARD.midiForString(stringNum)
            val targetHz = Pitch.frequency(targetMidi, reference = 440)
            val signal = FloatArray(frames) { i ->
                val t = i.toDouble() / sampleRate
                (0.55 * sin(2.0 * PI * targetHz * t) +
                    0.22 * sin(2.0 * PI * targetHz * 2.0 * t) +
                    0.10 * sin(2.0 * PI * targetHz * 3.0 * t)).toFloat()
            }

            val reading = PitchDetector.estimate(signal, sampleRate)
            assertNotNull("Expected YIN pitch reading for string $stringNum ($targetHz Hz)", reading)
            val centsError = abs(Pitch.cents(reading!!.frequency, from = targetHz))
            assertTrue(
                "Expected < 5 cents error for string $stringNum, got $centsError cents (${reading.frequency} Hz vs $targetHz Hz)",
                centsError < 5.0
            )
            assertEquals(stringNum, GuitarTuning.STANDARD.nearestString(reading.frequency, 440))
        }

        val silence = FloatArray(frames)
        assertEquals(null, PitchDetector.estimate(silence, sampleRate))
    }

    @Test
    fun chordRecognizer_twelveBinChromaAndStroke_recognizesChordsAndStrumDirection() {
        val chordNames = listOf("Em", "Am", "C", "G", "D")
        for (name in chordNames) {
            val shape = curriculum.chord(name)!!
            val audio = PracticeSound.chord(
                frets = shape.frets,
                stroke = "d",
                length = 0.75,
                instrument = GuitarInstrument.ACOUSTIC,
                sampleBank = sampleBank
            )
            val chroma = ChordRecognizer.analyze(audio, PracticeSound.SAMPLE_RATE)
            assertNotNull("Expected valid 12-bin chroma for $name", chroma)
            assertEquals(12, chroma!!.bins.size)

            val targetPcs = ChordRecognizer.pitchClasses(shape.frets)
            val match = ChordRecognizer.matches(chroma.bins, targetPcs, threshold = 0.48f)
            assertTrue(
                "Expected synthesized $name to match its pitch classes (score=${match.score})",
                match.matched
            )
        }

        // Verify downstroke vs upstroke spectral tilt detection on controlled two-window strums
        val sr = 16_000.0
        val subLen = (sr * 0.028).toInt()
        val downWaveform = FloatArray(subLen * 3) { i ->
            val t = i.toDouble() / sr
            val freq = if (i < subLen) 110.0 else 660.0
            (0.5 * sin(2.0 * PI * freq * t)).toFloat()
        }
        val upWaveform = FloatArray(subLen * 3) { i ->
            val t = i.toDouble() / sr
            val freq = if (i < subLen) 660.0 else 110.0
            (0.5 * sin(2.0 * PI * freq * t)).toFloat()
        }
        assertEquals("d", ChordRecognizer.detectStroke(downWaveform, onset = 0, sampleRate = sr))
        assertEquals("u", ChordRecognizer.detectStroke(upWaveform, onset = 0, sampleRate = sr))
    }

    @Test
    fun hand3DPoseEngine_anchorFingersAndVirtualCapo_computesExactParity() {
        val cShape = curriculum.chord("C")!!
        val amShape = curriculum.chord("Am")!!
        val anchors = Hand3DPoseEngine.anchorFingers(from = cShape, to = amShape)
        assertTrue(anchors.any { it.finger == 1 && it.string == 2 && it.fromFret == 1 })
        val coaching = Hand3DPoseEngine.anchorCoachingText(from = cShape, to = amShape)
        assertEquals("Ngón trụ: Giữ nguyên Ngón 1 (D2·P1) & Ngón 2 (D4·P2)", coaching)

        val fBarre = curriculum.chord("F·chặn")!!
        val fPose = Hand3DPoseEngine.poseForChord(fBarre)
        assertTrue(fPose.steps.first().isBarre)
        assertEquals(1..6, fPose.steps.first().barreRange)

        assertEquals("D", Hand3DPoseEngine.transposedChordName("C", capoFret = 2))
        assertEquals("Bm", Hand3DPoseEngine.transposedChordName("Am", capoFret = 2))
        assertEquals("G", Hand3DPoseEngine.transposedChordName("F·chặn", capoFret = 2))
        assertEquals(
            listOf(null, 5, 4, 2, 3, 2),
            Hand3DPoseEngine.transposedFrets(cShape.frets, capoFret = 2)
        )
        assertEquals(
            setOf(2, 6, 9), // D, F#, A
            Hand3DPoseEngine.transposedPitchClasses(setOf(0, 4, 7), capoFret = 2)
        )
    }

    @Test
    fun courseProgressionStarsHeartsAndScorer_handleCapoAndLifecycleCleanly() {
        val allSubs = CourseProgression.allSubLessons(curriculum)
        assertTrue("Expected >= 38 sub-lessons across 7 units, got ${allSubs.size}", allSubs.size >= 38)
        assertTrue(allSubs.any { it.title.contains("Tết Tây") })
        assertTrue(allSubs.any { it.title.contains("Countdown") })

        var stars = StarProgressStore()
        val firstSubId = allSubs.first().id
        stars = stars.recordResult(firstSubId, accuracy = 0.94)
        assertEquals(3, stars.starsFor(firstSubId))
        val decodedStars = StarProgressStore.load(stars.encoded())
        assertEquals(3, decodedStars.starsFor(firstSubId))

        var hearts = HeartsState()
        val t0 = 1_000_000.0
        val (afterMistake, ok) = hearts.consumeHeart(t0)
        assertTrue(ok)
        assertEquals(4, afterMistake.hearts)
        val regenerated = afterMistake.refreshed(t0 + HeartsState.REGEN_INTERVAL_SECONDS + 5.0)
        assertEquals(5, regenerated.hearts)

        hearts = afterMistake.activatePro("year")
        assertTrue(hearts.isSubscriber)
        assertEquals(5, hearts.consumeHeart(t0).first.hearts)

        // PlayAlongScorer with Virtual Capo = 2
        val lesson = curriculum.lesson("open-strings-01")!!
        val track = PlayTrack.fromLesson(lesson)
        val scorer = PlayAlongScorer(track = track, capoFret = 2)
        val firstNote = track.notes.first()
        val hit = scorer.input(
            time = scorer.songTimeForBeat(firstNote.beat),
            midi = firstNote.midi + 2,
            isOnset = true
        )
        assertNotNull(hit)
        assertEquals(HitGrade.PERFECT, hit!!.grade)
    }

    @Test
    fun warmupWeakSpotRadarAiModelsAndOmr_matchGoldenChecksAndScanTab() {
        val placementModel = PlacementModel.loadFromJson(
            File(assetsDir, "placement-model.json").readText(Charsets.UTF_8)
        )
        assertTrue(placementModel.checks.isNotEmpty())
        for (check in placementModel.checks) {
            val probs = placementModel.predictVector(check.features)
            assertEquals(check.probabilities.size, probs.size)
            for (i in probs.indices) {
                assertEquals(check.probabilities[i], probs[i], 1e-4)
            }
        }

        val reviewModel = ReviewModel.loadFromJson(
            File(assetsDir, "review-model.json").readText(Charsets.UTF_8)
        )
        assertTrue(reviewModel.checks.isNotEmpty())
        for (check in reviewModel.checks) {
            val prob = reviewModel.recallProbability(check.features)
            assertEquals(check.probability, prob, 1e-4)
        }

        val itemStats = mapOf(
            "chords-em-am" to WarmupItemStats(
                lastSeenDay = 10,
                attempts = 5,
                correct = 2,
                recentResults = listOf(true, false, false, true, false),
                responseTimesMs = listOf(2900, 3100, 2700, 2800, 3000)
            )
        )
        val skillMastery = mapOf("openChords" to 0.42, "strumming" to 0.78)
        val overview = WarmupEngine.dailyReviewOverview(
            curriculum = curriculum,
            completed = setOf("chords-em-am"),
            itemStats = itemStats,
            skillMastery = skillMastery,
            today = 12
        )
        assertTrue(overview.dueCount >= 1)
        assertEquals("Hợp âm mở", overview.weakestSkillLabel)

        val spots = WarmupEngine.weakSpots(
            curriculum = curriculum,
            itemStats = itemStats,
            skillMastery = skillMastery,
            limit = 3
        )
        assertFalse(spots.isEmpty())
        assertEquals("chords-em-am", spots.first().itemId)

        // Synthetic 6-line TAB raster test for offline TabOmrScanner
        val width = 480
        val height = 220
        val pixels = IntArray(width * height) { 250 }
        val topY = 46
        val spacing = 22
        for (line in 0 until 6) {
            val y = topY + line * spacing
            for (x in 30 until (width - 30)) {
                pixels[y * width + x] = 28
                pixels[(y + 1) * width + x] = 45
            }
        }
        // Stamp 4 fret digits ("1", "0", "3", "1") across string 1 & string 2
        val noteXs = listOf(100, 180, 260, 340)
        for ((idx, cx) in noteXs.withIndex()) {
            val cy = topY + (idx % 2) * spacing
            // Clear small white halo on line
            for (dy in -8..8) {
                for (dx in -6..6) {
                    pixels[(cy + dy) * width + (cx + dx)] = 250
                }
            }
            // Draw vertical '1' stem
            for (dy in -7..7) {
                pixels[(cy + dy) * width + cx] = 15
                pixels[(cy + dy) * width + (cx + 1)] = 15
            }
        }

        val raster = GrayscalePageRaster(width = width, height = height, pixels = pixels, wasInverted = false)
        val scanner = TabOmrScanner()
        val staffs = scanner.findLineGroups(raster, expectedLineCount = 6)
        assertEquals(1, staffs.size)
        val omrResult = scanner.scanRasters(listOf(raster), title = "Unit Test Tab", mode = OmrScanMode.TAB)
        assertEquals(4, omrResult.lesson.events.size)
        assertTrue(omrResult.lesson.isValid)
    }
}
