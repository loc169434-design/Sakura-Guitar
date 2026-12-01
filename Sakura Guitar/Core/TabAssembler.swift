import Foundation
import CoreGraphics

/// Single detected TAB fret digit or muted "x" in page top-left pixel coordinates.
struct TabDetection: Equatable, Sendable {
    let label: String // "f0"..."f24" or "x"
    let confidence: Float
    let box: CGRect

    var isMuted: Bool { label == "x" }

    var fret: Int? {
        guard label.hasPrefix("f"), let value = Int(label.dropFirst()), (0...24).contains(value) else { return nil }
        return value
    }

    var displayValue: String {
        isMuted ? "x" : (fret.map(String.init) ?? label)
    }
}

/// Overlay item kept for Review UI (box on photo + confidence + mapped tick).
struct TabRecognizedAnnotation: Identifiable, Equatable, Sendable {
    let id = UUID()
    let string: Int
    let fret: Int
    let isMuted: Bool
    let confidence: Float
    let box: CGRect
    let startTick: Int
}

struct TabAssemblyResult {
    let lesson: GuitarLesson
    let annotations: [TabRecognizedAnnotation]
    let warnings: [String]
}

enum TabAssembler {
    private static let allowedTicks = [1, 2, 4, 6, 8, 12, 16]

    /// Assembles Core ML TAB detections across one or more detected 6-line staffs into a playable GuitarLesson.
    static func assemble(
        staffs: [TabStaff],
        detectionsPerStaff: [[TabDetection]],
        title: String = "Tab đã nhập",
        tuning: Tuning = .standard,
        tempo: Int = 96,
        meter: [Int] = [4, 4]
    ) -> TabAssemblyResult {
        var warnings: [String] = []
        var allEvents: [TabEvent] = []
        var allAnnotations: [TabRecognizedAnnotation] = []
        var runningTick = 0
        var lowConfidenceCount = 0
        var sawMuted = false
        var truncatedLong = false

        let resolvedMeter = (meter.count == 2 && (1...12).contains(meter[0]) && [2, 4, 8].contains(meter[1])) ? meter : [4, 4]
        let ticksPerBeat = 4
        let ticksPerBar = ticksPerBeat * 4 / resolvedMeter[1] * resolvedMeter[0]
        let maxTickLimit = ticksPerBar * 64

        staffLoop: for (staffIdx, staff) in staffs.enumerated() {
            let detections = staffIdx < detectionsPerStaff.count ? detectionsPerStaff[staffIdx] : []
            struct MappedDetection {
                let detection: TabDetection
                let string: Int
            }
            let mapped: [MappedDetection] = detections.compactMap { det in
                guard det.isMuted || det.fret != nil,
                      let string = staff.stringIndex(forTopDownY: det.box.midY, atX: det.box.midX) else { return nil }
                return MappedDetection(detection: det, string: string)
            }.sorted { $0.detection.box.midX < $1.detection.box.midX }

            guard !mapped.isEmpty else { continue }

            let clusterTol = max(4.0, staff.spacing * 0.85)
            var clusters: [[MappedDetection]] = []
            for item in mapped {
                if let lastIdx = clusters.indices.last {
                    let anchorX = clusters[lastIdx].map { Double($0.detection.box.midX) }.reduce(0, +) / Double(clusters[lastIdx].count)
                    if abs(Double(item.detection.box.midX) - anchorX) <= clusterTol {
                        clusters[lastIdx].append(item)
                        continue
                    }
                }
                clusters.append([item])
            }

            struct Cluster {
                let midX: Double
                let items: [MappedDetection]
            }
            let cleaned: [Cluster] = clusters.compactMap { group in
                var byString: [Int: MappedDetection] = [:]
                for m in group {
                    if let prev = byString[m.string], prev.detection.confidence >= m.detection.confidence { continue }
                    byString[m.string] = m
                }
                let sorted = byString.values.sorted { $0.string < $1.string }
                guard !sorted.isEmpty else { return nil }
                let mx = sorted.map { Double($0.detection.box.midX) }.reduce(0, +) / Double(sorted.count)
                return Cluster(midX: mx, items: sorted)
            }

            var rawGaps: [Double] = []
            for k in 0..<max(0, cleaned.count - 1) {
                let dx = cleaned[k + 1].midX - cleaned[k].midX
                if dx > staff.spacing * 0.35 {
                    rawGaps.append(dx)
                }
            }
            let medianGap: Double = {
                guard !rawGaps.isEmpty else { return max(12.0, staff.spacing * 2.2) }
                let sortedGaps = rawGaps.sorted()
                let baseMed = sortedGaps[sortedGaps.count / 2]
                let normalGaps = sortedGaps.filter { $0 <= baseMed * 2.6 }
                guard !normalGaps.isEmpty else { return max(12.0, baseMed) }
                return max(8.0, normalGaps[normalGaps.count / 2])
            }()

            for k in cleaned.indices {
                let cluster = cleaned[k]
                let ticks: Int
                if k + 1 < cleaned.count {
                    let dx = cleaned[k + 1].midX - cluster.midX
                    let ratio = max(0.2, dx / medianGap)
                    let target = ratio * 4.0
                    let snapped = allowedTicks.min(by: { abs(Double($0) - target) < abs(Double($1) - target) }) ?? 4
                    ticks = min(snapped, ticksPerBar)
                } else {
                    ticks = min(4, ticksPerBar)
                }

                if allEvents.count >= 1024 || runningTick + ticks > maxTickLimit {
                    truncatedLong = true
                    break staffLoop
                }

                var playableNotes: [GuitarNote] = []
                for m in cluster.items {
                    if m.detection.confidence < 0.6 { lowConfidenceCount += 1 }
                    let isMuted = m.detection.isMuted
                    let fretVal = m.detection.fret ?? 0
                    allAnnotations.append(TabRecognizedAnnotation(
                        string: m.string,
                        fret: fretVal,
                        isMuted: isMuted,
                        confidence: m.detection.confidence,
                        box: m.detection.box,
                        startTick: runningTick
                    ))
                    if isMuted {
                        sawMuted = true
                    } else {
                        playableNotes.append(GuitarNote(
                            string: m.string,
                            fret: fretVal,
                            finger: nil,
                            pluck: nil
                        ))
                    }
                }

                if !playableNotes.isEmpty {
                    allEvents.append(TabEvent(
                        startTick: runningTick,
                        durationTick: ticks,
                        notes: playableNotes,
                        chord: nil,
                        stroke: playableNotes.count >= 4 ? "d" : nil
                    ))
                }
                runningTick += ticks
            }
        }

        if allEvents.isEmpty {
            warnings.append("Chưa nhận ra nốt tab nào rõ ràng.")
        } else {
            warnings.append("Nhịp được ước lượng tự động từ khoảng cách ngang; hãy nghe thử và chạm vào nốt nếu cần chỉnh.")
            if lowConfidenceCount > 0 {
                warnings.append("Có \(lowConfidenceCount) số ngăn có độ tin cậy thấp (< 60%), viền vàng trên ảnh.")
            }
            if sawMuted {
                warnings.append("Nốt chặn tiếng (x) chỉ hiển thị trên ảnh, không phát.")
            }
            if truncatedLong {
                warnings.append("Bài quá dài: chỉ giữ 64 ô nhịp đầu.")
            }
        }

        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let lesson = GuitarLesson(
            schemaVersion: 2,
            id: "import-\(UUID().uuidString.lowercased())",
            title: cleanTitle.isEmpty ? "Tab đã nhập" : cleanTitle,
            track: .basics,
            detail: "\(allEvents.count) nốt/hợp âm · Tab nhận dạng trên máy",
            coaching: "Nghe thử tốc độ chậm và chạm vào từng ngăn để chỉnh lại nếu ảnh bị mờ.",
            tempo: max(40, min(180, tempo)),
            ticksPerBeat: ticksPerBeat,
            meter: resolvedMeter,
            tuningMidiByStringFromSixToOne: tuning.pitches,
            events: allEvents,
            unit: "imported",
            skills: ["tabReading"],
            stage: nil
        )
        return TabAssemblyResult(lesson: lesson, annotations: allAnnotations, warnings: warnings)
    }

    /// Class-agnostic IoU NMS suppressing duplicate detections from overlapping sliding windows.
    static func suppressDuplicates(_ detections: [TabDetection], iouThreshold: Double = 0.5) -> [TabDetection] {
        var kept: [TabDetection] = []
        for det in detections.sorted(by: { $0.confidence > $1.confidence }) {
            let overlaps = kept.contains { other in
                let inter = other.box.intersection(det.box)
                guard !inter.isNull else { return false }
                let interArea = Double(inter.width * inter.height)
                let unionArea = Double(other.box.width * other.box.height + det.box.width * det.box.height) - interArea
                return unionArea > 0 && (interArea / unionArea) >= iouThreshold
            }
            if !overlaps { kept.append(det) }
        }
        return kept
    }
}
