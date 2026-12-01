import SwiftUI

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

    static func isWide(_ sizeClass: UserInterfaceSizeClass?) -> Bool {
        sizeClass == .regular
    }

    static func adaptiveGridColumns(minimum: CGFloat, maximum: CGFloat = .infinity, spacing: CGFloat = 12) -> [GridItem] {
        [GridItem(.adaptive(minimum: minimum, maximum: maximum), spacing: spacing)]
    }

    static func twoColumnGrid(spacing: CGFloat = 12) -> [GridItem] {
        [GridItem(.flexible(), spacing: spacing), GridItem(.flexible(), spacing: spacing)]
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

    func guitarWidePage(isRegular: Bool, maxWidth: CGFloat = GuitarTheme.widePageMaxWidth) -> some View {
        guitarPage(maxWidth: isRegular ? maxWidth : 680)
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
