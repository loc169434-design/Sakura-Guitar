import SwiftUI

struct SongCreditsView: View {
    private let lessons: [GuitarLesson] = (Curriculum.bundled()?.lessons ?? []).filter { $0.credit != nil }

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
                    LazyVGrid(columns: GuitarTheme.twoColumnGrid(spacing: 12), spacing: 12) {
                        ForEach(lessons) { lesson in
                            if let credit = lesson.credit {
                                creditCard(lesson: lesson, credit: credit)
                            }
                        }
                    }
                }
            }
            .guitarWidePage(isRegular: true, maxWidth: 1120)
        }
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
                            .lineLimit(2)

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
                        .lineLimit(1)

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

                if let source = credit.source, let url = URL(string: source) {
                    Link(destination: url) {
                        Label("Nguồn", systemImage: "arrow.up.right.square")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.teal)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(GuitarTheme.raised, in: Capsule())
                    }
                    .frame(minHeight: 40)
                }
            }
        }
        .guitarCard(padding: 14, radius: 18)
    }

    private func licenseLabel(_ license: String) -> String {
        license == "public-domain" ? "Phạm vi công cộng" : license
    }
}
