import SwiftUI

struct StudioSplash: View {
    static let duration = 4.4
    let onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    var body: some View {
        Button(action: onFinish) {
            TimelineView(.animation(minimumInterval: nil, paused: reduceMotion)) { context in
                let time = reduceMotion ? 3.1 : context.date.timeIntervalSince(start)
                GeometryReader { proxy in
                    Canvas { ctx, size in StudioSplashPainter(t: time).paint(&ctx, size: size) }
                    VStack(spacing: 6) {
                        Text("Fire Blossom")
                            .font(.system(.largeTitle, design: .serif, weight: .semibold))
                            .italic()
                            .foregroundStyle(Color(red: 0.62, green: 0.09, blue: 0.28))
                        Text("STUDIO")
                            .font(.system(.caption, design: .serif, weight: .bold)).tracking(6)
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    .opacity(StudioSplashPainter.ease(StudioSplashPainter.clamp((time - 1.9) / 0.85)))
                    .position(x: proxy.size.width / 2, y: proxy.size.height * 0.74)
                }
            }
        }
        .buttonStyle(.plain)
        .background(Color(red: 0.99, green: 0.96, blue: 0.93))
        .ignoresSafeArea()
        .accessibilityLabel("Fire Blossom Studio")
        .accessibilityHint("Bỏ qua màn giới thiệu")
        .task {
            do {
                try await Task.sleep(for: .seconds(reduceMotion ? 1.2 : Self.duration))
                onFinish()
            } catch {}
        }
    }
}

/// Vẽ toàn bộ cảnh ban mai ấm áp theo thời gian `t` (giây).
struct StudioSplashPainter {
    let t: Double

    static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    static func ease(_ x: Double) -> Double { x * x * (3 - 2 * x) }

    /// Cánh hoa đào: bầu ở giữa, đầu cánh có khía nhỏ. Gốc ở (0, 0), cánh hướng lên.
    private static func petalPath(length: CGFloat, width: CGFloat) -> Path {
        var p = Path()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: -width * 0.18, y: -length), control1: CGPoint(x: -width, y: -length * 0.35), control2: CGPoint(x: -width * 0.7, y: -length * 0.95))
        p.addLine(to: CGPoint(x: 0, y: -length * 0.86))
        p.addLine(to: CGPoint(x: width * 0.18, y: -length))
        p.addCurve(to: .zero, control1: CGPoint(x: width * 0.7, y: -length * 0.95), control2: CGPoint(x: width, y: -length * 0.35))
        p.closeSubpath()
        return p
    }

    private let impactTime = 1.35
    private let skyTop = Color(red: 0.99, green: 0.97, blue: 0.94)
    private let skyMid = Color(red: 0.99, green: 0.92, blue: 0.94)
    private let horizon = Color(red: 0.96, green: 0.95, blue: 0.92)
    private let petalLight = Color(red: 1.0, green: 0.84, blue: 0.89)
    private let petalDeep = Color(red: 0.91, green: 0.34, blue: 0.54)

    /// Số ngẫu nhiên cố định theo chỉ số (để cánh hoa giống nhau mỗi khung hình).
    private func rand(_ i: Int, _ salt: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: i &* 73856093 ^ salt &* 19349663) &+ 0x9E3779B97F4A7C15
        x = (x ^ (x >> 30)) &* 0xBF58476D1CE4E5B9
        x = (x ^ (x >> 27)) &* 0x94D049BB133111EB
        return Double((x ^ (x >> 31)) >> 11) / Double(1 << 53)
    }

    func paint(_ ctx: inout GraphicsContext, size: CGSize) {
        let w = size.width, h = size.height
        let impact = CGPoint(x: w * 0.5, y: h * 0.40)

        // Nền trời ban mai ấm áp
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(stops: [.init(color: skyTop, location: 0), .init(color: skyMid, location: 0.55), .init(color: horizon, location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))

        // Hạt nắng vàng & hồng nhẹ
        for i in 0..<60 {
            let x = rand(i, 1) * w, y = rand(i, 2) * h * 0.85
            let twinkle = 0.45 + 0.55 * sin(t * (1.5 + rand(i, 3) * 2.5) + rand(i, 4) * 6.28)
            let r = 1.0 + rand(i, 5) * 1.8
            let sparkleColor = rand(i, 6) > 0.45 ? Color(red: 0.98, green: 0.72, blue: 0.30) : petalDeep
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                     with: .color(sparkleColor.opacity(0.14 + 0.28 * twinkle * Self.clamp(t / 0.6))))
        }

        drawMeteor(&ctx, size: size, impact: impact)
        drawBloomLight(&ctx, size: size, impact: impact)
        drawFlowers(&ctx, size: size, impact: impact)
        drawPetals(&ctx, size: size, impact: impact)
    }

    // MARK: - Tia nắng hoa đào

    private func drawMeteor(_ ctx: inout GraphicsContext, size: CGSize, impact: CGPoint) {
        let begin = 0.25
        guard t > begin, t < impactTime + 0.05 else { return }
        let p = pow(Self.clamp((t - begin) / (impactTime - begin)), 1.6)
        let from = CGPoint(x: size.width * 1.05, y: -size.height * 0.12)
        let head = CGPoint(x: from.x + (impact.x - from.x) * p, y: from.y + (impact.y - from.y) * p)
        let dx = impact.x - from.x, dy = impact.y - from.y
        let len = (dx * dx + dy * dy).squareRoot()
        let ux = dx / len, uy = dy / len
        let tail = min(size.width * 0.36, len * p)
        let tailEnd = CGPoint(x: head.x - ux * tail, y: head.y - uy * tail)

        let nx = -uy, ny = ux
        let headR: CGFloat = 7
        var flame = Path()
        flame.move(to: CGPoint(x: head.x + nx * headR, y: head.y + ny * headR))
        flame.addQuadCurve(to: tailEnd, control: CGPoint(x: (head.x + tailEnd.x) / 2 + nx * headR * 0.6, y: (head.y + tailEnd.y) / 2 + ny * headR * 0.6))
        flame.addQuadCurve(to: CGPoint(x: head.x - nx * headR, y: head.y - ny * headR),
                           control: CGPoint(x: (head.x + tailEnd.x) / 2 - nx * headR * 0.6, y: (head.y + tailEnd.y) / 2 - ny * headR * 0.6))
        flame.closeSubpath()
        ctx.fill(flame, with: .linearGradient(
            Gradient(colors: [Color(red: 0.99, green: 0.56, blue: 0.22), Color(red: 0.94, green: 0.32, blue: 0.52).opacity(0)]),
            startPoint: head, endPoint: tailEnd))

        ctx.fill(Path(ellipseIn: CGRect(x: head.x - headR, y: head.y - headR, width: headR * 2, height: headR * 2)),
                 with: .color(Color(red: 0.99, green: 0.45, blue: 0.35)))
    }

    // MARK: - Vầng sáng ấm

    private func drawBloomLight(_ ctx: inout GraphicsContext, size: CGSize, impact: CGPoint) {
        let a = t - impactTime
        guard a > 0 else { return }
        let k = Self.clamp(a / 0.7)
        let r = min(size.width, size.height) * (0.14 + 0.60 * Self.ease(k))
        let alpha = (1 - k) * 0.65 + 0.16 * Self.clamp(a / 0.3)
        ctx.fill(Path(ellipseIn: CGRect(x: impact.x - r, y: impact.y - r, width: r * 2, height: r * 2)),
                 with: .radialGradient(Gradient(colors: [Color(red: 1.0, green: 0.76, blue: 0.84).opacity(alpha), Color(red: 0.98, green: 0.52, blue: 0.68).opacity(alpha * 0.28), .clear]),
                                       center: impact, startRadius: 0, endRadius: r))
        for ring in 0..<2 {
            let rk = Self.clamp((a - Double(ring) * 0.18) / 1.1)
            guard rk > 0, rk < 1 else { continue }
            let rr = min(size.width, size.height) * (0.10 + 0.55 * Self.ease(rk))
            ctx.stroke(Path(ellipseIn: CGRect(x: impact.x - rr, y: impact.y - rr * 0.42, width: rr * 2, height: rr * 0.84)),
                       with: .color(petalDeep.opacity(0.32 * (1 - rk))), lineWidth: 2.5 * (1 - rk) + 0.5)
        }
    }

    // MARK: - Hoa đào nở

    private func drawFlowers(_ ctx: inout GraphicsContext, size: CGSize, impact: CGPoint) {
        let a = t - impactTime
        guard a > 0 else { return }
        let count = 9
        let minDim = min(size.width, size.height)
        for i in 0..<count {
            let delay = Double(i) * 0.07 + rand(i, 21) * 0.08
            let k = Self.clamp((a - delay) / 0.75)
            guard k > 0 else { continue }
            let bloom = 1 + sin(k * .pi) * 0.12 * (1 - k)
            let scale = Self.ease(k) * bloom
            let angle = Double(i) / Double(count) * 2 * .pi + rand(i, 22) * 0.5
            let dist = i == 0 ? 0 : (0.14 + rand(i, 23) * 0.22) * minDim
            let center = CGPoint(x: impact.x + cos(angle) * dist * 1.35, y: impact.y + sin(angle) * dist * 0.55)
            let unit = minDim / 390
            let radius = (i == 0 ? 38 : 18 + rand(i, 24) * 16) * unit * scale
            drawFlower(&ctx, center: center, radius: radius, rotation: angle + a * 0.3, open: k)
        }
    }

    private func drawFlower(_ ctx: inout GraphicsContext, center: CGPoint, radius: CGFloat, rotation: Double, open: Double) {
        guard radius > 0.5 else { return }
        var glow = ctx
        glow.addFilter(.shadow(color: petalDeep.opacity(0.28), radius: radius * 0.35))
        let petal = Self.petalPath(length: radius, width: radius * 0.62)
        for k in 0..<5 {
            let rot = rotation + Double(k) * 2 * .pi / 5
            let transform = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: rot)
            glow.fill(petal.applying(transform), with: .radialGradient(
                Gradient(colors: [petalDeep, petalLight, .white]), center: center, startRadius: 0, endRadius: radius))
        }
        for k in 0..<7 {
            let ang = rotation + Double(k) * 2 * .pi / 7
            let d = radius * 0.26 * open
            let p = CGPoint(x: center.x + cos(ang) * d, y: center.y + sin(ang) * d)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 1.8, y: p.y - 1.8, width: 3.6, height: 3.6)), with: .color(Color(red: 0.96, green: 0.68, blue: 0.14)))
        }
        ctx.fill(Path(ellipseIn: CGRect(x: center.x - radius * 0.12, y: center.y - radius * 0.12, width: radius * 0.24, height: radius * 0.24)),
                 with: .color(Color(red: 0.88, green: 0.22, blue: 0.44)))
    }

    // MARK: - Cánh hoa bay

    private func drawPetals(_ ctx: inout GraphicsContext, size: CGSize, impact: CGPoint) {
        let a = t - impactTime
        guard a > 0 else { return }
        for i in 0..<64 {
            let delay = rand(i, 31) * 0.25
            let life = a - delay
            guard life > 0 else { continue }
            let angle = rand(i, 32) * 2 * .pi
            let speed = (0.25 + rand(i, 33) * 0.55) * Double(size.width)
            let drag = 2.6
            let travel = speed * (1 - exp(-drag * life)) / drag
            let fall = 26 * life * life + 34 * life * rand(i, 34)
            let sway = sin(life * (2 + rand(i, 35) * 2) + rand(i, 36) * 6) * 18 * Self.clamp(life / 0.8)
            let x = impact.x + cos(angle) * travel + sway
            let y = impact.y + sin(angle) * travel * 0.65 + fall
            let fade = Self.clamp((StudioSplash.duration + 0.4 - t) / 1.2)
            let len = CGFloat(7 + rand(i, 37) * 8) * max(1, min(size.width, size.height) / 500)
            let spin = life * (2 + rand(i, 38) * 4) + rand(i, 39) * 6
            let flip = abs(cos(life * (3 + rand(i, 40) * 3)))
            let transform = CGAffineTransform(translationX: x, y: y).rotated(by: spin).scaledBy(x: 0.35 + 0.65 * flip, y: 1)
            let color = rand(i, 41) > 0.5 ? petalLight : petalDeep
            ctx.fill(Self.petalPath(length: len, width: len * 0.6).applying(transform), with: .color(color.opacity(0.9 * fade)))
        }
    }
}

#Preview { StudioSplash { } }
