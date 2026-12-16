import SwiftUI

struct TheoryCardsView: View {
    let card: TheoryCard
    let chords: [ChordShape]
    let onComplete: () -> Void
    var onClose: (() -> Void)? = nil
    var embedded: Bool = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var page = 0
    @State private var showHand3D = true

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var hand3DChordNames: [String]? {
        switch card.id {
        case "th-strings": ["Em", "Am"]
        case "th-frets": ["C", "G"]
        case "th-chord-diagram": ["Em", "C", "G"]
        case "th-barre": ["F·chặn", "Bm"]
        case "th-barre-power": ["F·chặn", "Bm", "F#m"]
        case "th-pima": ["Am", "Em", "C"]
        default: nil
        }
    }

    var body: some View {
        GeometryReader { proxy in
            let isCompactHeight = proxy.size.height < 500
            let horizPad: CGFloat = isWide ? 28 : 16
            let maxW: CGFloat = isWide ? 1140 : .infinity

            VStack(spacing: isCompactHeight ? 8 : 14) {
                HStack(spacing: 12) {
                    if !embedded {
                        GuitarBackButton {
                            if let onClose { onClose() } else { dismiss() }
                        }
                    }

                    Text(card.title)
                        .font(.system(isCompactHeight ? .headline : .title3, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)

                    Spacer(minLength: 8)

                    if card.slides.count > 1 {
                        HStack(spacing: 6) {
                            ForEach(0..<card.slides.count, id: \.self) { idx in
                                    Capsule()
                                        .fill(idx == page ? GuitarTheme.primary : GuitarTheme.lip)
                                        .frame(width: idx == page ? 20 : 8, height: 8)
                                        .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 0.8), value: page)
                            }
                        }
                    }

                    Text("\(page + 1)/\(max(1, card.slides.count))")
                        .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(GuitarTheme.surface, in: Capsule())
                        .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1.5))
                }
                .frame(maxWidth: maxW)
                .padding(.horizontal, horizPad)
                .padding(.top, embedded ? 2 : (isCompactHeight ? 6 : 12))

                if card.slides.indices.contains(page) {
                    let slide = card.slides[page]
                    HStack(alignment: .center, spacing: isCompactHeight ? 16 : 24) {
                        // Left half: Interactive 3D Hand preview (for posture/chord cards) or TheoryVisual
                        leftVisualCard(slide: slide, isCompactHeight: isCompactHeight)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        // Right half: Vector illustration + short caption + 3D Green action button
                        VStack(alignment: .leading, spacing: isCompactHeight ? 10 : 18) {
                            LessonArtView(
                                spec: LessonArtwork.coverSpec(forTheory: card),
                                height: isCompactHeight ? 92 : 168,
                                cornerRadius: 16,
                                tint: GuitarTheme.lavender,
                                fallbackIcon: "lightbulb.fill"
                            )

                            Spacer(minLength: 0)

                            Text(slide.caption)
                                .font(.system(isCompactHeight ? .subheadline : .title2, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.ink)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 0)

                            let isLast = page + 1 >= card.slides.count
                            Button {
                                if !isLast {
                                    withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.85)) {
                                        page += 1
                                    }
                                } else {
                                    onComplete()
                                    if let onClose { onClose() } else if !embedded { dismiss() }
                                }
                            } label: {
                                Text(isLast ? "Hiểu rồi! ✓" : "Tiếp theo →")
                            }
                            .buttonStyle(
                                GuitarButtonStyle(
                                    primary: true,
                                    minHeight: isCompactHeight ? 46 : 60,
                                    radius: 18
                                )
                            )
                        }
                        .guitarCard(padding: isCompactHeight ? 14 : 22, radius: 22)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(maxWidth: maxW, maxHeight: .infinity)
                    .padding(.horizontal, horizPad)
                    .padding(.bottom, isCompactHeight ? 10 : 18)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background {
            if !embedded {
                GuitarTheme.background.ignoresSafeArea()
            }
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    @ViewBuilder
    private func leftVisualCard(slide: TheorySlide, isCompactHeight: Bool) -> some View {
        if let handChords = hand3DChordNames {
            VStack(spacing: isCompactHeight ? 8 : 12) {
                HStack(spacing: 6) {
                    visualModeButton(title: "🖐 Tay 3D", active: showHand3D) {
                        showHand3D = true
                    }
                    visualModeButton(title: "📘 Sơ đồ", active: !showHand3D) {
                        showHand3D = false
                    }
                    Spacer(minLength: 0)
                }

                if showHand3D {
                    Hand3DCoachView(
                        chordNames: handChords,
                        title: card.title,
                        compact: true
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                } else {
                    Spacer(minLength: 0)
                    TheoryVisual(name: slide.visual, chords: chords)
                        .frame(maxWidth: .infinity)
                    Spacer(minLength: 0)
                }
            }
            .guitarCard(padding: isCompactHeight ? 10 : 16, radius: 22)
        } else {
            VStack {
                Spacer(minLength: 0)
                TheoryVisual(name: slide.visual, chords: chords)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
            .guitarCard(padding: isCompactHeight ? 14 : 22, radius: 22)
        }
    }

    private func visualModeButton(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(active ? .white : GuitarTheme.ink)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(minHeight: 44)
                .background(active ? GuitarTheme.primary : GuitarTheme.raised, in: Capsule())
                .overlay(Capsule().stroke(active ? .clear : GuitarTheme.border, lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
