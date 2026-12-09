import Foundation

enum LessonArtwork {
    static let allAssetNames: [String] = [
        "art_unit_chords",
        "art_unit_notes",
        "art_unit_strum",
        "art_unit_fingerstyle",
        "art_unit_reading",
        "art_unit_songs",
        "art_unit_lead",
        "art_unit_chord_library",
        "art_tech_fretting",
        "art_tech_barre",
        "art_style_ballad_sunset",
        "art_style_latin_flamenco",
        "art_song_starry_carol",
        "art_song_classical_salon",
        "art_song_celtic_meadow",
        "art_song_spanish_courtyard",
        "art_studio_metronome",
        "art_studio_headphones"
    ]

    static func forUnit(_ unitID: String) -> String {
        switch unitID {
        case "chords": return "art_unit_chords"
        case "notes": return "art_unit_notes"
        case "strum-styles": return "art_unit_strum"
        case "fingerstyle": return "art_unit_fingerstyle"
        case "reading": return "art_unit_reading"
        case "songs": return "art_unit_songs"
        case "lead-barre": return "art_unit_lead"
        case "chord-library": return "art_unit_chord_library"
        default: return "art_unit_chords"
        }
    }

    static func forLesson(_ lesson: GuitarLesson) -> String {
        switch lesson.id {
        // Notes & fretting
        case "open-strings-01", "notes-s2", "scale-c-major-open", "fingerstyle-bass-melody":
            return "art_unit_notes"
        case "open-strings-02":
            return "art_unit_fingerstyle"
        case "fret-1234", "notes-s1", "chords-em-am":
            return "art_tech_fretting"

        // Chords & progressions
        case "strum-c-g", "fs-arpeggio-c-am-g-em":
            return "art_unit_chords"
        case "strum-em-am-quarters", "strum-am-dm-e":
            return "art_unit_strum"
        case "strum-g-d-em-c":
            return "art_unit_songs"
        case "barre-bm-g-d-a":
            return "art_unit_chord_library"
        case "strum-f-barre", "barre-f-c-am-g":
            return "art_tech_barre"

        // Lead & scales
        case "scale-am-pentatonic", "lead-blues-riff":
            return "art_unit_lead"

        // Fingerstyle
        case "fingerstyle-pima", "fs-travis-c-g":
            return "art_unit_fingerstyle"

        // 9 Strum styles (thematic & zero adjacent duplicates in both strum-styles unit and LibraryView)
        case "strum-style-pop", "strum-style-reggae":
            return "art_unit_strum"
        case "strum-style-ballad", "strum-style-bossa-nova":
            return "art_style_ballad_sunset"
        case "strum-style-slow-rock":
            return "art_studio_metronome"
        case "strum-style-valse":
            return "art_song_classical_salon"
        case "strum-style-bolero", "strum-style-rumba":
            return "art_style_latin_flamenco"
        case "strum-style-flamenco":
            return "art_song_spanish_courtyard"

        // Songs (thematic & zero adjacent duplicates in both songs/fingerstyle units and LibraryView)
        case "song-ode-to-joy", "song-happy-birthday":
            return "art_unit_songs"
        case "song-jingle-bells":
            return "art_unit_strum"
        case "song-twinkle", "song-first-noel", "song-brahms-lullaby", "song-silent-night":
            return "art_song_starry_carol"
        case "song-auld-lang-syne", "song-rising-sun":
            return "art_style_ballad_sunset"
        case "song-pachelbel-canon", "song-minuet-in-g":
            return "art_song_classical_salon"
        case "song-greensleeves", "song-amazing-grace", "song-londonderry-air":
            return "art_song_celtic_meadow"
        case "song-scarborough-fair", "song-fur-elise":
            return "art_unit_fingerstyle"
        case "song-lagrima", "song-romance-intro":
            return "art_song_spanish_courtyard"
        case "song-adelita":
            return "art_style_latin_flamenco"

        default:
            if let unit = lesson.unit {
                return forUnit(unit)
            }
            switch lesson.track {
            case .basics: return "art_unit_notes"
            case .fingers: return "art_tech_fretting"
            case .chords: return "art_unit_chords"
            case .fingerstyle: return "art_unit_fingerstyle"
            }
        }
    }

    static func forTheory(_ card: TheoryCard) -> String {
        switch card.id {
        case "th-strings": return "art_unit_notes"
        case "th-frets", "th-tab", "th-pima": return "art_unit_reading"
        case "th-chord-diagram": return "art_unit_chord_library"
        case "th-barre": return "art_tech_fretting"
        case "th-rhythm", "th-travis": return "art_studio_metronome"
        case "th-staff": return "art_song_classical_salon"
        case "th-classical-stroke", "th-strum-latin-flamenco": return "art_song_spanish_courtyard"
        case "th-strum-pop-ballad", "th-barre-power": return "art_unit_chords"
        case "th-strum-valse-bolero", "th-pentatonic-box": return "art_unit_reading"
        case "th-strum-reggae-bossa": return "art_studio_headphones"
        default: return forUnit(card.unit)
        }
    }

    static func forDrill(_ drill: Drill) -> String {
        switch drill.id {
        case "q-string-names", "q-notes-s34", "q-chords-3": return "art_studio_headphones"
        case "q-notes-s12": return "art_unit_reading"
        case "q-find-notes", "q-tab-1", "q-barre-lead": return "art_tech_fretting"
        case "q-chords-1": return "art_unit_chords"
        case "q-chords-2", "q-chords-4": return "art_unit_chord_library"
        case "q-rhythm-1": return "art_unit_strum"
        case "q-staff-1": return "art_unit_reading"
        case "q-staff-tab": return "art_unit_notes"
        case "q-final-mix": return "art_unit_songs"
        default: return forUnit(drill.unit)
        }
    }

    static func forItem(_ item: CurriculumItem) -> String {
        switch item {
        case .lesson(let lesson): return forLesson(lesson)
        case .drill(let drill): return forDrill(drill)
        case .theory(let card): return forTheory(card)
        }
    }

    static func forStudioTool(_ toolID: String) -> String {
        switch toolID {
        case "chordTrainer": return "art_unit_chords"
        case "metronome": return "art_studio_metronome"
        case "scaleJam": return "art_unit_lead"
        case "earTrainer": return "art_studio_headphones"
        default: return "art_unit_chords"
        }
    }
}
