import SwiftUI

struct SongCreditsView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var containerWidth: CGFloat = 0
    private let lessons: [GuitarLesson] = (Curriculum.bundled()?.lessons ?? []).filter { $0.credit != nil }

    private var gridColumns: [GridItem] {
        if containerWidth > 0 && containerWidth < 680 {
            return [GridItem(.flexible(), spacing: 12, alignment: .top)]
        }
        return GuitarTheme.adaptiveGridColumns(minimum: 320, spacing: 12)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    GuitarBackButton()
                    Text("Nguồn bài hát")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                }

                if lessons.isEmpty {
                    GuitarNotice(message: "Chưa có dữ liệu nguồn bài hát.", icon: "music.note")
                        .guitarCard()
                } else {
                    LazyVGrid(columns: gridColumns, spacing: 12) {
                        ForEach(lessons) { lesson in
                            if let credit = lesson.credit {
                                creditCard(lesson: lesson, credit: credit)
                            }
                        }
                    }
                }

                chordPhotoAttributionCard
            }
            .guitarWidePage(isRegular: GuitarTheme.isWide(horizontalSizeClass), maxWidth: 1120)
        }
        .guitarReadWidth($containerWidth)
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .preferredColorScheme(.light)
    }

    private func creditCard(lesson: GuitarLesson, credit: LessonCredit) -> some View {
        let portraitName = credit.portraitAsset ?? LessonArtwork.forLesson(lesson)
        let portraitImage = UIImage(named: portraitName)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Color.clear
                    .frame(width: 64, height: 64)
                    .overlay {
                        if let portraitImage {
                            Image(uiImage: portraitImage)
                                .resizable()
                                .scaledToFill()
                        } else {
                            GuitarTheme.raised
                                .overlay {
                                    Image(systemName: "person.crop.square")
                                        .font(.title3.weight(.bold))
                                        .foregroundStyle(GuitarTheme.muted)
                                }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(GuitarTheme.border, lineWidth: 1.2)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .top, spacing: 6) {
                        Text(credit.title ?? lesson.title)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .lineLimit(3)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 4)

                        if let year = credit.year {
                            Text("\(year)")
                                .font(.system(.caption2, design: .rounded, weight: .bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.gold)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(GuitarTheme.gold.opacity(0.14), in: Capsule())
                        }
                    }

                    Text(credit.artist ?? credit.composer)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(licenseLabel(credit.license))
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.mint)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(GuitarTheme.mintSoft, in: Capsule())
                }
            }

            if let eraNote = credit.eraNote, !eraNote.isEmpty {
                Text(eraNote)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(GuitarTheme.ink.opacity(0.85))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(GuitarTheme.raised.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            HStack {
                Text("Soạn: \(credit.arranger)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(GuitarTheme.muted)

                Spacer(minLength: 8)
            }
        }
        .guitarCard(padding: 14, radius: 18)
    }

    private var chordPhotoAttributionCard: some View {
        let previewImage = UIImage(named: "chord_photo_c")

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Color.clear
                    .frame(width: 84, height: 56)
                    .overlay {
                        if let previewImage {
                            Image(uiImage: previewImage)
                                .resizable()
                                .scaledToFill()
                        } else {
                            GuitarTheme.raised
                                .overlay {
                                    Image(systemName: "camera.fill")
                                        .font(.title3.weight(.bold))
                                        .foregroundStyle(GuitarTheme.muted)
                                }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(GuitarTheme.border, lineWidth: 1.2)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .top, spacing: 6) {
                        Text("Ảnh mẫu thế tay hợp âm (CC BY-SA 3.0)")
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .fixedSize(horizontal: false, vertical: true)

                        Spacer(minLength: 4)

                        Text("CC BY-SA 3.0")
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.mint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(GuitarTheme.mintSoft, in: Capsule())
                    }

                    Text("© Alexander Mikhalenko & Elenaf — Wikimedia Commons")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(GuitarTheme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Text("Bộ 19 ảnh chụp ngón bấm hợp âm guitar thật (Em, E, Am, A, C, G, D, Dm, E7, A7, D7, G7, F, F·chặn, Bm, Cadd9, B7, F#m, Am7) được trích từ Wikimedia Commons theo giấy phép Creative Commons Attribution-ShareAlike 3.0 Unported và cắt khung vùng cần đàn để hiển thị rõ thế bấm.")
                .font(.caption.weight(.medium))
                .foregroundStyle(GuitarTheme.ink.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(GuitarTheme.raised.opacity(0.75), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .guitarCard(padding: 14, radius: 18)
    }

    private func licenseLabel(_ license: String) -> String {
        license == "public-domain" ? "Phạm vi công cộng" : license
    }
}
