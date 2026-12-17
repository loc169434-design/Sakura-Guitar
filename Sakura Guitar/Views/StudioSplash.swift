import SwiftUI

/// Màn mở đầu của studio Fire Blossom: một thiên thạch rơi xuống, nhưng thay vì vụ nổ thì hoa đào nở rộ —
/// trong nghịch cảnh vẫn nở ra điều tốt đẹp. Chạm để bỏ qua; tôn trọng "Giảm chuyển động".
struct StudioSplash: View {
    let onFinish: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var leaving = false

    static let duration = 4.4
    /// Chỉ để kiểm tra: chạy app với tham số `-splashFreeze 1.8` để dừng hình ở giây 1.8.
    #if DEBUG
    private static let freeze: Double? = UserDefaults.standard.object(forKey: "splashFreeze") as? Double
        ?? (UserDefaults.standard.string(forKey: "splashFreeze")).flatMap(Double.init)

    #else
    private static let freeze: Double? = nil
    #endif

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: reduceMotion)) { context in
            let t = Self.freeze ?? (reduceMotion ? 3.0 : context.date.timeIntervalSince(start))
            GeometryReader { proxy in
                ZStack {
                    Canvas { ctx, size in StudioSplashPainter(t: t).paint(&ctx, size: size) }
                    title(t).position(x: proxy.size.width / 2, y: proxy.size.height * 0.70)
                }
            }
            .onChange(of: t >= Self.duration) { _, done in if done && Self.freeze == nil { leave() } }
        }
        .ignoresSafeArea()
        .background(Color(red: 0.04, green: 0.03, blue: 0.10))
        .opacity(leaving ? 0 : 1)
        .contentShape(Rectangle())
        .onTapGesture { leave() }
        .accessibilityElement()
        .accessibilityLabel("Fire Blossom Studio")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Chạm để vào app")
        .task {
            if reduceMotion {
                try? await Task.sleep(for: .seconds(0.65))
                leave()
            }
        }
    }

    private func title(_ t: Double) -> some View {
        let appear = StudioSplashPainter.ease(StudioSplashPainter.clamp((t - 2.0) / 0.9))
        return VStack(spacing: 10) {
            Text("Fire Blossom")
                .font(.system(size: 48, weight: .semibold, design: .serif))
                .italic().lineLimit(1).minimumScaleFactor(0.6)
                .foregroundStyle(LinearGradient(colors: [Color(red: 1, green: 0.86, blue: 0.62), Color(red: 1, green: 0.62, blue: 0.75)],
                                                startPoint: .leading, endPoint: .trailing))
                .shadow(color: Color(red: 1, green: 0.5, blue: 0.7).opacity(0.7), radius: 18)
            Text("S T U D I O")
                .font(.system(size: 15, weight: .medium, design: .serif))
                .foregroundStyle(.white.opacity(0.75))
        }
        .opacity(appear)
        .scaleEffect(0.92 + 0.08 * appear)
        .offset(y: -12 * appear)
    }

    private func leave() {
        guard !leaving else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.32)) { leaving = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + (reduceMotion ? 0 : 0.32)) { onFinish() }
    }
}

/// Vẽ toàn bộ cảnh theo thời gian `t` (giây) — có tính được trước nên mượt và lặp lại y hệt.
struct StudioSplashPainter {
    let t: Double

    static func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
    static func ease(_ x: Double) -> Double { x * x * (3 - 2 * x) }

    private let impactTime = 1.35
    private let skyTop = Color(red: 0.04, green: 0.03, blue: 0.12)
    private let skyMid = Color(red: 0.16, green: 0.08, blue: 0.30)
    private let horizon = Color(red: 0.55, green: 0.22, blue: 0.42)
    private let petalLight = Color(red: 1.0, green: 0.86, blue: 0.91)
    private let petalDeep = Color(red: 0.96, green: 0.52, blue: 0.68)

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

        // Bầu trời đêm
        ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
            Gradient(stops: [.init(color: skyTop, location: 0), .init(color: skyMid, location: 0.6), .init(color: horizon, location: 1)]),
            startPoint: .zero, endPoint: CGPoint(x: 0, y: h)))

        // Sao lấp lánh
        for i in 0..<90 {
            let x = rand(i, 1) * w, y = rand(i, 2) * h * 0.85
            let twinkle = 0.45 + 0.55 * sin(t * (1.5 + rand(i, 3) * 2.5) + rand(i, 4) * 6.28)
            let r = 0.6 + rand(i, 5) * 1.4
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                     with: .color(.white.opacity(0.25 + 0.6 * twinkle * Self.clamp(t / 0.6))))
        }

        drawMeteor(&ctx, size: size, impact: impact)
        drawBloomLight(&ctx, size: size, impact: impact)
        drawFlowers(&ctx, size: size, impact: impact)
        drawPetals(&ctx, size: size, impact: impact)
    }

    // MARK: - Thiên thạch

    private func drawMeteor(_ ctx: inout GraphicsContext, size: CGSize, impact: CGPoint) {
        let begin = 0.25
        guard t > begin, t < impactTime + 0.05 else { return }
        let p = pow(Self.clamp((t - begin) / (impactTime - begin)), 1.6)     // tăng tốc khi rơi
        let from = CGPoint(x: size.width * 1.05, y: -size.height * 0.12)
        let head = CGPoint(x: from.x + (impact.x - from.x) * p, y: from.y + (impact.y - from.y) * p)
        let dx = impact.x - from.x, dy = impact.y - from.y
        let len = (dx * dx + dy * dy).squareRoot()
        let ux = dx / len, uy = dy / len
        let tail = min(size.width * 0.42, len * p)
        let tailEnd = CGPoint(x: head.x - ux * tail, y: head.y - uy * tail)

        // Đuôi lửa: dải nhọn dần, cam → hồng → trong suốt
        let nx = -uy, ny = ux
        let headR: CGFloat = 7
        var flame = Path()
        flame.move(to: CGPoint(x: head.x + nx * headR, y: head.y + ny * headR))
        flame.addQuadCurve(to: tailEnd, control: CGPoint(x: (head.x + tailEnd.x) / 2 + nx * headR * 0.6, y: (head.y + tailEnd.y) / 2 + ny * headR * 0.6))
        flame.addQuadCurve(to: CGPoint(x: head.x - nx * headR, y: head.y - ny * headR),
                           control: CGPoint(x: (head.x + tailEnd.x) / 2 - nx * headR * 0.6, y: (head.y + tailEnd.y) / 2 - ny * headR * 0.6))
        flame.closeSubpath()
        var glow = ctx
        glow.addFilter(.blur(radius: 10))
        glow.fill(flame, with: .linearGradient(Gradient(colors: [Color(red: 1, green: 0.6, blue: 0.3), Color(red: 1, green: 0.4, blue: 0.65).opacity(0)]),
                                               startPoint: head, endPoint: tailEnd))
        ctx.fill(flame, with: .linearGradient(Gradient(colors: [Color(red: 1, green: 0.92, blue: 0.75), Color(red: 1, green: 0.55, blue: 0.7).opacity(0)]),
                                              startPoint: head, endPoint: tailEnd))
        // Lõi sáng
        var core = ctx
        core.addFilter(.shadow(color: Color(red: 1, green: 0.75, blue: 0.5), radius: 16))
        core.fill(Path(ellipseIn: CGRect(x: head.x - headR, y: head.y - headR, width: headR * 2, height: headR * 2)), with: .color(.white))

        // Tia lửa nhỏ rơi rớt phía sau
        for i in 0..<14 {
            let back = rand(i, 11) * tail * 0.8
            let off = (rand(i, 12) - 0.5) * 14
            let sx = head.x - ux * back + nx * off, sy = head.y - uy * back + ny * off
            let r = 1 + rand(i, 13) * 1.8
            ctx.fill(Path(ellipseIn: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2)),
                     with: .color(Color(red: 1, green: 0.8, blue: 0.6).opacity(0.7 * (1 - back / max(tail, 1)))))
        }
    }

    // MARK: - Ánh sáng hồng thay cho vụ nổ

    private func drawBloomLight(_ ctx: inout GraphicsContext, size: CGSize, impact: CGPoint) {
        let a = t - impactTime
        guard a > 0 else { return }
        // Vầng sáng ấm toả dịu (không có mảnh vỡ)
        let k = Self.clamp(a / 0.7)
        let r = size.width * (0.08 + 0.55 * Self.ease(k))
        let alpha = (1 - k) * 0.85 + 0.18 * Self.clamp(a / 0.3)
        ctx.fill(Path(ellipseIn: CGRect(x: impact.x - r, y: impact.y - r, width: r * 2, height: r * 2)),
                 with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.85, blue: 0.9).opacity(alpha), Color(red: 1, green: 0.45, blue: 0.65).opacity(alpha * 0.35), .clear]),
                                       center: impact, startRadius: 0, endRadius: r))
        // Vòng sóng mềm
        for ring in 0..<2 {
            let rk = Self.clamp((a - Double(ring) * 0.18) / 1.1)
            guard rk > 0, rk < 1 else { continue }
            let rr = size.width * 0.06 + size.width * 0.5 * Self.ease(rk)
            ctx.stroke(Path(ellipseIn: CGRect(x: impact.x - rr, y: impact.y - rr * 0.42, width: rr * 2, height: rr * 0.84)),
                       with: .color(petalLight.opacity(0.55 * (1 - rk))), lineWidth: 2.5 * (1 - rk) + 0.5)
        }
    }

    // MARK: - Hoa đào nở

    private func drawFlowers(_ ctx: inout GraphicsContext, size: CGSize, impact: CGPoint) {
        let a = t - impactTime
        guard a > 0 else { return }
        let count = 9
        for i in 0..<count {
            let delay = Double(i) * 0.07 + rand(i, 21) * 0.08
            let k = Self.clamp((a - delay) / 0.75)
            guard k > 0 else { continue }
            // Lò xo nhẹ: hơi vượt quá rồi về đúng kích thước
            let bloom = 1 + sin(k * .pi) * 0.12 * (1 - k)
            let scale = Self.ease(k) * bloom
            let angle = Double(i) / Double(count) * 2 * .pi + rand(i, 22) * 0.5
            let dist = i == 0 ? 0 : (0.10 + rand(i, 23) * 0.18) * min(size.width, size.height)
            let center = CGPoint(x: impact.x + cos(angle) * dist, y: impact.y + sin(angle) * dist * 0.55)
            let unit = min(size.width, size.height) / 390          // to hơn trên iPad
            let radius = (i == 0 ? 38 : 18 + rand(i, 24) * 16) * unit * scale
            drawFlower(&ctx, center: center, radius: radius, rotation: angle + a * 0.3, open: k)
        }
    }


    private func drawFlower(_ ctx: inout GraphicsContext, center: CGPoint, radius: CGFloat, rotation: Double, open: Double) {
        guard radius > 0.5 else { return }
        var glow = ctx
        glow.addFilter(.shadow(color: petalDeep.opacity(0.6), radius: radius * 0.5))
        let petal = Sakura.petalPath(length: radius, width: radius * 0.62)
        for k in 0..<5 {
            let rot = rotation + Double(k) * 2 * .pi / 5
            let transform = CGAffineTransform(translationX: center.x, y: center.y).rotated(by: rot)
            glow.fill(petal.applying(transform), with: .radialGradient(
                Gradient(colors: [petalDeep, petalLight, .white]), center: center, startRadius: 0, endRadius: radius))
        }
        // Nhuỵ vàng
        for k in 0..<7 {
            let ang = rotation + Double(k) * 2 * .pi / 7
            let d = radius * 0.26 * open
            let p = CGPoint(x: center.x + cos(ang) * d, y: center.y + sin(ang) * d)
            ctx.fill(Path(ellipseIn: CGRect(x: p.x - 1.8, y: p.y - 1.8, width: 3.6, height: 3.6)), with: .color(Color(red: 1, green: 0.84, blue: 0.4)))
        }
        ctx.fill(Path(ellipseIn: CGRect(x: center.x - radius * 0.12, y: center.y - radius * 0.12, width: radius * 0.24, height: radius * 0.24)),
                 with: .color(Color(red: 0.95, green: 0.4, blue: 0.55)))
    }

    // MARK: - Cánh hoa bay

    private func drawPetals(_ ctx: inout GraphicsContext, size: CGSize, impact: CGPoint) {
        let a = t - impactTime
        guard a > 0 else { return }
        for i in 0..<70 {
            let delay = rand(i, 31) * 0.25
            let life = a - delay
            guard life > 0 else { continue }
            let angle = rand(i, 32) * 2 * .pi
            let speed = (0.25 + rand(i, 33) * 0.55) * Double(size.width)
            // Bay vọt ra rồi chậm dần (lực cản), sau đó rơi lả lướt
            let drag = 2.6
            let travel = speed * (1 - exp(-drag * life)) / drag
            let fall = 30 * life * life + 40 * life * rand(i, 34)
            let sway = sin(life * (2 + rand(i, 35) * 2) + rand(i, 36) * 6) * 18 * Self.clamp(life / 0.8)
            let x = impact.x + cos(angle) * travel + sway
            let y = impact.y + sin(angle) * travel * 0.7 + fall
            let fade = Self.clamp((Double(StudioSplash.duration) + 0.4 - t) / 1.2)
            let len = CGFloat(7 + rand(i, 37) * 8) * max(1, min(size.width, size.height) / 500)
            let spin = life * (2 + rand(i, 38) * 4) + rand(i, 39) * 6
            let flip = abs(cos(life * (3 + rand(i, 40) * 3)))       // lật nghiêng khi rơi
            let transform = CGAffineTransform(translationX: x, y: y).rotated(by: spin).scaledBy(x: 0.35 + 0.65 * flip, y: 1)
            let color = rand(i, 41) > 0.5 ? petalLight : petalDeep
            ctx.fill(Sakura.petalPath(length: len, width: len * 0.6).applying(transform), with: .color(color.opacity(0.92 * fade)))
        }
    }
}

private enum Sakura {
    static func petalPath(length: CGFloat, width: CGFloat) -> Path {
        var p = Path()
        p.move(to: .zero)
        p.addCurve(to: CGPoint(x: -width * 0.18, y: -length), control1: CGPoint(x: -width, y: -length * 0.35), control2: CGPoint(x: -width * 0.7, y: -length * 0.95))
        p.addLine(to: CGPoint(x: 0, y: -length * 0.86))
        p.addLine(to: CGPoint(x: width * 0.18, y: -length))
        p.addCurve(to: .zero, control1: CGPoint(x: width * 0.7, y: -length * 0.95), control2: CGPoint(x: width, y: -length * 0.35))
        p.closeSubpath()
        return p
    }
}
