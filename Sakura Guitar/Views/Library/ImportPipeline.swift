import Foundation
import CoreGraphics
import UIKit

enum ImportMode: String, CaseIterable, Identifiable {
    case auto, tab, sheet
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: "Tự động"
        case .tab: "Tab"
        case .sheet: "Khuông"
        }
    }
}

struct ImportResult {
    let lesson: GuitarLesson
    let sourceKind: String
    let warnings: [String]
    let overlayBoxes: [ImportedOverlayBox]
    let pageImages: [UIImage]
}

enum ImportPipelineError: LocalizedError {
    case noNotesFound
    var errorDescription: String? {
        switch self {
        case .noNotesFound:
            return "Không tìm thấy tab hoặc khuông nhạc rõ. Hãy chụp thẳng, đủ sáng."
        }
    }
}

enum ImportPipeline {
    static func run(images: [UIImage], mode: ImportMode, title: String) async throws -> ImportResult {
        try await Task.detached(priority: .userInitiated) {
            let normalized = images.compactMap(normalizeOrientation)
            guard !normalized.isEmpty else { throw ImportPipelineError.noNotesFound }

            if mode == .tab || mode == .auto {
                if let tabResult = try recognizeTabPages(normalized, title: title), !tabResult.lesson.events.isEmpty {
                    return tabResult
                }
                if mode == .tab {
                    throw ImportPipelineError.noNotesFound
                }
            }

            return try recognizeSheetPages(normalized, title: title)
        }.value
    }

    static func pdfPages(data: Data) throws -> [UIImage] {
        let count = try ScoreDocumentProcessor.pdfPageCount(data: data)
        guard count > 0 else { return [] }
        let limit = min(4, count)
        var pages: [UIImage] = []
        for page in 1...limit {
            let jpeg = try ScoreDocumentProcessor.pdfPageImage(data: data, page: page)
            if let img = UIImage(data: jpeg) {
                pages.append(img)
            }
        }
        return pages
    }

    // MARK: - Helpers

    private static func normalizeOrientation(_ image: UIImage) -> UIImage? {
        let size = image.size
        guard size.width > 1, size.height > 1 else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1.0
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    private static func recognizeTabPages(_ images: [UIImage], title: String) throws -> ImportResult? {
        guard let detector = TabSymbolDetector.shared else { return nil }
        var firstLesson: GuitarLesson?
        var mergedEvents: [TabEvent] = []
        var mergedBoxes: [ImportedOverlayBox] = []
        var warnings: [String] = []
        var runningOffset = 0
        var anyDarkInverted = false

        for (pageIdx, img) in images.enumerated() {
            try Task.checkCancellation()
            guard let cg = img.cgImage,
                  let recognized = try detector.recognizePage(cgImage: cg, title: title) else {
                continue
            }
            if recognized.raster.wasInverted { anyDarkInverted = true }
            let lesson = recognized.assembly.lesson
            if firstLesson == nil { firstLesson = lesson }

            let rw = max(1.0, Double(recognized.raster.width))
            let rh = max(1.0, Double(recognized.raster.height))

            let maxTicks = lesson.ticksPerBar * 64
            for ev in lesson.events {
                let shiftedStart = ev.startTick + runningOffset
                guard mergedEvents.count < 1024, shiftedStart + ev.durationTick <= maxTicks else { break }
                mergedEvents.append(TabEvent(
                    startTick: shiftedStart,
                    durationTick: ev.durationTick,
                    notes: ev.notes,
                    chord: ev.chord,
                    stroke: ev.stroke
                ))
            }

            for ann in recognized.assembly.annotations {
                mergedBoxes.append(ImportedOverlayBox(
                    pageIndex: pageIdx,
                    x: Double(ann.box.minX) / rw,
                    y: Double(ann.box.minY) / rh,
                    width: Double(ann.box.width) / rw,
                    height: Double(ann.box.height) / rh,
                    label: ann.isMuted ? "x" : "\(ann.fret)",
                    confidence: ann.confidence,
                    startTick: ann.startTick + runningOffset
                ))
            }

            for w in recognized.assembly.warnings where !warnings.contains(w) {
                warnings.append(w)
            }
            if let last = lesson.events.last {
                let barTicks = lesson.ticksPerBar
                let end = last.startTick + last.durationTick
                runningOffset += ((end + barTicks - 1) / barTicks) * barTicks
            }
        }

        guard let base = firstLesson, !mergedEvents.isEmpty else { return nil }
        if anyDarkInverted {
            warnings.insert("Đã tự đảo màu nền tối để nhận dạng.", at: 0)
        }

        let mergedLesson = GuitarLesson(
            schemaVersion: base.schemaVersion,
            id: base.id,
            title: base.title,
            track: base.track,
            detail: "\(mergedEvents.count) nốt/hợp âm · Tab nhận dạng trên máy",
            coaching: base.coaching,
            tempo: base.tempo,
            ticksPerBeat: base.ticksPerBeat,
            meter: base.meter,
            tuningMidiByStringFromSixToOne: base.tuningMidiByStringFromSixToOne,
            events: mergedEvents,
            unit: base.unit,
            skills: base.skills,
            stage: base.stage
        )
        return ImportResult(
            lesson: mergedLesson,
            sourceKind: "tab",
            warnings: warnings,
            overlayBoxes: mergedBoxes,
            pageImages: images
        )
    }

    private static func recognizeSheetPages(_ images: [UIImage], title: String) throws -> ImportResult {
        let jpegs = images.compactMap { $0.jpegData(compressionQuality: 0.92) }
        guard !jpegs.isEmpty else { throw ImportPipelineError.noNotesFound }

        let score: ScannedScore
        if jpegs.count == 1 {
            let processed = try PhotoScoreProcessor.recognize(data: jpegs[0], mode: .treble, numerator: 4, denominator: 4)
            score = processed.detection.score
        } else {
            let doc = try ScoreDocumentProcessor.recognizeImages(jpegs, title: title, mode: .treble, numerator: 4, denominator: 4)
            score = doc.score
        }

        let lesson = SheetToTabConverter.convert(score: score, title: title)
        guard !lesson.events.isEmpty else { throw ImportPipelineError.noNotesFound }

        let beatsPerMeasure = max(1.0, score.beatsPerMeasure)
        let boxes: [ImportedOverlayBox] = score.notes.compactMap { note in
            guard let b = note.box else { return nil }
            let startTick = max(0, Int(((Double(note.measure) * beatsPerMeasure + note.beat) * 4.0).rounded()))
            return ImportedOverlayBox(
                pageIndex: note.pageIndex,
                x: b.x,
                y: b.y,
                width: b.width,
                height: b.height,
                label: note.pitchName,
                confidence: 1.0,
                startTick: startTick
            )
        }
        return ImportResult(
            lesson: lesson,
            sourceKind: "sheet",
            warnings: score.warnings,
            overlayBoxes: boxes,
            pageImages: images
        )
    }
}
