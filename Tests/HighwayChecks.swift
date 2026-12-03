import CoreGraphics
import Foundation

enum HighwayChecks {
    static func run(_ curriculum: Curriculum) {
        // 1. Grouping coverage across curriculum lessons
        for lesson in curriculum.lessons {
            let track = PlayTrack(lesson: lesson)
            let groups = HighwayLayout.groups(from: track)
            let coveredIDs = groups.flatMap(\.noteIDs)
            let expectedIDs = track.notes.map(\.id)
            precondition(coveredIDs.count == expectedIDs.count, "Duplicate/missing notes in \(lesson.id)")
            precondition(Set(coveredIDs) == Set(expectedIDs), "Note ID mismatch in \(lesson.id)")
            precondition(groups.allSatisfy { $0.strings == $0.strings.sorted() }, "Strings not ascending in \(lesson.id)")
            precondition(groups.allSatisfy { (0..<6).contains($0.colorIndex) }, "Invalid colorIndex in \(lesson.id)")
        }

        // 2. Strum chord group labels match event.chord & deterministic colorIndex
        let popLesson = curriculum.lesson("strum-style-pop")!
        let popTrack = PlayTrack(lesson: popLesson)
        let popGroups = HighwayLayout.groups(from: popTrack)
        let chordEvents = popLesson.events.filter { $0.notes.count > 1 && !($0.chord ?? "").isEmpty }
        precondition(!chordEvents.isEmpty)
        for (group, event) in zip(popGroups.filter(\.isChord), chordEvents) {
            precondition(group.label == event.chord, "Expected \(event.chord ?? "") got \(group.label)")
            let repeated = HighwayLayout.colorIndex(forChordName: group.label)
            precondition(group.colorIndex == repeated && (0..<6).contains(repeated))
        }
        let popGroupsAgain = HighwayLayout.groups(from: popTrack)
        precondition(popGroups == popGroupsAgain, "HighwayLayout.groups not deterministic")

        // 3. Unnamed multi-note groups (e.g., Lágrima pinch) have isChord == false
        let lagrima = curriculum.lesson("song-lagrima")!
        let lagrimaGroups = HighwayLayout.groups(from: PlayTrack(lesson: lagrima))
        let multiGroups = lagrimaGroups.filter { $0.noteIDs.count > 1 }
        precondition(!multiGroups.isEmpty)
        precondition(multiGroups.allSatisfy { !$0.isChord && $0.label.isEmpty })

        // 4. HighwayProjection perspective & depth invariants
        let proj = HighwayProjection(size: CGSize(width: 800, height: 480), pxPerBeat: 120)
        precondition(proj.depth(forString: 1) == 0)
        precondition(proj.depth(forString: 6) == 1)
        precondition(abs(proj.scale(depth: 0) - proj.farScale) < 1e-6)
        precondition(abs(proj.scale(depth: 1) - 1.0) < 1e-6)
        for s in 1..<6 {
            precondition(proj.laneY(depth: proj.depth(forString: s)) < proj.laneY(depth: proj.depth(forString: s + 1)))
        }
        let nearHit = proj.point(beat: 4.0, currentBeat: 4.0, depth: 1.0)
        precondition(abs(nearHit.x - proj.hitX) < 1e-6)

        // 5. BounceBall phase & parabolic height
        let beats = [0.0, 2.0, 5.0]
        let before = BounceBall.phase(currentBeat: -0.5, beats: beats)
        precondition(before.from == -1)

        let atZero = BounceBall.phase(currentBeat: 0.0, beats: beats)
        precondition(atZero.from == 0 && atZero.to == 1 && abs(atZero.t) < 1e-9)

        let atOne = BounceBall.phase(currentBeat: 2.0, beats: beats)
        precondition(atOne.from == 1 && atOne.to == 2 && abs(atOne.t) < 1e-9)

        let mid = BounceBall.phase(currentBeat: 3.5, beats: beats)
        precondition(mid.from == 1 && mid.to == 2 && abs(mid.t - 0.5) < 1e-9)

        let after = BounceBall.phase(currentBeat: 5.0, beats: beats)
        precondition(after.from == 2 && after.to == 2 && abs(after.t - 1.0) < 1e-9)

        let arc: CGFloat = 80
        precondition(abs(BounceBall.height(t: 0, arc: arc)) < 1e-6)
        precondition(abs(BounceBall.height(t: 1, arc: arc)) < 1e-6)
        precondition(abs(BounceBall.height(t: 0.5, arc: arc) - arc) < 1e-6)
        precondition(BounceBall.arcHeight(gapBeats: 0.25, pxPerBeat: 40) == 28)
        precondition(BounceBall.arcHeight(gapBeats: 10.0, pxPerBeat: 120) == 120)
    }
}
