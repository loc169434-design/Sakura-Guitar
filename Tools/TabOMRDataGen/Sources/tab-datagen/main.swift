import Foundation
import CoreGraphics
import CoreText
import CoreImage
import ImageIO
import UniformTypeIdentifiers

// Synthetic guitar TAB generator producing Create ML Object Detection tiles
// (H = 11 * spacing, sliding windows step 0.6H) plus full-strip --test fixtures.

struct Options {
    var out = URL(fileURLWithPath: ".build/tab-omr-data")
    var count = 3000
    var seed: UInt64 = 501
    var validationShare = 0.12
    var preview = false
    var testMode = false
    var theme = "auto" // auto | light | dark

    init(_ args: [String]) {
        var i = 1
        func next() -> String { i += 1; return i < args.count ? args[i] : "" }
        while i < args.count {
            switch args[i] {
            case "--out": out = URL(fileURLWithPath: (next() as NSString).expandingTildeInPath)
            case "--count": count = Int(next()) ?? count
            case "--seed": seed = UInt64(next()) ?? seed
            case "--validation": validationShare = Double(next()) ?? validationShare
            case "--preview": preview = true
            case "--test": testMode = true
            case "--theme": theme = next()
            default:
                FileHandle.standardError.write("Unknown flag: \(args[i])\n".data(using: .utf8)!)
                exit(2)
            }
            i += 1
        }
    }
}

struct RNG {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func range(_ r: ClosedRange<Double>) -> Double { r.lowerBound + unit() * (r.upperBound - r.lowerBound) }
    mutating func int(_ r: ClosedRange<Int>) -> Int { r.lowerBound + Int(next() % UInt64(r.count)) }
    mutating func chance(_ p: Double) -> Bool { unit() < p }
    mutating func pick<T>(_ items: [T]) -> T { items[int(0...(items.count - 1))] }
}

enum Label: String, CaseIterable {
    case f0, f1, f2, f3, f4, f5, f6, f7, f8, f9
    case f10, f11, f12, f13, f14, f15, f16, f17, f18, f19
    case f20, f21, f22, f23, f24
    case x

    var text: String {
        switch self {
        case .x: return "x"
        default: return String(rawValue.dropFirst())
        }
    }

    var isMuted: Bool { self == .x }
    var fretNumber: Int { self == .x ? -1 : (Int(rawValue.dropFirst()) ?? 0) }

    static func fret(_ n: Int) -> Label {
        Label(rawValue: "f\(max(0, min(24, n)))") ?? .f0
    }
}

struct Box {
    let label: Label
    let rect: CGRect // CoreGraphics bottom-left coordinates
}

struct GTNote: Codable {
    let string: Int // 1 (high E, top line) ... 6 (low E, bottom line)
    let fret: Int
    let isMuted: Bool
}

struct GTEvent: Codable {
    let x: Double
    let duration: Double
    let notes: [GTNote]
}

struct GTMusicSample: Codable {
    let image: String
    let width: Int
    let height: Int
    let spacing: Double
    let lineYsTopDown: [Double] // 6 lines, string 1..6 (top to bottom)
    let darkTheme: Bool
    let events: [GTEvent]
}

// MARK: - Palette & Renderer

struct Palette {
    let paperR: CGFloat, paperG: CGFloat, paperB: CGFloat
    let lineGray: CGFloat
    let inkR: CGFloat, inkG: CGFloat, inkB: CGFloat
    let lineColor: CGColor
    let isDark: Bool

    static func make(theme: String, rng: inout RNG) -> Palette {
        let dark: Bool = switch theme {
        case "dark": true
        case "light": false
        default: false // training data matches luminance-normalized input (light paper, dark ink)
        }
        if dark {
            // Sakura Guitar / Songsterr dark-purple & charcoal styles
            let variants: [(CGFloat, CGFloat, CGFloat)] = [
                (0.063, 0.043, 0.110), // #100B1C Sakura background
                (0.110, 0.082, 0.196), // #1C1532 Sakura surface
                (0.095, 0.095, 0.110), // Charcoal dark
                (0.070, 0.090, 0.120), // Slate dark
            ]
            let bg = rng.pick(variants)
            let lg = CGFloat(rng.range(0.32...0.48))
            let ink = CGFloat(rng.range(0.86...0.98))
            return Palette(paperR: bg.0, paperG: bg.1, paperB: bg.2,
                           lineGray: lg,
                           inkR: ink, inkG: ink * CGFloat(rng.range(0.95...1.0)), inkB: ink,
                           lineColor: CGColor(red: lg * 0.9, green: lg * 0.85, blue: min(1, lg * 1.1), alpha: 1),
                           isDark: true)
        } else {
            let p = CGFloat(rng.range(0.76...1.0))
            let ink = CGFloat(rng.range(0.0...0.24))
            let lg = CGFloat(rng.range(max(ink + 0.05, 0.18)...min(0.62, p - 0.15)))
            return Palette(paperR: p, paperG: p * CGFloat(rng.range(0.97...1.0)), paperB: p * CGFloat(rng.range(0.92...1.0)),
                           lineGray: lg,
                           inkR: ink, inkG: ink, inkB: ink,
                           lineColor: CGColor(gray: lg, alpha: 1),
                           isDark: false)
        }
    }
}

final class TabRenderer {
    let width: Int
    let height: Int
    let s: CGFloat
    var bottom: CGFloat // CG y of string 6 (lowest line)
    let ctx: CGContext
    let transform: CGAffineTransform
    let palette: Palette
    let fontName: String
    var boxes: [Box] = []

    init(width: Int, height: Int, spacing: CGFloat, palette: Palette, fontName: String, transform: CGAffineTransform) {
        self.width = width
        self.height = height
        self.s = spacing
        self.bottom = (CGFloat(height) - 5 * spacing) / 2
        self.palette = palette
        self.fontName = fontName
        self.transform = transform
        ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(red: palette.paperR, green: palette.paperG, blue: palette.paperB, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.concatenate(transform)
    }

    // string: 1 = top line (index 5 from bottom), 6 = bottom line (index 0)
    func stringY(_ string: Int) -> CGFloat {
        bottom + CGFloat(6 - string) * s
    }

    func record(_ label: Label, _ localRect: CGRect) {
        let r = localRect.applying(transform).intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard !r.isNull, r.width >= 2, r.height >= 2 else { return }
        boxes.append(Box(label: label, rect: r))
    }

    func line(from a: CGPoint, to b: CGPoint, width w: CGFloat, color: CGColor? = nil) {
        ctx.setStrokeColor(color ?? palette.lineColor)
        ctx.setLineWidth(w)
        ctx.move(to: a)
        ctx.addLine(to: b)
        ctx.strokePath()
    }

    func drawTabLines(from x0: CGFloat, to x1: CGFloat, lineWidth lw: CGFloat) {
        for string in 1...6 {
            let yy = stringY(string)
            line(from: CGPoint(x: x0, y: yy), to: CGPoint(x: x1, y: yy), width: lw)
        }
    }

    func drawBarline(at x: CGFloat, width w: CGFloat) {
        line(from: CGPoint(x: x, y: stringY(6)), to: CGPoint(x: x, y: stringY(1)),
             width: w, color: CGColor(red: palette.inkR, green: palette.inkG, blue: palette.inkB, alpha: 0.85))
    }

    func drawClefTAB(at x: CGFloat, font: CTFont) {
        let letters = ["T", "A", "B"]
        let ys = [stringY(2) - s * 0.25, stringY(4) + s * 0.15, stringY(5) - s * 0.15]
        let ink = CGColor(red: palette.inkR, green: palette.inkG, blue: palette.inkB, alpha: 0.9)
        for (ch, cy) in zip(letters, ys) {
            drawUnlabeledText(ch, centerX: x, centerY: cy, font: font, color: ink, knockout: false)
        }
    }

    func drawTextRaw(_ str: String, x: CGFloat, yBaseline: CGFloat, font: CTFont, color: CGColor) {
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]
        let attrStr = NSAttributedString(string: str, attributes: attrs)
        let ctLine = CTLineCreateWithAttributedString(attrStr)
        ctx.textPosition = CGPoint(x: x, y: yBaseline)
        CTLineDraw(ctLine, ctx)
    }

    func drawUnlabeledText(_ str: String, centerX: CGFloat, centerY: CGFloat, font: CTFont, color: CGColor, knockout: Bool) {
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]
        let ctLine = CTLineCreateWithAttributedString(NSAttributedString(string: str, attributes: attrs))
        let bounds = CTLineGetBoundsWithOptions(ctLine, .useGlyphPathBounds)
        let drawX = centerX - bounds.midX
        let drawY = centerY - bounds.midY
        let placed = bounds.offsetBy(dx: drawX, dy: drawY)
        if knockout {
            ctx.setFillColor(red: palette.paperR, green: palette.paperG, blue: palette.paperB, alpha: 1)
            ctx.fill(placed.insetBy(dx: -s * 0.12, dy: -s * 0.08))
        }
        ctx.textPosition = CGPoint(x: drawX, y: drawY)
        CTLineDraw(ctLine, ctx)
    }

    func drawDigit(_ label: Label, centerX: CGFloat, string: Int, font: CTFont, knockout: Bool, boxPad: CGFloat) -> CGRect {
        let str = label.text
        let ink = CGColor(red: palette.inkR, green: palette.inkG, blue: palette.inkB, alpha: 1)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink,
        ]
        let ctLine = CTLineCreateWithAttributedString(NSAttributedString(string: str, attributes: attrs))
        let bounds = CTLineGetBoundsWithOptions(ctLine, .useGlyphPathBounds)
        let cy = stringY(string)
        let drawX = centerX - bounds.midX
        let drawY = cy - bounds.midY
        let placed = bounds.offsetBy(dx: drawX, dy: drawY)
        if knockout {
            ctx.setFillColor(red: palette.paperR, green: palette.paperG, blue: palette.paperB, alpha: 1)
            ctx.fill(placed.insetBy(dx: -s * 0.14, dy: -s * 0.08))
        }
        ctx.textPosition = CGPoint(x: drawX, y: drawY)
        CTLineDraw(ctLine, ctx)
        let padded = placed.insetBy(dx: -boxPad, dy: -boxPad)
        record(label, padded)
        return placed
    }

    func image() -> CGImage { ctx.makeImage()! }
}

// MARK: - Random Tab Phrase Generation

struct SyntheticEvent {
    let duration: Double
    let notes: [(string: Int, label: Label)]
}

func randomLabel(rng: inout RNG, balanced: Bool) -> Label {
    let r = rng.unit()
    if balanced {
        if r < 0.07 { return .x }
        if r < 0.54 { return .fret(rng.int(0...12)) }
        return .fret(rng.int(13...24))
    } else {
        if r < 0.05 { return .x }
        if r < 0.70 { return .fret(rng.int(0...5)) }
        if r < 0.92 { return .fret(rng.int(6...12)) }
        return .fret(rng.int(13...20))
    }
}

func randomTabMeasure(beats: Double, rng: inout RNG, balanced: Bool) -> [SyntheticEvent] {
    var out: [SyntheticEvent] = []
    var left = beats
    let durations = [2.0, 1.5, 1.0, 1.0, 1.0, 0.5, 0.5, 0.25]
    while left > 1e-9 {
        let valid = durations.filter { $0 <= left + 1e-9 }
        let dur = rng.pick(valid)
        left -= dur
        // 30% chord (2..4 strings), 70% single note
        var stringsUsed: [Int] = []
        if rng.chance(0.30) {
            let count = rng.int(2...4)
            let pool = Array(1...6).shuffledUsing(&rng)
            stringsUsed = Array(pool.prefix(count)).sorted()
        } else {
            stringsUsed = [rng.int(1...6)]
        }
        let notes = stringsUsed.map { ($0, randomLabel(rng: &rng, balanced: balanced)) }
        out.append(SyntheticEvent(duration: dur, notes: notes))
    }
    return out
}

extension Array {
    func shuffledUsing(_ rng: inout RNG) -> [Element] {
        var copy = self
        guard copy.count > 1 else { return copy }
        for i in stride(from: copy.count - 1, through: 1, by: -1) {
            let j = rng.int(0...i)
            copy.swapAt(i, j)
        }
        return copy
    }
}

func makeSample(index: Int, rng: inout RNG, theme: String, isTest: Bool) -> (CGImage, [Box], GTMusicSample?) {
    let spacing = CGFloat(isTest ? rng.range(18...24) : rng.range(14...26))
    let width = isTest ? rng.int(900...1150) : rng.int(720...1120)
    let height = Int(round(spacing * 11))
    let angle = isTest ? CGFloat(rng.range(-0.008...0.008)) : CGFloat(rng.range(-0.022...0.022))
    let scale = isTest ? CGFloat(1.0) : CGFloat(rng.range(0.94...1.02))
    let center = CGPoint(x: CGFloat(width) / 2, y: CGFloat(height) / 2)
    let transform = CGAffineTransform(translationX: center.x, y: center.y)
        .rotated(by: angle).scaledBy(x: scale, y: scale)
        .translatedBy(x: -center.x, y: -center.y)

    let fonts = [
        "Helvetica-Bold", "Helvetica", "Arial-BoldMT", "ArialMT",
        "Menlo-Bold", "CourierNewPS-BoldMT", "AvenirNext-DemiBold", "Georgia-Bold",
    ]
    let fontName = rng.pick(fonts)
    let palette = Palette.make(theme: theme, rng: &rng)
    let r = TabRenderer(width: width, height: height, spacing: spacing, palette: palette, fontName: fontName, transform: transform)

    let fontScale = CGFloat(rng.range(0.76...0.96))
    let digitFont = CTFontCreateWithName(fontName as CFString, spacing * fontScale, nil)
    let tabFont = CTFontCreateWithName("Helvetica-Bold" as CFString, spacing * 1.15, nil)
    let smallFont = CTFontCreateWithName(fontName as CFString, spacing * 0.65, nil)

    let left = CGFloat(rng.range(14...32))
    let right = CGFloat(width) - CGFloat(rng.range(14...32))
    let lineWidth = max(1.0, spacing * CGFloat(rng.range(0.06...0.11)))
    let knockout = rng.chance(0.75)
    let boxPad = max(1.5, spacing * 0.08)

    let negative = !isTest && (index % 14 == 0)
    var gtEvents: [GTEvent] = []

    if !negative {
        r.drawTabLines(from: left, to: right, lineWidth: lineWidth)
        var x = left + spacing * 0.5
        if rng.chance(0.75) || isTest {
            r.drawBarline(at: x, width: max(1.2, lineWidth * 1.3))
            x += spacing * 1.0
            r.drawClefTAB(at: x, font: tabFont)
            x += spacing * 1.3
        } else {
            x += spacing * 0.8
        }

        if rng.chance(0.35) && !isTest {
            let meterTop = rng.pick(["4", "3", "6"])
            let meterBot = meterTop == "6" ? "8" : "4"
            let mFont = CTFontCreateWithName("Helvetica-Bold" as CFString, spacing * 1.5, nil)
            let ink = CGColor(red: palette.inkR, green: palette.inkG, blue: palette.inkB, alpha: 0.9)
            r.drawUnlabeledText(meterTop, centerX: x, centerY: r.stringY(2) - spacing * 0.5, font: mFont, color: ink, knockout: true)
            r.drawUnlabeledText(meterBot, centerX: x, centerY: r.stringY(5) + spacing * 0.5, font: mFont, color: ink, knockout: true)
            x += spacing * 1.6
        }

        // Optional tuning labels on left
        if rng.chance(0.25) {
            let labels = ["e", "B", "G", "D", "A", "E"]
            let ink = CGColor(red: palette.inkR, green: palette.inkG, blue: palette.inkB, alpha: 0.7)
            for sIdx in 1...6 {
                r.drawUnlabeledText(labels[sIdx - 1], centerX: left - spacing * 0.45, centerY: r.stringY(sIdx), font: smallFont, color: ink, knockout: false)
            }
        }

        let drawRhythmStems = rng.chance(0.45)
        let beats = Double(rng.pick([4, 4, 3]))
        while x < right - spacing * 5.0 {
            let measure = randomTabMeasure(beats: beats, rng: &rng, balanced: !isTest)
            var drewAny = false
            for ev in measure {
                let hasTwoDigits = ev.notes.contains { $0.label.fretNumber >= 10 }
                let minAdv = spacing * (hasTwoDigits ? 2.1 : 1.65)
                let durAdv = spacing * CGFloat(1.3 + 1.15 * ev.duration) * CGFloat(rng.range(0.92...1.15))
                let advance = max(minAdv, durAdv)
                if x + advance * 0.6 > right - spacing { break }

                for (str, lbl) in ev.notes {
                    _ = r.drawDigit(lbl, centerX: x, string: str, font: digitFont, knockout: knockout, boxPad: boxPad)
                }

                // Optional chord label above top line or technique marks (background noise to ignore)
                if rng.chance(0.18), let first = ev.notes.first {
                    let sym = rng.pick(["h", "p", "/", "~", "b"])
                    let ink = CGColor(red: palette.inkR, green: palette.inkG, blue: palette.inkB, alpha: 0.75)
                    r.drawUnlabeledText(sym, centerX: x + advance * 0.45, centerY: r.stringY(first.string) + spacing * 0.15,
                                        font: smallFont, color: ink, knockout: false)
                }
                if drawRhythmStems {
                    let stemColor = CGColor(red: palette.inkR, green: palette.inkG, blue: palette.inkB, alpha: 0.75)
                    let topStem = r.bottom - spacing * 0.7
                    let botStem = r.bottom - spacing * 1.9
                    if ev.duration < 4.0 {
                        r.line(from: CGPoint(x: x, y: topStem), to: CGPoint(x: x, y: botStem), width: max(1.0, spacing * 0.08), color: stemColor)
                    }
                    if ev.duration <= 0.5 {
                        r.line(from: CGPoint(x: x, y: botStem), to: CGPoint(x: x + advance * 0.55, y: botStem), width: max(1.3, spacing * 0.14), color: stemColor)
                    }
                }

                let tx = CGPoint(x: x, y: r.stringY(3)).applying(transform).x
                gtEvents.append(GTEvent(
                    x: Double(tx),
                    duration: ev.duration,
                    notes: ev.notes.map { GTNote(string: $0.string, fret: $0.label.fretNumber, isMuted: $0.label.isMuted) }
                ))
                x += advance
                drewAny = true
            }
            if drewAny && x < right - spacing * 0.8 {
                r.drawBarline(at: x - spacing * 0.35, width: max(1.2, lineWidth * 1.25))
                x += spacing * 0.65
            } else {
                break
            }
        }

        // Occasional chord symbols / bar numbers above line 1
        if rng.chance(0.45) {
            let chords = ["C", "Am", "G", "Em", "F", "Dm", "D7", "G7", "Bm"]
            let ink = CGColor(red: palette.inkR, green: palette.inkG, blue: palette.inkB, alpha: 0.85)
            let cFont = CTFontCreateWithName("Helvetica-Bold" as CFString, spacing * 0.95, nil)
            var cx = left + spacing * 3
            while cx < right - spacing * 3 {
                r.drawUnlabeledText(rng.pick(chords), centerX: cx, centerY: r.stringY(1) + spacing * 1.5, font: cFont, color: ink, knockout: false)
                cx += spacing * CGFloat(rng.range(6...12))
            }
        }
    } else {
        // Hard negative tile: chord charts, UI labels, digits NOT on a 6-line tab
        let words = ["Intro", "Verse", "Chorus", "Capo 2", "Am", "G", "C", "F", "BPM 120", "1.", "2.", "12", "03", "T", "A", "B"]
        let ink = CGColor(red: palette.inkR, green: palette.inkG, blue: palette.inkB, alpha: 0.85)
        for row in [1.5, 4.0, 6.5, 9.0] {
            var cx = left + spacing
            while cx < right - spacing * 2 {
                r.drawUnlabeledText(rng.pick(words), centerX: cx, centerY: CGFloat(row) * spacing, font: digitFont, color: ink, knockout: false)
                cx += spacing * CGFloat(rng.range(2.5...5.5))
            }
        }
    }

    let lineYsTopDown = (1...6).map { Double(CGFloat(height) - r.stringY($0)) }
    let img = r.image()
    let gt: GTMusicSample? = isTest ? GTMusicSample(
        image: "",
        width: width,
        height: height,
        spacing: Double(spacing),
        lineYsTopDown: lineYsTopDown,
        darkTheme: palette.isDark,
        events: gtEvents
    ) : nil
    return (img, r.boxes, gt)
}

// MARK: - Degradation & I/O

let ciContext = CIContext()

func degrade(_ image: CGImage, rng: inout RNG, mild: Bool) -> CGImage {
    var ci = CIImage(cgImage: image)
    let extent = ci.extent
    if rng.chance(mild ? 0.35 : 0.6) {
        let gradient = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: rng.range(0...extent.width), y: 0),
            "inputPoint1": CIVector(x: rng.range(0...extent.width), y: extent.height),
            "inputColor0": CIColor(red: 1, green: 1, blue: 1),
            "inputColor1": CIColor(red: rng.range(0.75...0.95), green: rng.range(0.75...0.95), blue: rng.range(0.72...0.95)),
        ])!.outputImage!.cropped(to: extent)
        ci = ci.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: gradient])
    }
    if rng.chance(mild ? 0.3 : 0.6) {
        let radius = mild ? rng.range(0.2...0.7) : rng.range(0.3...1.3)
        ci = ci.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius]).cropped(to: extent)
    }
    if rng.chance(mild ? 0.25 : 0.55) {
        let noise = CIFilter(name: "CIRandomGenerator")!.outputImage!
            .transformed(by: CGAffineTransform(translationX: CGFloat(rng.range(0...500)), y: CGFloat(rng.range(0...500))))
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(mild ? rng.range(0.01...0.04) : rng.range(0.02...0.09))),
            ]).cropped(to: extent)
        ci = noise.composited(over: ci)
    }
    ci = ci.applyingFilter("CIColorControls", parameters: [
        kCIInputContrastKey: mild ? rng.range(0.95...1.1) : rng.range(0.85...1.22),
        kCIInputBrightnessKey: mild ? rng.range(-0.02...0.02) : rng.range(-0.05...0.05),
        kCIInputSaturationKey: 1.0,
    ])
    return ciContext.createCGImage(ci, from: extent)!
}

func writeJPEG(_ image: CGImage, to url: URL, quality: Double) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
    CGImageDestinationFinalize(dest)
}

func writePNG(_ image: CGImage, to url: URL) {
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    CGImageDestinationFinalize(dest)
}

func previewImage(_ image: CGImage, boxes: [Box]) -> CGImage {
    let ctx = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
    ctx.setLineWidth(1.5)
    let font = CTFontCreateWithName("Helvetica-Bold" as CFString, 10, nil)
    for box in boxes {
        let color = CGColor(red: 0.15, green: 0.95, blue: 0.55, alpha: 1)
        ctx.setStrokeColor(color)
        ctx.stroke(box.rect)
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 1, green: 0.25, blue: 0.4, alpha: 1),
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: box.label.rawValue, attributes: attrs))
        ctx.textPosition = CGPoint(x: box.rect.minX, y: min(CGFloat(image.height - 10), box.rect.maxY + 1))
        CTLineDraw(line, ctx)
    }
    return ctx.makeImage()!
}

func tiles(of image: CGImage, boxes: [Box]) -> [(CGImage, [Box])] {
    let size = image.height
    guard image.width > size else { return [(image, boxes)] }
    let stride = max(1, Int(Double(size) * 0.6))
    var starts = Array(Swift.stride(from: 0, through: image.width - size, by: stride))
    if starts.last != image.width - size { starts.append(image.width - size) }
    return starts.compactMap { x0 in
        guard let crop = image.cropping(to: CGRect(x: x0, y: 0, width: size, height: size)) else { return nil }
        let window = CGRect(x: x0, y: 0, width: size, height: size)
        let inside: [Box] = boxes.compactMap { box in
            let clipped = box.rect.intersection(window)
            guard !clipped.isNull, clipped.width * clipped.height >= 0.65 * box.rect.width * box.rect.height else { return nil }
            return Box(label: box.label, rect: clipped.offsetBy(dx: -CGFloat(x0), dy: 0))
        }
        return (crop, inside)
    }
}

// MARK: - Main

let options = Options(CommandLine.arguments)
var rng = RNG(state: options.seed)
let fm = FileManager.default

if options.testMode {
    try fm.createDirectory(at: options.out, withIntermediateDirectories: true)
    var samples: [GTMusicSample] = []
    for index in 0..<options.count {
        let theme = options.theme == "auto" ? (index % 4 == 0 ? "dark" : "light") : options.theme
        var (image, boxes, gt) = makeSample(index: index, rng: &rng, theme: theme, isTest: true)
        image = degrade(image, rng: &rng, mild: true)
        let name = String(format: "test_%04d.png", index)
        writePNG(image, to: options.out.appendingPathComponent(name))
        if options.preview {
            writePNG(previewImage(image, boxes: boxes), to: options.out.appendingPathComponent("preview_" + name))
        }
        if var g = gt {
            g = GTMusicSample(image: name, width: g.width, height: g.height, spacing: g.spacing,
                              lineYsTopDown: g.lineYsTopDown, darkTheme: g.darkTheme, events: g.events)
            samples.append(g)
        }
    }
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    try encoder.encode(samples).write(to: options.out.appendingPathComponent("ground_truth.json"))
    print("Generated \(samples.count) test tab strips -> \(options.out.path)")
    exit(0)
}

guard options.count > 0, options.validationShare >= 0, options.validationShare < 1 else {
    fatalError("count > 0 and validation in [0, 1)")
}
let manifest = options.out.appendingPathComponent("dataset.json")
guard !fm.fileExists(atPath: manifest.path) else {
    fatalError("Output dataset already exists; choose a fresh --out directory.")
}

let trainDir = options.out.appendingPathComponent("train")
let validDir = options.out.appendingPathComponent("validation")
for dir in [trainDir, validDir] { try fm.createDirectory(at: dir, withIntermediateDirectories: true) }

var trainItems: [[String: Any]] = []
var validItems: [[String: Any]] = []
var labelCounts: [String: Int] = [:]
var tileCount = 0

for index in 0..<options.count {
    var (image, boxes, _) = makeSample(index: index, rng: &rng, theme: options.theme, isTest: false)
    image = degrade(image, rng: &rng, mild: false)
    let isValidation = rng.unit() < options.validationShare
    let dir = isValidation ? validDir : trainDir
    for (part, (tile, tileBoxes)) in tiles(of: image, boxes: boxes).enumerated() {
        let name = String(format: "tab_%05d_%d.jpg", index, part)
        writeJPEG(tile, to: dir.appendingPathComponent(name), quality: rng.range(0.5...0.94))
        if options.preview {
            writeJPEG(previewImage(tile, boxes: tileBoxes), to: dir.appendingPathComponent("preview_" + name), quality: 0.9)
        }
        let height = CGFloat(tile.height)
        let annotations: [[String: Any]] = tileBoxes.map { box in
            labelCounts[box.label.rawValue, default: 0] += 1
            return [
                "label": box.label.rawValue,
                "coordinates": [
                    "x": Double(box.rect.midX),
                    "y": Double(height - box.rect.midY),
                    "width": Double(box.rect.width),
                    "height": Double(box.rect.height),
                ],
            ]
        }
        let item: [String: Any] = ["image": name, "annotations": annotations]
        if isValidation { validItems.append(item) } else { trainItems.append(item) }
        tileCount += 1
    }
    if (index + 1) % 300 == 0 { print("Generated \(index + 1)/\(options.count) strips (\(tileCount) tiles)") }
}

for (dir, items) in [(trainDir, trainItems), (validDir, validItems)] {
    let ordered = items.sorted {
        let a = ($0["annotations"] as? [[String: Any]])?.isEmpty ?? true
        let b = ($1["annotations"] as? [[String: Any]])?.isEmpty ?? true
        if a != b { return !a }
        return ($0["image"] as? String ?? "") < ($1["image"] as? String ?? "")
    }
    let data = try JSONSerialization.data(withJSONObject: ordered, options: [.prettyPrinted])
    try data.write(to: dir.appendingPathComponent("annotations.json"))
}

print("Done: \(trainItems.count) train tiles, \(validItems.count) validation tiles -> \(options.out.path)")
for (label, count) in labelCounts.sorted(by: { $0.key < $1.key }) { print("  \(label): \(count)") }

let metadata: [String: Any] = [
    "version": 1,
    "seed": options.seed,
    "sources": options.count,
    "trainTiles": trainItems.count,
    "validationTiles": validItems.count,
    "labels": labelCounts,
    "splitUnit": "source tab strip (all overlapping tiles stay together)",
]
try JSONSerialization.data(withJSONObject: metadata, options: [.prettyPrinted, .sortedKeys]).write(to: manifest)
