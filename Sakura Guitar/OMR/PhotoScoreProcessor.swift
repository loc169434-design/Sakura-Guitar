import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

nonisolated struct ProcessedPhotoScore: Sendable {
    let detection: OMRDetection
    let imageData: Data
}

nonisolated enum PhotoScoreProcessor {
    static let maximumImageDimension = 2400

    static func recognize(data: Data, mode: ScanStaffMode, numerator: Int, denominator: Int,
                          detector: (any MusicSymbolDetecting)? = CoreMLSymbolDetector.shared) throws -> ProcessedPhotoScore {
        guard data.count <= 40_000_000 else { throw ScanScoreError.invalid("Ảnh quá lớn. Hãy chọn ảnh dưới 40 MB.") }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maximumImageDimension,
              ] as CFDictionary) else { throw ScanScoreError.invalid("Không đọc được ảnh. Hãy dùng ảnh JPEG, PNG hoặc HEIC.") }
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 255, count: width * height)
        let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            context.setFillColor(gray: 1, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard rendered else { throw ScanScoreError.invalid("Không xử lý được ảnh này.") }
        let raster = try OMRRaster(width: width, height: height, pixels: pixels)
        let detection = try OMRRecognizer.recognize(raster, mode: mode, numerator: numerator, denominator: denominator, detector: detector)
        return ProcessedPhotoScore(detection: detection, imageData: try jpeg(detection.raster))
    }

    static func jpeg(_ raster: OMRRaster) throws -> Data {
        guard let provider = CGDataProvider(data: Data(raster.pixels) as CFData),
              let image = CGImage(width: raster.width, height: raster.height, bitsPerComponent: 8, bitsPerPixel: 8,
                                  bytesPerRow: raster.width, space: CGColorSpaceCreateDeviceGray(),
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue), provider: provider,
                                  decode: nil, shouldInterpolate: false, intent: .defaultIntent) else {
            throw ScanScoreError.invalid("Không tạo được ảnh xem trước.")
        }
        let result = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(result, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ScanScoreError.invalid("Không lưu được ảnh xem trước.")
        }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ScanScoreError.invalid("Không mã hoá được ảnh.") }
        return result as Data
    }
}
