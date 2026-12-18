package com.loctandev.sakuraguitar.core.model

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.util.Locale

data class Curriculum(
    val schemaVersion: Int,
    val chords: List<ChordShape>,
    val lessons: List<GuitarLesson>,
    val theory: List<TheoryCard>,
    val drills: List<Drill>,
    val units: List<CourseUnit>,
    val stages: List<ProgramStage>,
    val placement: PlacementBank,
    val invalidLessonIds: List<String> = emptyList(),
    val chordLabels: Map<String, String> = emptyMap()
) {
    private val chordByName: Map<String, ChordShape> by lazy { chords.associateBy { it.name } }
    private val lessonById: Map<String, GuitarLesson> by lazy { lessons.associateBy { it.id } }
    private val theoryById: Map<String, TheoryCard> by lazy { theory.associateBy { it.id } }
    private val drillById: Map<String, Drill> by lazy { drills.associateBy { it.id } }
    private val unitById: Map<String, CourseUnit> by lazy { units.associateBy { it.id } }

    fun chord(name: String): ChordShape? = chordByName[name]

    fun chordDisplayName(name: String): String = chordLabels[name] ?: name

    fun lesson(id: String): GuitarLesson? = lessonById[id]

    fun theoryCard(id: String): TheoryCard? = theoryById[id]

    fun drill(id: String): Drill? = drillById[id]

    fun unit(id: String): CourseUnit? = unitById[id]

    fun item(id: String): CurriculumItem? {
        lessonById[id]?.let { return CurriculumItem.Lesson(it) }
        theoryById[id]?.let { return CurriculumItem.Theory(it) }
        drillById[id]?.let { return CurriculumItem.DrillItem(it) }
        return null
    }

    companion object {
        const val ASSET_FILE_NAME = "guitar-curriculum.json"
        private const val ENGLISH_ASSET_FILE_NAME = "guitar-curriculum-en.json"

        fun loadFromAssets(context: Context): Curriculum {
            val jsonText = context.assets.open(ASSET_FILE_NAME).bufferedReader(Charsets.UTF_8).use {
                it.readText()
            }
            val language = context.resources.configuration.locales[0]?.language ?: Locale.getDefault().language
            val overlay = if (language == "vi") null else runCatching {
                context.assets.open(ENGLISH_ASSET_FILE_NAME).bufferedReader(Charsets.UTF_8).use { it.readText() }
            }.getOrNull()
            return loadFromJson(jsonText, overlay)
        }

        fun loadFromJson(jsonText: String, englishOverlay: String? = null): Curriculum {
            val root = JSONObject(jsonText)
            val chordLabels = applyEnglishOverlay(root, englishOverlay)
            val schemaVersion = root.optInt("schemaVersion", 2)
            require(schemaVersion in 1..3) { "Unsupported curriculum version $schemaVersion" }

            val chords = root.optJSONArray("chords").mapObjects { obj ->
                val fretsArr = obj.getJSONArray("frets")
                val frets = (0 until fretsArr.length()).map { idx ->
                    if (fretsArr.isNull(idx)) null else fretsArr.getInt(idx)
                }
                val fingers = obj.getJSONArray("fingers").toIntList()
                val barreObj = obj.optJSONObject("barre")
                val barre = barreObj?.let {
                    ChordBarre(
                        fret = it.getInt("fret"),
                        from = it.getInt("from"),
                        to = it.getInt("to")
                    )
                }
                ChordShape(
                    name = obj.getString("name"),
                    frets = frets,
                    fingers = fingers,
                    root = obj.getInt("root"),
                    barre = barre
                )
            }

            val lessons = mutableListOf<GuitarLesson>()
            val invalidIds = mutableListOf<String>()
            val seenIds = mutableSetOf<String>()
            val lessonsArr = root.optJSONArray("lessons") ?: JSONArray()
            for (i in 0 until lessonsArr.length()) {
                val obj = lessonsArr.optJSONObject(i)
                if (obj == null) {
                    invalidIds.add("#${i + 1}")
                    continue
                }
                val rawId = obj.optString("id", "#${i + 1}")
                val parsed = runCatching { parseLesson(obj) }.getOrNull()
                if (parsed != null && parsed.isValid && seenIds.add(parsed.id)) {
                    lessons.add(parsed)
                } else {
                    invalidIds.add(rawId)
                }
            }

            val theory = root.optJSONArray("theory").mapObjects { obj ->
                TheoryCard(
                    id = obj.getString("id"),
                    unit = obj.getString("unit"),
                    title = obj.getString("title"),
                    slides = obj.optJSONArray("slides").mapObjects { slideObj ->
                        TheorySlide(
                            visual = slideObj.getString("visual"),
                            caption = slideObj.getString("caption")
                        )
                    }
                )
            }

            val drills = root.optJSONArray("drills").mapObjects { obj ->
                val paramsObj = obj.optJSONObject("params") ?: JSONObject()
                val params = QuizParams(
                    strings = paramsObj.optJSONArray("strings")?.toIntList(),
                    maxFret = paramsObj.optNullableInt("maxFret"),
                    naturalOnly = paramsObj.optNullableBoolean("naturalOnly"),
                    chords = paramsObj.optJSONArray("chords")?.toStringList(),
                    values = paramsObj.optJSONArray("values")?.toStringList(),
                    minMidi = paramsObj.optNullableInt("minMidi"),
                    maxMidi = paramsObj.optNullableInt("maxMidi")
                )
                Drill(
                    id = obj.getString("id"),
                    unit = obj.getString("unit"),
                    title = obj.getString("title"),
                    quiz = obj.getString("quiz"),
                    params = params,
                    skill = obj.getString("skill")
                )
            }

            val units = root.optJSONArray("units").mapObjects { obj ->
                CourseUnit(
                    id = obj.getString("id"),
                    title = obj.getString("title"),
                    icon = obj.getString("icon"),
                    color = obj.getString("color"),
                    items = obj.optJSONArray("items").toStringList()
                )
            }

            val stages = root.optJSONArray("stages").mapObjects { obj ->
                ProgramStage(
                    index = obj.getInt("index"),
                    title = obj.getString("title"),
                    skills = obj.optJSONArray("skills").toStringList(),
                    items = obj.optJSONArray("items").toStringList()
                )
            }

            val placement = parsePlacementBank(root.optJSONObject("placement") ?: JSONObject())

            return Curriculum(
                schemaVersion = schemaVersion,
                chords = chords,
                lessons = lessons,
                theory = theory,
                drills = drills,
                units = units,
                stages = stages,
                placement = placement,
                invalidLessonIds = invalidIds,
                chordLabels = chordLabels
            )
        }

        /** Apply display text only. IDs, chord symbols, musical events and grading data stay intact. */
        private fun applyEnglishOverlay(root: JSONObject, json: String?): Map<String, String> {
            val patch = json?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return emptyMap()
            if (patch.optInt("schemaVersion") != 1 || patch.optString("locale") != "en") return emptyMap()
            val sections = mapOf(
                "lessons" to listOf("title", "detail", "coaching"),
                "theory" to listOf("title"), "drills" to listOf("title"),
                "units" to listOf("title"), "stages" to listOf("title")
            )
            for ((section, fields) in sections) {
                val rows = root.optJSONArray(section) ?: continue
                val translations = patch.optJSONObject(section) ?: continue
                for (i in 0 until rows.length()) {
                    val row = rows.optJSONObject(i) ?: continue
                    val id = if (section == "stages") row.optInt("index").toString() else row.optString("id")
                    val translated = translations.optJSONObject(id) ?: continue
                    for (field in fields) {
                        (translated.opt(field) as? String)?.takeIf { it.isNotEmpty() }?.let { row.put(field, it) }
                    }
                    if (section == "lessons") {
                        val credit = row.optJSONObject("credit")
                        val translatedCredit = translated.optJSONObject("credit")
                        if (credit != null && translatedCredit != null) {
                            for (field in listOf("title", "composer", "artist", "eraNote")) {
                                val text = translatedCredit.opt(field) as? String
                                if (credit.has(field) && !text.isNullOrEmpty()) credit.put(field, text)
                            }
                        }
                    }
                    if (section == "theory") {
                        val slides = row.optJSONArray("slides")
                        val captions = translated.optJSONArray("captions")
                        if (slides != null && captions != null && slides.length() == captions.length()) {
                            for (s in 0 until slides.length()) {
                                val text = captions.opt(s) as? String
                                if (!text.isNullOrEmpty()) slides.optJSONObject(s)?.put("caption", text)
                            }
                        }
                    }
                }
            }
            val names = root.optJSONArray("chords").mapObjects { it.getString("name") }.toSet()
            val labels = patch.optJSONObject("chords") ?: return emptyMap()
            return names.mapNotNull { name ->
                val label = labels.optJSONObject(name)?.opt("displayName") as? String
                label?.takeIf { it.isNotEmpty() }?.let { name to it }
            }.toMap()
        }

        private fun parseLesson(obj: JSONObject): GuitarLesson {
            val events = obj.getJSONArray("events").mapObjects { evObj ->
                val notes = evObj.getJSONArray("notes").mapObjects { nObj ->
                    GuitarNote(
                        string = nObj.getInt("string"),
                        fret = nObj.getInt("fret"),
                        finger = nObj.optNullableInt("finger"),
                        pluck = nObj.optNullableString("pluck"),
                        technique = nObj.optNullableString("technique")?.let { value ->
                            TabTechnique.fromWire(value) ?: error("Unknown TAB technique: $value")
                        }
                    )
                }
                TabEvent(
                    startTick = evObj.getInt("startTick"),
                    durationTick = evObj.getInt("durationTick"),
                    notes = notes,
                    chord = evObj.optNullableString("chord"),
                    stroke = evObj.optNullableString("stroke")
                )
            }
            val creditObj = obj.optJSONObject("credit")
            val credit = creditObj?.let {
                LessonCredit(
                    title = it.optNullableString("title"),
                    composer = it.getString("composer"),
                    arranger = it.getString("arranger"),
                    license = it.getString("license"),
                    source = it.optNullableString("source"),
                    artist = it.optNullableString("artist"),
                    year = it.optNullableInt("year"),
                    portraitAsset = it.optNullableString("portraitAsset"),
                    eraNote = it.optNullableString("eraNote")
                )
            }
            return GuitarLesson(
                id = obj.getString("id"),
                title = obj.getString("title"),
                track = obj.getString("track"),
                detail = obj.optString("detail", ""),
                coaching = obj.optString("coaching", ""),
                tempo = obj.getInt("tempo"),
                ticksPerBeat = obj.getInt("ticksPerBeat"),
                meter = obj.getJSONArray("meter").toIntList(),
                tuningMidiByStringFromSixToOne = obj.getJSONArray("tuningMidiByStringFromSixToOne").toIntList(),
                events = events,
                unit = obj.optNullableString("unit"),
                skills = obj.optJSONArray("skills")?.toStringList() ?: emptyList(),
                stage = obj.optInt("stage", 1),
                style = obj.optNullableString("style"),
                credit = credit,
                schemaVersion = obj.optInt("schemaVersion", 1)
            )
        }

        private fun parsePlacementBank(obj: JSONObject): PlacementBank {
            val srObj = obj.optJSONObject("selfReport") ?: JSONObject()
            val selfReport = PlacementSelfReport(
                experience = srObj.optJSONArray("experience").toStringList(),
                chordsKnown = srObj.optJSONArray("chordsKnown").toStringList(),
                readsTab = srObj.optJSONArray("readsTab").toStringList()
            )
            val items = obj.optJSONArray("items").mapObjects { itemObj ->
                PlacementItem(
                    id = itemObj.getString("id"),
                    category = itemObj.getString("category"),
                    difficulty = itemObj.optDouble("difficulty", 0.0),
                    string = itemObj.optNullableInt("string"),
                    fret = itemObj.optNullableInt("fret"),
                    writtenMidi = itemObj.optNullableInt("writtenMidi"),
                    chord = itemObj.optNullableString("chord"),
                    values = itemObj.optJSONArray("values")?.toStringList(),
                    options = itemObj.optJSONArray("options").toStringList(),
                    answer = itemObj.getString("answer")
                )
            }
            val micObj = obj.optJSONObject("micTasks") ?: JSONObject()
            val openObj = micObj.optJSONObject("openStrings") ?: JSONObject()
            val frettedObj = micObj.optJSONObject("fretted") ?: JSONObject()
            val melodyObj = micObj.optJSONObject("melody") ?: JSONObject()
            val strumObj = micObj.optJSONObject("strum") ?: JSONObject()

            val micTasks = PlacementMicTasks(
                openStrings = PlacementOpenStringsTask(
                    difficulty = openObj.optDouble("difficulty", 0.0),
                    trials = openObj.optInt("trials", 3),
                    targets = openObj.optJSONArray("targets").toIntList()
                ),
                fretted = PlacementFrettedTask(
                    difficulty = frettedObj.optDouble("difficulty", 0.0),
                    trials = frettedObj.optInt("trials", 3),
                    targets = frettedObj.optJSONArray("targets").mapObjects { tObj ->
                        PlacementFrettedTarget(
                            midi = tObj.getInt("midi"),
                            string = tObj.getInt("string"),
                            fret = tObj.getInt("fret")
                        )
                    }
                ),
                melody = PlacementMelodyTask(
                    difficulty = melodyObj.optDouble("difficulty", 0.0),
                    trials = melodyObj.optInt("trials", 1),
                    tempo = melodyObj.optInt("tempo", 80),
                    notes = melodyObj.optJSONArray("notes").mapObjects { nObj ->
                        PlacementMelodyNote(
                            midi = nObj.getInt("midi"),
                            string = nObj.getInt("string"),
                            fret = nObj.getInt("fret")
                        )
                    }
                ),
                strum = PlacementStrumTask(
                    difficulty = strumObj.optDouble("difficulty", 0.0),
                    trials = strumObj.optInt("trials", 3),
                    chords = strumObj.optJSONArray("chords").toStringList()
                )
            )
            return PlacementBank(
                selfReport = selfReport,
                items = items,
                micTasks = micTasks
            )
        }

        private inline fun <T> JSONArray?.mapObjects(transform: (JSONObject) -> T): List<T> {
            if (this == null) return emptyList()
            val out = ArrayList<T>(length())
            for (i in 0 until length()) {
                val obj = optJSONObject(i) ?: continue
                out.add(transform(obj))
            }
            return out
        }

        private fun JSONArray?.toIntList(): List<Int> {
            if (this == null) return emptyList()
            return (0 until length()).map { getInt(it) }
        }

        private fun JSONArray?.toStringList(): List<String> {
            if (this == null) return emptyList()
            return (0 until length()).map { getString(it) }
        }

        private fun JSONObject.optNullableString(key: String): String? {
            if (!has(key) || isNull(key)) return null
            return optString(key).takeIf { it.isNotEmpty() }
        }

        private fun JSONObject.optNullableInt(key: String): Int? {
            if (!has(key) || isNull(key)) return null
            return optInt(key)
        }

        private fun JSONObject.optNullableBoolean(key: String): Boolean? {
            if (!has(key) || isNull(key)) return null
            return optBoolean(key)
        }
    }
}
