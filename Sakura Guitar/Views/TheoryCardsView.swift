import SwiftUI

struct TheoryCardsView: View {
    let card: TheoryCard
    let chords: [ChordShape]
    let onComplete: () -> Void
    var onClose: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Button {
                    if let onClose { onClose() } else { dismiss() }
                } label: {
                    Image(systemName: "xmark")
                }
                .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.surface, foreground: .white, size: 44))
                .accessibilityLabel("Đóng")

                Text(card.title)
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .lineLimit(1)

                Spacer()

                Text("\(page + 1)/\(max(1, card.slides.count))")
                    .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.muted)
            }
            .padding(.horizontal, 18)
            .padding(.top, 8)

            TabView(selection: $page) {
                ForEach(Array(card.slides.enumerated()), id: \.offset) { idx, slide in
                    VStack(spacing: 20) {
                        Spacer(minLength: 0)
                        TheoryVisual(name: slide.visual, chords: chords)
                            .guitarCard()
                        Text(slide.caption)
                            .font(.system(.title3, design: .rounded, weight: .bold))
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 18)
                    .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button(page + 1 < card.slides.count ? "Tiếp" : "Xong") {
                if page + 1 < card.slides.count {
                    withAnimation { page += 1 }
                } else {
                    onComplete()
                    if let onClose { onClose() } else { dismiss() }
                }
            }
            .buttonStyle(GuitarButtonStyle(primary: true))
            .padding(.horizontal, 18)
            .padding(.bottom, 16)
        }
        .frame(maxWidth: GuitarTheme.readableMaxWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
