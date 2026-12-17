import Foundation

enum LessonCoverStyle: Equatable, Hashable {
    case composerPortrait(asset: String, artist: String, year: Int?)
    case masterTrio
    case chordCards(names: [String], barreFret: Int?)
    case fretboardNotes(mode: String)
    case strumPattern(style: String, arrows: [String], meter: String)
    case fingerstylePattern(label: String, pattern: [String])
    case sheetAndTab(mode: String)
    case studioVector(tool: String)
}

enum LessonArtwork {
    static let allComposerAssets: [String] = [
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
        "composer_strauss_1875",
        "composer_strauss_sr_1848",
        "composer_handel_1749",
    ]

    static let allAssetNames: [String] = allComposerAssets

    private static let songMetadataByAsset: [String: (artist: String, year: Int)] = [
        "composer_beethoven_1804": ("Ludwig van Beethoven", 1810),
        "composer_beethoven_1820": ("Ludwig van Beethoven", 1824),
        "composer_tarrega_1891": ("Francisco Tárrega", 1891),
        "composer_tarrega_1900": ("Francisco Tárrega", 1899),
        "composer_brahms_1866": ("Johannes Brahms", 1868),
        "composer_burns_1787": ("Robert Burns", 1788),
        "composer_mozart_1780": ("Wolfgang Amadeus Mozart", 1781),
        "composer_bach_1746": ("J.S. Bach & C. Petzold", 1725),
        "composer_pachelbel_1680": ("Johann Pachelbel", 1680),
        "composer_gruber_1846": ("Franz Xaver Gruber", 1818),
        "composer_pierpont_1857": ("James Lord Pierpont", 1857),
        "composer_hill_1893": ("Mildred & Patty Hill", 1893),
        "composer_newton_1772": ("John Newton", 1772),
        "composer_sor_spain": ("Fernando Sor · Tây Ban Nha", 1890),
        "composer_renaissance_1580": ("Dân ca cổ điển Anh", 1580),
        "composer_vermeer_1672": ("Dân ca cổ điển Anh", 1670),
        "composer_carol_1823": ("William Sandys · Dân ca Anh", 1823),
        "composer_petrie_1855": ("George Petrie · Dân ca Ireland", 1855),
        "composer_folk_1933": ("Dân ca Folk Mỹ", 1933),
        "composer_vn_beodat": ("Dân ca Việt Nam", 1850),
        "composer_vn_trongcom": ("Dân ca Việt Nam", 1860),
        "composer_vn_lycaybong": ("Dân ca Nam Bộ", 1880),
        "composer_vn_caytrucxinh": ("Quan họ Bắc Ninh", 1840),
        "composer_vn_lynguao": ("Dân ca Nam Bộ", 1875),
        "composer_vn_tet_hoixuan": ("Nhạc Tết Cổ Truyền", 1890),
        "composer_vivaldi_1723": ("Antonio Vivaldi", 1725),
        "composer_strauss_1875": ("Johann Strauss II", 1867),
        "composer_strauss_sr_1848": ("Johann Strauss I", 1848),
        "composer_handel_1749": ("George Frideric Handel", 1749),
    ]

    private static let songAssetByID: [String: String] = [
        "song-fur-elise": "composer_beethoven_1804",
        "song-ode-to-joy": "composer_beethoven_1820",
        "song-lagrima": "composer_tarrega_1891",
        "song-adelita": "composer_tarrega_1900",
        "song-brahms-lullaby": "composer_brahms_1866",
        "song-auld-lang-syne": "composer_burns_1787",
        "song-twinkle": "composer_mozart_1780",
        "song-minuet-in-g": "composer_bach_1746",
        "song-pachelbel-canon": "composer_pachelbel_1680",
        "song-silent-night": "composer_gruber_1846",
        "song-jingle-bells": "composer_pierpont_1857",
        "song-happy-birthday": "composer_hill_1893",
        "song-amazing-grace": "composer_newton_1772",
        "song-romance-intro": "composer_sor_spain",
        "song-greensleeves": "composer_renaissance_1580",
        "song-scarborough-fair": "composer_vermeer_1672",
        "song-first-noel": "composer_carol_1823",
        "song-londonderry-air": "composer_petrie_1855",
        "song-rising-sun": "composer_folk_1933",
        "song-beo-dat-may-troi": "composer_vn_beodat",
        "song-trong-com": "composer_vn_trongcom",
        "song-ly-cay-bong": "composer_vn_lycaybong",
        "song-cay-truc-xinh": "composer_vn_caytrucxinh",
        "song-ly-ngua-o": "composer_vn_lynguao",
        "song-tet-hoi-xuan": "composer_vn_tet_hoixuan",
        "song-vivaldi-spring": "composer_vivaldi_1723",
        "song-strauss-spring-waltz": "composer_strauss_1875",
        "song-radetzky-new-year": "composer_strauss_sr_1848",
        "song-handel-fireworks": "composer_handel_1749",
    ]

    static func coverSpec(forUnit unitID: String) -> LessonCoverStyle {
        switch unitID {
        case "chords":
            return .chordCards(names: ["Em", "Am", "C", "G"], barreFret: nil)
        case "notes":
            return .fretboardNotes(mode: "openStrings")
        case "strum-styles":
            return .strumPattern(style: "pop", arrows: ["↓", "↓", "↑", "↑", "↓", "↑"], meter: "4/4")
        case "fingerstyle":
            return .fingerstylePattern(label: "p · i · m · a", pattern: ["p", "i", "m", "a", "m", "i"])
        case "reading":
            return .sheetAndTab(mode: "staff")
        case "songs":
            return .masterTrio
        case "lead-barre":
            return .fretboardNotes(mode: "pentatonicBox")
        case "chord-library":
            return .fretboardNotes(mode: "chordGrid18")
        default:
            return .chordCards(names: ["Em", "Am"], barreFret: nil)
        }
    }

    static func coverSpec(forLesson lesson: GuitarLesson) -> LessonCoverStyle {
        if let asset = lesson.credit?.portraitAsset ?? songAssetByID[lesson.id] {
            let meta = songMetadataByAsset[asset]
            let artist = lesson.credit?.artist ?? lesson.credit?.composer ?? meta?.artist ?? ""
            let year = lesson.credit?.year ?? meta?.year
            return .composerPortrait(asset: asset, artist: artist, year: year)
        }

        switch lesson.id {
        // Notes & fretting
        case "melody-first-light": return .sheetAndTab(mode: "tab")
        case "melody-quiet-river": return .fretboardNotes(mode: "cMajorScale")
        case "melody-evening-star": return .sheetAndTab(mode: "rhythm")
        case "open-strings-01":
            return .fretboardNotes(mode: "openStrings")
        case "open-strings-02":
            return .fingerstylePattern(label: "6 Dây buông", pattern: ["E", "A", "D", "G", "B", "e"])
        case "fret-1234":
            return .fretboardNotes(mode: "frets1234")
        case "notes-s1":
            return .sheetAndTab(mode: "tab")
        case "notes-s2":
            return .fretboardNotes(mode: "cMajorScale")

        // Chords & barre
        case "chords-em-am":
            return .chordCards(names: ["Em", "Am"], barreFret: nil)
        case "strum-em-am-quarters":
            return .strumPattern(style: "quarters", arrows: ["↓", "↓", "↓", "↓"], meter: "4/4")
        case "strum-c-g":
            return .chordCards(names: ["C", "G"], barreFret: nil)
        case "strum-g-d-em-c":
            return .strumPattern(style: "folk", arrows: ["↓", "↓", "↑", "↑", "↓", "↑"], meter: "4/4")
        case "chords-anchor-c-am-dm-g7":
            return .chordCards(names: ["C", "Am", "Dm", "G7"], barreFret: nil)
        case "strum-am-dm-e":
            return .chordCards(names: ["Am", "Dm", "E"], barreFret: nil)
        case "strum-f-barre":
            return .chordCards(names: ["F·chặn"], barreFret: 1)
        case "barre-f-c-am-g":
            return .chordCards(names: ["F·chặn", "C", "Am", "G"], barreFret: 1)
        case "barre-bm-g-d-a":
            return .chordCards(names: ["Bm", "G", "D", "A"], barreFret: 2)

        // Lead & scales
        case "scale-am-pentatonic":
            return .fretboardNotes(mode: "pentatonicBox")
        case "scale-c-major-open":
            return .fretboardNotes(mode: "cMajorScale")
        case "lead-blues-riff":
            return .fingerstylePattern(label: "Blues Am", pattern: ["p", "i", "m", "i", "m", "a"])

        // Fingerstyle
        case "fingerstyle-pima":
            return .fingerstylePattern(label: "p · i · m · a", pattern: ["p", "i", "m", "a", "m", "i"])
        case "fs-arpeggio-c-am-g-em":
            return .chordCards(names: ["C", "Am", "G", "Em"], barreFret: nil)
        case "fs-vn-pentatonic":
            return .fingerstylePattern(label: "Ngũ cung C·D·E·G·A", pattern: ["C", "D", "E", "G", "A"])
        case "fingerstyle-bass-melody":
            return .fingerstylePattern(label: "Bass & Giai điệu", pattern: ["p", "i", "m", "p", "a", "m"])
        case "fs-travis-c-g":
            return .fingerstylePattern(label: "Travis Picking", pattern: ["p", "m", "p", "i", "p", "a"])

        // 9 Strum styles (each unique)
        case "strum-style-pop":
            return .strumPattern(style: "pop", arrows: ["↓", "↓", "↑", "↑", "↓", "↑"], meter: "4/4")
        case "strum-style-ballad":
            return .strumPattern(style: "ballad", arrows: ["↓", "↓", "↑", "↑", "↓", "↓↑"], meter: "4/4")
        case "strum-style-slow-rock":
            return .strumPattern(style: "slowrock", arrows: ["↓", "↓", "↑", "↓", "↓", "↑"], meter: "6/8")
        case "strum-style-valse":
            return .strumPattern(style: "valse", arrows: ["p", "↓", "↓"], meter: "3/4")
        case "strum-style-bolero":
            return .strumPattern(style: "bolero", arrows: ["p", "↓↑", "p", "↓", "p", "↓"], meter: "4/4")
        case "strum-style-reggae":
            return .strumPattern(style: "reggae", arrows: ["p", "↓", "✕", "↓", "p", "↓"], meter: "4/4")
        case "strum-style-bossa-nova":
            return .strumPattern(style: "bossa", arrows: ["p+ima", "ima", "p", "ima"], meter: "4/4")
        case "strum-style-rumba":
            return .strumPattern(style: "rumba", arrows: ["↓", "↑", "✕", "↑", "↓↑", "↓"], meter: "4/4")
        case "strum-style-flamenco":
            return .strumPattern(style: "flamenco", arrows: ["⇣", "⇣", "⇣", "↑", "↓"], meter: "4/4")
        case "strum-newyear-countdown":
            return .strumPattern(style: "newyear-countdown", arrows: ["🎆", "↓", "↓", "↑", "↑", "↓↑"], meter: "4/4")
        case "strum-tet-festival":
            return .strumPattern(style: "tet-fest", arrows: ["🌸", "↓", "↓", "↑", "↑", "↓↑"], meter: "4/4")

        default:
            if let unit = lesson.unit {
                return coverSpec(forUnit: unit)
            }
            switch lesson.track {
            case .basics: return .fretboardNotes(mode: "openStrings")
            case .fingers: return .fretboardNotes(mode: "frets1234")
            case .chords: return .chordCards(names: ["Em", "Am", "C", "G"], barreFret: nil)
            case .fingerstyle: return .fingerstylePattern(label: "p · i · m · a", pattern: ["p", "i", "m", "a"])
            }
        }
    }

    static func coverSpec(forTheory card: TheoryCard) -> LessonCoverStyle {
        switch card.id {
        case "th-strings":
            return .fretboardNotes(mode: "openStrings")
        case "th-frets":
            return .fingerstylePattern(label: "Phím 1 · 2 · 3 · 4", pattern: ["1", "2", "3", "4"])
        case "th-chord-diagram":
            return .chordCards(names: ["Em", "C", "G"], barreFret: nil)
        case "th-tab":
            return .sheetAndTab(mode: "tab")
        case "th-rhythm":
            return .sheetAndTab(mode: "rhythm")
        case "th-staff":
            return .sheetAndTab(mode: "staff")
        case "th-pima":
            return .fingerstylePattern(label: "Thế tay p·i·m·a", pattern: ["p", "i", "m", "a"])
        case "th-barre":
            return .chordCards(names: ["F·chặn", "Bm"], barreFret: 1)
        case "th-classical-stroke":
            return .fingerstylePattern(label: "Tirando · Apoyando", pattern: ["i", "m", "i", "m"])
        case "th-travis":
            return .fingerstylePattern(label: "Travis Bass", pattern: ["p", "i", "p", "m"])
        case "th-strum-pop-ballad":
            return .strumPattern(style: "pop-guide", arrows: ["↓", "—", "↓", "↑", "—", "↑", "↓", "↑"], meter: "4/4")
        case "th-strum-valse-bolero":
            return .strumPattern(style: "valse-guide", arrows: ["Bùm", "↓", "↓", "↓↑"], meter: "3/4 · 4/4")
        case "th-strum-reggae-bossa":
            return .strumPattern(style: "bossa-guide", arrows: ["p", "✕", "↑", "p+ima"], meter: "4/4")
        case "th-strum-latin-flamenco":
            return .strumPattern(style: "latin-guide", arrows: ["⇣", "⇣", "⇣", "↑", "✕"], meter: "4/4")
        case "th-barre-power":
            return .chordCards(names: ["F·chặn", "F#m"], barreFret: 2)
        case "th-pentatonic-box":
            return .fingerstylePattern(label: "5 Nốt Am (5–8)", pattern: ["A", "C", "D", "E", "G"])
        case "th-anchor-fingers":
            return .fingerstylePattern(label: "Ngón trụ 1 · 2", pattern: ["1⚓", "2", "3", "1⚓"])
        case "th-capo-transpose":
            return .fretboardNotes(mode: "capoFret2")
        default:
            return coverSpec(forUnit: card.unit)
        }
    }

    static func coverSpec(forDrill drill: Drill) -> LessonCoverStyle {
        switch drill.id {
        case "q-string-names":
            return .sheetAndTab(mode: "tab")
        case "q-notes-s12":
            return .sheetAndTab(mode: "staff")
        case "q-notes-s34":
            return .sheetAndTab(mode: "staff")
        case "q-find-notes":
            return .fretboardNotes(mode: "frets1234")
        case "q-chords-1":
            return .studioVector(tool: "chordTrainer")
        case "q-chords-2":
            return .chordCards(names: ["C", "G", "D"], barreFret: nil)
        case "q-capo-anchor":
            return .fretboardNotes(mode: "capoFret2")
        case "q-chords-3":
            return .chordCards(names: ["Am", "C", "D", "F"], barreFret: nil)
        case "q-chords-4":
            return .chordCards(names: ["E", "A", "Dm"], barreFret: nil)
        case "q-barre-lead":
            return .chordCards(names: ["F·chặn", "Bm", "F#m", "B7"], barreFret: 1)
        case "q-tab-1":
            return .fretboardNotes(mode: "frets1234")
        case "q-rhythm-1":
            return .studioVector(tool: "metronome")
        case "q-staff-1":
            return .fretboardNotes(mode: "cMajorScale")
        case "q-staff-tab":
            return .sheetAndTab(mode: "tab")
        case "q-final-mix":
            return .fretboardNotes(mode: "chordGrid18")
        default:
            return coverSpec(forUnit: drill.unit)
        }
    }

    static func coverSpec(forItem item: CurriculumItem) -> LessonCoverStyle {
        switch item {
        case .lesson(let lesson): return coverSpec(forLesson: lesson)
        case .drill(let drill): return coverSpec(forDrill: drill)
        case .theory(let card): return coverSpec(forTheory: card)
        }
    }

    static func coverSpec(forStudioTool toolID: String) -> LessonCoverStyle {
        .studioVector(tool: toolID)
    }

    static func key(for spec: LessonCoverStyle) -> String {
        switch spec {
        case .composerPortrait(let asset, _, _):
            return asset
        case .masterTrio:
            return "vec_master_trio"
        case .chordCards(let names, let barreFret):
            let barreTag = barreFret.map { "_b\($0)" } ?? ""
            return "vec_chords_\(names.joined(separator: "_").lowercased())\(barreTag)"
        case .fretboardNotes(let mode):
            return "vec_fret_\(mode)"
        case .strumPattern(let style, _, _):
            return "vec_strum_\(style)"
        case .fingerstylePattern(let label, _):
            let slug = label.lowercased().replacingOccurrences(of: " ", with: "_")
            return "vec_finger_\(slug)"
        case .sheetAndTab(let mode):
            return "vec_sheet_\(mode)"
        case .studioVector(let tool):
            return "vec_studio_\(tool)"
        }
    }

    static func coverSpec(forKey key: String) -> LessonCoverStyle {
        if key.hasPrefix("composer_"), let meta = songMetadataByAsset[key] {
            return .composerPortrait(asset: key, artist: meta.artist, year: meta.year)
        }
        switch key {
        case "vec_master_trio":
            return .masterTrio
        case "vec_fret_openStrings":
            return .fretboardNotes(mode: "openStrings")
        case "vec_fret_frets1234":
            return .fretboardNotes(mode: "frets1234")
        case "vec_fret_pentatonicBox":
            return .fretboardNotes(mode: "pentatonicBox")
        case "vec_fret_cMajorScale":
            return .fretboardNotes(mode: "cMajorScale")
        case "vec_fret_chordGrid18":
            return .fretboardNotes(mode: "chordGrid18")
        case "vec_fret_capoFret2":
            return .fretboardNotes(mode: "capoFret2")
        case "vec_sheet_tab":
            return .sheetAndTab(mode: "tab")
        case "vec_sheet_staff":
            return .sheetAndTab(mode: "staff")
        case "vec_sheet_rhythm":
            return .sheetAndTab(mode: "rhythm")
        case "vec_studio_chordTrainer", "vec_studio_metronome", "vec_studio_scaleJam", "vec_studio_earTrainer":
            return .studioVector(tool: String(key.dropFirst("vec_studio_".count)))
        default:
            if key.hasPrefix("vec_strum_") {
                let style = String(key.dropFirst("vec_strum_".count))
                return strumSpecByStyle[style] ?? .strumPattern(style: style, arrows: ["↓", "↓", "↑", "↑", "↓", "↑"], meter: "4/4")
            }
            if key.hasPrefix("vec_chords_") {
                return chordSpecByKey[key] ?? .chordCards(names: ["Em", "Am", "C", "G"], barreFret: nil)
            }
            if key.hasPrefix("vec_finger_") {
                return fingerSpecByKey[key] ?? .fingerstylePattern(label: "p · i · m · a", pattern: ["p", "i", "m", "a"])
            }
            return .chordCards(names: ["Em", "Am"], barreFret: nil)
        }
    }

    private static let strumSpecByStyle: [String: LessonCoverStyle] = [
        "quarters": .strumPattern(style: "quarters", arrows: ["↓", "↓", "↓", "↓"], meter: "4/4"),
        "folk": .strumPattern(style: "folk", arrows: ["↓", "↓", "↑", "↑", "↓", "↑"], meter: "4/4"),
        "pop": .strumPattern(style: "pop", arrows: ["↓", "↓", "↑", "↑", "↓", "↑"], meter: "4/4"),
        "ballad": .strumPattern(style: "ballad", arrows: ["↓", "↓", "↑", "↑", "↓", "↓↑"], meter: "4/4"),
        "slowrock": .strumPattern(style: "slowrock", arrows: ["↓", "↓", "↑", "↓", "↓", "↑"], meter: "6/8"),
        "valse": .strumPattern(style: "valse", arrows: ["p", "↓", "↓"], meter: "3/4"),
        "bolero": .strumPattern(style: "bolero", arrows: ["p", "↓↑", "p", "↓", "p", "↓"], meter: "4/4"),
        "reggae": .strumPattern(style: "reggae", arrows: ["p", "↓", "✕", "↓", "p", "↓"], meter: "4/4"),
        "bossa": .strumPattern(style: "bossa", arrows: ["p+ima", "ima", "p", "ima"], meter: "4/4"),
        "rumba": .strumPattern(style: "rumba", arrows: ["↓", "↑", "✕", "↑", "↓↑", "↓"], meter: "4/4"),
        "flamenco": .strumPattern(style: "flamenco", arrows: ["⇣", "⇣", "⇣", "↑", "↓"], meter: "4/4"),
        "newyear-countdown": .strumPattern(style: "newyear-countdown", arrows: ["🎆", "↓", "↓", "↑", "↑", "↓↑"], meter: "4/4"),
        "tet-fest": .strumPattern(style: "tet-fest", arrows: ["🌸", "↓", "↓", "↑", "↑", "↓↑"], meter: "4/4"),
        "pop-guide": .strumPattern(style: "pop-guide", arrows: ["↓", "—", "↓", "↑", "—", "↑", "↓", "↑"], meter: "4/4"),
        "valse-guide": .strumPattern(style: "valse-guide", arrows: ["Bùm", "↓", "↓", "↓↑"], meter: "3/4 · 4/4"),
        "bossa-guide": .strumPattern(style: "bossa-guide", arrows: ["p", "✕", "↑", "p+ima"], meter: "4/4"),
        "latin-guide": .strumPattern(style: "latin-guide", arrows: ["⇣", "⇣", "⇣", "↑", "✕"], meter: "4/4"),
    ]

    private static let chordSpecByKey: [String: LessonCoverStyle] = {
        let specs: [LessonCoverStyle] = [
            .chordCards(names: ["Em", "Am", "C", "G"], barreFret: nil),
            .chordCards(names: ["Em", "Am"], barreFret: nil),
            .chordCards(names: ["Em", "C", "G"], barreFret: nil),
            .chordCards(names: ["C", "G"], barreFret: nil),
            .chordCards(names: ["C", "G", "D"], barreFret: nil),
            .chordCards(names: ["Am", "C", "D", "F"], barreFret: nil),
            .chordCards(names: ["E", "A", "Dm"], barreFret: nil),
            .chordCards(names: ["Am", "Dm", "E"], barreFret: nil),
            .chordCards(names: ["C", "Am", "G", "Em"], barreFret: nil),
            .chordCards(names: ["C", "Am", "Dm", "G7"], barreFret: nil),
            .chordCards(names: ["F·chặn"], barreFret: 1),
            .chordCards(names: ["F·chặn", "Bm"], barreFret: 1),
            .chordCards(names: ["F·chặn", "F#m"], barreFret: 2),
            .chordCards(names: ["F·chặn", "C", "Am", "G"], barreFret: 1),
            .chordCards(names: ["Bm", "G", "D", "A"], barreFret: 2),
            .chordCards(names: ["F·chặn", "Bm", "F#m", "B7"], barreFret: 1),
        ]
        var dict: [String: LessonCoverStyle] = [:]
        for spec in specs {
            dict[key(for: spec)] = spec
        }
        return dict
    }()

    private static let fingerSpecByKey: [String: LessonCoverStyle] = {
        let specs: [LessonCoverStyle] = [
            .fingerstylePattern(label: "p · i · m · a", pattern: ["p", "i", "m", "a", "m", "i"]),
            .fingerstylePattern(label: "Thế tay p·i·m·a", pattern: ["p", "i", "m", "a"]),
            .fingerstylePattern(label: "6 Dây buông", pattern: ["E", "A", "D", "G", "B", "e"]),
            .fingerstylePattern(label: "Blues Am", pattern: ["p", "i", "m", "i", "m", "a"]),
            .fingerstylePattern(label: "Bass & Giai điệu", pattern: ["p", "i", "m", "p", "a", "m"]),
            .fingerstylePattern(label: "Travis Picking", pattern: ["p", "m", "p", "i", "p", "a"]),
            .fingerstylePattern(label: "Tirando · Apoyando", pattern: ["i", "m", "i", "m"]),
            .fingerstylePattern(label: "Travis Bass", pattern: ["p", "i", "p", "m"]),
            .fingerstylePattern(label: "Phím 1 · 2 · 3 · 4", pattern: ["1", "2", "3", "4"]),
            .fingerstylePattern(label: "5 Nốt Am (5–8)", pattern: ["A", "C", "D", "E", "G"]),
            .fingerstylePattern(label: "Ngón trụ 1 · 2", pattern: ["1⚓", "2", "3", "1⚓"]),
            .fingerstylePattern(label: "Ngũ cung C·D·E·G·A", pattern: ["C", "D", "E", "G", "A"]),
        ]
        var dict: [String: LessonCoverStyle] = [:]
        for spec in specs {
            dict[key(for: spec)] = spec
        }
        return dict
    }()

    static func forUnit(_ unitID: String) -> String { key(for: coverSpec(forUnit: unitID)) }
    static func forLesson(_ lesson: GuitarLesson) -> String { key(for: coverSpec(forLesson: lesson)) }
    static func forTheory(_ card: TheoryCard) -> String { key(for: coverSpec(forTheory: card)) }
    static func forDrill(_ drill: Drill) -> String { key(for: coverSpec(forDrill: drill)) }
    static func forItem(_ item: CurriculumItem) -> String { key(for: coverSpec(forItem: item)) }
    static func forStudioTool(_ toolID: String) -> String { key(for: coverSpec(forStudioTool: toolID)) }
}
