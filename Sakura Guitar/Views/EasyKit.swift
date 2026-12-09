import SwiftUI
import UIKit

struct TapHint: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: String
    @State private var bouncing = false

    init(_ text: String = "Bấm vào đây") {
        self.text = text
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "hand.point.up.left.fill")
                .font(.caption.weight(.bold))
            Text(text)
                .font(.system(.caption, design: .rounded, weight: .bold))
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background {
            ZStack {
                Capsule().fill(GuitarTheme.lipColor(for: GuitarTheme.tangerine)).offset(y: 2)
                Capsule().fill(GuitarTheme.tangerine)
            }
        }
        .padding(.bottom, 2)
        .offset(y: reduceMotion ? 0 : (bouncing ? -4 : 0))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) {
                bouncing = true
            }
        }
        .accessibilityHidden(true)
    }
}

struct PulsingPlayButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let size: CGFloat
    let systemImage: String
    let tint: Color
    let accessibilityLabel: String
    let action: () -> Void

    @State private var pulseOuter = false
    @State private var pulseInner = false

    init(
        size: CGFloat = 96,
        systemImage: String = "play.fill",
        tint: Color = GuitarTheme.primary,
        accessibilityLabel: String = "Chơi",
        action: @escaping () -> Void
    ) {
        self.size = size
        self.systemImage = systemImage
        self.tint = tint
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }

    var body: some View {
        let fg = GuitarTheme.contrastForeground(for: tint)
        let lip = GuitarTheme.lipColor(for: tint)

        Button(action: action) {
            ZStack {
                if reduceMotion {
                    Circle()
                        .stroke(tint.opacity(0.32), lineWidth: 3)
                        .frame(width: size * 1.16, height: size * 1.16)
                } else {
                    Circle()
                        .stroke(tint.opacity(pulseOuter ? 0 : 0.42), lineWidth: 3)
                        .frame(width: size, height: size)
                        .scaleEffect(pulseOuter ? 1.38 : 1.0)
                    Circle()
                        .stroke(tint.opacity(pulseInner ? 0 : 0.42), lineWidth: 3)
                        .frame(width: size, height: size)
                        .scaleEffect(pulseInner ? 1.38 : 1.0)
                }

                Circle()
                    .fill(lip)
                    .frame(width: size, height: size)
                    .offset(y: 4)

                Circle()
                    .fill(tint)
                    .frame(width: size, height: size)

                Image(systemName: systemImage)
                    .font(.system(size: size * 0.36, weight: .bold))
                    .foregroundStyle(fg)
                    .offset(x: systemImage == "play.fill" ? size * 0.03 : 0)
            }
            .frame(width: size * 1.24, height: size * 1.24)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false)) {
                pulseOuter = true
            }
            withAnimation(.easeOut(duration: 1.6).repeatForever(autoreverses: false).delay(0.8)) {
                pulseInner = true
            }
        }
    }
}

struct StarRow: View {
    let filled: Int
    var total: Int = 3
    var size: CGFloat = 18

    var body: some View {
        HStack(spacing: max(3, size * 0.2)) {
            ForEach(0..<total, id: \.self) { index in
                Image(systemName: "star.fill")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(index < filled ? GuitarTheme.starGold : GuitarTheme.lip)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(filled) trên \(total) sao")
    }
}

struct EasyModeToggleButton: View {
    @AppStorage(GuitarUIMode.storageKey) private var mode: GuitarUIMode = .easy

    private var nextMode: GuitarUIMode {
        mode == .easy ? .pro : .easy
    }

    private var currentLabel: String {
        mode == .easy ? "Chế độ: Dễ" : "Chế độ: Tab"
    }

    private var accessibilityText: String {
        nextMode == .pro ? "Chuyển sang chế độ Tab" : "Chuyển sang chế độ Dễ"
    }

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            mode = nextMode
        } label: {
            HStack(spacing: 6) {
                Image(systemName: mode.icon)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(mode == .easy ? GuitarTheme.mint : GuitarTheme.teal)
                Text(currentLabel)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 38)
            .background {
                ZStack {
                    Capsule().fill(GuitarTheme.lip).offset(y: 2.5)
                    Capsule().fill(GuitarTheme.surface)
                    Capsule().stroke(GuitarTheme.border, lineWidth: 1.5)
                }
            }
            .padding(.bottom, 2.5)
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(accessibilityText)
    }
}

struct LessonArtView: View {
    let assetName: String
    var height: CGFloat
    var cornerRadius: CGFloat = 14
    var tint: Color = GuitarTheme.primary
    var fallbackIcon: String = "guitars.fill"

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay {
                if let uiImage = UIImage(named: assetName) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(
                        colors: [tint.opacity(0.22), GuitarTheme.raised],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .overlay {
                        Image(systemName: fallbackIcon)
                            .font(.system(size: min(36, height * 0.42), weight: .bold))
                            .foregroundStyle(tint)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(GuitarTheme.border.opacity(0.75), lineWidth: 1)
            )
            .accessibilityHidden(true)
    }
}
