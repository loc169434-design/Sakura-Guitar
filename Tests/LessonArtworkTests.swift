import Foundation

enum LessonArtworkTests {
    static func runMappings(_ curriculum: Curriculum) {
        let validComposerAssets = Set(LessonArtwork.allComposerAssets)
        precondition(validComposerAssets.count == 29, "Expected 29 unique composer portrait assets, got \(validComposerAssets.count)")

        for unit in curriculum.units {
            let spec = LessonArtwork.coverSpec(forUnit: unit.id)
            let key = LessonArtwork.forUnit(unit.id)
            precondition(!key.isEmpty, "Empty artwork key for unit \(unit.id)")
            precondition(LessonArtwork.coverSpec(forKey: key) == spec, "Roundtrip mismatch for unit \(unit.id)")

            var previousSpec: LessonCoverStyle?
            for itemID in unit.items {
                guard let item = curriculum.item(itemID) else {
                    preconditionFailure("Missing item \(itemID) in unit \(unit.id)")
                }
                let itemSpec = LessonArtwork.coverSpec(forItem: item)
                let itemKey = LessonArtwork.forItem(item)
                precondition(!itemKey.isEmpty, "Empty artwork key for item \(itemID)")
                precondition(LessonArtwork.coverSpec(forKey: itemKey) == itemSpec, "Roundtrip mismatch for item \(itemID)")
                if let prev = previousSpec {
                    precondition(itemSpec != prev, "Adjacent items share coverSpec in unit \(unit.id): \(itemID)")
                }
                previousSpec = itemSpec
            }
        }

        let chordLibSpec = LessonArtwork.coverSpec(forUnit: "chord-library")
        precondition(chordLibSpec == .fretboardNotes(mode: "chordGrid18"), "Unexpected chord-library coverSpec")

        let songsUnit = curriculum.units.first { $0.id == "songs" }
        precondition(songsUnit != nil, "Missing songs unit")
        let songIDs = Set(songsUnit?.items ?? [])
        precondition(songIDs.count == 32, "Expected 32 songs in unit:songs, got \(songIDs.count)")

        for songID in songIDs {
            guard let song = curriculum.lesson(songID) else {
                preconditionFailure("Missing song lesson \(songID)")
            }
            guard let credit = song.credit else {
                preconditionFailure("Missing credit on song \(songID)")
            }
            if credit.license == "original" {
                precondition(["melody-first-light", "melody-quiet-river", "melody-evening-star"].contains(songID), "Unexpected original song in unit:songs: \(songID)")
                precondition(credit.composer == "Sakura Guitar" && credit.arranger == "Sakura Guitar", "Original song must credit Sakura Guitar on \(songID)")
                precondition(credit.artist == "Sakura Guitar" && credit.source == "Tools/curriculum/build_curriculum.py", "Missing internal original-work attribution on \(songID)")
                precondition(credit.year == nil && credit.portraitAsset == nil, "Original song must not claim historical composer metadata on \(songID)")
                continue
            }
            precondition(!(credit.artist ?? "").isEmpty, "Missing credit.artist on \(songID)")
            precondition(credit.year != nil, "Missing credit.year on \(songID)")
            precondition(!(credit.eraNote ?? "").isEmpty, "Missing credit.eraNote on \(songID)")
            guard let asset = credit.portraitAsset, validComposerAssets.contains(asset) else {
                preconditionFailure("Missing or invalid credit.portraitAsset on \(songID)")
            }
            let spec = LessonArtwork.coverSpec(forLesson: song)
            if case .composerPortrait(let specAsset, _, _) = spec {
                precondition(specAsset == asset, "Mismatch portraitAsset for \(songID)")
            } else {
                preconditionFailure("Expected composerPortrait coverSpec for \(songID)")
            }
        }

        precondition(curriculum.lessons.count >= 48, "Expected at least 48 lessons")
        for lesson in curriculum.lessons {
            let spec = LessonArtwork.coverSpec(forLesson: lesson)
            let key = LessonArtwork.forLesson(lesson)
            precondition(LessonArtwork.coverSpec(forKey: key) == spec, "Roundtrip mismatch for lesson \(lesson.id)")
        }

        let creditedSongs = curriculum.lessons.filter { $0.credit != nil && $0.credit?.portraitAsset != nil }
        precondition(creditedSongs.count >= 29, "Expected the public-domain and licensed portrait songs to remain credited, got \(creditedSongs.count)")
        var previousSongSpec: LessonCoverStyle?
        for song in creditedSongs {
            let spec = LessonArtwork.coverSpec(forLesson: song)
            if let prev = previousSongSpec {
                precondition(spec != prev, "Adjacent credited songs share coverSpec at \(song.id)")
            }
            previousSongSpec = spec
        }

        let styledLessons = curriculum.lessons.filter { $0.style != nil }
        precondition(styledLessons.count >= 9, "Expected at least 9 styled strum lessons")
        var previousStyleSpec: LessonCoverStyle?
        for strum in styledLessons {
            let spec = LessonArtwork.coverSpec(forLesson: strum)
            if let prev = previousStyleSpec {
                precondition(spec != prev, "Adjacent styled lessons share coverSpec at \(strum.id)")
            }
            previousStyleSpec = spec
        }

        precondition(curriculum.theory.count >= 16, "Expected at least 16 theory cards")
        for card in curriculum.theory {
            let spec = LessonArtwork.coverSpec(forTheory: card)
            let key = LessonArtwork.forTheory(card)
            precondition(LessonArtwork.coverSpec(forKey: key) == spec, "Roundtrip mismatch for theory \(card.id)")
        }

        precondition(curriculum.drills.count >= 14, "Expected at least 14 drills")
        for drill in curriculum.drills {
            let spec = LessonArtwork.coverSpec(forDrill: drill)
            let key = LessonArtwork.forDrill(drill)
            precondition(LessonArtwork.coverSpec(forKey: key) == spec, "Roundtrip mismatch for drill \(drill.id)")
        }

        for toolID in ["chordTrainer", "metronome", "scaleJam", "earTrainer"] {
            let spec = LessonArtwork.coverSpec(forStudioTool: toolID)
            let key = LessonArtwork.forStudioTool(toolID)
            precondition(LessonArtwork.coverSpec(forKey: key) == spec, "Roundtrip mismatch for studio tool \(toolID)")
        }
    }

    static func runAssetsOnDisk() {
        let fm = FileManager.default
        let legacyAIPath = "Sakura Guitar/Assets.xcassets/LessonArt"
        precondition(!fm.fileExists(atPath: legacyAIPath), "AI LessonArt directory must be deleted: \(legacyAIPath)")

        let root = URL(fileURLWithPath: "Sakura Guitar/Assets.xcassets/Composers")
        precondition(fm.fileExists(atPath: root.appendingPathComponent("Contents.json").path), "Missing Composers/Contents.json")
        for name in LessonArtwork.allComposerAssets {
            let imageset = root.appendingPathComponent("\(name).imageset")
            let contents = imageset.appendingPathComponent("Contents.json")
            let jpg = imageset.appendingPathComponent("\(name).jpg")
            precondition(fm.fileExists(atPath: contents.path), "Missing Contents.json for \(name)")
            precondition(fm.fileExists(atPath: jpg.path), "Missing image file for \(name)")
            let attrs = try? fm.attributesOfItem(atPath: jpg.path)
            let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
            precondition(size > 5000, "Portrait file too small/empty for \(name): \(size) bytes")
        }
    }
}
