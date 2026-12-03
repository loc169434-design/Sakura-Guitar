import SwiftUI
import UIKit

enum GuitarTheme {
    static let background = color(0x140B2E)
    static let surface = color(0x22164A)
    static let raised = color(0x2F2160)
    static let ink = Color.white
    static let muted = color(0xA99CCF)
    static let mint = color(0x3DF5A0)
    static let action = color(0x3DF5A0)
    static let pink = color(0xFF8FB8)
    static let lavender = color(0xC9A5FF)
    static let teal = color(0x4DD1DB)
    static let gold = color(0xFFC94D)
    static let warning = color(0xFFB547)
    static let primary = color(0x7C4DFF)
    static let primaryDeep = color(0x4A1FC9)
    static let onMint = color(0x0B1F17)

    static let heroGradient = LinearGradient(
        colors: [primary, primaryDeep],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static func color(_ hex: Int) -> Color {
        Color(
            red: Double(hex >> 16) / 255,
            green: Double(hex >> 8 & 255) / 255,
            blue: Double(hex & 255) / 255
        )
    }

    static let readableMaxWidth: CGFloat = 720
    static let widePageMaxWidth: CGFloat = 1100
    static let canvasMaxWidth: CGFloat = 1280

    static func isWide(_ sizeClass: UserInterfaceSizeClass?) -> Bool {
        sizeClass == .regular
    }

    static func adaptiveGridColumns(minimum: CGFloat, maximum: CGFloat = .infinity, spacing: CGFloat = 12) -> [GridItem] {
        [GridItem(.adaptive(minimum: minimum, maximum: maximum), spacing: spacing)]
    }

    static func twoColumnGrid(spacing: CGFloat = 12) -> [GridItem] {
        [GridItem(.flexible(), spacing: spacing), GridItem(.flexible(), spacing: spacing)]
    }

    static func bentoColumns(for width: CGFloat, spacing: CGFloat = 14) -> [GridItem] {
        let count: Int = if width >= 960 {
            4
        } else if width >= 660 {
            3
        } else {
            2
        }
        return Array(repeating: GridItem(.flexible(), spacing: spacing), count: count)
    }

    static func track(_ track: GuitarLesson.Track) -> Color {
        switch track {
        case .basics: action
        case .fingers: lavender
        case .chords: teal
        case .fingerstyle: pink
        }
    }
}

extension View {
    func guitarCard() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 24))
            .overlay(
                RoundedRectangle(cornerRadius: 24)
                    .stroke(.white.opacity(0.06), lineWidth: 1)
            )
    }

    func guitarPage(maxWidth: CGFloat = 680) -> some View {
        frame(maxWidth: maxWidth)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity)
    }

    func guitarReadablePage(maxWidth: CGFloat = GuitarTheme.readableMaxWidth) -> some View {
        guitarPage(maxWidth: maxWidth)
    }

    func guitarWidePage(isRegular: Bool, maxWidth: CGFloat = GuitarTheme.canvasMaxWidth) -> some View {
        guitarPage(maxWidth: isRegular ? maxWidth : 680)
    }

    func guitarReadWidth(_ width: Binding<CGFloat>) -> some View {
        background(
            GeometryReader { proxy in
                Color.clear.preference(key: GuitarWidthPreferenceKey.self, value: proxy.size.width)
            }
        )
        .onPreferenceChange(GuitarWidthPreferenceKey.self) { next in
            if next > 0, abs(width.wrappedValue - next) > 0.5 {
                width.wrappedValue = next
            }
        }
    }
}

private struct GuitarWidthPreferenceKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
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
        HStack(spacing: 8) {
            if let icon {
                Image(systemName: icon)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(tint)
            }
            Text(title)
                .font(.system(.headline, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
                .lineLimit(1)
            Spacer(minLength: 4)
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
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                SectionHeader(title, icon: icon, tint: tint, trailing: trailing)
            }
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(.white.opacity(0.06), lineWidth: 1)
        )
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
    var primary = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.headline, design: .rounded, weight: .bold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(.white)
            .background {
                if primary {
                    Capsule().fill(GuitarTheme.heroGradient)
                } else {
                    Capsule().fill(GuitarTheme.raised)
                }
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct CircleIconButtonStyle: ButtonStyle {
    var fill: Color
    var foreground: Color = .white
    var size: CGFloat = 56

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: size * 0.36, weight: .bold))
            .frame(width: size, height: size)
            .foregroundStyle(foreground)
            .background(fill, in: Circle())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
    }
}

struct GuitarNotice: View {
    let message: String
    var icon = "info.circle"

    var body: some View {
        Label(message, systemImage: icon)
            .font(.subheadline)
            .foregroundStyle(GuitarTheme.muted)
            .fixedSize(horizontal: false, vertical: true)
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
            if let action {
                action()
            } else {
                dismiss()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left")
                    .font(.body.weight(.bold))
                Text(title)
                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                    .lineLimit(1)
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .foregroundStyle(.white)
            .background(GuitarTheme.surface, in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.10), lineWidth: 1))
        }
        .buttonStyle(.plain)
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
        uiViewController.coordinator = context.coordinator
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
