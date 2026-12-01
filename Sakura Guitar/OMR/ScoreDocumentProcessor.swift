import Foundation
import CoreGraphics

nonisolated struct RecognizedScoreDocument: Sendable {
    var score: ScannedScore
    let images: [Data]
}

nonisolated enum ScoreDocumentProcessor {
    static let maximumPages = 8

    static func pdfPageCount(data: Data) throws -> Int { try pdf(data).numberOfPages }

    static func pdfPageImage(data: Data, page index: Int, maximumDimension: Int = 1800) throws -> Data {
        try Task.checkCancellation()
        guard (32...1800).contains(maximumDimension) else {
            throw ScanScoreError.invalid("Kích thước xem trước PDF không hợp lệ.")
        }
        let document = try pdf(data)
        guard index >= 1, index <= document.numberOfPages, let page = document.page(at: index) else {
            throw ScanScoreError.invalid("Trang PDF không tồn tại.")
        }
        let box = page.getBoxRect(.cropBox)
        guard box.width.isFinite, box.height.isFinite, (1...100_000).contains(box.width), (1...100_000).contains(box.height) else {
            throw ScanScoreError.invalid("Kích thước trang PDF không hợp lệ.")
        }
        let rotated = abs(page.rotationAngle) % 180 == 90
        let pageWidth = rotated ? box.height : box.width
        let pageHeight = rotated ? box.width : box.height
        let scale = Double(maximumDimension) / max(pageWidth, pageHeight)
        let width = max(32, Int((pageWidth * scale).rounded()))
        let height = max(32, Int((pageHeight * scale).rounded()))
        var pixels = [UInt8](repeating: 255, count: width * height)
        let rendered = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let ctx = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return false }
            let rect = CGRect(x: 0, y: 0, width: width, height: height)
            ctx.setFillColor(gray: 1, alpha: 1)
            ctx.fill(rect)
            // Bitmap CGContext dùng hệ toạ độ Quartz; không áp phép lật dành cho UIGraphics.
            ctx.scaleBy(x: scale, y: scale)
            let pageRect = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
            ctx.concatenate(page.getDrawingTransform(.cropBox, rect: pageRect, rotate: 0, preserveAspectRatio: true))
            ctx.drawPDFPage(page)
            return true
        }
        guard rendered else { throw ScanScoreError.invalid("Không render được trang PDF.") }
        try Task.checkCancellation()
        return try PhotoScoreProcessor.jpeg(OMRRaster(width: width, height: height, pixels: pixels))
    }

    static func recognizePDF(data: Data, pages: ClosedRange<Int>, title: String, mode: ScanStaffMode,
                             numerator: Int, denominator: Int,
                             progress: @Sendable (Int, Int) -> Void = { _, _ in }) throws -> RecognizedScoreDocument {
        let count = try pdfPageCount(data: data)
        guard pages.lowerBound >= 1, pages.upperBound <= count, pages.count <= maximumPages else {
            throw ScanScoreError.invalid("Chọn tối đa 8 trang PDF liên tiếp, trong phạm vi của tài liệu.")
        }
        return try recognizePDF(data: data, pages: Array(pages), title: title, mode: mode,
                                numerator: numerator, denominator: denominator, progress: progress)
    }

    static func recognizePDF(data: Data, pages: [Int], title: String, mode: ScanStaffMode,
                             numerator: Int, denominator: Int,
                             progress: @Sendable (Int, Int) -> Void = { _, _ in }) throws -> RecognizedScoreDocument {
        let count = try pdfPageCount(data: data)
        guard !pages.isEmpty, pages.count <= maximumPages, pages.allSatisfy({ (1...count).contains($0) }),
              Set(pages).count == pages.count, pages == pages.sorted() else {
            throw ScanScoreError.invalid("Chọn từ 1 đến 8 trang khác nhau, theo thứ tự trong PDF.")
        }
        var results: [ProcessedPhotoScore] = []
        for (offset, page) in pages.enumerated() {
            try Task.checkCancellation()
            progress(offset + 1, pages.count)
            do {
                let image = try pdfPageImage(data: data, page: page)
                results.append(try PhotoScoreProcessor.recognize(data: image, mode: mode, numerator: numerator, denominator: denominator))
            } catch is CancellationError { throw CancellationError() }
            catch { throw ScanScoreError.invalid("Trang \(page): \(error.localizedDescription) Các trang chưa được lưu; hãy chọn lại phạm vi hoặc ảnh rõ hơn.") }
        }
        return try combine(results, title: title, sourcePDFPages: pages)
    }

    static func recognizeImages(_ images: [Data], title: String, mode: ScanStaffMode, numerator: Int, denominator: Int,
                                progress: @Sendable (Int, Int) -> Void = { _, _ in }) throws -> RecognizedScoreDocument {
        guard !images.isEmpty, images.count <= maximumPages else { throw ScanScoreError.invalid("Chọn từ 1 đến 8 ảnh mỗi lần.") }
        var results: [ProcessedPhotoScore] = []
        for (offset, data) in images.enumerated() {
            try Task.checkCancellation()
            progress(offset + 1, images.count)
            do { results.append(try PhotoScoreProcessor.recognize(data: data, mode: mode, numerator: numerator, denominator: denominator)) }
            catch is CancellationError { throw CancellationError() }
            catch { throw ScanScoreError.invalid("Ảnh \(offset + 1): \(error.localizedDescription)") }
        }
        return try combine(results, title: title)
    }

    static func combine(_ results: [ProcessedPhotoScore], title: String, sourcePDFPages: [Int]? = nil) throws -> RecognizedScoreDocument {
        guard let first = results.first, results.count <= maximumPages else { throw ScanScoreError.invalid("Chưa có trang được nhận dạng.") }
        var score = first.detection.score
        score.id = UUID()
        score.title = title
        score.notes = []
        score.warnings = []
        score.staffCount = 0
        score.sourcePageCount = results.count
        score.sourcePDFPages = sourcePDFPages
        var measureOffset = 0
        for (page, result) in results.enumerated() {
            let input = result.detection.score
            guard input.numerator == score.numerator, input.denominator == score.denominator, input.mode == score.mode else {
                throw ScanScoreError.invalid("Các trang cần cùng kiểu khuông và số chỉ nhịp.")
            }
            try Task.checkCancellation()
            for var note in input.notes {
                note.measure += measureOffset
                note.sourcePage = page
                score.notes.append(note)
            }
            measureOffset += max(input.measureCountHint ?? 0, (input.notes.map(\.measure).max() ?? 0) + 1)
            score.staffCount += input.staffCount
            score.warnings += input.warnings.map { "\(score.pageTitle(at: page)): \($0)" }
        }
        guard score.notes.count <= ScannedScore.noteLimit, measureOffset <= 1000 else { throw ScanScoreError.invalid("Bản nhạc quá dài; hãy chọn ít trang hơn.") }
        score.measureCountHint = measureOffset
        try Task.checkCancellation()
        _ = ScanRhythmRecovery.recover(&score)
        try Task.checkCancellation()
        return RecognizedScoreDocument(score: score, images: results.map(\.imageData))
    }

    private static func pdf(_ data: Data) throws -> CGPDFDocument {
        guard data.count <= 40_000_000 else { throw ScanScoreError.invalid("PDF quá lớn; hãy dùng file dưới 40 MB.") }
        guard let provider = CGDataProvider(data: data as CFData), let document = CGPDFDocument(provider), document.numberOfPages > 0 else {
            throw ScanScoreError.invalid("Không đọc được PDF này.")
        }
        guard !document.isEncrypted || document.isUnlocked else { throw ScanScoreError.invalid("PDF có mật khẩu; hãy dùng bản PDF đã mở khoá.") }
        return document
    }
}
