import SwiftUI
import UIKit

enum GuitarTheme {
    // MARK: - Crisp US Daylight Minimalist Surfaces (Apple / Fender Play / Linear)
    static let background = color(0xF6F7F9)      // Soft Alabaster Studio Daylight (zero muddy yellow)
    static let surface = color(0xFFFFFF)         // Pure Crisp Card White
    static let subSurface = color(0xF8FAFC)      // Subtle Framed Inset Surface
    static let surfaceMuted = color(0xF1F3F6)    // Clean Cool-Warm Slate Track / Pill Fill
    static let raised = surfaceMuted             // Alias kept for existing callers
    static let border = color(0xE5E7EB)          // Ultra-Clean 1pt Hairline Border
    static let lip = color(0xCBD5E1)             // Subtle Cool Slate Lip (buttons only)

    // MARK: - High-Contrast Typography & Monochrome Filter Hierarchy
    static let ink = color(0x111827)             // Deep Charcoal-Slate
    static let inkSecondary = color(0x64748B)    // Balanced Slate Secondary Copy
    static let muted = inkSecondary              // Alias kept for existing callers
    static let chipActive = color(0x0F172A)      // Active Filter / Monochrome Pill Fill
    static let chipInactiveText = color(0x475569)// Inactive Filter / Nav Label

    // MARK: - Disciplined Semantic & Brand Accents
    static let primary = color(0x16A34A)         // Brand Green (strictly Primary CTAs & active progress)
    static let primaryDeep = color(0x15803D)     // Tactile Primary CTA Bottom Lip
    static let mint = color(0x16A34A)            // Rich Emerald (readable on white)
    static let mintSoft = color(0xECFDF5)        // Soft Emerald Tint BG
    static let onMint = Color.white              // Text inside filled primary CTA

    static let action = primary                  // Alias kept for existing callers
    static let teal = color(0x0284C7)            // Studio Accent Blue
    static let sky = color(0x0EA5E9)             // Clean Daylight Sky
    static let gold = color(0xD97706)            // Readable Warm Amber Text
    static let starGold = color(0xF59E0B)        // Warm Amber (Streak / Stars)
    static let amberSoft = color(0xFEF3C7)       // Soft Amber Pill Fill
    static let tangerine = color(0xF59E0B)       // Streak Flame Amber
    static let warning = color(0xEA580C)         // Amber-Orange Warning
    static let pink = color(0xF43F5E)            // Crisp US Rose (Hearts)
    static let roseSoft = color(0xFFF1F2)        // Soft Rose Pill Fill
    static let lavender = color(0x7C3AED)        // Accent Violet

    // MARK: - Handcrafted Guitar Wood & Meadow Stage Tokens
    static let rosewood = color(0x3B251C)
    static let rosewoodDeep = color(0x241611)
    static let mapleEdge = color(0xD8B480)
    static let ivoryPaper = color(0xFAFAF9)
    static let meadowTop = color(0x9BD068)
    static let meadowMid = color(0xBBE28E)
    static let meadowBottom = color(0xD7F0B5)
    static let fingerColors: [Color] = [
        color(0x38BDF8), // 1: Sky Blue
        color(0x22C55E), // 2: Leaf Green
        color(0xF59E0B), // 3: Warm Amber
        color(0xF43F5E)  // 4: Crisp Rose
    ]

    static let heroGradient = LinearGradient(
        colors: [color(0xF0FDF4), color(0xF8FAFC)],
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
        if fill == chipActive || fill == ink { return color(0x020617) }
        if fill == teal { return color(0x0369A1) }
        if fill == sky { return color(0x0284C7) }
        if fill == gold || fill == tangerine || fill == warning { return color(0xB45309) }
        if fill == starGold { return color(0xD97706) }
        if fill == pink { return color(0xE11D48) }
        if fill == lavender { return color(0x5B21B6) }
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
    /// Clean US Daylight Minimalist card: pure crisp `#FFFFFF`, 1pt `#E5E7EB` hairline stroke,
    /// and soft diffused ambient shadow (no chunky 3D cartoon bottom lip on passive containers).
    func guitarCard(
        padding: CGFloat = 16,
        radius: CGFloat = 20,
        fill: Color = GuitarTheme.surface,
        border: Color = GuitarTheme.border,
        lip: Color = GuitarTheme.lip,
        lipHeight: CGFloat = 0
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let isHighlighted = border == GuitarTheme.primary
        return self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                shape
                    .fill(fill)
                    .shadow(color: Color.black.opacity(0.045), radius: 12, x: 0, y: 4)
            }
            .overlay {
                shape.stroke(border, lineWidth: isHighlighted ? 1.5 : 1)
            }
    }

    func guitarCard() -> some View {
        guitarCard(padding: 16, radius: 20)
    }

    func guitarHairlinePill(
        fill: Color = GuitarTheme.surface,
        border: Color = GuitarTheme.border,
        lineWidth: CGFloat = 1
    ) -> some View {
        self
            .background {
                Capsule()
                    .fill(fill)
                    .shadow(color: Color.black.opacity(0.035), radius: 6, x: 0, y: 2)
            }
            .overlay {
                Capsule().stroke(border, lineWidth: lineWidth)
            }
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

// MARK: - Unified US-Style Monochrome Filter Chip & Segmented Capsule

struct SakuraFilterChip: View {
    let title: String
    var icon: SakuraIconName? = nil
    var badgeCount: Int? = nil
    let isSelected: Bool
    var compact: Bool = false
    let action: () -> Void

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        } label: {
            HStack(spacing: 6) {
                if let icon {
                    SakuraIcon(
                        icon,
                        size: compact ? 13 : 14,
                        color: isSelected ? .white : GuitarTheme.chipInactiveText
                    )
                }
                Text(title)
                    .font(.system(compact ? .caption2 : .caption, design: .rounded, weight: isSelected ? .bold : .semibold))
                    .foregroundStyle(isSelected ? .white : GuitarTheme.chipInactiveText)
                    .lineLimit(1)

                if let badgeCount, badgeCount > 0 {
                    Text("\(badgeCount)")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(isSelected ? GuitarTheme.chipActive : GuitarTheme.inkSecondary)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(
                            isSelected ? Color.white.opacity(0.92) : GuitarTheme.surfaceMuted,
                            in: Capsule()
                        )
                }
            }
            .padding(.horizontal, compact ? 11 : 13)
            .frame(height: compact ? 32 : 36)
            .background {
                if isSelected {
                    Capsule()
                        .fill(GuitarTheme.chipActive)
                        .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: 1.5)
                } else {
                    Capsule()
                        .fill(GuitarTheme.surface)
                }
            }
            .overlay {
                if !isSelected {
                    Capsule().stroke(GuitarTheme.border, lineWidth: 1)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct SakuraSegmentOption<Value: Hashable>: Identifiable {
    let value: Value
    let title: String
    var icon: SakuraIconName? = nil

    var id: Value { value }
}

struct SakuraSegmentedControl<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [SakuraSegmentOption<Value>]
    var compact: Bool = false
    var expandEqually: Bool = false

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                let active = selection == option.value
                Button {
                    guard selection != option.value else { return }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    selection = option.value
                } label: {
                    HStack(spacing: 5) {
                        if let icon = option.icon {
                            SakuraIcon(
                                icon,
                                size: compact ? 13 : 14,
                                color: active ? GuitarTheme.ink : GuitarTheme.inkSecondary
                            )
                        }
                        Text(option.title)
                            .font(.system(compact ? .caption2 : .caption, design: .rounded, weight: active ? .bold : .semibold))
                            .foregroundStyle(active ? GuitarTheme.ink : GuitarTheme.inkSecondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, compact ? 9 : 12)
                    .frame(maxWidth: expandEqually ? .infinity : nil)
                    .frame(height: compact ? 28 : 32)
                    .background {
                        if active {
                            Capsule()
                                .fill(GuitarTheme.surface)
                                .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(active ? .isSelected : [])
            }
        }
        .padding(3)
        .background(GuitarTheme.surfaceMuted, in: Capsule())
        .overlay(Capsule().stroke(GuitarTheme.border.opacity(0.85), lineWidth: 1))
        .frame(minHeight: 44)
    }
}

// MARK: - Structural Headers, Bento Cards & Tactile Primary CTA Buttons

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
        HStack(spacing: 9) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .frame(width: 26, height: 26)
                    .background(GuitarTheme.surfaceMuted, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(GuitarTheme.border, lineWidth: 1)
                    )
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
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                SectionHeader(title, icon: icon, tint: tint, trailing: trailing)
            }
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            shape
                .fill(GuitarTheme.surface)
                .shadow(color: Color.black.opacity(0.045), radius: 12, x: 0, y: 4)
        }
        .overlay {
            shape.stroke(GuitarTheme.border, lineWidth: 1)
        }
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
    var minHeight: CGFloat = 50
    var radius: CGFloat = 15

    func makeBody(configuration: Configuration) -> some View {
        let baseFill = fill ?? (primary ? GuitarTheme.primary : GuitarTheme.surface)
        let usesTactileLip = primary || fill != nil
        let baseLip = lip ?? (usesTactileLip ? GuitarTheme.lipColor(for: baseFill) : .clear)
        let labelColor = foreground ?? (usesTactileLip ? GuitarTheme.contrastForeground(for: baseFill) : GuitarTheme.ink)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let lipDepth: CGFloat = usesTactileLip ? 3.5 : 0
        let animatePress = !reduceMotion && configuration.isPressed

        configuration.label
            .font(.system(.headline, design: .rounded, weight: .bold))
            .foregroundStyle(labelColor)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background {
                if usesTactileLip {
                    ZStack {
                        if !animatePress {
                            shape.fill(baseLip).offset(y: lipDepth)
                        }
                        shape.fill(baseFill)
                    }
                } else {
                    shape
                        .fill(animatePress ? GuitarTheme.surfaceMuted : baseFill)
                        .shadow(color: Color.black.opacity(0.035), radius: 6, x: 0, y: 2)
                }
            }
            .overlay {
                if !usesTactileLip {
                    shape.stroke(GuitarTheme.border, lineWidth: 1)
                }
            }
            .opacity(reduceMotion && configuration.isPressed ? 0.88 : 1)
            .scaleEffect(!usesTactileLip && animatePress ? 0.988 : 1)
            .offset(y: usesTactileLip && animatePress ? lipDepth : 0)
            .padding(.bottom, lipDepth)
            .animation(reduceMotion ? nil : .spring(response: 0.16, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

struct TactileCardButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var radius: CGFloat = 20
    var lipDepth: CGFloat = 0

    func makeBody(configuration: Configuration) -> some View {
        let animatePress = !reduceMotion && configuration.isPressed
        configuration.label
            .opacity(configuration.isPressed ? 0.92 : 1)
            .scaleEffect(animatePress ? 0.988 : 1)
            .animation(reduceMotion ? nil : .spring(response: 0.16, dampingFraction: 0.82), value: configuration.isPressed)
    }
}

struct CircleIconButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var fill: Color = GuitarTheme.surface
    var foreground: Color? = nil
    var lip: Color? = nil
    var size: CGFloat = 52

    func makeBody(configuration: Configuration) -> some View {
        let isNeutral = fill == GuitarTheme.surface || fill == GuitarTheme.raised || fill == GuitarTheme.background
        let resolvedForeground = foreground ?? (isNeutral ? GuitarTheme.ink : GuitarTheme.contrastForeground(for: fill))
        let resolvedLip = lip ?? GuitarTheme.lipColor(for: fill)
        let lipDepth: CGFloat = isNeutral ? 0 : 2.5
        let animatePress = !reduceMotion && configuration.isPressed

        configuration.label
            .font(.system(.title3, design: .rounded, weight: .bold))
            .foregroundStyle(resolvedForeground)
            .frame(width: size, height: size)
            .background {
                if isNeutral {
                    Circle()
                        .fill(animatePress ? GuitarTheme.surfaceMuted : fill)
                        .shadow(color: Color.black.opacity(0.045), radius: 8, x: 0, y: 2)
                } else {
                    ZStack {
                        if !animatePress {
                            Circle().fill(resolvedLip).offset(y: lipDepth)
                        }
                        Circle().fill(fill)
                    }
                }
            }
            .overlay {
                if isNeutral {
                    Circle().stroke(GuitarTheme.border, lineWidth: 1)
                }
            }
            .opacity(reduceMotion && configuration.isPressed ? 0.88 : 1)
            .scaleEffect(isNeutral && animatePress ? 0.96 : 1)
            .offset(y: !isNeutral && animatePress ? lipDepth : 0)
            .padding(.bottom, lipDepth)
            .animation(reduceMotion ? nil : .spring(response: 0.16, dampingFraction: 0.8), value: configuration.isPressed)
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

    init(_ title: String = String(localized: "Quay lại"), action: (() -> Void)? = nil) {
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
                SakuraIcon(.back, size: 16, color: GuitarTheme.ink)
                Text(title)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(GuitarTheme.ink)
            .padding(.horizontal, 13)
            .frame(height: 38)
            .guitarHairlinePill()
            .frame(minHeight: 44)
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
