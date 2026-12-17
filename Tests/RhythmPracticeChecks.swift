import Foundation

enum RhythmPracticeChecks {
    static func run() {
        precondition(Hand3DPoseEngine.transposedChordName("G/B", capoFret: 2) == "A/C#")
        let expected: [GuitarPracticePattern: String] = [
            .surf: "D..DU.", .bolero: "D.UDX.U.", .waltz: "D.D.D.",
            .disco: "D.XUD.XU", .fox: "D.UDD.U.", .ballad: "D.DU.UDU",
            .spider: String(repeating: "1234", count: 6)
        ]
        for pattern in GuitarPracticePattern.allCases {
            precondition(pattern.steps == expected[pattern])
            let clock = pattern.clock(bpm: 120)
            precondition(clock.start(0) == 0 && clock.start(clock.steps) == clock.frames)
            precondition(clock.step(atElapsed: 0) == 0)
            precondition(clock.step(atElapsed: Double(clock.frames) / 44_100) == 0)
        }
        let clock = GuitarPracticePattern.bolero.clock(bpm: 120)
        precondition(clock.frames == 88_200 && clock.step(atElapsed: 0.25) == 1)
        precondition(GuitarPracticePattern.surf.clock(bpm: 0).frames ==
                     GuitarPracticePattern.surf.clock(bpm: 50).frames)
        precondition(GuitarPracticePattern.spider.spiderPosition(at: 0)?.string == 6)
        precondition(GuitarPracticePattern.spider.spiderPosition(at: 0)?.fret == 1)
        precondition(GuitarPracticePattern.spider.spiderPosition(at: 23)?.string == 1)
        precondition(GuitarPracticePattern.spider.spiderPosition(at: 23)?.fret == 4)
        precondition(GuitarPracticePattern.spider.spiderPosition(at: 24) == nil)
        precondition(GuitarPracticePattern.surf.spiderPosition(at: 0) == nil)
    }
}
