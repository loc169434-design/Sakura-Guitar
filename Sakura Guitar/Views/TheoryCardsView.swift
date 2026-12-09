import SwiftUI

struct TheoryCardsView: View {
    let card: TheoryCard
    let chords: [ChordShape]
    let onComplete: () -> Void
    var onClose: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var page = 0

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    var body: some View {
        GeometryReader { proxy in
            let isCompactHeight = proxy.size.height < 500
            let horizPad: CGFloat = isWide ? 28 : 16
            let maxW: CGFloat = isWide ? 1140 : .infinity

            VStack(spacing: isCompactHeight ? 8 : 14) {
                HStack(spacing: 12) {
                    GuitarBackButton {
                        if let onClose { onClose() } else { dismiss() }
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
                                    .animation(.spring(response: 0.25, dampingFraction: 0.8), value: page)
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
                .padding(.top, isCompactHeight ? 6 : 12)

                TabView(selection: $page) {
                    ForEach(Array(card.slides.enumerated()), id: \.offset) { idx, slide in
                        HStack(alignment: .center, spacing: isCompactHeight ? 16 : 24) {
                            // Left half: Large TheoryVisual illustration
                            VStack {
                                Spacer(minLength: 0)
                                TheoryVisual(name: slide.visual, chords: chords)
                                    .frame(maxWidth: .infinity)
                                Spacer(minLength: 0)
                            }
                            .guitarCard(padding: isCompactHeight ? 14 : 22, radius: 22)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                            // Right half: Lifelike illustration + short caption + 3D Green action button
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

                                let isLast = idx + 1 >= card.slides.count
                                Button {
                                    if !isLast {
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                            page = idx + 1
                                        }
                                    } else {
                                        onComplete()
                                        if let onClose { onClose() } else { dismiss() }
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
                        .tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if card.slides.count <= 1 { onComplete() }
        }
        .onChange(of: page) { _, newValue in
            if newValue >= card.slides.count - 1 { onComplete() }
        }
    }
}
