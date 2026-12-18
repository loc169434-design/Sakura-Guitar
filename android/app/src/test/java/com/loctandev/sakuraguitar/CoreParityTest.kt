package com.loctandev.sakuraguitar

import com.loctandev.sakuraguitar.core.audio.AcousticSampleBank
import com.loctandev.sakuraguitar.core.audio.ChordRecognizer
import com.loctandev.sakuraguitar.core.audio.GuitarTuning
import com.loctandev.sakuraguitar.core.audio.LiveTutorEngine
import com.loctandev.sakuraguitar.core.audio.PitchDetector
import com.loctandev.sakuraguitar.core.audio.PitchReading
import com.loctandev.sakuraguitar.core.audio.PracticeSound
import com.loctandev.sakuraguitar.core.audio.TutorMistakeKind
import com.loctandev.sakuraguitar.core.model.Curriculum
import com.loctandev.sakuraguitar.core.model.DifficultyTier
import com.loctandev.sakuraguitar.core.model.GuitarInstrument
import com.loctandev.sakuraguitar.core.model.Hand3DPoseEngine
import com.loctandev.sakuraguitar.core.model.Pitch
import com.loctandev.sakuraguitar.core.progression.AttemptGate
import com.loctandev.sakuraguitar.core.progression.BillingManager
import com.loctandev.sakuraguitar.core.progression.TrainerTransition
import com.loctandev.sakuraguitar.core.progression.TrainerTransitionGate
import com.loctandev.sakuraguitar.core.progression.CourseProgression
import com.loctandev.sakuraguitar.core.progression.EarTrainerEngine
import com.loctandev.sakuraguitar.core.progression.EarTrainingMode
import com.loctandev.sakuraguitar.core.progression.GrayscalePageRaster
import com.loctandev.sakuraguitar.core.progression.HeartsState
import com.loctandev.sakuraguitar.core.progression.HitGrade
import com.loctandev.sakuraguitar.core.progression.LessonArtwork
import com.loctandev.sakuraguitar.core.progression.OmrScanMode
import com.loctandev.sakuraguitar.core.progression.PlacementModel
import com.loctandev.sakuraguitar.core.progression.PlayAlongScorer
import com.loctandev.sakuraguitar.core.progression.PlayChordGroup
import com.loctandev.sakuraguitar.core.progression.PlayNote
import com.loctandev.sakuraguitar.core.progression.PlayTrack
import com.loctandev.sakuraguitar.core.progression.ProgramPlan
import com.loctandev.sakuraguitar.core.progression.ReviewModel
import com.loctandev.sakuraguitar.core.progression.SkillTracker
import com.loctandev.sakuraguitar.core.progression.StarProgressStore
import com.loctandev.sakuraguitar.core.progression.SubExercise
import com.loctandev.sakuraguitar.core.progression.TabOmrScanner
import com.loctandev.sakuraguitar.core.progression.TabScanQuotaStore
import com.loctandev.sakuraguitar.core.progression.WarmupEngine
import com.loctandev.sakuraguitar.core.progression.WarmupItemStats
import com.loctandev.sakuraguitar.gl3d.GuitarHandRigAsset
import com.loctandev.sakuraguitar.gl3d.Hand3DBiomechanicalTransition
import com.loctandev.sakuraguitar.gl3d.resolveRigBonePose
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.BeforeClass
import org.junit.Test
import java.io.File
import java.time.LocalDate
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.pow
import kotlin.math.sin
import kotlin.math.sqrt

class CoreParityTest {

    companion object {
        private const val QUAT_NORM_TOLERANCE = 1e-3f
        private const val ENDPOINT_ANGLE_TOLERANCE_DEG = 0.05f
        private const val ENDPOINT_POS_TOLERANCE = 1e-4f
        private const val MAX_CONSECUTIVE_FRAME_STEP_DEG = 25.0f
        private const val TRAJECTORY_SAMPLE_INTERVALS = 25

        private lateinit var assetsDir: File
        private lateinit var curriculum: Curriculum
        private lateinit var sampleBank: AcousticSampleBank
        private lateinit var handRig: GuitarHandRigAsset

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
            handRig = File(assetsDir, "guitar-hand-rig.json").inputStream().use { stream ->
                GuitarHandRigAsset.loadFromStream(stream)
            }
        }
    }

    @Test
    fun playAlong_everyLessonCountsEachPlayableEventOnce() {
        for (lesson in curriculum.lessons) {
            val track = PlayTrack(lesson)
            val scorer = PlayAlongScorer(track)
            val targets = lesson.events.count { event -> event.notes.any { !it.isMuted } }
            scorer.advance(Double.MAX_VALUE)
            assertEquals(lesson.title, targets, scorer.summary().miss)
            scorer.reset()
            for (note in track.notes) {
                if (note.id in scorer.results) continue
                val bins = note.chordId?.let { id ->
                    List(12) { if (it in track.chords.getValue(id).pitchClasses) 1f else 0f }
                }
                val hit = scorer.input(scorer.songTimeForBeat(note.beat), note.midi, true, bins)
                assertEquals("${lesson.title} at ${note.beat}", HitGrade.PERFECT, hit?.grade)
            }
            assertEquals(lesson.title, targets, scorer.summary().perfect)
        }
    }

    @Test
    fun curriculum_loadFromSyncedJson_parsesSongsChordsUnitsAndPortraits() {
        assertEquals(2, curriculum.schemaVersion)
        assertTrue("Expected zero invalid lessons, got ${curriculum.invalidLessonIds}", curriculum.invalidLessonIds.isEmpty())
        assertEquals(18, curriculum.chords.size)
        assertTrue("Expected >= 62 lessons, got ${curriculum.lessons.size}", curriculum.lessons.size >= 62)
        assertEquals(7, curriculum.units.size)
        assertEquals(21, curriculum.theory.size)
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
        assertEquals(29, creditedSongs.count { it.credit?.license != "original" })
        assertEquals(setOf("melody-first-light", "melody-quiet-river", "melody-evening-star"),
            creditedSongs.filter { it.credit?.license == "original" }.map { it.id }.toSet())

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
        assertEquals(com.loctandev.sakuraguitar.ui.localized(
            "Ngón trụ: Giữ nguyên Ngón 1 (D2·P1) & Ngón 2 (D4·P2)",
            "Anchor fingers: Hold Finger 1 (S2·F1) & Finger 2 (S4·F2)"
        ), coaching)

        val fBarre = curriculum.chord("F·chặn")!!
        val fPose = Hand3DPoseEngine.poseForChord(fBarre)
        assertTrue(fPose.steps.first().isBarre)
        assertEquals(1..6, fPose.steps.first().barreRange)

        assertEquals("D", Hand3DPoseEngine.transposedChordName("C", capoFret = 2))
        assertEquals("Bm", Hand3DPoseEngine.transposedChordName("Am", capoFret = 2))
        assertEquals("G", Hand3DPoseEngine.transposedChordName("F·chặn", capoFret = 2))
        assertEquals("A/C#", Hand3DPoseEngine.transposedChordName("G/B", capoFret = 2))
        assertEquals("A7/C#", Hand3DPoseEngine.transposedChordName("G7/B", capoFret = 2))
        assertEquals("D6/9", Hand3DPoseEngine.transposedChordName("C6/9", capoFret = 2))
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
        assertTrue(allSubs.any { it.title.contains("Tết Tây") || it.title.contains("New Year") })
        assertTrue(allSubs.any { it.title.contains("Countdown", ignoreCase = true) })

        var stars = StarProgressStore()
        val firstSubId = allSubs.first().id
        stars = stars.recordResult(firstSubId, accuracy = 0.94)
        assertEquals(3, stars.starsFor(firstSubId))
        val decodedStars = StarProgressStore.load(stars.encoded())
        assertEquals(3, decodedStars.starsFor(firstSubId))

        var hearts = HeartsState()
        assertEquals(1_800.0, HeartsState.REGEN_INTERVAL_SECONDS, 1e-6)
        val t0 = 1_000_000.0
        val (afterMistake, ok) = hearts.consumeHeart(t0)
        assertTrue(ok)
        assertEquals(4, afterMistake.hearts)
        val regenerated = afterMistake.refreshed(t0 + 1_800.0 + 5.0)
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

    @Test
    fun warmupStarterFallback_onFreshInstall_servesBeginnerPromptsWithoutCompletedLessons() {
        val reviewModel = ReviewModel.loadFromJson(
            File(assetsDir, "review-model.json").readText(Charsets.UTF_8)
        )
        assertFalse(WarmupEngine.hasReviewMaterial(emptySet(), SkillTracker()))

        val candidates = WarmupEngine.rankedCandidatesWithStarterFallback(
            completedIds = emptySet(),
            tracker = SkillTracker(),
            statsByItem = emptyMap(),
            userBias = 0.0,
            currentDay = 1,
            curriculum = curriculum,
            model = reviewModel
        )
        assertTrue("Expected starter fallback candidates on fresh install", candidates.isNotEmpty())
        assertTrue(
            candidates.all { it.itemId in WarmupEngine.STARTER_FALLBACK_ITEM_IDS }
        )

        var lastKey: String? = null
        var lastPair: Pair<String, String>? = null
        for (step in 1..4) {
            val prompt = WarmupEngine.nextPrompt(
                candidates = candidates,
                curriculum = curriculum,
                avoidingPromptKey = lastKey,
                avoidingItemSkill = lastPair
            )
            assertNotNull("Expected non-null starter warmup prompt at step $step", prompt)
            lastKey = prompt!!.promptKey
            lastPair = prompt.itemId to prompt.skill
        }
    }

    @Test
    fun courseProgression_dayOneOpenStringsAndAllFolkSongs_preservedAcrossSubLessons() {
        val dayOne = CourseProgression.subLesson("sub-notes-1", curriculum)
        assertNotNull("Expected sub-notes-1 in CourseProgression", dayOne)
        val hand3dStep = dayOne!!.exercises.filterIsInstance<SubExercise.Hand3D>().firstOrNull()
        assertNotNull(hand3dStep)
        assertTrue(
            "Day-1 sub-notes-1 Hand3D step must be open-string only (no chords), got ${hand3dStep!!.chordNames}",
            hand3dStep.chordNames.isEmpty()
        )
        val reviewStep = dayOne.exercises.filterIsInstance<SubExercise.SpacedReview>().firstOrNull()
        assertNotNull(reviewStep)
        assertEquals(listOf("q-string-names", "open-strings-01"), reviewStep!!.reviewItemIDs)

        val songsUnit = curriculum.units.first { it.id == "songs" }
        val songSubLessons = CourseProgression.subLessons(songsUnit, curriculum)
        assertEquals(11, songSubLessons.size)

        val practicedLessonIds = songSubLessons
            .flatMap { it.exercises }
            .filterIsInstance<SubExercise.Practice>()
            .map { it.lessonID }
            .toSet()

        assertTrue(
            "Folk song song-beo-dat-may-troi must be preserved in songs sub-lessons",
            practicedLessonIds.contains("song-beo-dat-may-troi")
        )
        assertTrue(
            "Folk song song-trong-com must be preserved in songs sub-lessons",
            practicedLessonIds.contains("song-trong-com")
        )
        for (songId in songsUnit.items) {
            if (curriculum.lesson(songId) != null) {
                assertTrue(
                    "Expected song $songId from songs unit to appear in a Practice step",
                    practicedLessonIds.contains(songId)
                )
            }
        }
    }

    @Test
    fun chordPhotos_allCurriculumChordsAndAm7_resolveToSyncedAssets() {
        val chordPhotosDir = File(assetsDir, "chord_photos")
        assertTrue("Missing assets/chord_photos directory", chordPhotosDir.isDirectory)

        val allExpectedNames = curriculum.chords.map { it.name } + listOf("Am7")
        for (chordName in allExpectedNames) {
            val slug = Hand3DPoseEngine.chordPhotoSlug(chordName)
            assertNotNull("Expected non-null chordPhotoSlug for $chordName", slug)
            val photoFile = File(chordPhotosDir, "$slug.jpg")
            assertTrue(
                "Missing or empty chord photo asset ${photoFile.path} for $chordName",
                photoFile.exists() && photoFile.length() > 5_000L
            )
        }
        assertEquals("f_barre", Hand3DPoseEngine.chordPhotoSlug("F chặn"))
        assertEquals("fsharp_m", Hand3DPoseEngine.chordPhotoSlug("f#m"))
        assertNull(Hand3DPoseEngine.chordPhotoSlug(null))
        assertNull(Hand3DPoseEngine.chordPhotoSlug(""))
    }

    @Test
    fun earTrainerScorerTunerAndProgramCheckin_matchParityContracts() {
        // 1. EarTrainer randomized Major/Minor quality with run-length cap <= 3
        val earRound = EarTrainerEngine.makeRound(
            mode = EarTrainingMode.CHORD_QUALITY,
            chords = curriculum.chords,
            count = 8,
            seed = 2026L,
            allowQualityRepeats = true
        )
        assertEquals(8, earRound.size)
        assertTrue(earRound.any { it.answerIndex == 0 })
        assertTrue(earRound.any { it.answerIndex == 1 })
        var maxRun = 1
        var curRun = 1
        for (i in 1 until earRound.size) {
            if (earRound[i].answerIndex == earRound[i - 1].answerIndex) {
                curRun += 1
                if (curRun > maxRun) maxRun = curRun
            } else {
                curRun = 1
            }
        }
        assertTrue("Expected quality run-length <= 3, got $maxRun", maxRun <= 3)

        // 2. PlayAlongScorer clears strum direction badge on single-note events & 0ms wait-mode hit
        val mixedTrack = PlayTrack(
            notes = listOf(
                PlayNote(id = 0, beat = 0.0, beats = 1.0, string = 6, fret = 0, finger = null, midi = 40, chordId = 0, stroke = "d"),
                PlayNote(id = 1, beat = 0.0, beats = 1.0, string = 5, fret = 2, finger = 2, midi = 47, chordId = 0, stroke = "d"),
                PlayNote(id = 2, beat = 0.0, beats = 1.0, string = 4, fret = 2, finger = 3, midi = 52, chordId = 0, stroke = "d"),
                PlayNote(id = 3, beat = 1.0, beats = 1.0, string = 1, fret = 0, finger = null, midi = 64, chordId = null, stroke = null)
            ),
            tempo = 90,
            beatsPerBar = 4.0,
            totalBeats = 4.0,
            chords = mapOf(
                0 to PlayChordGroup(
                    id = 0,
                    name = "Em",
                    beat = 0.0,
                    stroke = "d",
                    noteIds = listOf(0, 1, 2),
                    pitchClasses = setOf(4, 7, 11)
                )
            )
        )
        val mixedScorer = PlayAlongScorer(track = mixedTrack, waitMode = true)
        val fakeChroma = FloatArray(12) { pc -> if (pc in setOf(4, 7, 11)) 1f else 0.02f }
        val waitModeHit = mixedScorer.input(
            time = mixedScorer.songTimeForBeat(0.0),
            midi = null,
            isOnset = true,
            chroma = fakeChroma,
            strumDirection = "d"
        )
        assertNotNull(waitModeHit)
        assertEquals(HitGrade.PERFECT, waitModeHit!!.grade)
        assertEquals(0.0, mixedScorer.lastTimingOffsetMs ?: 999.0, 0.01)
        assertEquals(true, mixedScorer.lastStrumDirectionMatched)

        val singleNoteHit = mixedScorer.input(
            time = mixedScorer.songTimeForBeat(1.0),
            midi = 64,
            isOnset = true
        )
        assertNotNull(singleNoteHit)
        assertNull(mixedScorer.lastStrumDirectionMatched)

        // 3. Tuner nearestString beyond ±160 cents & ProgramPlan weekly check-in round-trip
        val lowEHz = Pitch.frequency(40, reference = 440)
        val slackLowEHz = lowEHz * Math.pow(2.0, -220.0 / 1200.0)
        assertEquals(6, GuitarTuning.STANDARD.nearestString(slackLowEHz, reference = 440))

        val basePlan = ProgramPlan(startDateIso = "2026-01-01", completedDays = setOf(2))
        assertTrue(basePlan.isCheckinDue(onDate = LocalDate.parse("2026-01-08")))
        val withCheckin = basePlan.copy(
            checkins = listOf(ProgramPlan.Checkin(dayIndex = 7, level = 1, accuracy = 0.88))
        )
        val roundTripped = ProgramPlan.decodeFromJson(withCheckin.encodeToJson())
        assertNotNull(roundTripped)
        assertEquals(1, roundTripped!!.checkins.size)
        assertEquals(7, roundTripped.checkins.first().dayIndex)
        assertFalse(roundTripped.isCheckinDue(onDate = LocalDate.parse("2026-01-08")))
    }

    @Test
    fun hand3DBiomechanicalTransition_all18x18ChordTransitions_preserveUnitQuaternionsZeroFlipsAndExactConvergence() {
        assertEquals(1, handRig.schemaVersion)
        assertEquals(22, handRig.bones.size)
        assertEquals(18, curriculum.chords.size)
        assertTrue("Expected >= 7,720 hand vertices, got ${handRig.handMesh.vertexCount}", handRig.handMesh.vertexCount >= 7_720)

        val allPressed = Hand3DBiomechanicalTransition.ALL_FINGERS_PRESSED
        val poses = curriculum.chords.map { Hand3DPoseEngine.poseForChord(it) }
        val resolvedPoses = poses.map { pose ->
            val resolved = pose.resolveRigBonePose(handRig, allPressed)
            assertEquals("Expected 22 pressedBoneOrientations for ${pose.chordName}", 22, resolved.pressedBoneOrientations.size)
            assertEquals("Expected 22 hoverBoneOrientations for ${pose.chordName}", 22, resolved.hoverBoneOrientations.size)
            resolved
        }

        val transition = Hand3DBiomechanicalTransition(handRig.bones.size)
        val evalArmPos = FloatArray(3)
        val evalArmQuat = FloatArray(4)
        val evalBoneQuats = Array(handRig.bones.size) { FloatArray(4) }
        val evalContacts = FloatArray(5)

        val prevArmQuat = FloatArray(4)
        val prevBoneQuats = Array(handRig.bones.size) { FloatArray(4) }
        val checkpoints = floatArrayOf(0f, 0.2f, 0.5f, 0.8f, 1.0f)

        for (fromIdx in poses.indices) {
            val fromPose = poses[fromIdx]
            val fromResolved = resolvedPoses[fromIdx]
            for (toIdx in poses.indices) {
                val toPose = poses[toIdx]
                val toResolved = resolvedPoses[toIdx]
                val pairLabel = "${fromPose.chordName} -> ${toPose.chordName}"

                transition.configure(
                    rig = handRig,
                    fromPose = fromPose,
                    fromPressedFingers = allPressed,
                    fromCapoFret = 0,
                    fromResolved = fromResolved,
                    toPose = toPose,
                    toPressedFingers = allPressed,
                    toCapoFret = 0,
                    toResolved = toResolved
                )
                assertEquals(
                    Hand3DBiomechanicalTransition.CHORD_TRANSITION_DURATION_SEC,
                    transition.durationSec,
                    1e-5f
                )

                // 1. Verify required checkpoints u = 0f, 0.2f, 0.5f, 0.8f, 1.0f
                for (u in checkpoints) {
                    val liftZ = transition.evaluateInPlace(
                        u = u,
                        outArmPos = evalArmPos,
                        outArmQuat = evalArmQuat,
                        outBoneQuats = evalBoneQuats,
                        outContactWeights = evalContacts
                    )
                    assertTrue("$pairLabel u=$u liftZ must be finite", liftZ.isFinite() && liftZ >= 0f)
                    for (axis in 0..2) {
                        assertTrue("$pairLabel u=$u armPos[$axis] must be finite", evalArmPos[axis].isFinite())
                    }
                    assertUnitQuat(evalArmQuat, "$pairLabel u=$u armatureOrientation")
                    for (b in handRig.bones.indices) {
                        assertUnitQuat(evalBoneQuats[b], "$pairLabel u=$u bone[$b](${handRig.bones[b].name})")
                    }
                    for (f in 1..4) {
                        val w = evalContacts[f]
                        assertTrue("$pairLabel u=$u finger[$f] contactWeight=$w out of [0,1]", w.isFinite() && w in 0f..1f)
                    }

                    if (u == 0f) {
                        for (axis in 0..2) {
                            assertEquals(
                                "$pairLabel u=0f armPos[$axis]",
                                fromResolved.armaturePosition[axis],
                                evalArmPos[axis],
                                ENDPOINT_POS_TOLERANCE
                            )
                        }
                        val armErr = Hand3DBiomechanicalTransition.quatAngleDegrees(evalArmQuat, fromResolved.armatureOrientation)
                        assertTrue("$pairLabel u=0f armQuat err=$armErr°", armErr < ENDPOINT_ANGLE_TOLERANCE_DEG)
                        for (b in handRig.bones.indices) {
                            val boneErr = Hand3DBiomechanicalTransition.quatAngleDegrees(
                                evalBoneQuats[b],
                                fromResolved.boneOrientations[b]
                            )
                            assertTrue("$pairLabel u=0f bone[$b] err=$boneErr°", boneErr < ENDPOINT_ANGLE_TOLERANCE_DEG)
                        }
                    } else if (u == 0.5f && fromIdx != toIdx) {
                        assertTrue("$pairLabel u=0.5f expected positive clearanceLiftZ, got $liftZ", liftZ > 0.005f)
                    } else if (u == 1.0f) {
                        for (axis in 0..2) {
                            assertEquals(
                                "$pairLabel u=1f armPos[$axis]",
                                toResolved.armaturePosition[axis],
                                evalArmPos[axis],
                                ENDPOINT_POS_TOLERANCE
                            )
                        }
                        val armErr = Hand3DBiomechanicalTransition.quatAngleDegrees(evalArmQuat, toResolved.armatureOrientation)
                        assertTrue("$pairLabel u=1f armQuat convergence err=$armErr°", armErr < ENDPOINT_ANGLE_TOLERANCE_DEG)
                        for (b in handRig.bones.indices) {
                            val boneErr = Hand3DBiomechanicalTransition.quatAngleDegrees(
                                evalBoneQuats[b],
                                toResolved.boneOrientations[b]
                            )
                            assertTrue("$pairLabel u=1f bone[$b] convergence err=$boneErr°", boneErr < ENDPOINT_ANGLE_TOLERANCE_DEG)
                        }
                    }
                }

                // 2. Verify zero antipodal flips across 60 FPS trajectory steps (consecutive step angle < 25°)
                for (step in 0..TRAJECTORY_SAMPLE_INTERVALS) {
                    val u = step.toFloat() / TRAJECTORY_SAMPLE_INTERVALS.toFloat()
                    transition.evaluateInPlace(
                        u = u,
                        outArmPos = evalArmPos,
                        outArmQuat = evalArmQuat,
                        outBoneQuats = evalBoneQuats,
                        outContactWeights = evalContacts
                    )
                    if (step > 0) {
                        val armDeltaDeg = Hand3DBiomechanicalTransition.quatAngleDegrees(prevArmQuat, evalArmQuat)
                        assertTrue(
                            "$pairLabel step=$step arm step angle $armDeltaDeg° >= $MAX_CONSECUTIVE_FRAME_STEP_DEG°",
                            armDeltaDeg < MAX_CONSECUTIVE_FRAME_STEP_DEG
                        )
                        for (b in handRig.bones.indices) {
                            val boneDeltaDeg = Hand3DBiomechanicalTransition.quatAngleDegrees(prevBoneQuats[b], evalBoneQuats[b])
                            assertTrue(
                                "$pairLabel step=$step bone[$b](${handRig.bones[b].name}) step angle $boneDeltaDeg° >= $MAX_CONSECUTIVE_FRAME_STEP_DEG°",
                                boneDeltaDeg < MAX_CONSECUTIVE_FRAME_STEP_DEG
                            )
                        }
                    }
                    System.arraycopy(evalArmQuat, 0, prevArmQuat, 0, 4)
                    for (b in handRig.bones.indices) {
                        System.arraycopy(evalBoneQuats[b], 0, prevBoneQuats[b], 0, 4)
                    }
                }
            }
        }
    }

    @Test
    fun hand3DBiomechanicalTransition_anchorPinningStaggerAndContactWeights_keepAnchorsPlantedAndLiftMovingFingers() {
        val poseC = Hand3DPoseEngine.poseForChord(curriculum.chord("C")!!)
        val poseAm = Hand3DPoseEngine.poseForChord(curriculum.chord("Am")!!)
        val poseD = Hand3DPoseEngine.poseForChord(curriculum.chord("D")!!)
        val poseDm = Hand3DPoseEngine.poseForChord(curriculum.chord("Dm")!!)
        val poseE = Hand3DPoseEngine.poseForChord(curriculum.chord("E")!!)
        val poseEm = Hand3DPoseEngine.poseForChord(curriculum.chord("Em")!!)
        val poseG = Hand3DPoseEngine.poseForChord(curriculum.chord("G")!!)
        val poseFBarre = Hand3DPoseEngine.poseForChord(curriculum.chord("F·chặn")!!)

        val checkpoints = floatArrayOf(0f, 0.2f, 0.5f, 0.8f, 1.0f)

        // 1. C -> Am: Fingers 1 & 2 stay anchored (contactWeight == 1f), moving Finger 3 lifts (0f at u = 0.5f)
        val cToAm = Hand3DBiomechanicalTransition.create(handRig, fromPose = poseC, toPose = poseAm)
        assertEquals(setOf(1, 2), cToAm.anchoredFingers())
        for (u in checkpoints) {
            val frame = cToAm.evaluate(u)
            assertEquals("C->Am u=$u anchor finger 1", 1.0f, frame.fingerContactWeights[1], 1e-5f)
            assertEquals("C->Am u=$u anchor finger 2", 1.0f, frame.fingerContactWeights[2], 1e-5f)
        }
        assertEquals(1.0f, cToAm.evaluate(0.0f).fingerContactWeights[3], 1e-5f)
        assertEquals(0.0f, cToAm.evaluate(0.5f).fingerContactWeights[3], 1e-5f)
        assertEquals(1.0f, cToAm.evaluate(1.0f).fingerContactWeights[3], 1e-5f)

        // 2. D -> Dm: Finger 3 stays anchored (contactWeight == 1f), moving Fingers 1 & 2 lift (0f at u = 0.5f)
        val dToDm = Hand3DBiomechanicalTransition.create(handRig, fromPose = poseD, toPose = poseDm)
        assertEquals(setOf(3), dToDm.anchoredFingers())
        for (u in checkpoints) {
            val frame = dToDm.evaluate(u)
            assertEquals("D->Dm u=$u anchor finger 3", 1.0f, frame.fingerContactWeights[3], 1e-5f)
        }
        val dToDmMid = dToDm.evaluate(0.5f)
        assertEquals(0.0f, dToDmMid.fingerContactWeights[1], 1e-5f)
        assertEquals(0.0f, dToDmMid.fingerContactWeights[2], 1e-5f)
        val dToDmEnd = dToDm.evaluate(1.0f)
        assertEquals(1.0f, dToDmEnd.fingerContactWeights[1], 1e-5f)
        assertEquals(1.0f, dToDmEnd.fingerContactWeights[2], 1e-5f)

        // 3. E -> Em: Fingers 2 & 3 stay anchored, releasing Finger 1 drops from 1f -> 0f
        val eToEm = Hand3DBiomechanicalTransition.create(handRig, fromPose = poseE, toPose = poseEm)
        assertEquals(setOf(2, 3), eToEm.anchoredFingers())
        assertEquals(1.0f, eToEm.evaluate(0.0f).fingerContactWeights[1], 1e-5f)
        assertEquals(0.0f, eToEm.evaluate(0.5f).fingerContactWeights[1], 1e-5f)
        assertEquals(0.0f, eToEm.evaluate(1.0f).fingerContactWeights[1], 1e-5f)

        // 4. Full-hand shifts C -> G and E -> F·chặn: zero anchors, full clearance lift peaking near u = 0.42f
        val cToG = Hand3DBiomechanicalTransition.create(handRig, fromPose = poseC, toPose = poseG)
        assertTrue(cToG.anchoredFingers().isEmpty())
        assertTrue("Expected full clearance peak in 0.11..0.16, got ${cToG.clearanceLiftPeakZ}", cToG.clearanceLiftPeakZ in 0.11f..0.16f)
        assertTrue("Anchored C->Am root lift must be attenuated vs C->G", cToAm.clearanceLiftPeakZ < cToG.clearanceLiftPeakZ * 0.35f)
        assertTrue(Hand3DBiomechanicalTransition.clearanceBell(0.42f) > 0.99f)

        val cToGMid = cToG.evaluate(0.5f)
        for (f in 1..3) {
            assertEquals("C->G mid-air finger $f must have contactWeight == 0f", 0.0f, cToGMid.fingerContactWeights[f], 1e-5f)
        }
        val eToFBarre = Hand3DBiomechanicalTransition.create(handRig, fromPose = poseE, toPose = poseFBarre)
        assertTrue(eToFBarre.anchoredFingers().isEmpty())
        val eToFBarreMid = eToFBarre.evaluate(0.5f)
        for (f in 1..4) {
            assertEquals("E->F·chặn mid-air finger $f must have contactWeight == 0f", 0.0f, eToFBarreMid.fingerContactWeights[f], 1e-5f)
        }
        val eToFBarreEnd = eToFBarre.evaluate(1.0f)
        for (f in 1..4) {
            assertEquals("E->F·chặn settled finger $f must have contactWeight == 1f", 1.0f, eToFBarreEnd.fingerContactWeights[f], 1e-5f)
        }

        // 5. Anatomical finger stagger (1 -> 2 -> 3 -> 4) & 0.26s single-finger step placement
        val p1 = Hand3DBiomechanicalTransition.staggeredFingerProgress(0.86f, 1)
        val p2 = Hand3DBiomechanicalTransition.staggeredFingerProgress(0.86f, 2)
        val p3 = Hand3DBiomechanicalTransition.staggeredFingerProgress(0.86f, 3)
        val p4 = Hand3DBiomechanicalTransition.staggeredFingerProgress(0.86f, 4)
        assertTrue("Expected lead finger stagger 1 > 2 > 3 > 4, got $p1, $p2, $p3, $p4", p1 > p2 && p2 > p3 && p3 > p4)

        val singleStep = Hand3DBiomechanicalTransition.create(
            rig = handRig,
            fromPose = poseC,
            toPose = poseC,
            fromPressedFingers = setOf(1),
            toPressedFingers = setOf(1, 2)
        )
        assertEquals(Hand3DBiomechanicalTransition.STEP_TRANSITION_DURATION_SEC, singleStep.durationSec, 1e-5f)
        assertEquals(setOf(1), singleStep.anchoredFingers())
        assertEquals(0.0f, singleStep.clearanceLiftPeakZ, 1e-5f)
        assertEquals(1.0f, singleStep.evaluate(0.5f).fingerContactWeights[1], 1e-5f)
        assertEquals(1.0f, singleStep.evaluate(1.0f).fingerContactWeights[2], 1e-5f)
        assertEquals(0.0f, singleStep.evaluate(1.0f).fingerContactWeights[3], 1e-5f)

        // 6. Direct antipodal hemisphere guard verification (q vs -q must never spin 180°/360°)
        val qPos = floatArrayOf(0.25f, -0.45f, 0.30f, 0.803119f)
        val qNeg = floatArrayOf(-qPos[0], -qPos[1], -qPos[2], -qPos[3])
        val qMid = FloatArray(4)
        Hand3DBiomechanicalTransition.shortestSlerp(qPos, qNeg, 0.5f, qMid)
        assertUnitQuat(qMid, "Antipodal shortestSlerp midpoint")
        assertTrue(
            "Antipodal q vs -q SLERP must hold stationary rotation (< 0.01°)",
            Hand3DBiomechanicalTransition.quatAngleDegrees(qPos, qMid) < 0.01f
        )
    }

    @Test
    fun liveTutorEngine_syntheticGuitarWaveformsAndPostureGuides_pinpointsAllMistakesDeterministically() {
        val sr = PracticeSound.SAMPLE_RATE
        val cShape = curriculum.chord("C")!!
        val amShape = curriculum.chord("Am")!!
        val dShape = curriculum.chord("D")!!

        // 1. All 18 clean curriculum chords pass with zero false-positive fault diagnoses
        for (shape in curriculum.chords) {
            val cleanWave = PracticeSound.chord(
                frets = shape.frets,
                stroke = "d",
                length = 0.75,
                instrument = GuitarInstrument.ACOUSTIC,
                sampleBank = sampleBank
            )
            val outcome = LiveTutorEngine.diagnoseChord(
                chordName = shape.name,
                frets = shape.frets,
                fingers = shape.fingers,
                samples = cleanWave,
                sampleRate = sr,
                allChords = curriculum.chords
            )
            assertTrue("Clean chord ${shape.name} must match (score=${outcome.score})", outcome.matched)
            assertNull(
                "Clean chord ${shape.name} must have null diagnosis, got ${outcome.diagnosis?.kind} (${outcome.diagnosis?.badgeText})",
                outcome.diagnosis
            )
        }

        val cleanCWave = PracticeSound.chord(
            frets = cShape.frets,
            stroke = "d",
            length = 0.75,
            instrument = GuitarInstrument.ACOUSTIC,
            sampleBank = sampleBank
        )
        val cleanC = LiveTutorEngine.diagnoseChord(
            chordName = "C",
            frets = cShape.frets,
            fingers = cShape.fingers,
            samples = cleanCWave,
            sampleRate = sr,
            allChords = curriculum.chords
        )
        assertTrue(cleanC.matched)
        for (s in 1..5) {
            assertEquals("Expected C string D$s ringing clean", true, cleanC.stringStatuses[s])
        }

        // 2. C chord with muted D2·P1 (finger 1 collapsed / unpressed) at both 44.1 kHz and 14.7 kHz decimated mic rate
        val mutedCWave = PracticeSound.chord(
            frets = listOf(null, 3, 2, 0, null, 0),
            stroke = "d",
            length = 0.75,
            instrument = GuitarInstrument.ACOUSTIC,
            sampleBank = sampleBank
        )
        val mutedC44k = LiveTutorEngine.diagnoseChord(
            chordName = "C",
            frets = cShape.frets,
            fingers = cShape.fingers,
            samples = mutedCWave,
            sampleRate = sr,
            allChords = curriculum.chords
        )
        assertFalse(mutedC44k.matched)
        assertNotNull(mutedC44k.diagnosis)
        assertEquals(TutorMistakeKind.MUTED_CHORD_STRING, mutedC44k.diagnosis!!.kind)
        assertEquals(2, mutedC44k.diagnosis!!.problemString)
        assertEquals(1, mutedC44k.diagnosis!!.problemFinger)
        assertEquals(1, mutedC44k.diagnosis!!.targetFret)
        assertEquals(false, mutedC44k.stringStatuses[2])
        assertTrue(mutedC44k.diagnosis!!.badgeText.trim().split(Regex("\\s+")).size <= 6)

        val decimatedMutedC = FloatArray((mutedCWave.size + 2) / 3) { idx -> mutedCWave[idx * 3] }
        val mutedC14k = LiveTutorEngine.diagnoseChord(
            chordName = "C",
            frets = cShape.frets,
            fingers = cShape.fingers,
            samples = decimatedMutedC,
            sampleRate = sr / 3.0,
            allChords = curriculum.chords
        )
        assertEquals(TutorMistakeKind.MUTED_CHORD_STRING, mutedC14k.diagnosis?.kind)
        assertEquals(2, mutedC14k.diagnosis?.problemString)
        assertEquals(1, mutedC14k.diagnosis?.problemFinger)

        // 3. Struck muted × bass string (open D6 hit on D major and C major)
        val dWithOpenD6 = PracticeSound.chord(
            frets = listOf(0, null, 0, 2, 3, 2),
            stroke = "d",
            length = 0.75,
            instrument = GuitarInstrument.ACOUSTIC,
            sampleBank = sampleBank
        )
        val bassFaultD = LiveTutorEngine.diagnoseChord(
            chordName = "D",
            frets = dShape.frets,
            fingers = dShape.fingers,
            samples = dWithOpenD6,
            sampleRate = sr,
            allChords = curriculum.chords
        )
        assertFalse(bassFaultD.matched)
        assertEquals(TutorMistakeKind.STRUCK_MUTED_BASS, bassFaultD.diagnosis?.kind)
        assertEquals(6, bassFaultD.diagnosis?.problemString)
        assertEquals(4, bassFaultD.diagnosis?.targetString)
        assertTrue(bassFaultD.diagnosis!!.badgeText.trim().split(Regex("\\s+")).size <= 6)

        val cWithOpenD6 = PracticeSound.chord(
            frets = listOf(0, 3, 2, 0, 1, 0),
            stroke = "d",
            length = 0.75,
            instrument = GuitarInstrument.ACOUSTIC,
            sampleBank = sampleBank
        )
        val bassFaultC = LiveTutorEngine.diagnoseChord(
            chordName = "C",
            frets = cShape.frets,
            fingers = cShape.fingers,
            samples = cWithOpenD6,
            sampleRate = sr,
            allChords = curriculum.chords
        )
        assertFalse(bassFaultC.matched)
        assertEquals(TutorMistakeKind.STRUCK_MUTED_BASS, bassFaultC.diagnosis?.kind)
        assertEquals(6, bassFaultC.diagnosis?.problemString)
        assertEquals(5, bassFaultC.diagnosis?.targetString)

        // 4. Confused neighbor chord (playing Am when C is expected)
        val amWave = PracticeSound.chord(
            frets = amShape.frets,
            stroke = "d",
            length = 0.75,
            instrument = GuitarInstrument.ACOUSTIC,
            sampleBank = sampleBank
        )
        val wrongChordEval = LiveTutorEngine.diagnoseChord(
            chordName = "C",
            frets = cShape.frets,
            fingers = cShape.fingers,
            samples = amWave,
            sampleRate = sr,
            allChords = curriculum.chords
        )
        assertFalse(wrongChordEval.matched)
        assertEquals(TutorMistakeKind.WRONG_CHORD, wrongChordEval.diagnosis?.kind)
        assertEquals(3, wrongChordEval.diagnosis?.problemFinger)
        assertEquals(5, wrongChordEval.diagnosis?.targetString)
        assertEquals(3, wrongChordEval.diagnosis?.targetFret)
        assertTrue(wrongChordEval.diagnosis!!.badgeText.contains("Am"))

        // 5. Wrong strum stroke direction (upstroke C when downstroke expected)
        val upstrokeCWave = PracticeSound.chord(
            frets = cShape.frets,
            stroke = "u",
            length = 0.75,
            instrument = GuitarInstrument.ACOUSTIC,
            sampleBank = sampleBank
        )
        val wrongStrokeEval = LiveTutorEngine.diagnoseChord(
            chordName = "C",
            frets = cShape.frets,
            fingers = cShape.fingers,
            samples = upstrokeCWave,
            sampleRate = sr,
            allChords = curriculum.chords,
            expectedStroke = "d",
            detectedStroke = "u"
        )
        assertTrue(wrongStrokeEval.matched)
        assertEquals(TutorMistakeKind.WRONG_STRUM_STROKE, wrongStrokeEval.diagnosis?.kind)
        assertTrue(wrongStrokeEval.diagnosis!!.badgeText.trim().split(Regex("\\s+")).size <= 6)

        // 6. Single-note WRONG_FRET (expected D2·P1 = MIDI 60, played open D2·P0 = MIDI 59)
        val openB3Wave = PracticeSound.guitar(
            midi = 59,
            length = 0.65,
            instrument = GuitarInstrument.ACOUSTIC,
            sampleBank = sampleBank
        )
        val openB3Slice = openB3Wave.copyOfRange(1_200, minOf(openB3Wave.size, 1_200 + 8_192))
        val readingB3 = PitchDetector.estimate(openB3Slice, sr)
        assertNotNull(readingB3)
        val wrongFretDiag = LiveTutorEngine.diagnoseSingleNote(
            expectedString = 2,
            expectedFret = 1,
            expectedFinger = 1,
            reading = readingB3
        )
        assertNotNull(wrongFretDiag)
        assertEquals(TutorMistakeKind.WRONG_FRET, wrongFretDiag!!.kind)
        assertEquals(2, wrongFretDiag.problemString)
        assertEquals(0, wrongFretDiag.problemFret)
        assertEquals(1, wrongFretDiag.targetFret)

        // 7. Single-note WRONG_STRING (expected D4·P2 = MIDI 52, played open D3·P0 = MIDI 55)
        val openG3Wave = PracticeSound.guitar(
            midi = 55,
            length = 0.65,
            instrument = GuitarInstrument.ACOUSTIC,
            sampleBank = sampleBank
        )
        val openG3Slice = openG3Wave.copyOfRange(1_200, minOf(openG3Wave.size, 1_200 + 8_192))
        val readingG3 = PitchDetector.estimate(openG3Slice, sr)
        assertNotNull(readingG3)
        val wrongStringDiag = LiveTutorEngine.diagnoseSingleNote(
            expectedString = 4,
            expectedFret = 2,
            expectedFinger = 2,
            reading = readingG3
        )
        assertNotNull(wrongStringDiag)
        assertEquals(TutorMistakeKind.WRONG_STRING, wrongStringDiag!!.kind)
        assertEquals(3, wrongStringDiag.problemString)
        assertEquals(4, wrongStringDiag.targetString)

        // 8. Single-note OUT_OF_TUNE (-42 cents flat on MIDI 60) & STRING_OVERLAP (0.85 probability)
        val flatC4Hz = Pitch.frequency(60, reference = 440) * 2.0.pow(-42.0 / 1_200.0)
        val outOfTuneDiag = LiveTutorEngine.diagnoseSingleNote(
            expectedString = 2,
            expectedFret = 1,
            expectedFinger = 1,
            reading = PitchReading(frequency = flatC4Hz, confidence = 0.95)
        )
        assertEquals(TutorMistakeKind.OUT_OF_TUNE, outOfTuneDiag?.kind)
        assertEquals(2, outOfTuneDiag?.problemString)

        val cleanC4Hz = Pitch.frequency(60, reference = 440)
        val overlapDiag = LiveTutorEngine.diagnoseSingleNote(
            expectedString = 2,
            expectedFret = 1,
            expectedFinger = 1,
            reading = PitchReading(frequency = cleanC4Hz, confidence = 0.96),
            overlapProbability = 0.85f
        )
        assertEquals(TutorMistakeKind.STRING_OVERLAP, overlapDiag?.kind)

        // 9. Unified PlayAlong dispatcher timing drift & Guided 2-Bar Phrase slicing
        val odeLesson = curriculum.lesson("song-ode-to-joy")!!
        val odeTrack = PlayTrack.fromLesson(odeLesson)
        val phraseRanges = odeTrack.guidedPhraseRanges(barsPerPhrase = 2)
        assertEquals(4, phraseRanges.size)
        assertEquals(0..1, phraseRanges.first())
        val firstNote = odeTrack.notes.first()
        val firstNoteHz = Pitch.frequency(firstNote.midi, reference = 440)
        val earlyDiag = LiveTutorEngine.diagnosePlayAlongAttempt(
            track = odeTrack,
            pendingNotes = listOf(firstNote),
            timingOffsetMs = -140.0,
            reading = PitchReading(frequency = firstNoteHz, confidence = 0.95),
            chroma = null
        )
        assertEquals(TutorMistakeKind.TIMING_EARLY, earlyDiag?.kind)

        val lateDiag = LiveTutorEngine.diagnosePlayAlongAttempt(
            track = odeTrack,
            pendingNotes = listOf(firstNote),
            timingOffsetMs = 165.0,
            reading = PitchReading(frequency = firstNoteHz, confidence = 0.95),
            chroma = null
        )
        assertEquals(TutorMistakeKind.TIMING_LATE, lateDiag?.kind)

        // 10. Verify 3 picture-first technique micro-guides exist in curriculum & beginner sub-lessons
        val expectedGuides = listOf(
            "th-arch-no-mute" to "fingerArchTunnel",
            "th-thumb-neck" to "thumbNeckPivot",
            "th-strum-wrist" to "wristStrumArc"
        )
        val beginnerTheoryIds = CourseProgression.allSubLessons(curriculum)
            .filter { it.tier == DifficultyTier.BEGINNER }
            .flatMap { it.exercises }
            .filterIsInstance<SubExercise.Theory>()
            .map { it.cardID }
            .toSet()

        for ((cardId, visualKey) in expectedGuides) {
            val card = curriculum.theoryCard(cardId)
            assertNotNull("Expected technique guide $cardId in synced curriculum", card)
            assertEquals(visualKey, card!!.slides.firstOrNull()?.visual)
            assertTrue(
                "Expected $cardId in BEGINNER sub-lesson flow, got $beginnerTheoryIds",
                cardId in beginnerTheoryIds
            )
        }
    }

    @Test
    fun attackEvidenceAndTrainerTransitions_matchParityContracts() {
        fun bins(pcs: Set<Int>) = List(12) { if (it in pcs) 1f else 0f }
        val c = setOf(0, 4, 7)
        val am = setOf(9, 0, 4)
        assertFalse(AttemptGate.hasChordEvidence(null, c))
        assertFalse(AttemptGate.hasChordEvidence(bins(setOf(0)), c))
        assertTrue(AttemptGate.hasChordEvidence(bins(c), c))
        val gate = AttemptGate()
        gate.begin(10.0)
        assertFalse(gate.canEvaluate(1, 1, 9.9, 10.1, false))
        assertTrue(gate.canEvaluate(1, 1, 10.1, 10.2, false))
        gate.consume(1)
        assertFalse(gate.canEvaluate(1, 1, 10.1, 10.3, false))
        assertFalse(gate.canEvaluate(2, 2, 10.4, 10.5, false))
        assertFalse(gate.canEvaluate(1, 2, 10.4, 10.8, false))
        gate.invalidate()
        assertFalse(gate.canEvaluate(1, 3, 11.0, 11.1, false))
        val trainer = TrainerTransitionGate()
        trainer.begin(0.0)
        fun transition(id: Long, pcs: Set<Int>): TrainerTransition? {
            val time = id * 0.2
            return trainer.evaluate(1, id, time, time + 0.08, false, bins(pcs), pcs)
        }
        assertEquals(TrainerTransition.ESTABLISHED, transition(1, c))
        assertNull(transition(1, am))
        for (id in 2L..11L) {
            val target = if (id % 2L == 0L) am else c
            assertEquals(TrainerTransition.SWITCHED, transition(id, target))
            assertNull(transition(id, target))
        }
        assertEquals(TrainerTransitionGate.recordKey(listOf("C", "Am")), TrainerTransitionGate.recordKey(listOf("Am", "C")))
        assertTrue(TrainerTransitionGate.recordKey(listOf("C", "G")) != TrainerTransitionGate.recordKey(listOf("C", "Am")))
    }

    @Test
    fun heartsState_thirtyMinuteRegenEarnHeartAndCountdownFormat_handlesAllEdgeCases() {
        assertEquals(30, HeartsState.REGEN_MINUTES)
        assertEquals(1_800.0, HeartsState.REGEN_INTERVAL_SECONDS, 1e-6)

        val t0 = 2_000_000.0
        val initial = HeartsState()
        assertNull(initial.nextHeartCountdownText(t0))

        // Consume 2 hearts (5 -> 4 -> 3)
        val (h4, ok1) = initial.consumeHeart(t0)
        assertTrue(ok1)
        assertEquals(4, h4.hearts)
        assertEquals("30:00", h4.nextHeartCountdownText(t0))

        val (h3, ok2) = h4.consumeHeart(t0 + 65.0)
        assertTrue(ok2)
        assertEquals(3, h3.hearts)
        // Ongoing anchor from first heart loss at t0 is preserved (65s elapsed -> 28:55 left)
        assertEquals("28:55", h3.nextHeartCountdownText(t0 + 65.0))
        assertEquals("00:01", h3.nextHeartCountdownText(t0 + 1_799.0))

        // Earn +1 heart at t0 + 720s (12 min in): 3 -> 4, preserving ongoing regen anchor t0!
        val (earned4, didEarn1) = h3.earnHeart(t0 + 720.0)
        assertTrue(didEarn1)
        assertEquals(4, earned4.hearts)
        assertEquals(t0, earned4.lastRegenAnchorEpochSec!!, 1e-6)
        assertEquals("18:00", earned4.nextHeartCountdownText(t0 + 720.0))

        // Earn +1 heart to reach MAX_FREE_HEARTS = 5: clears regen anchor and countdown
        val (earned5, didEarn2) = earned4.earnHeart(t0 + 800.0)
        assertTrue(didEarn2)
        assertEquals(5, earned5.hearts)
        assertNull(earned5.lastRegenAnchorEpochSec)
        assertNull(earned5.nextHeartCountdownText(t0 + 800.0))

        // Earning while already at 5/5 or while Pro subscriber is a no-op
        val (still5, didEarn3) = earned5.earnHeart(t0 + 900.0)
        assertFalse(didEarn3)
        assertEquals(5, still5.hearts)

        val proState = h3.activatePro("year")
        val (proAfterEarn, didEarnPro) = proState.earnHeart(t0 + 900.0)
        assertFalse(didEarnPro)
        assertTrue(proAfterEarn.isSubscriber)
        assertNull(proAfterEarn.nextHeartCountdownText(t0 + 900.0))

        // Clock rollback on HeartsState clamps anchor to rolled-back timestamp so countdown <= 30:00
        val rolledBack = h3.refreshed(t0 - 5_000.0)
        assertEquals(t0 - 5_000.0, rolledBack.lastRegenAnchorEpochSec!!, 1e-6)
        assertEquals("30:00", rolledBack.nextHeartCountdownText(t0 - 5_000.0))
    }

    @Test
    fun tabScanQuotaStore_threePerDayClockRollbackAndProBypass_enforcesDailyQuotaDeterministically() {
        var currentDay = LocalDate.of(2026, 12, 17)
        val quota = TabScanQuotaStore.inMemory { currentDay }

        assertEquals(3, TabScanQuotaStore.FREE_DAILY_LIMIT)
        assertEquals(0, quota.usedToday())
        assertEquals(3, quota.remaining(isPro = false))
        assertTrue(quota.canScan(isPro = false))

        assertEquals(1, quota.recordSuccessfulScan())
        assertEquals(2, quota.remaining(isPro = false))
        assertTrue(quota.canScan(isPro = false))

        assertEquals(2, quota.recordSuccessfulScan())
        assertEquals(1, quota.remaining(isPro = false))
        assertTrue(quota.canScan(isPro = false))

        assertEquals(3, quota.recordSuccessfulScan())
        assertEquals(3, quota.usedToday())
        assertEquals(0, quota.remaining(isPro = false))
        assertFalse(quota.canScan(isPro = false))

        // Pro subscribers bypass daily limit completely
        assertTrue(quota.canScan(isPro = true))
        assertEquals(Int.MAX_VALUE, quota.remaining(isPro = true))

        // Clock rollback to yesterday must NOT reset used count or allow free bypass
        currentDay = LocalDate.of(2026, 12, 16)
        assertEquals(3, quota.usedToday())
        assertEquals(0, quota.remaining(isPro = false))
        assertFalse(quota.canScan(isPro = false))
        quota.recordSuccessfulScan()
        // Advancing back to 2026-12-17 still preserves high-water date
        currentDay = LocalDate.of(2026, 12, 17)
        assertEquals(4, quota.usedToday())
        assertFalse(quota.canScan(isPro = false))

        // Advancing to next calendar day (2026-12-18) cleanly resets quota to 3/3
        currentDay = LocalDate.of(2026, 12, 18)
        assertEquals(0, quota.usedToday())
        assertEquals(3, quota.remaining(isPro = false))
        assertTrue(quota.canScan(isPro = false))
    }

    @Test
    fun billingManager_twoSkuMappingSavingsMathAndOfflineGrace_matchesGooglePlayReleaseContract() {
        assertEquals("sakura_guitar_pro_monthly", BillingManager.MONTHLY_PRODUCT_ID)
        assertEquals("sakura_guitar_pro_yearly", BillingManager.YEARLY_PRODUCT_ID)
        assertEquals(
            listOf("sakura_guitar_pro_monthly", "sakura_guitar_pro_yearly"),
            BillingManager.ALL_PRODUCT_IDS
        )
        assertEquals("https://play.google.com/store/account/subscriptions", BillingManager.MANAGE_SUBSCRIPTIONS_URL)
        assertEquals("https://loc169434-design.github.io/piano-for-free-privacy/", BillingManager.PRIVACY_POLICY_URL)

        assertEquals(BillingManager.MONTHLY_PRODUCT_ID, BillingManager.productIdForPlanKey("month"))
        assertEquals(BillingManager.MONTHLY_PRODUCT_ID, BillingManager.productIdForPlanKey("monthly"))
        assertEquals(BillingManager.YEARLY_PRODUCT_ID, BillingManager.productIdForPlanKey("year"))
        assertEquals(BillingManager.YEARLY_PRODUCT_ID, BillingManager.productIdForPlanKey("yearly"))
        assertEquals("month", BillingManager.planKeyForProductId(BillingManager.MONTHLY_PRODUCT_ID))
        assertEquals("year", BillingManager.planKeyForProductId(BillingManager.YEARLY_PRODUCT_ID))

        // 29,000 VND * 12 = 348,000 VND vs 290,000 VND -> 16.67% -> rounds to 17%
        assertEquals(
            17,
            BillingManager.computeYearlySavingsPercent(
                monthlyMicros = 29_000_000_000L,
                yearlyMicros = 290_000_000_000L,
                monthlyCurrency = "VND",
                yearlyCurrency = "VND"
            )
        )
        // Currency mismatch, non-positive micros, or non-discounted yearly return null
        assertNull(
            BillingManager.computeYearlySavingsPercent(
                monthlyMicros = 29_000_000_000L,
                yearlyMicros = 290_000_000_000L,
                monthlyCurrency = "VND",
                yearlyCurrency = "USD"
            )
        )
        assertNull(BillingManager.computeYearlySavingsPercent(0L, 290_000_000_000L, "VND", "VND"))
        assertNull(BillingManager.computeYearlySavingsPercent(29_000_000_000L, 360_000_000_000L, "VND", "VND"))

        // 7-day offline entitlement grace window
        val verifiedAt = 1_700_000_000_000L
        assertTrue(BillingManager.isOfflineGraceValid(verifiedAt, verifiedAt))
        assertTrue(BillingManager.isOfflineGraceValid(verifiedAt, verifiedAt + 3L * 24L * 3600_000L))
        assertTrue(BillingManager.isOfflineGraceValid(verifiedAt, verifiedAt + BillingManager.OFFLINE_GRACE_MS))
        assertFalse(BillingManager.isOfflineGraceValid(verifiedAt, verifiedAt + BillingManager.OFFLINE_GRACE_MS + 1L))
        assertFalse(BillingManager.isOfflineGraceValid(verifiedAt, verifiedAt - 24L * 3600_000L))
    }

    private fun assertUnitQuat(q: FloatArray, label: String) {
        assertEquals("$label size", 4, q.size)
        var sumSq = 0f
        for (i in 0..3) {
            assertTrue("$label[$i] is not finite: ${q[i]}", q[i].isFinite())
            sumSq += q[i] * q[i]
        }
        val norm = sqrt(sumSq)
        assertEquals("$label unit norm", 1.0f, norm, QUAT_NORM_TOLERANCE)
    }
}
