package com.locnguyen.sakuraguitar.core.progression

import com.locnguyen.sakuraguitar.core.model.CurriculumItem
import com.locnguyen.sakuraguitar.core.model.Drill
import com.locnguyen.sakuraguitar.core.model.GuitarLesson
import com.locnguyen.sakuraguitar.core.model.TheoryCard

sealed interface LessonCoverStyle {
    data class ComposerPortrait(
        val asset: String,
        val artist: String,
        val year: Int?
    ) : LessonCoverStyle

    data object MasterTrio : LessonCoverStyle

    data class ChordCards(
        val names: List<String>,
        val barreFret: Int? = null
    ) : LessonCoverStyle

    data class FretboardNotes(
        val mode: String
    ) : LessonCoverStyle

    data class StrumPattern(
        val style: String,
        val arrows: List<String>,
        val meter: String
    ) : LessonCoverStyle

    data class FingerstylePattern(
        val label: String,
        val pattern: List<String>
    ) : LessonCoverStyle

    data class SheetAndTab(
        val mode: String
    ) : LessonCoverStyle

    data class StudioVector(
        val tool: String
    ) : LessonCoverStyle
}

object LessonArtwork {
    val ALL_COMPOSER_ASSETS: List<String> = listOf(
        "composer_strauss_sr_1848",
        "composer_handel_1749",
        "composer_beethoven_1804",
        "composer_beethoven_1820",
        "composer_tarrega_1891",
        "composer_tarrega_1900",
        "composer_brahms_1866",
        "composer_burns_1787",
        "composer_mozart_1780",
        "composer_bach_1746",
        "composer_pachelbel_1680",
        "composer_gruber_1846",
        "composer_pierpont_1857",
        "composer_hill_1893",
        "composer_newton_1772",
        "composer_sor_spain",
        "composer_renaissance_1580",
        "composer_vermeer_1672",
        "composer_carol_1823",
        "composer_petrie_1855",
        "composer_folk_1933",
        "composer_vn_beodat",
        "composer_vn_trongcom",
        "composer_vn_lycaybong",
        "composer_vn_caytrucxinh",
        "composer_vn_lynguao",
        "composer_vn_tet_hoixuan",
        "composer_vivaldi_1723",
        "composer_strauss_1875"
    )

    val allComposerAssets: List<String>
        get() = ALL_COMPOSER_ASSETS

    val NEW_YEAR_TET_AND_VIET_FOLK_IDS: Set<String> = setOf(
        "song-radetzky-new-year",
        "song-handel-fireworks",
        "song-auld-lang-syne",
        "song-ode-to-joy",
        "strum-newyear-countdown",
        "strum-tet-festival",
        "song-tet-hoi-xuan",
        "song-vivaldi-spring",
        "song-strauss-spring-waltz",
        "song-beo-dat-may-troi",
        "song-trong-com",
        "song-ly-cay-bong",
        "song-cay-truc-xinh",
        "song-ly-ngua-o",
        "fs-vn-pentatonic"
    )

    fun isNewYearTetOrVietFolk(lesson: GuitarLesson): Boolean {
        if (lesson.id in NEW_YEAR_TET_AND_VIET_FOLK_IDS) return true
        val portrait = lesson.credit?.portraitAsset ?: ""
        return portrait.startsWith("composer_vn_") ||
            portrait == "composer_strauss_sr_1848" ||
            portrait == "composer_handel_1749"
    }

    private val SONG_METADATA_BY_ASSET: Map<String, Pair<String, Int>> = mapOf(
        "composer_strauss_sr_1848" to ("Johann Strauss I" to 1848),
        "composer_handel_1749" to ("George Frideric Handel" to 1749),
        "composer_beethoven_1804" to ("Ludwig van Beethoven" to 1810),
        "composer_beethoven_1820" to ("Ludwig van Beethoven" to 1824),
        "composer_tarrega_1891" to ("Francisco Tárrega" to 1891),
        "composer_tarrega_1900" to ("Francisco Tárrega" to 1899),
        "composer_brahms_1866" to ("Johannes Brahms" to 1868),
        "composer_burns_1787" to ("Robert Burns" to 1788),
        "composer_mozart_1780" to ("Wolfgang Amadeus Mozart" to 1781),
        "composer_bach_1746" to ("J.S. Bach & C. Petzold" to 1725),
        "composer_pachelbel_1680" to ("Johann Pachelbel" to 1680),
        "composer_gruber_1846" to ("Franz Xaver Gruber" to 1818),
        "composer_pierpont_1857" to ("James Lord Pierpont" to 1857),
        "composer_hill_1893" to ("Mildred & Patty Hill" to 1893),
        "composer_newton_1772" to ("John Newton" to 1772),
        "composer_sor_spain" to ("Fernando Sor · Tây Ban Nha" to 1890),
        "composer_renaissance_1580" to ("Dân ca cổ điển Anh" to 1580),
        "composer_vermeer_1672" to ("Dân ca cổ điển Anh" to 1670),
        "composer_carol_1823" to ("William Sandys · Dân ca Anh" to 1823),
        "composer_petrie_1855" to ("George Petrie · Dân ca Ireland" to 1855),
        "composer_folk_1933" to ("Dân ca Folk Mỹ" to 1933),
        "composer_vn_beodat" to ("Dân ca Việt Nam" to 1850),
        "composer_vn_trongcom" to ("Dân ca Việt Nam" to 1860),
        "composer_vn_lycaybong" to ("Dân ca Nam Bộ" to 1880),
        "composer_vn_caytrucxinh" to ("Quan họ Bắc Ninh" to 1840),
        "composer_vn_lynguao" to ("Dân ca Nam Bộ" to 1875),
        "composer_vn_tet_hoixuan" to ("Nhạc Tết Cổ Truyền" to 1890),
        "composer_vivaldi_1723" to ("Antonio Vivaldi" to 1725),
        "composer_strauss_1875" to ("Johann Strauss II" to 1867)
    )

    private val SONG_ASSET_BY_ID: Map<String, String> = mapOf(
        "song-radetzky-new-year" to "composer_strauss_sr_1848",
        "song-handel-fireworks" to "composer_handel_1749",
        "song-fur-elise" to "composer_beethoven_1804",
        "song-ode-to-joy" to "composer_beethoven_1820",
        "song-lagrima" to "composer_tarrega_1891",
        "song-adelita" to "composer_tarrega_1900",
        "song-brahms-lullaby" to "composer_brahms_1866",
        "song-auld-lang-syne" to "composer_burns_1787",
        "song-twinkle" to "composer_mozart_1780",
        "song-minuet-in-g" to "composer_bach_1746",
        "song-pachelbel-canon" to "composer_pachelbel_1680",
        "song-silent-night" to "composer_gruber_1846",
        "song-jingle-bells" to "composer_pierpont_1857",
        "song-happy-birthday" to "composer_hill_1893",
        "song-amazing-grace" to "composer_newton_1772",
        "song-romance-intro" to "composer_sor_spain",
        "song-greensleeves" to "composer_renaissance_1580",
        "song-scarborough-fair" to "composer_vermeer_1672",
        "song-first-noel" to "composer_carol_1823",
        "song-londonderry-air" to "composer_petrie_1855",
        "song-rising-sun" to "composer_folk_1933",
        "song-beo-dat-may-troi" to "composer_vn_beodat",
        "song-trong-com" to "composer_vn_trongcom",
        "song-ly-cay-bong" to "composer_vn_lycaybong",
        "song-cay-truc-xinh" to "composer_vn_caytrucxinh",
        "song-ly-ngua-o" to "composer_vn_lynguao",
        "song-tet-hoi-xuan" to "composer_vn_tet_hoixuan",
        "song-vivaldi-spring" to "composer_vivaldi_1723",
        "song-strauss-spring-waltz" to "composer_strauss_1875"
    )

    fun coverSpecForUnit(unitId: String): LessonCoverStyle {
        return when (unitId) {
            "chords" -> LessonCoverStyle.ChordCards(listOf("Em", "Am", "C", "G"), null)
            "notes" -> LessonCoverStyle.FretboardNotes("openStrings")
            "strum-styles" -> LessonCoverStyle.StrumPattern("pop", listOf("↓", "↓", "↑", "↑", "↓", "↑"), "4/4")
            "fingerstyle" -> LessonCoverStyle.FingerstylePattern("p · i · m · a", listOf("p", "i", "m", "a", "m", "i"))
            "reading" -> LessonCoverStyle.SheetAndTab("staff")
            "songs" -> LessonCoverStyle.MasterTrio
            "lead-barre" -> LessonCoverStyle.FretboardNotes("pentatonicBox")
            "chord-library" -> LessonCoverStyle.FretboardNotes("chordGrid18")
            else -> LessonCoverStyle.ChordCards(listOf("Em", "Am"), null)
        }
    }

    fun coverSpec(unitId: String): LessonCoverStyle = coverSpecForUnit(unitId)

    fun coverSpecForLesson(lesson: GuitarLesson): LessonCoverStyle {
        val asset = lesson.credit?.portraitAsset ?: SONG_ASSET_BY_ID[lesson.id]
        if (asset != null) {
            val meta = SONG_METADATA_BY_ASSET[asset]
            val artist = lesson.credit?.artist ?: lesson.credit?.composer ?: meta?.first ?: ""
            val year = lesson.credit?.year ?: meta?.second
            return LessonCoverStyle.ComposerPortrait(asset = asset, artist = artist, year = year)
        }

        return when (lesson.id) {
            "melody-first-light" -> LessonCoverStyle.SheetAndTab("tab")
            "melody-quiet-river" -> LessonCoverStyle.FretboardNotes("cMajorScale")
            "melody-evening-star" -> LessonCoverStyle.SheetAndTab("rhythm")
            "open-strings-01" -> LessonCoverStyle.FretboardNotes("openStrings")
            "open-strings-02" -> LessonCoverStyle.FingerstylePattern("6 Dây buông", listOf("E", "A", "D", "G", "B", "e"))
            "fret-1234" -> LessonCoverStyle.FretboardNotes("frets1234")
            "notes-s1" -> LessonCoverStyle.SheetAndTab("tab")
            "notes-s2" -> LessonCoverStyle.FretboardNotes("cMajorScale")

            "chords-em-am" -> LessonCoverStyle.ChordCards(listOf("Em", "Am"), null)
            "strum-em-am-quarters" -> LessonCoverStyle.StrumPattern("quarters", listOf("↓", "↓", "↓", "↓"), "4/4")
            "strum-c-g" -> LessonCoverStyle.ChordCards(listOf("C", "G"), null)
            "strum-g-d-em-c" -> LessonCoverStyle.StrumPattern("folk", listOf("↓", "↓", "↑", "↑", "↓", "↑"), "4/4")
            "chords-anchor-c-am-dm-g7" -> LessonCoverStyle.ChordCards(listOf("C", "Am", "Dm", "G7"), null)
            "strum-am-dm-e" -> LessonCoverStyle.ChordCards(listOf("Am", "Dm", "E"), null)
            "strum-f-barre" -> LessonCoverStyle.ChordCards(listOf("F·chặn"), 1)
            "barre-f-c-am-g" -> LessonCoverStyle.ChordCards(listOf("F·chặn", "C", "Am", "G"), 1)
            "barre-bm-g-d-a" -> LessonCoverStyle.ChordCards(listOf("Bm", "G", "D", "A"), 2)

            "scale-am-pentatonic" -> LessonCoverStyle.FretboardNotes("pentatonicBox")
            "scale-c-major-open" -> LessonCoverStyle.FretboardNotes("cMajorScale")
            "lead-blues-riff" -> LessonCoverStyle.FingerstylePattern("Blues Am", listOf("p", "i", "m", "i", "m", "a"))

            "fingerstyle-pima" -> LessonCoverStyle.FingerstylePattern("p · i · m · a", listOf("p", "i", "m", "a", "m", "i"))
            "fs-arpeggio-c-am-g-em" -> LessonCoverStyle.ChordCards(listOf("C", "Am", "G", "Em"), null)
            "fs-vn-pentatonic" -> LessonCoverStyle.FingerstylePattern("Ngũ cung C·D·E·G·A", listOf("C", "D", "E", "G", "A"))
            "fingerstyle-bass-melody" -> LessonCoverStyle.FingerstylePattern("Bass & Giai điệu", listOf("p", "i", "m", "p", "a", "m"))
            "fs-travis-c-g" -> LessonCoverStyle.FingerstylePattern("Travis Picking", listOf("p", "m", "p", "i", "p", "a"))

            "strum-style-pop" -> LessonCoverStyle.StrumPattern("pop", listOf("↓", "↓", "↑", "↑", "↓", "↑"), "4/4")
            "strum-style-ballad" -> LessonCoverStyle.StrumPattern("ballad", listOf("↓", "↓", "↑", "↑", "↓", "↓↑"), "4/4")
            "strum-style-slow-rock" -> LessonCoverStyle.StrumPattern("slowrock", listOf("↓", "↓", "↑", "↓", "↓", "↑"), "6/8")
            "strum-style-valse" -> LessonCoverStyle.StrumPattern("valse", listOf("p", "↓", "↓"), "3/4")
            "strum-style-bolero" -> LessonCoverStyle.StrumPattern("bolero", listOf("p", "↓↑", "p", "↓", "p", "↓"), "4/4")
            "strum-style-reggae" -> LessonCoverStyle.StrumPattern("reggae", listOf("p", "↓", "✕", "↓", "p", "↓"), "4/4")
            "strum-style-bossa-nova" -> LessonCoverStyle.StrumPattern("bossa", listOf("p+ima", "ima", "p", "ima"), "4/4")
            "strum-style-rumba" -> LessonCoverStyle.StrumPattern("rumba", listOf("↓", "↑", "✕", "↑", "↓↑", "↓"), "4/4")
            "strum-style-flamenco" -> LessonCoverStyle.StrumPattern("flamenco", listOf("⇣", "⇣", "⇣", "↑", "↓"), "4/4")
            "strum-tet-festival" -> LessonCoverStyle.StrumPattern("tet-fest", listOf("🌸", "↓", "↓", "↑", "↑", "↓↑"), "4/4")
            "strum-newyear-countdown" -> LessonCoverStyle.StrumPattern("newyear-countdown", listOf("🎆", "↓", "↓", "↑", "↑", "↓↑"), "4/4")

            else -> {
                val unit = lesson.unit
                if (unit != null) {
                    coverSpecForUnit(unit)
                } else {
                    when (lesson.track) {
                        "Luyện ngón" -> LessonCoverStyle.FretboardNotes("frets1234")
                        "Hợp âm" -> LessonCoverStyle.ChordCards(listOf("Em", "Am", "C", "G"), null)
                        "Fingerstyle" -> LessonCoverStyle.FingerstylePattern("p · i · m · a", listOf("p", "i", "m", "a"))
                        else -> LessonCoverStyle.FretboardNotes("openStrings")
                    }
                }
            }
        }
    }

    fun coverSpec(lesson: GuitarLesson): LessonCoverStyle = coverSpecForLesson(lesson)

    fun coverSpecForTheory(card: TheoryCard): LessonCoverStyle {
        return when (card.id) {
            "th-strings" -> LessonCoverStyle.FretboardNotes("openStrings")
            "th-frets" -> LessonCoverStyle.FingerstylePattern("Phím 1 · 2 · 3 · 4", listOf("1", "2", "3", "4"))
            "th-chord-diagram" -> LessonCoverStyle.ChordCards(listOf("Em", "C", "G"), null)
            "th-tab" -> LessonCoverStyle.SheetAndTab("tab")
            "th-rhythm" -> LessonCoverStyle.SheetAndTab("rhythm")
            "th-staff" -> LessonCoverStyle.SheetAndTab("staff")
            "th-pima" -> LessonCoverStyle.FingerstylePattern("Thế tay p·i·m·a", listOf("p", "i", "m", "a"))
            "th-barre" -> LessonCoverStyle.ChordCards(listOf("F·chặn", "Bm"), 1)
            "th-classical-stroke" -> LessonCoverStyle.FingerstylePattern("Tirando · Apoyando", listOf("i", "m", "i", "m"))
            "th-travis" -> LessonCoverStyle.FingerstylePattern("Travis Bass", listOf("p", "i", "p", "m"))
            "th-strum-pop-ballad" -> LessonCoverStyle.StrumPattern("pop-guide", listOf("↓", "—", "↓", "↑", "—", "↑", "↓", "↑"), "4/4")
            "th-strum-valse-bolero" -> LessonCoverStyle.StrumPattern("valse-guide", listOf("Bùm", "↓", "↓", "↓↑"), "3/4 · 4/4")
            "th-strum-reggae-bossa" -> LessonCoverStyle.StrumPattern("bossa-guide", listOf("p", "✕", "↑", "p+ima"), "4/4")
            "th-strum-latin-flamenco" -> LessonCoverStyle.StrumPattern("latin-guide", listOf("⇣", "⇣", "⇣", "↑", "✕"), "4/4")
            "th-barre-power" -> LessonCoverStyle.ChordCards(listOf("F·chặn", "F#m"), 2)
            "th-pentatonic-box" -> LessonCoverStyle.FingerstylePattern("5 Nốt Am (5–8)", listOf("A", "C", "D", "E", "G"))
            "th-anchor-fingers" -> LessonCoverStyle.FingerstylePattern("Ngón trụ 1 · 2", listOf("1⚓", "2", "3", "1⚓"))
            "th-capo-transpose" -> LessonCoverStyle.FretboardNotes("capoFret2")
            else -> coverSpecForUnit(card.unit)
        }
    }

    fun coverSpec(card: TheoryCard): LessonCoverStyle = coverSpecForTheory(card)

    fun coverSpecForDrill(drill: Drill): LessonCoverStyle {
        return when (drill.id) {
            "q-string-names" -> LessonCoverStyle.SheetAndTab("tab")
            "q-notes-s12" -> LessonCoverStyle.SheetAndTab("staff")
            "q-notes-s34" -> LessonCoverStyle.SheetAndTab("staff")
            "q-find-notes" -> LessonCoverStyle.FretboardNotes("frets1234")
            "q-chords-1" -> LessonCoverStyle.StudioVector("chordTrainer")
            "q-chords-2" -> LessonCoverStyle.ChordCards(listOf("C", "G", "D"), null)
            "q-capo-anchor" -> LessonCoverStyle.FretboardNotes("capoFret2")
            "q-chords-3" -> LessonCoverStyle.ChordCards(listOf("Am", "C", "D", "F"), null)
            "q-chords-4" -> LessonCoverStyle.ChordCards(listOf("E", "A", "Dm"), null)
            "q-barre-lead" -> LessonCoverStyle.ChordCards(listOf("F·chặn", "Bm", "F#m", "B7"), 1)
            "q-tab-1" -> LessonCoverStyle.FretboardNotes("frets1234")
            "q-rhythm-1" -> LessonCoverStyle.StudioVector("metronome")
            "q-staff-1" -> LessonCoverStyle.FretboardNotes("cMajorScale")
            "q-staff-tab" -> LessonCoverStyle.SheetAndTab("tab")
            "q-final-mix" -> LessonCoverStyle.FretboardNotes("chordGrid18")
            else -> coverSpecForUnit(drill.unit)
        }
    }

    fun coverSpec(drill: Drill): LessonCoverStyle = coverSpecForDrill(drill)

    fun coverSpecForItem(item: CurriculumItem): LessonCoverStyle {
        return when (item) {
            is CurriculumItem.Lesson -> coverSpecForLesson(item.lesson)
            is CurriculumItem.DrillItem -> coverSpecForDrill(item.drill)
            is CurriculumItem.Theory -> coverSpecForTheory(item.card)
        }
    }

    fun coverSpec(item: CurriculumItem): LessonCoverStyle = coverSpecForItem(item)

    fun coverSpecForStudioTool(toolId: String): LessonCoverStyle =
        LessonCoverStyle.StudioVector(tool = toolId)

    fun key(spec: LessonCoverStyle): String {
        return when (spec) {
            is LessonCoverStyle.ComposerPortrait -> spec.asset
            is LessonCoverStyle.MasterTrio -> "vec_master_trio"
            is LessonCoverStyle.ChordCards -> {
                val barreTag = spec.barreFret?.let { "_b$it" } ?: ""
                "vec_chords_${spec.names.joinToString("_").lowercase()}$barreTag"
            }
            is LessonCoverStyle.FretboardNotes -> "vec_fret_${spec.mode}"
            is LessonCoverStyle.StrumPattern -> "vec_strum_${spec.style}"
            is LessonCoverStyle.FingerstylePattern -> {
                val slug = spec.label.lowercase().replace(" ", "_")
                "vec_finger_$slug"
            }
            is LessonCoverStyle.SheetAndTab -> "vec_sheet_${spec.mode}"
            is LessonCoverStyle.StudioVector -> "vec_studio_${spec.tool}"
        }
    }

    fun forUnit(unitId: String): String = key(coverSpecForUnit(unitId))
    fun forLesson(lesson: GuitarLesson): String = key(coverSpecForLesson(lesson))
    fun forTheory(card: TheoryCard): String = key(coverSpecForTheory(card))
    fun forDrill(drill: Drill): String = key(coverSpecForDrill(drill))
    fun forItem(item: CurriculumItem): String = key(coverSpecForItem(item))
    fun forStudioTool(toolId: String): String = key(coverSpecForStudioTool(toolId))

    private val STRUM_SPEC_BY_STYLE: Map<String, LessonCoverStyle> = mapOf(
        "quarters" to LessonCoverStyle.StrumPattern("quarters", listOf("↓", "↓", "↓", "↓"), "4/4"),
        "folk" to LessonCoverStyle.StrumPattern("folk", listOf("↓", "↓", "↑", "↑", "↓", "↑"), "4/4"),
        "pop" to LessonCoverStyle.StrumPattern("pop", listOf("↓", "↓", "↑", "↑", "↓", "↑"), "4/4"),
        "ballad" to LessonCoverStyle.StrumPattern("ballad", listOf("↓", "↓", "↑", "↑", "↓", "↓↑"), "4/4"),
        "slowrock" to LessonCoverStyle.StrumPattern("slowrock", listOf("↓", "↓", "↑", "↓", "↓", "↑"), "6/8"),
        "valse" to LessonCoverStyle.StrumPattern("valse", listOf("p", "↓", "↓"), "3/4"),
        "bolero" to LessonCoverStyle.StrumPattern("bolero", listOf("p", "↓↑", "p", "↓", "p", "↓"), "4/4"),
        "reggae" to LessonCoverStyle.StrumPattern("reggae", listOf("p", "↓", "✕", "↓", "p", "↓"), "4/4"),
        "bossa" to LessonCoverStyle.StrumPattern("bossa", listOf("p+ima", "ima", "p", "ima"), "4/4"),
        "rumba" to LessonCoverStyle.StrumPattern("rumba", listOf("↓", "↑", "✕", "↑", "↓↑", "↓"), "4/4"),
        "flamenco" to LessonCoverStyle.StrumPattern("flamenco", listOf("⇣", "⇣", "⇣", "↑", "↓"), "4/4"),
        "newyear-countdown" to LessonCoverStyle.StrumPattern("newyear-countdown", listOf("🎆", "↓", "↓", "↑", "↑", "↓↑"), "4/4"),
        "tet-fest" to LessonCoverStyle.StrumPattern("tet-fest", listOf("🌸", "↓", "↓", "↑", "↑", "↓↑"), "4/4"),
        "pop-guide" to LessonCoverStyle.StrumPattern("pop-guide", listOf("↓", "—", "↓", "↑", "—", "↑", "↓", "↑"), "4/4"),
        "valse-guide" to LessonCoverStyle.StrumPattern("valse-guide", listOf("Bùm", "↓", "↓", "↓↑"), "3/4 · 4/4"),
        "bossa-guide" to LessonCoverStyle.StrumPattern("bossa-guide", listOf("p", "✕", "↑", "p+ima"), "4/4"),
        "latin-guide" to LessonCoverStyle.StrumPattern("latin-guide", listOf("⇣", "⇣", "⇣", "↑", "✕"), "4/4")
    )

    private val CHORD_SPEC_BY_KEY: Map<String, LessonCoverStyle> by lazy {
        listOf(
            LessonCoverStyle.ChordCards(listOf("Em", "Am", "C", "G"), null),
            LessonCoverStyle.ChordCards(listOf("Em", "Am"), null),
            LessonCoverStyle.ChordCards(listOf("Em", "C", "G"), null),
            LessonCoverStyle.ChordCards(listOf("C", "G"), null),
            LessonCoverStyle.ChordCards(listOf("C", "G", "D"), null),
            LessonCoverStyle.ChordCards(listOf("Am", "C", "D", "F"), null),
            LessonCoverStyle.ChordCards(listOf("E", "A", "Dm"), null),
            LessonCoverStyle.ChordCards(listOf("Am", "Dm", "E"), null),
            LessonCoverStyle.ChordCards(listOf("C", "Am", "G", "Em"), null),
            LessonCoverStyle.ChordCards(listOf("C", "Am", "Dm", "G7"), null),
            LessonCoverStyle.ChordCards(listOf("F·chặn"), 1),
            LessonCoverStyle.ChordCards(listOf("F·chặn", "Bm"), 1),
            LessonCoverStyle.ChordCards(listOf("F·chặn", "F#m"), 2),
            LessonCoverStyle.ChordCards(listOf("F·chặn", "C", "Am", "G"), 1),
            LessonCoverStyle.ChordCards(listOf("Bm", "G", "D", "A"), 2),
            LessonCoverStyle.ChordCards(listOf("F·chặn", "Bm", "F#m", "B7"), 1)
        ).associateBy { key(it) }
    }

    private val FINGER_SPEC_BY_KEY: Map<String, LessonCoverStyle> by lazy {
        listOf(
            LessonCoverStyle.FingerstylePattern("p · i · m · a", listOf("p", "i", "m", "a", "m", "i")),
            LessonCoverStyle.FingerstylePattern("Thế tay p·i·m·a", listOf("p", "i", "m", "a")),
            LessonCoverStyle.FingerstylePattern("6 Dây buông", listOf("E", "A", "D", "G", "B", "e")),
            LessonCoverStyle.FingerstylePattern("Blues Am", listOf("p", "i", "m", "i", "m", "a")),
            LessonCoverStyle.FingerstylePattern("Bass & Giai điệu", listOf("p", "i", "m", "p", "a", "m")),
            LessonCoverStyle.FingerstylePattern("Travis Picking", listOf("p", "m", "p", "i", "p", "a")),
            LessonCoverStyle.FingerstylePattern("Tirando · Apoyando", listOf("i", "m", "i", "m")),
            LessonCoverStyle.FingerstylePattern("Travis Bass", listOf("p", "i", "p", "m")),
            LessonCoverStyle.FingerstylePattern("Phím 1 · 2 · 3 · 4", listOf("1", "2", "3", "4")),
            LessonCoverStyle.FingerstylePattern("5 Nốt Am (5–8)", listOf("A", "C", "D", "E", "G")),
            LessonCoverStyle.FingerstylePattern("Ngón trụ 1 · 2", listOf("1⚓", "2", "3", "1⚓")),
            LessonCoverStyle.FingerstylePattern("Ngũ cung C·D·E·G·A", listOf("C", "D", "E", "G", "A"))
        ).associateBy { key(it) }
    }

    fun coverSpecForKey(key: String): LessonCoverStyle {
        if (key.startsWith("composer_")) {
            val meta = SONG_METADATA_BY_ASSET[key]
            if (meta != null) {
                return LessonCoverStyle.ComposerPortrait(asset = key, artist = meta.first, year = meta.second)
            }
        }
        return when (key) {
            "vec_master_trio" -> LessonCoverStyle.MasterTrio
            "vec_fret_openStrings" -> LessonCoverStyle.FretboardNotes("openStrings")
            "vec_fret_frets1234" -> LessonCoverStyle.FretboardNotes("frets1234")
            "vec_fret_pentatonicBox" -> LessonCoverStyle.FretboardNotes("pentatonicBox")
            "vec_fret_cMajorScale" -> LessonCoverStyle.FretboardNotes("cMajorScale")
            "vec_fret_chordGrid18" -> LessonCoverStyle.FretboardNotes("chordGrid18")
            "vec_fret_capoFret2" -> LessonCoverStyle.FretboardNotes("capoFret2")
            "vec_sheet_tab" -> LessonCoverStyle.SheetAndTab("tab")
            "vec_sheet_staff" -> LessonCoverStyle.SheetAndTab("staff")
            "vec_sheet_rhythm" -> LessonCoverStyle.SheetAndTab("rhythm")
            "vec_studio_chordTrainer",
            "vec_studio_metronome",
            "vec_studio_scaleJam",
            "vec_studio_earTrainer" -> LessonCoverStyle.StudioVector(key.removePrefix("vec_studio_"))
            else -> when {
                key.startsWith("vec_strum_") -> {
                    val style = key.removePrefix("vec_strum_")
                    STRUM_SPEC_BY_STYLE[style]
                        ?: LessonCoverStyle.StrumPattern(style, listOf("↓", "↓", "↑", "↑", "↓", "↑"), "4/4")
                }
                key.startsWith("vec_chords_") ->
                    CHORD_SPEC_BY_KEY[key] ?: LessonCoverStyle.ChordCards(listOf("Em", "Am", "C", "G"), null)
                key.startsWith("vec_finger_") ->
                    FINGER_SPEC_BY_KEY[key] ?: LessonCoverStyle.FingerstylePattern("p · i · m · a", listOf("p", "i", "m", "a"))
                else -> LessonCoverStyle.ChordCards(listOf("Em", "Am"), null)
            }
        }
    }
}
