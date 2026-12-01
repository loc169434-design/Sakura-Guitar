import SwiftUI

struct SongCreditsView: View {
    private let lessons: [GuitarLesson] = (Curriculum.bundled()?.lessons ?? []).filter { $0.credit != nil }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Nguồn bài hát")
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .accessibilityAddTraits(.isHeader)

                if lessons.isEmpty {
                    GuitarNotice(message: "Chưa có dữ liệu nguồn bài hát.", icon: "music.note")
                        .guitarCard()
                } else {
                    ForEach(lessons) { lesson in
                        if let credit = lesson.credit {
                            creditCard(lesson: lesson, credit: credit)
                        }
                    }
                }
            }
            .guitarPage()
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(GuitarTheme.background, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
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
                    .font(.caption)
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
                    .frame(minHeight: 44)
                }
            }
        }
        .guitarCard()
    }

    private func licenseLabel(_ license: String) -> String {
        license == "public-domain" ? "Phạm vi công cộng" : license
    }
}
