import Foundation
import CoreGraphics
import Vision
import CoreText

/// Đọc ký âm số (giản phổ): chữ số 1–7, số 0 (lặng), chấm trên/dưới (lên/xuống quãng 8),
/// gạch dưới (móc đơn/kép), gạch ngang "–" (ngân thêm 1 phách), chấm dôi bên phải, vạch nhịp,
/// "1=D" (giọng) và hai hàng một hệ (tay phải / tay trái). Không cần model; chạy trên máy.
nonisolated enum JianpuReader {
    // MARK: - Vùng mực liền nhau

    struct Component: Equatable {
        var minX: Int, minY: Int, maxX: Int, maxY: Int
        var count: Int
        var width: Int { maxX - minX + 1 }
        var height: Int { maxY - minY + 1 }
        var midX: Double { Double(minX + maxX) / 2 }
        var midY: Double { Double(minY + maxY) / 2 }
        var rect: CGRect { CGRect(x: minX, y: minY, width: width, height: height) }
        var fill: Double { Double(count) / Double(width * height) }
    }

    /// Tách các vùng mực (8 hướng). `ink[i] == 1` là điểm mực, hàng trên cùng trước.
    static func components(_ ink: [UInt8], width w: Int, height h: Int) -> [Component] {
        var labels = [Int32](repeating: -1, count: w * h)
        var result: [Component] = []
        var stack: [Int] = []
        for start in 0..<(w * h) where ink[start] == 1 && labels[start] < 0 {
            let id = Int32(result.count)
            var c = Component(minX: start % w, minY: start / w, maxX: start % w, maxY: start / w, count: 0)
            labels[start] = id
            stack.append(start)
            while let p = stack.popLast() {
                let x = p % w, y = p / w
                c.count += 1
                c.minX = min(c.minX, x); c.maxX = max(c.maxX, x)
                c.minY = min(c.minY, y); c.maxY = max(c.maxY, y)
                for dy in -1...1 {
                    let ny = y + dy
                    guard ny >= 0 && ny < h else { continue }
                    for dx in -1...1 where dx != 0 || dy != 0 {
                        let nx = x + dx
                        guard nx >= 0 && nx < w else { continue }
                        let q = ny * w + nx
                        if ink[q] == 1 && labels[q] < 0 { labels[q] = id; stack.append(q) }
                    }
                }
            }
            result.append(c)
        }
        return result
    }

    // MARK: - Nhận chữ số bằng so mẫu

    static let gridW = 12, gridH = 18

    /// Véc-tơ hình dạng: ô lưới 12×18 tỉ lệ mực trong khung bao của chữ số, đã chuẩn hoá về trung bình 0.
    static func shapeVector(_ ink: [UInt8], width: Int, rect: CGRect) -> [Float] {
        let x0 = Int(rect.minX), y0 = Int(rect.minY), w = max(1, Int(rect.width)), h = max(1, Int(rect.height))
        var v = [Float](repeating: 0, count: gridW * gridH)
        for gy in 0..<gridH {
            for gx in 0..<gridW {
                let ax = x0 + gx * w / gridW, bx = max(ax + 1, x0 + (gx + 1) * w / gridW)
                let ay = y0 + gy * h / gridH, by = max(ay + 1, y0 + (gy + 1) * h / gridH)
                var n = 0, total = 0
                for y in ay..<by { for x in ax..<bx { total += 1; if ink[y * width + x] == 1 { n += 1 } } }
                v[gy * gridW + gx] = Float(n) / Float(max(1, total))
            }
        }
        let mean = v.reduce(0, +) / Float(v.count)
        var norm: Float = 0
        for i in v.indices { v[i] -= mean; norm += v[i] * v[i] }
        norm = max(norm.squareRoot(), 1e-6)
        return v.map { $0 / norm }
    }

    static func correlation(_ a: [Float], _ b: [Float]) -> Float { zip(a, b).reduce(0) { $0 + $1.0 * $1.1 } }

    /// Mẫu chữ số 0–7 vẽ bằng vài font phổ biến (có cả trên iPhone/iPad và Mac).
    static let fontTemplates: [(digit: Int, vector: [Float], aspect: Double)] = {
        let fonts = ["Helvetica", "Helvetica-Bold", "Times New Roman", "TimesNewRomanPS-BoldMT", "Arial", "Georgia",
                     "Courier", "Verdana", "PingFangSC-Regular", "PingFangSC-Semibold", "Menlo-Regular", "AvenirNext-Regular"]
        var result: [(Int, [Float], Double)] = []
        for name in fonts {
            let font = CTFontCreateWithName(name as CFString, 80, nil)
            for digit in 0...7 {
                let w = 120, h = 120
                var pixels = [UInt8](repeating: 0, count: w * h)
                pixels.withUnsafeMutableBytes { b in
                    guard let ctx = CGContext(data: b.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                              space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0) else { return }
                    ctx.setFillColor(gray: 1, alpha: 1)
                    var ch = UniChar(48 + digit)
                    var glyph: CGGlyph = 0
                    guard CTFontGetGlyphsForCharacters(font, &ch, &glyph, 1) else { return }
                    var pos = CGPoint(x: 20, y: 25)
                    CTFontDrawGlyphs(font, &glyph, &pos, 1, ctx)
                }
                // Bộ nhớ bitmap của CGContext đã là hàng trên cùng trước
                let ink = pixels.map { UInt8($0 > 127 ? 1 : 0) }
                guard let c = components(ink, width: w, height: h).max(by: { $0.count < $1.count }) else { continue }
                // Gộp mọi vùng mực (số 0 có thể là một vùng; giữ khung bao toàn bộ mực)
                let all = components(ink, width: w, height: h).filter { $0.count > 3 }
                let box = all.reduce(c.rect) { $0.union($1.rect) }
                result.append((digit, shapeVector(ink, width: w, rect: box), Double(box.width) / Double(box.height)))
            }
        }
        return result
    }()

    /// Phân loại các khung chữ số: so với mẫu font, rồi tự hiệu chỉnh theo font của chính bản nhạc
    /// (lấy trung bình các chữ số đã chắc chắn làm mẫu mới, phân loại lại).
    static func classify(_ vectors: [[Float]], aspects: [Double]) -> [(digit: Int, score: Float)] {
        func best(_ v: [Float], aspect: Double, templates: [(digit: Int, vector: [Float], aspect: Double)]) -> (Int, Float) {
            var top = (0, Float(-1))
            for t in templates {
                // Số 1 hẹp hơn hẳn: phạt khi tỉ lệ khung quá khác
                let penalty = Float(min(0.3, abs(log(aspect / max(t.aspect, 0.05))) * 0.25))
                let c = correlation(v, t.vector) - penalty
                if c > top.1 { top = (t.digit, c) }
            }
            return top
        }
        var labels = zip(vectors, aspects).map { best($0, aspect: $1, templates: fontTemplates) }
        for _ in 0..<2 {
            var own: [(digit: Int, vector: [Float], aspect: Double)] = []
            for digit in 0...7 {
                let members = labels.indices.filter { labels[$0].0 == digit && labels[$0].1 > 0.55 }
                guard members.count >= 2 else { continue }
                var mean = [Float](repeating: 0, count: gridW * gridH)
                for i in members { for k in mean.indices { mean[k] += vectors[i][k] } }
                let norm = max(mean.reduce(0) { $0 + $1 * $1 }.squareRoot(), 1e-6)
                own.append((digit, mean.map { $0 / norm }, members.map { aspects[$0] }.reduce(0, +) / Double(members.count)))
            }
            guard !own.isEmpty else { break }
            labels = zip(vectors, aspects).map { v, a in
                let o = best(v, aspect: a, templates: own)
                let f = best(v, aspect: a, templates: fontTemplates)
                return o.1 >= f.1 - 0.05 ? o : f
            }
        }
        return labels.map { (digit: $0.0, score: $0.1) }
    }

    /// Cắt một vùng của ảnh xám (thêm lề trắng, phóng to) để đưa cho Vision.
    static func crop(_ pixels: [UInt8], width: Int, height: Int, rect: CGRect, scale: Int = 3, margin: Int = 12) -> CGImage? {
        let r = rect.integral
        let cw = Int(r.width) * scale + margin * 2, ch = Int(r.height) * scale + margin * 2
        var out = [UInt8](repeating: 255, count: cw * ch)
        for y in 0..<Int(r.height) * scale {
            let sy = Int(r.minY) + y / scale
            guard sy >= 0 && sy < height else { continue }
            for x in 0..<Int(r.width) * scale {
                let sx = Int(r.minX) + x / scale
                guard sx >= 0 && sx < width else { continue }
                out[(y + margin) * cw + x + margin] = pixels[sy * width + sx]
            }
        }
        guard let provider = CGDataProvider(data: Data(out) as CFData) else { return nil }
        return CGImage(width: cw, height: ch, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: cw,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
