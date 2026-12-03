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
                .font(.caption.weight(.bold))
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .foregroundStyle(GuitarTheme.onMint)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(GuitarTheme.mint, in: Capsule())
        .shadow(color: GuitarTheme.mint.opacity(0.35), radius: 8, y: 2)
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

    private var iconForeground: Color {
        (tint == GuitarTheme.mint || tint == GuitarTheme.gold) ? GuitarTheme.onMint : .white
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                if reduceMotion {
                    Circle()
                        .stroke(tint.opacity(0.3), lineWidth: 3)
                        .frame(width: size * 1.16, height: size * 1.16)
                } else {
                    Circle()
                        .stroke(tint.opacity(pulseOuter ? 0 : 0.45), lineWidth: 3)
                        .frame(width: size, height: size)
                        .scaleEffect(pulseOuter ? 1.4 : 1.0)
                    Circle()
                        .stroke(tint.opacity(pulseInner ? 0 : 0.45), lineWidth: 3)
                        .frame(width: size, height: size)
                        .scaleEffect(pulseInner ? 1.4 : 1.0)
                }

                Circle()
                    .fill(tint)
                    .frame(width: size, height: size)
                    .shadow(color: tint.opacity(0.45), radius: 12, y: 4)

                Image(systemName: systemImage)
                    .font(.system(size: size * 0.36, weight: .bold))
                    .foregroundStyle(iconForeground)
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
                Image(systemName: index < filled ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(index < filled ? GuitarTheme.gold : GuitarTheme.muted.opacity(0.45))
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

    private var accessibilityText: String {
        nextMode == .pro ? "Chế độ chuyên nghiệp" : "Chế độ dễ"
    }

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            mode = nextMode
        } label: {
            Image(systemName: nextMode.icon)
        }
        .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.raised, foreground: GuitarTheme.ink, size: 44))
        .accessibilityLabel(accessibilityText)
    }
}
