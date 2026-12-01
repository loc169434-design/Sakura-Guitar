import Foundation
import CoreGraphics
import ImageIO

// Compile with:
//   swiftc -O -parse-as-library "Sakura Guitar/Core/"*.swift(excluding GuitarAudio) \
//     "Sakura Guitar/TabOMR/TabSymbolDetector.swift" Tools/TabOMRTrain/evaluate.swift -o /tmp/tab-eval
// Usage:
//   /tmp/tab-eval MODELC_DIR TEST_DIR [REPORT_JSON]

@main
struct TabOMREvaluate {
    struct GTNote: Decodable {
        let string: Int
        let fret: Int
        let isMuted: Bool
    }

    struct GTEvent: Decodable {
        let x: Double
        let duration: Double
        let notes: [GTNote]
    }

    struct GTSample: Decodable {
        let image: String
        let width: Int
        let height: Int
        let spacing: Double
        let lineYsTopDown: [Double]
        let darkTheme: Bool
        let events: [GTEvent]
    }

    struct ImageScore: Codable {
        let image: String
        let darkTheme: Bool
        let staffFound: Int
        let gtCount: Int
        let predCount: Int
        let tp: Int
        let fp: Int
        let fn: Int
        let f1: Double
    }

    struct EvalReport: Codable {
        let modelPath: String
        let totalImages: Int
        let staffDetectedImages: Int
        let staffDetectionRate: Double
        let precision: Double
        let recall: Double
        let f1: Double
        let lightF1: Double
        let darkF1: Double
        let tp: Int
        let fp: Int
        let fn: Int
        let worstImages: [ImageScore]
    }

    static func main() throws {
        let args = CommandLine.arguments
        guard args.count >= 3 else {
            fputs("Usage: tab-eval MODELC_DIR TEST_DIR [REPORT_JSON]\n", stderr)
            exit(2)
        }
        let modelURL = URL(fileURLWithPath: args[1]).standardizedFileURL
        let testDir = URL(fileURLWithPath: args[2]).standardizedFileURL
        let reportURL: URL? = args.count >= 4 ? URL(fileURLWithPath: args[3]).standardizedFileURL : nil

        let detector = try TabSymbolDetector(compiledModelAt: modelURL)
        let gtData = try Data(contentsOf: testDir.appendingPathComponent("ground_truth.json"))
        let samples = try JSONDecoder().decode([GTSample].self, from: gtData)

        var totalTP = 0, totalFP = 0, totalFN = 0
        var lightTP = 0, lightFP = 0, lightFN = 0
        var darkTP = 0, darkFP = 0, darkFN = 0
        var staffDetectedCount = 0
        var perImage: [ImageScore] = []

        for sample in samples {
            let imgURL = testDir.appendingPathComponent(sample.image)
            guard let src = CGImageSourceCreateWithURL(imgURL as CFURL, nil),
                  let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
                fatalError("Failed to load test image \(imgURL.path)")
            }

            let gtNotes: [(x: Double, string: Int, fret: Int, isMuted: Bool)] = sample.events.flatMap { ev in
                ev.notes.map { (x: ev.x, string: $0.string, fret: $0.fret, isMuted: $0.isMuted) }
            }

            let recognized = try detector.recognizePage(cgImage: cg, title: sample.image)
            let preds = recognized?.assembly.annotations ?? []
            let staffsFound = recognized?.staffs.count ?? 0
            if staffsFound > 0 { staffDetectedCount += 1 }

            // Greedy 1-to-1 matching by string, |pred.box.midX - gt.x| <= 0.8 * spacing, exact fret/muted match
            let xTol = sample.spacing * 0.8
            var matchedGT = Set<Int>()
            var tp = 0
            for pred in preds {
                if let matchIdx = gtNotes.indices.first(where: { idx in
                    guard !matchedGT.contains(idx) else { return false }
                    let g = gtNotes[idx]
                    guard g.string == pred.string else { return false }
                    guard abs(Double(pred.box.midX) - g.x) <= xTol else { return false }
                    if pred.isMuted || g.isMuted {
                        return pred.isMuted && g.isMuted
                    }
                    return pred.fret == g.fret
                }) {
                    matchedGT.insert(matchIdx)
                    tp += 1
                }
            }
            let fp = preds.count - tp
            let fn = gtNotes.count - tp

            totalTP += tp
            totalFP += fp
            totalFN += fn
            if sample.darkTheme {
                darkTP += tp; darkFP += fp; darkFN += fn
            } else {
                lightTP += tp; lightFP += fp; lightFN += fn
            }

            let p = tp + fp > 0 ? Double(tp) / Double(tp + fp) : (gtNotes.isEmpty ? 1.0 : 0.0)
            let r = tp + fn > 0 ? Double(tp) / Double(tp + fn) : (preds.isEmpty ? 1.0 : 0.0)
            let f1 = (p + r) > 0 ? (2.0 * p * r / (p + r)) : 0.0
            perImage.append(ImageScore(
                image: sample.image,
                darkTheme: sample.darkTheme,
                staffFound: staffsFound,
                gtCount: gtNotes.count,
                predCount: preds.count,
                tp: tp,
                fp: fp,
                fn: fn,
                f1: f1
            ))
        }

        func f1Score(_ tp: Int, _ fp: Int, _ fn: Int) -> (p: Double, r: Double, f1: Double) {
            let p = (tp + fp) > 0 ? Double(tp) / Double(tp + fp) : 0.0
            let r = (tp + fn) > 0 ? Double(tp) / Double(tp + fn) : 0.0
            let f1 = (p + r) > 0 ? (2.0 * p * r / (p + r)) : 0.0
            return (p, r, f1)
        }

        let overall = f1Score(totalTP, totalFP, totalFN)
        let light = f1Score(lightTP, lightFP, lightFN)
        let dark = f1Score(darkTP, darkFP, darkFN)
        let staffRate = samples.isEmpty ? 0.0 : Double(staffDetectedCount) / Double(samples.count)
        let worst = Array(perImage.sorted { $0.f1 < $1.f1 }.prefix(10))

        print(String(format: "Model: %@", modelURL.lastPathComponent))
        print(String(format: "Staff detection: %d/%d (%.1f%%)", staffDetectedCount, samples.count, staffRate * 100))
        print(String(format: "Overall: P=%.4f  R=%.4f  F1=%.4f  (TP=%d FP=%d FN=%d)", overall.p, overall.r, overall.f1, totalTP, totalFP, totalFN))
        print(String(format: "Light:   F1=%.4f (TP=%d FP=%d FN=%d) | Dark: F1=%.4f (TP=%d FP=%d FN=%d)",
                     light.f1, lightTP, lightFP, lightFN, dark.f1, darkTP, darkFP, darkFN))
        print("10 worst images:")
        for w in worst {
            print(String(format: "  %@ [dark=%@] F1=%.3f staff=%d tp=%d fp=%d fn=%d",
                         w.image, w.darkTheme ? "Y" : "N", w.f1, w.staffFound, w.tp, w.fp, w.fn))
        }

        if let reportURL {
            let report = EvalReport(
                modelPath: modelURL.path,
                totalImages: samples.count,
                staffDetectedImages: staffDetectedCount,
                staffDetectionRate: staffRate,
                precision: overall.p,
                recall: overall.r,
                f1: overall.f1,
                lightF1: light.f1,
                darkF1: dark.f1,
                tp: totalTP,
                fp: totalFP,
                fn: totalFN,
                worstImages: worst
            )
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            try enc.encode(report).write(to: reportURL, options: .atomic)
        }
    }
}
