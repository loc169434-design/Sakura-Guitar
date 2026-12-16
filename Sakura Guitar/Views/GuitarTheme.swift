import SwiftUI
import UIKit

enum GuitarTheme {
    // MARK: - Core Daylight Surfaces
    static let background = color(0xF6F3EC)   // Warm Alabaster Cream
    static let surface = color(0xFFFFFF)      // Crisp Card White
    static let raised = color(0xEDE8DD)       // Soft Sand / Inset
    static let border = color(0xE1DACB)       // Warm Hairline Border
    static let lip = color(0xD2C9B8)          // 3D Card & Button Bottom Lip

    // MARK: - High-Contrast Ink
    static let ink = color(0x1E242B)          // Deep Charcoal
    static let muted = color(0x667080)        // Warm Slate

    // MARK: - Vibrant Gamified Accents (Light-Safe)
    static let primary = color(0x22C55E)      // Leaf Green (Primary CTA)
    static let primaryDeep = color(0x169C46)  // 3D Button Lip Green
    static let mint = color(0x16A34A)         // Rich Emerald (readable on white)
    static let mintSoft = color(0xDCFCE7)     // Soft Mint Badge BG
    static let onMint = Color.white           // Text inside filled primary/mint CTA

    static let action = primary               // Alias kept for existing callers
    static let teal = color(0x0284C7)         // Ocean Blue
    static let sky = color(0x38BDF8)          // Friendly Sky (Simply Guitar)
    static let gold = color(0xD97706)         // Rich Warm Amber (readable on white)
    static let starGold = color(0xFACC15)     // Sunbeam Gold (filled stars)
    static let tangerine = color(0xF97316)    // Streak Flame / Fun Badges
    static let warning = color(0xEA580C)      // Warm Amber-Orange Warning
    static let pink = color(0xE11D48)         // Coral Rose
    static let lavender = color(0x7C3AED)     // Vibrant Violet

    // MARK: - Handcrafted Guitar Wood & Meadow Stage Tokens
    static let rosewood = color(0x3B251C)
    static let rosewoodDeep = color(0x241611)
    static let mapleEdge = color(0xD8B480)
    static let ivoryPaper = Color(red: 0.99, green: 0.98, blue: 0.95)
    static let meadowTop = color(0x9BD068)
    static let meadowMid = color(0xBBE28E)
    static let meadowBottom = color(0xD7F0B5)
    static let fingerColors: [Color] = [
        color(0x38BDF8), // 1: Sky Blue
        color(0x22C55E), // 2: Leaf Green
        color(0xFACC15), // 3: Sunbeam Gold
        color(0xFB7185)  // 4: Coral Rose
    ]

    static let heroGradient = LinearGradient(
        colors: [color(0xEBFBF1), color(0xE8F6FE)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let meadowGradient = LinearGradient(
        colors: [meadowTop, meadowMid, meadowBottom],
        startPoint: .top,
        endPoint: .bottom
    )

    static func color(_ hex: Int) -> Color {
        Color(
            red: Double((hex >> 16) & 0xff) / 255,
            green: Double((hex >> 8) & 0xff) / 255,
            blue: Double(hex & 0xff) / 255
        )
    }

    /// Returns dark charcoal ink on light surfaces and crisp white on saturated/dark fills.
    static func contrastForeground(for fill: Color) -> Color {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(fill).getRed(&r, green: &g, blue: &b, alpha: &a) else {
            return .white
        }
        let luminance = 0.299 * r + 0.587 * g + 0.114 * b
        return luminance > 0.72 ? ink : .white
    }

    static func lipColor(for fill: Color) -> Color {
        if fill == primary || fill == mint { return primaryDeep }
        if fill == teal { return color(0x0369A1) }
        if fill == sky { return color(0x0284C7) }
        if fill == gold || fill == tangerine || fill == warning { return color(0xC2410C) }
        if fill == starGold { return color(0xCA8A04) }
        if fill == pink { return color(0xBE123C) }
        if fill == lavender { return color(0x5B21B6) }
        if fill == surface || fill == background || fill == raised || fill == mintSoft { return lip }
        return lip
    }

    // MARK: - Responsive Layout Helpers
    static let readableMaxWidth: CGFloat = 760
    static let widePageMaxWidth: CGFloat = 1140
    static let canvasMaxWidth: CGFloat = 1320

    static func isWide(_ sizeClass: UserInterfaceSizeClass?) -> Bool {
        sizeClass == .regular
    }

    static func adaptiveGridColumns(
        minimum: CGFloat,
        maximum: CGFloat = .infinity,
        spacing: CGFloat = 12
    ) -> [GridItem] {
        [GridItem(.adaptive(minimum: minimum, maximum: maximum), spacing: spacing, alignment: .top)]
    }

    static func twoColumnGrid(spacing: CGFloat = 12) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .top), count: 2)
    }

    static func bentoColumns(for width: CGFloat, spacing: CGFloat = 14) -> [GridItem] {
        let count: Int
        if width >= 1040 {
            count = 4
        } else if width >= 720 {
            count = 3
        } else if width >= 520 {
            count = 2
        } else {
            count = 1
        }
        return Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .top), count: count)
    }

    static func track(_ track: GuitarLesson.Track) -> Color {
        switch track {
        case .basics: return teal
        case .fingers: return tangerine
        case .chords: return primary
        case .fingerstyle: return pink
        }
    }
}

extension View {
    func guitarCard(
        padding: CGFloat = 16,
        radius: CGFloat = 20,
        fill: Color = GuitarTheme.surface,
        border: Color = GuitarTheme.border,
        lip: Color = GuitarTheme.lip,
        lipHeight: CGFloat = 3.5
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack {
                    shape.fill(lip).offset(y: lipHeight)
                    shape.fill(fill)
                    shape.stroke(border, lineWidth: 1.5)
                }
            }
            .padding(.bottom, lipHeight)
    }

    func guitarCard() -> some View {
        guitarCard(padding: 16, radius: 20)
    }

    func guitarPage(maxWidth: CGFloat = 680) -> some View {
        self
            .frame(maxWidth: maxWidth, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
    }

    func guitarReadablePage(maxWidth: CGFloat = GuitarTheme.readableMaxWidth) -> some View {
        guitarPage(maxWidth: maxWidth)
    }

    func guitarWidePage(isRegular: Bool, maxWidth: CGFloat = GuitarTheme.canvasMaxWidth) -> some View {
        guitarPage(maxWidth: isRegular ? maxWidth : 860)
    }

    func guitarReadWidth(_ width: Binding<CGFloat>) -> some View {
        background(
            GeometryReader { proxy in
                Color.clear
                    .preference(key: GuitarWidthPreferenceKey.self, value: proxy.size.width)
            }
        )
        .onPreferenceChange(GuitarWidthPreferenceKey.self) { newWidth in
            if abs(width.wrappedValue - newWidth) > 1 {
                width.wrappedValue = newWidth
            }
        }
    }
}

private struct GuitarWidthPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct SectionHeader<Trailing: View>: View {
    let title: String
    var icon: String? = nil
    var tint: Color = GuitarTheme.mint
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: String, icon: String? = nil, tint: Color = GuitarTheme.mint, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.icon = icon
        self.tint = tint
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: 10) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.contrastForeground(for: tint))
                    .frame(width: 28, height: 28)
                    .background(tint, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
            Text(title)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
            Spacer(minLength: 8)
            trailing()
        }
    }
}

extension SectionHeader where Trailing == EmptyView {
    init(_ title: String, icon: String? = nil, tint: Color = GuitarTheme.mint) {
        self.init(title, icon: icon, tint: tint) { EmptyView() }
    }
}

struct BentoCard<Content: View, Trailing: View>: View {
    let title: String?
    var icon: String? = nil
    var tint: Color = GuitarTheme.mint
    var padding: CGFloat = 16
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    init(
        _ title: String? = nil,
        icon: String? = nil,
        tint: Color = GuitarTheme.mint,
        padding: CGFloat = 16,
        @ViewBuilder content: @escaping () -> Content,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.title = title
        self.icon = icon
        self.tint = tint
        self.padding = padding
        self.content = content
        self.trailing = trailing
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                SectionHeader(title, icon: icon, tint: tint, trailing: trailing)
            }
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                shape.fill(GuitarTheme.lip).offset(y: 3.5)
                shape.fill(GuitarTheme.surface)
                shape.stroke(GuitarTheme.border, lineWidth: 1.5)
            }
        }
        .padding(.bottom, 3.5)
    }
}

extension BentoCard where Trailing == EmptyView {
    init(
        _ title: String? = nil,
        icon: String? = nil,
        tint: Color = GuitarTheme.mint,
        padding: CGFloat = 16,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(title, icon: icon, tint: tint, padding: padding, content: content) { EmptyView() }
    }
}

struct GuitarButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var primary: Bool = true
    var fill: Color? = nil
    var lip: Color? = nil
    var foreground: Color? = nil
    var minHeight: CGFloat = 52
    var radius: CGFloat = 16

    func makeBody(configuration: Configuration) -> some View {
        let baseFill = fill ?? (primary ? GuitarTheme.primary : GuitarTheme.surface)
        let baseLip = lip ?? (primary ? GuitarTheme.lipColor(for: baseFill) : GuitarTheme.lip)
        let labelColor = foreground ?? (primary ? GuitarTheme.contrastForeground(for: baseFill) : GuitarTheme.ink)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let lipDepth: CGFloat = 4
        let animatePress = !reduceMotion && configuration.isPressed

        configuration.label
            .font(.system(.headline, design: .rounded, weight: .bold))
            .foregroundStyle(labelColor)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background {
                ZStack {
                    if !animatePress {
                        shape.fill(baseLip).offset(y: lipDepth)
                    }
                    shape.fill(baseFill)
                    if !primary && fill == nil {
                        shape.stroke(GuitarTheme.border, lineWidth: 1.5)
                    } else {
                        shape.stroke(baseLip.opacity(0.35), lineWidth: 1)
                    }
                }
            }
            .opacity(reduceMotion && configuration.isPressed ? 0.86 : 1)
            .offset(y: animatePress ? lipDepth : 0)
            .padding(.bottom, lipDepth)
            .animation(reduceMotion ? nil : .spring(response: 0.16, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

struct TactileCardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var radius: CGFloat = 20
    var lipDepth: CGFloat = 4

    func makeBody(configuration: Configuration) -> some View {
        let animatePress = !reduceMotion && configuration.isPressed
        configuration.label
            .opacity(reduceMotion && configuration.isPressed ? 0.88 : 1)
            .offset(y: animatePress ? lipDepth : 0)
            .scaleEffect(animatePress ? 0.99 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.16, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

struct CircleIconButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var fill: Color = GuitarTheme.surface
    var foreground: Color? = nil
    var lip: Color? = nil
    var size: CGFloat = 54

    func makeBody(configuration: Configuration) -> some View {
        let resolvedForeground = foreground ?? GuitarTheme.contrastForeground(for: fill)
        let resolvedLip = lip ?? GuitarTheme.lipColor(for: fill)
        let lipDepth: CGFloat = 3
        let animatePress = !reduceMotion && configuration.isPressed

        configuration.label
            .font(.system(.title3, design: .rounded, weight: .bold))
            .foregroundStyle(resolvedForeground)
            .frame(width: size, height: size)
            .background {
                ZStack {
                    if !animatePress {
                        Circle().fill(resolvedLip).offset(y: lipDepth)
                    }
                    Circle().fill(fill)
                    if fill == GuitarTheme.surface || fill == GuitarTheme.raised || fill == GuitarTheme.background {
                        Circle().stroke(GuitarTheme.border, lineWidth: 1.5)
                    }
                }
            }
            .opacity(reduceMotion && configuration.isPressed ? 0.86 : 1)
            .offset(y: animatePress ? lipDepth : 0)
            .padding(.bottom, lipDepth)
            .animation(reduceMotion ? nil : .spring(response: 0.16, dampingFraction: 0.78), value: configuration.isPressed)
    }
}

struct GuitarNotice: View {
    let message: String
    var icon = "info.circle.fill"
    var tint: Color = GuitarTheme.teal

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tint)
            Text(message)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(GuitarTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct GuitarBackButton: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let action: (() -> Void)?

    init(_ title: String = "Quay lại", action: (() -> Void)? = nil) {
        self.title = title
        self.action = action
    }

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if let action {
                action()
            } else {
                dismiss()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left")
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                Text(title)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundStyle(GuitarTheme.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background {
                ZStack {
                    Capsule().fill(GuitarTheme.lip).offset(y: 2.5)
                    Capsule().fill(GuitarTheme.surface)
                    Capsule().stroke(GuitarTheme.border, lineWidth: 1.5)
                }
            }
            .padding(.bottom, 2.5)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .background(SwipeBackEnabler())
        .accessibilityLabel(title)
    }
}

private struct SwipeBackEnabler: UIViewControllerRepresentable {
    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIViewController(context: Context) -> SwipeBackHostController {
        let controller = SwipeBackHostController()
        controller.coordinator = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: SwipeBackHostController, context: Context) {
        uiViewController.attachIfNeeded()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var navigationController: UINavigationController?

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            (navigationController?.viewControllers.count ?? 0) > 1
        }
    }

    final class SwipeBackHostController: UIViewController {
        weak var coordinator: Coordinator?

        override func loadView() {
            let emptyView = UIView()
            emptyView.isUserInteractionEnabled = false
            emptyView.backgroundColor = .clear
            view = emptyView
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            attachIfNeeded()
        }

        func attachIfNeeded() {
            guard let nav = navigationController else { return }
            coordinator?.navigationController = nav
            nav.interactivePopGestureRecognizer?.isEnabled = true
            nav.interactivePopGestureRecognizer?.delegate = coordinator
        }
    }
}
