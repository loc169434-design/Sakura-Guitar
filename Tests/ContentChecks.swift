import Foundation

enum ContentChecks {
    private struct MelodyReportEntry: Decodable {
        let pitch: Double
        let rhythm: Double
        let key: Double
        let passed: Bool
        let source_url: String?
    }

    static func run(_ curriculum: Curriculum) {
        let allowedUnitColors = Set(["teal", "mint", "pink", "lavender", "gold"])
        let verifiedExternalLicenses = Set(["public-domain", "CC0-1.0", "CC-BY-4.0"])

        precondition(curriculum.invalidLessonIDs.isEmpty, "Invalid lessons in curriculum: \(curriculum.invalidLessonIDs)")
        precondition(curriculum.lessons.allSatisfy(\.isValid), "Not all lessons are valid")

        for unit in curriculum.units {
            precondition(allowedUnitColors.contains(unit.color), "Invalid unit color \(unit.color) for \(unit.id)")
            for itemID in unit.items {
                precondition(curriculum.item(itemID) != nil, "Unresolved unit item: \(itemID)")
            }
        }
        for stage in curriculum.stages {
            for itemID in stage.items {
                precondition(curriculum.item(itemID) != nil, "Unresolved stage item: \(itemID)")
            }
        }

        precondition(curriculum.units.contains { $0.id == "strum-styles" }, "Missing strum-styles unit")

        let styledLessons = curriculum.lessons.filter { $0.style != nil }
        precondition(styledLessons.count >= 8, "Expected at least 8 lessons with non-nil style, got \(styledLessons.count)")
        for lesson in styledLessons {
            if let style = lesson.style {
                precondition(TutorScript.styleExplanation(for: style) != nil, "Missing TutorScript explanation for style \(style)")
            }
        }

        let creditedLessons = curriculum.lessons.filter { $0.credit != nil }
        precondition(creditedLessons.count >= 10, "Expected at least 10 credited songs, got \(creditedLessons.count)")

        let reportURL = URL(fileURLWithPath: "Tools/melody_check/melody-report.json")
        guard let reportData = try? Data(contentsOf: reportURL),
              let report = try? JSONDecoder().decode([String: MelodyReportEntry].self, from: reportData) else {
            preconditionFailure("Missing or unreadable Tools/melody_check/melody-report.json")
        }

        for lesson in creditedLessons {
            guard let credit = lesson.credit else { continue }
            precondition(!credit.composer.isEmpty && !credit.arranger.isEmpty, "Incomplete credit on \(lesson.id)")
            precondition((8...16).contains(lesson.barCount), "Expected 8-16 bars on \(lesson.id), got \(lesson.barCount)")

            if credit.license == "original" {
                let originalIDs: Set<String> = ["melody-first-light", "melody-quiet-river", "melody-evening-star"]
                precondition(originalIDs.contains(lesson.id), "Unexpected original-work credit on \(lesson.id)")
                precondition(credit.composer == "Sakura Guitar" && credit.arranger == "Sakura Guitar", "Original work must credit Sakura Guitar on \(lesson.id)")
                precondition(credit.source == "Tools/curriculum/build_curriculum.py", "Original work must cite its internal project source on \(lesson.id)")
                precondition(credit.source?.hasPrefix("https://") == false, "Original work must not claim an external source URL on \(lesson.id)")
                precondition(credit.portraitAsset == nil && credit.year == nil, "Original work must not imply historical composer metadata on \(lesson.id)")
            } else {
                precondition(verifiedExternalLicenses.contains(credit.license), "Unsupported license \(credit.license) on \(lesson.id)")
                precondition((credit.source ?? "").hasPrefix("https://"), "Missing HTTPS source URL on \(lesson.id)")
            }

            if let entry = report[lesson.id] {
                precondition(entry.passed, "Melody QA gate failed for \(lesson.id): pitch=\(entry.pitch), rhythm=\(entry.rhythm), key=\(entry.key)")
            }
        }
        precondition(creditedLessons.filter { $0.credit?.license == "original" }.count == 3, "Expected exactly three Sakura Guitar original compositions")
        precondition(report.count >= 12, "Expected at least 12 melody-verified songs in report, got \(report.count)")
        precondition(report.values.allSatisfy(\.passed), "All melody report entries must pass")

        let fingerstyleCredited = creditedLessons.filter { $0.track == .fingerstyle }
        precondition(fingerstyleCredited.count >= 6, "Expected at least 6 fingerstyle credited songs, got \(fingerstyleCredited.count)")

        precondition(curriculum.theoryCard("th-classical-stroke") != nil, "Missing classical stroke theory card")
        precondition(curriculum.theoryCard("th-travis") != nil, "Missing Travis picking theory card")
    }
}
