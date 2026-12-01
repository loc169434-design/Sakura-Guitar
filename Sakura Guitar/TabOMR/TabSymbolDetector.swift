import Foundation
import CoreGraphics
import CoreML
import Vision

/// On-device Core ML / Vision detector for guitar TAB fret digits (`f0`...`f24`, `x`).
/// Keeps zero UIKit dependencies so both the iOS app and macOS CLI evaluation share the exact implementation.
final class TabSymbolDetector: @unchecked Sendable {
    static let shared: TabSymbolDetector? = {
        guard let url = Bundle.main.url(forResource: "TabSymbols", withExtension: "mlmodelc") else { return nil }
        return try? TabSymbolDetector(compiledModelAt: url)
    }()

    private let model: VNCoreMLModel
    var minimumConfidence: Float = 0.35

    init(compiledModelAt url: URL) throws {
        let cfg = MLModelConfiguration()
        cfg.computeUnits = .all
        model = try VNCoreMLModel(for: MLModel(contentsOf: url, configuration: cfg))
    }

    /// Runs sliding square windows (`H = crop.height`, step `0.6 * H`) along a cropped 6-line TAB strip.
    /// Returned boxes are in top-left pixel coordinates of `stripImage`.
    func detect(inStrip stripImage: CGImage) throws -> [TabDetection] {
        let size = stripImage.height
        guard size >= 16, stripImage.width >= 16 else { return [] }

        var starts = [0]
        if stripImage.width > size {
            let step = max(1, Int(Double(size) * 0.6))
            starts = Array(stride(from: 0, through: stripImage.width - size, by: step))
            if starts.last != stripImage.width - size {
                starts.append(stripImage.width - size)
            }
        }

        var raw: [TabDetection] = []
        for x0 in starts {
            try Task.checkCancellation()
            let window: CGImage? = stripImage.width > size
                ? stripImage.cropping(to: CGRect(x: x0, y: 0, width: size, height: size))
                : stripImage
            guard let window else { continue }
            let local = try detectWindow(window)
            raw.append(contentsOf: local.map {
                TabDetection(label: $0.label, confidence: $0.confidence, box: $0.box.offsetBy(dx: CGFloat(x0), dy: 0))
            })
        }
        return TabAssembler.suppressDuplicates(raw, iouThreshold: 0.5)
    }

    /// Full single-page TAB OMR pipeline (normalize -> find 6-line staffs -> slide & detect -> assemble).
    func recognizePage(cgImage: CGImage, title: String = "Tab đã nhập", tuning: Tuning = .standard) throws -> (raster: TabPageRaster, staffs: [TabStaff], assembly: TabAssemblyResult)? {
        guard let raster = TabPageRaster(cgImage: cgImage) else { return nil }
        let staffs = TabStaffFinder.findStaffs(in: raster)
        guard !staffs.isEmpty else { return nil }

        var detectionsPerStaff: [[TabDetection]] = []
        for staff in staffs {
            try Task.checkCancellation()
            guard let crop = raster.staffStripCrop(for: staff) else {
                detectionsPerStaff.append([])
                continue
            }
            let local = try detect(inStrip: crop.image)
            let pageCoords = local.map {
                TabDetection(label: $0.label, confidence: $0.confidence, box: $0.box.offsetBy(dx: crop.origin.x, dy: crop.origin.y))
            }
            detectionsPerStaff.append(pageCoords)
        }
        let assembly = TabAssembler.assemble(staffs: staffs, detectionsPerStaff: detectionsPerStaff, title: title, tuning: tuning)
        return (raster, staffs, assembly)
    }

    private func detectWindow(_ image: CGImage) throws -> [TabDetection] {
        let request = VNCoreMLRequest(model: model)
        request.imageCropAndScaleOption = .scaleFill
        try VNImageRequestHandler(cgImage: image).perform([request])
        let w = Double(image.width)
        let h = Double(image.height)
        let observations = request.results as? [VNRecognizedObjectObservation] ?? []
        return observations.compactMap { obs in
            guard obs.confidence >= minimumConfidence, let top = obs.labels.first else { return nil }
            let label = top.identifier
            guard label == "x" || (label.hasPrefix("f") && Int(label.dropFirst()) != nil) else { return nil }
            let b = obs.boundingBox // normalized, bottom-left origin
            return TabDetection(
                label: label,
                confidence: obs.confidence,
                box: CGRect(x: b.minX * w, y: (1.0 - b.maxY) * h, width: b.width * w, height: b.height * h)
            )
        }
    }
}
