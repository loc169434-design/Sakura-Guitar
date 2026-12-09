import Foundation

enum LessonArtworkTests {
    static func runMappings(_ curriculum: Curriculum) {
        let validAssets = Set(LessonArtwork.allAssetNames)
        precondition(validAssets.count == 18, "Expected 18 unique LessonArtwork assets, got \(validAssets.count)")

        for unit in curriculum.units {
            let asset = LessonArtwork.forUnit(unit.id)
            precondition(validAssets.contains(asset), "Invalid artwork asset \(asset) for unit \(unit.id)")

            var previousAsset: String?
            for itemID in unit.items {
                guard let item = curriculum.item(itemID) else {
                    preconditionFailure("Missing item \(itemID) in unit \(unit.id)")
                }
                let currentAsset = LessonArtwork.forItem(item)
                precondition(validAssets.contains(currentAsset), "Invalid artwork asset \(currentAsset) for item \(itemID)")
                if let prev = previousAsset {
                    precondition(currentAsset != prev, "Adjacent items share artwork \(currentAsset) in unit \(unit.id): \(itemID)")
                }
                previousAsset = currentAsset
            }
        }
        precondition(validAssets.contains(LessonArtwork.forUnit("chord-library")), "Invalid chord-library unit artwork")

        precondition(curriculum.lessons.count >= 48, "Expected at least 48 lessons")
        for lesson in curriculum.lessons {
            let asset = LessonArtwork.forLesson(lesson)
            precondition(validAssets.contains(asset), "Invalid artwork asset \(asset) for lesson \(lesson.id)")
        }

        let creditedSongs = curriculum.lessons.filter { $0.credit != nil }
        precondition(creditedSongs.count >= 12, "Expected at least 12 credited songs")
        var previousSongAsset: String?
        for song in creditedSongs {
            let asset = LessonArtwork.forLesson(song)
            if let prev = previousSongAsset {
                precondition(asset != prev, "Adjacent credited songs share artwork \(asset) at \(song.id)")
            }
            previousSongAsset = asset
        }

        let styledLessons = curriculum.lessons.filter { $0.style != nil }
        precondition(styledLessons.count >= 9, "Expected at least 9 styled strum lessons")
        var previousStyleAsset: String?
        for strum in styledLessons {
            let asset = LessonArtwork.forLesson(strum)
            if let prev = previousStyleAsset {
                precondition(asset != prev, "Adjacent styled lessons share artwork \(asset) at \(strum.id)")
            }
            previousStyleAsset = asset
        }

        precondition(curriculum.theory.count >= 16, "Expected at least 16 theory cards")
        for card in curriculum.theory {
            let asset = LessonArtwork.forTheory(card)
            precondition(validAssets.contains(asset), "Invalid artwork asset \(asset) for theory \(card.id)")
        }

        precondition(curriculum.drills.count >= 14, "Expected at least 14 drills")
        for drill in curriculum.drills {
            let asset = LessonArtwork.forDrill(drill)
            precondition(validAssets.contains(asset), "Invalid artwork asset \(asset) for drill \(drill.id)")
        }

        for toolID in ["chordTrainer", "metronome", "scaleJam", "earTrainer"] {
            let asset = LessonArtwork.forStudioTool(toolID)
            precondition(validAssets.contains(asset), "Invalid artwork asset \(asset) for studio tool \(toolID)")
        }
    }

    static func runAssetsOnDisk() {
        let fm = FileManager.default
        let root = URL(fileURLWithPath: "Sakura Guitar/Assets.xcassets/LessonArt")
        for name in LessonArtwork.allAssetNames {
            let imageset = root.appendingPathComponent("\(name).imageset")
            let contents = imageset.appendingPathComponent("Contents.json")
            let jpg = imageset.appendingPathComponent("\(name).jpg")
            precondition(fm.fileExists(atPath: contents.path), "Missing Contents.json for \(name)")
            precondition(fm.fileExists(atPath: jpg.path), "Missing image file for \(name)")
            let attrs = try? fm.attributesOfItem(atPath: jpg.path)
            let size = (attrs?[.size] as? NSNumber)?.intValue ?? 0
            precondition(size > 1000, "Image file too small/empty for \(name): \(size) bytes")
        }
    }
}
