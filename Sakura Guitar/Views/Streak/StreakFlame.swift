import SwiftUI

struct StreakFlame: View {
    let size: CGFloat
    let lit: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isIgniting = false
    @State private var ignitionTask: Task<Void, Never>?

    var body: some View {
        Group {
            if !lit || reduceMotion || !isIgniting {
                flameCanvas(time: 0, animate: false)
            } else {
                TimelineView(.animation) { timeline in
                    flameCanvas(time: timeline.date.timeIntervalSinceReferenceDate, animate: true)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lit ? "Ngọn lửa đang cháy" : "Ngọn lửa chưa thắp")
        .onAppear {
            if lit && !reduceMotion {
                startIgnitionWindow()
            }
        }
        .onChange(of: lit) { _, newLit in
            if newLit && !reduceMotion {
                startIgnitionWindow()
            } else {
                ignitionTask?.cancel()
                isIgniting = false
            }
        }
        .onChange(of: reduceMotion) { _, newReduce in
            if newReduce {
                ignitionTask?.cancel()
                isIgniting = false
            }
        }
        .onDisappear {
            ignitionTask?.cancel()
            isIgniting = false
        }
    }

    private func startIgnitionWindow() {
        ignitionTask?.cancel()
        isIgniting = true
        ignitionTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1800))
            guard !Task.isCancelled else { return }
            isIgniting = false
        }
    }

    private func flameCanvas(time: TimeInterval, animate: Bool) -> some View {
        Canvas { context, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let minDim = min(w, h)

            if lit {
                drawLitFlame(&context, w: w, h: h, minDim: minDim, time: time, animate: animate)
            } else {
                drawUnlitFlame(&context, w: w, h: h, minDim: minDim, time: 0, animate: false)
            }
        }
    }

    private func drawLitFlame(
        _ context: inout GraphicsContext,
        w: CGFloat,
        h: CGFloat,
        minDim: CGFloat,
        time: TimeInterval,
        animate: Bool
    ) {
        let swayOuter = animate ? CGFloat(sin(time * 4.2)) * w * 0.055 : 0
        let stretchOuter = animate ? 1 + CGFloat(sin(time * 6.4)) * 0.045 : 1
        let swayMid = animate ? CGFloat(cos(time * 5.3)) * w * 0.045 : 0
        let stretchMid = animate ? 1 + CGFloat(cos(time * 7.1)) * 0.05 : 1
        let swayCore = animate ? CGFloat(sin(time * 7.8 + 1.1)) * w * 0.025 : 0

        let baseBottom = h * 0.92
        let outerHeight = h * 0.78 * stretchOuter
        let outerWidth = w * 0.66
        let outerRect = CGRect(
            x: (w - outerWidth) / 2,
            y: baseBottom - outerHeight,
            width: outerWidth,
            height: outerHeight
        )

        if minDim >= 36 {
            let glowRect = CGRect(
                x: w * 0.08,
                y: h * 0.14,
                width: w * 0.84,
                height: h * 0.82
            )
            context.fill(
                Path(ellipseIn: glowRect),
                with: .radialGradient(
                    Gradient(colors: [
                        Color(red: 1.0, green: 0.45, blue: 0.1).opacity(0.34),
                        Color(red: 1.0, green: 0.30, blue: 0.05).opacity(0.0),
                    ]),
                    center: CGPoint(x: w * 0.5, y: h * 0.62),
                    startRadius: minDim * 0.04,
                    endRadius: minDim * 0.46
                )
            )
        }

        // Outer teardrop: red -> orange
        let outerPath = teardropPath(in: outerRect, tipOffsetX: swayOuter, fullness: 0.54)
        context.fill(
            outerPath,
            with: .linearGradient(
                Gradient(colors: [
                    Color(red: 1.0, green: 0.56, blue: 0.06),
                    Color(red: 1.0, green: 0.24, blue: 0.12),
                ]),
                startPoint: CGPoint(x: w * 0.5, y: outerRect.minY),
                endPoint: CGPoint(x: w * 0.5, y: outerRect.maxY)
            )
        )

        // Middle teardrop: orange -> yellow
        let midHeight = outerHeight * 0.68 * stretchMid
        let midWidth = outerWidth * 0.68
        let midRect = CGRect(
            x: (w - midWidth) / 2 + swayOuter * 0.18,
            y: baseBottom - midHeight - h * 0.03,
            width: midWidth,
            height: midHeight
        )
        let midPath = teardropPath(in: midRect, tipOffsetX: swayMid, fullness: 0.52)
        context.fill(
            midPath,
            with: .linearGradient(
                Gradient(colors: [
                    Color(red: 1.0, green: 0.90, blue: 0.20),
                    Color(red: 1.0, green: 0.62, blue: 0.05),
                ]),
                startPoint: CGPoint(x: w * 0.5, y: midRect.minY),
                endPoint: CGPoint(x: w * 0.5, y: midRect.maxY)
            )
        )

        // Core teardrop: warm white-yellow
        let coreHeight = outerHeight * 0.39
        let coreWidth = outerWidth * 0.38
        let coreRect = CGRect(
            x: (w - coreWidth) / 2 + swayMid * 0.15,
            y: baseBottom - coreHeight - h * 0.05,
            width: coreWidth,
            height: coreHeight
        )
        let corePath = teardropPath(in: coreRect, tipOffsetX: swayCore, fullness: 0.50)
        context.fill(
            corePath,
            with: .linearGradient(
                Gradient(colors: [
                    .white,
                    Color(red: 1.0, green: 0.94, blue: 0.58),
                ]),
                startPoint: CGPoint(x: w * 0.5, y: coreRect.minY),
                endPoint: CGPoint(x: w * 0.5, y: coreRect.maxY)
            )
        )

        // Rising ember particles
        if animate {
            let emberCount = minDim >= 64 ? 9 : (minDim >= 26 ? 5 : 2)
            for idx in 0..<emberCount {
                let seed = Double(idx)
                let speed = 0.55 + (seed * 0.17).truncatingRemainder(dividingBy: 0.45)
                let offset = (seed * 0.29).truncatingRemainder(dividingBy: 1.0)
                let progress = (time * speed + offset).truncatingRemainder(dividingBy: 1.0)
                let startY = h * 0.56
                let endY = h * 0.05
                let y = startY - CGFloat(progress) * (startY - endY)
                let baseSpread = CGFloat(sin(seed * 2.7)) * w * 0.18
                let drift = CGFloat(sin(time * 3.1 + seed * 1.9)) * w * 0.05
                let x = w * 0.5 + baseSpread + drift
                let fade = sin(progress * .pi)
                let radius = max(1.0, minDim * 0.026 * CGFloat(1.1 - progress * 0.55))
                let emberColor = idx.isMultiple(of: 2)
                    ? Color(red: 1.0, green: 0.85, blue: 0.22)
                    : Color(red: 1.0, green: 0.48, blue: 0.12)
                let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(emberColor.opacity(0.88 * fade)))
            }
        }
    }

    private func drawUnlitFlame(
        _ context: inout GraphicsContext,
        w: CGFloat,
        h: CGFloat,
        minDim: CGFloat,
        time: TimeInterval,
        animate: Bool
    ) {
        let baseBottom = h * 0.90
        let outerHeight = h * 0.68
        let outerWidth = w * 0.60
        let outerRect = CGRect(
            x: (w - outerWidth) / 2,
            y: baseBottom - outerHeight,
            width: outerWidth,
            height: outerHeight
        )
        let outline = teardropPath(in: outerRect, tipOffsetX: 0, fullness: 0.52)
        context.fill(outline, with: .color(GuitarTheme.muted.opacity(0.12)))
        context.stroke(
            outline,
            with: .color(GuitarTheme.muted.opacity(0.68)),
            style: StrokeStyle(lineWidth: max(1.5, minDim * 0.058), lineCap: .round, lineJoin: .round)
        )

        // Faint smoke wisps rising above unlit tip
        let wispCount = minDim >= 48 ? 3 : 2
        for idx in 0..<wispCount {
            let progress: Double
            if animate {
                let speed = 0.28 + Double(idx) * 0.07
                let phaseOffset = Double(idx) * 0.34
                progress = (time * speed + phaseOffset).truncatingRemainder(dividingBy: 1.0)
            } else {
                progress = 0.25 + Double(idx) * 0.28
            }
            let startY = outerRect.minY - minDim * 0.02
            let endY = h * 0.05
            let y = startY - CGFloat(progress) * (startY - endY)
            let sway = animate ? CGFloat(sin(time * 2.2 + Double(idx) * 1.7)) * w * 0.06 : CGFloat(idx - 1) * w * 0.04
            let x = w * 0.5 + sway
            let radius = max(1.5, minDim * (0.045 + CGFloat(progress) * 0.055))
            let alpha = 0.26 * sin(progress * .pi)
            let puff = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: puff), with: .color(GuitarTheme.muted.opacity(alpha)))
        }
    }

    private func teardropPath(in rect: CGRect, tipOffsetX: CGFloat, fullness: CGFloat) -> Path {
        let tip = CGPoint(x: rect.midX + tipOffsetX, y: rect.minY)
        let bottom = CGPoint(x: rect.midX, y: rect.maxY)
        let leftX = rect.minX
        let rightX = rect.maxX
        let waistY = rect.minY + rect.height * 0.56
        let bellyY = rect.maxY - rect.height * 0.06

        var path = Path()
        path.move(to: tip)
        path.addCurve(
            to: CGPoint(x: rightX, y: rect.minY + rect.height * fullness),
            control1: CGPoint(x: rect.midX + rect.width * 0.16 + tipOffsetX * 0.4, y: rect.minY + rect.height * 0.24),
            control2: CGPoint(x: rightX, y: waistY - rect.height * 0.14)
        )
        path.addCurve(
            to: bottom,
            control1: CGPoint(x: rightX, y: bellyY),
            control2: CGPoint(x: rect.midX + rect.width * 0.24, y: rect.maxY)
        )
        path.addCurve(
            to: CGPoint(x: leftX, y: rect.minY + rect.height * fullness),
            control1: CGPoint(x: rect.midX - rect.width * 0.24, y: rect.maxY),
            control2: CGPoint(x: leftX, y: bellyY)
        )
        path.addCurve(
            to: tip,
            control1: CGPoint(x: leftX, y: waistY - rect.height * 0.14),
            control2: CGPoint(x: rect.midX - rect.width * 0.16 + tipOffsetX * 0.4, y: rect.minY + rect.height * 0.24)
        )
        path.closeSubpath()
        return path
    }
}
