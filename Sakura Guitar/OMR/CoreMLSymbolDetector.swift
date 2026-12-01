import Foundation
import CoreGraphics
import CoreML
import Vision

/// Tìm ký hiệu nhạc trên ảnh một khuông. Trả về toạ độ pixel, gốc trên-trái của ảnh đưa vào.
nonisolated protocol MusicSymbolDetecting: Sendable {
    func detect(in image: CGImage) throws -> [MusicSymbol]
}

/// Chạy model Create ML (`MusicSymbols.mlmodel` train bằng `Tools/OMRTrain`) qua Vision, hoàn toàn trên máy.
/// Khi app chưa có model trong bundle, `shared` là nil và bộ nhận dạng dùng cách hình học cũ.
nonisolated final class CoreMLSymbolDetector: MusicSymbolDetecting, @unchecked Sendable {
    static let shared: CoreMLSymbolDetector? = {
        guard let url = Bundle.main.url(forResource: "MusicSymbols", withExtension: "mlmodelc") else { return nil }
        return try? CoreMLSymbolDetector(compiledModelAt: url)
    }()

    private let model: VNCoreMLModel
    var minimumConfidence: Float = 0.35

    init(compiledModelAt url: URL) throws {
        let configuration = MLModelConfiguration()
        configuration.computeUnits = .all
        model = try VNCoreMLModel(for: MLModel(contentsOf: url, configuration: configuration))
    }

    /// Đọc theo các ô vuông trượt dọc khuông (cạnh = chiều cao ảnh, bước 60%), giống cách cắt ảnh khi train,
    /// rồi gộp ký hiệu trùng ở vùng chồng nhau.
    func detect(in image: CGImage) throws -> [MusicSymbol] {
        let size = image.height
        var starts = [0]
        if image.width > size {
            starts = Array(stride(from: 0, through: image.width - size, by: max(1, Int(Double(size) * 0.6))))
            if starts.last != image.width - size { starts.append(image.width - size) }
        }
        var found: [MusicSymbol] = []
        for x0 in starts {
            try Task.checkCancellation()
            let window = image.width > size ? image.cropping(to: CGRect(x: x0, y: 0, width: size, height: size)) : image
            guard let window else { continue }
            found += try detectWindow(window).map {
                MusicSymbol(kind: $0.kind, rect: $0.rect.offsetBy(dx: CGFloat(x0), dy: 0), confidence: $0.confidence)
            }
        }
        return Self.suppressDuplicates(found)
    }

    private func detectWindow(_ image: CGImage) throws -> [MusicSymbol] {
        let request = VNCoreMLRequest(model: model)
        request.imageCropAndScaleOption = .scaleFill
        try VNImageRequestHandler(cgImage: image).perform([request])
        let w = Double(image.width), h = Double(image.height)
        let observations = request.results as? [VNRecognizedObjectObservation] ?? []
        return observations.compactMap { observation in
            guard observation.confidence >= minimumConfidence,
                  let label = observation.labels.first,
                  let kind = MusicSymbolKind(rawValue: label.identifier) else { return nil }
            let b = observation.boundingBox   // chuẩn hoá, gốc dưới-trái
            return MusicSymbol(kind: kind,
                               rect: CGRect(x: b.minX * w, y: (1 - b.maxY) * h, width: b.width * w, height: b.height * h),
                               confidence: Double(observation.confidence))
        }
    }

    /// Bỏ ký hiệu trùng (cùng loại hoặc hai loại đầu nốt, chồng nhau nhiều) — giữ cái tin cậy nhất.
    static func suppressDuplicates(_ symbols: [MusicSymbol], overlap: Double = 0.45) -> [MusicSymbol] {
        var kept: [MusicSymbol] = []
        for symbol in symbols.sorted(by: { $0.confidence > $1.confidence }) {
            let duplicate = kept.contains { other in
                guard other.kind == symbol.kind || (other.kind.isNotehead && symbol.kind.isNotehead) else { return false }
                if other.kind.isNotehead && symbol.kind.isNotehead,
                   abs(other.rect.midX - symbol.rect.midX) < min(other.rect.width, symbol.rect.width) * 0.65,
                   abs(other.rect.midY - symbol.rect.midY) < min(other.rect.height, symbol.rect.height) * 0.45 {
                    return true
                }
                let i = other.rect.intersection(symbol.rect)
                guard !i.isNull else { return false }
                let smaller = min(other.rect.width * other.rect.height, symbol.rect.width * symbol.rect.height)
                return Double(i.width * i.height) > overlap * Double(smaller)
            }
            if !duplicate { kept.append(symbol) }
        }
        return kept
    }
}

extension OMRRaster {
    /// Cắt vùng quanh một khuông đúng tỉ lệ ảnh train (cao 16 khoảng dòng kẻ, khuông ở giữa).
    /// Trả về ảnh cắt và gốc của nó trên trang để đổi toạ độ ngược lại.
    nonisolated func staffCrop(_ staff: OMRStaff) -> (image: CGImage, origin: CGPoint)? {
        let s = staff.spacing
        let x0 = max(0, Int(Double(staff.left) - 2 * s)), x1 = min(width, Int(Double(staff.right) + 2 * s))
        let y0 = max(0, Int(staff.top - 6 * s)), y1 = min(height, Int(staff.top + 10 * s))
        guard x1 - x0 > 16, y1 - y0 > 16 else { return nil }
        var crop = [UInt8](repeating: 255, count: (x1 - x0) * (y1 - y0))
        for y in y0..<y1 {
            let src = y * width + x0
            crop.replaceSubrange((y - y0) * (x1 - x0)..<(y - y0 + 1) * (x1 - x0), with: pixels[src..<src + (x1 - x0)])
        }
        guard let provider = CGDataProvider(data: Data(crop) as CFData),
              let image = CGImage(width: x1 - x0, height: y1 - y0, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: x1 - x0,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { return nil }
        return (image, CGPoint(x: x0, y: y0))
    }
}
