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
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(credit.title ?? lesson.title)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                    Text(credit.composer)
                        .font(.subheadline)
                        .foregroundStyle(GuitarTheme.muted)
                }

                Spacer(minLength: 8)

                Text(licenseLabel(credit.license))
                    .font(.system(.caption2, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.onMint)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(GuitarTheme.mint, in: Capsule())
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
