import SwiftUI

enum PathNodeState {
    case done, next, upcoming
}

struct PathNodeRow: View {
    let icon: String
    let color: Color
    let title: String
    var subtitle: String?
    let state: PathNodeState
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                ZStack {
                    Rectangle()
                        .fill(GuitarTheme.raised)
                        .frame(width: 3)
                        .frame(maxHeight: .infinity)
                        .accessibilityHidden(true)

                    node
                        .padding(.vertical, 8)
                }
                .frame(width: 48)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(.headline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                    }
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.muted)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(state == .done ? "Đã hoàn thành" : "")
    }

    @ViewBuilder
    private var node: some View {
        switch state {
        case .done:
            Image(systemName: "checkmark")
                .font(.body.weight(.bold))
                .foregroundStyle(GuitarTheme.onMint)
                .frame(width: 48, height: 48)
                .background(GuitarTheme.mint, in: Circle())
        case .next:
            Image(systemName: icon)
                .font(.body.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(GuitarTheme.primary, in: Circle())
        case .upcoming:
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 48, height: 48)
                .background(GuitarTheme.raised, in: Circle())
        }
    }
}

struct UnitView: View {
    let unit: CourseUnit
    let curriculum: Curriculum
    let completed: Set<String>
    let onOpen: (GuitarRoute) -> Void

    private var unitColor: Color {
        switch unit.color {
        case "teal": GuitarTheme.teal
        case "mint": GuitarTheme.mint
        case "pink": GuitarTheme.pink
        case "lavender": GuitarTheme.lavender
        case "gold": GuitarTheme.gold
        default: GuitarTheme.primary
        }
    }

    var body: some View {
        let nextID = unit.items.first { !completed.contains($0) }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 12) {
                    Image(systemName: unit.icon)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(unitColor)
                        .frame(width: 48, height: 48)
                        .background(unitColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
                        .accessibilityHidden(true)
                    Text(unit.title)
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                }

                VStack(spacing: 0) {
                    ForEach(unit.items, id: \.self) { itemID in
                        if let item = curriculum.item(itemID) {
                            let isDone = completed.contains(itemID)
                            let state: PathNodeState = isDone ? .done : (itemID == nextID ? .next : .upcoming)
                            PathNodeRow(
                                icon: icon(for: item),
                                color: unitColor,
                                title: item.title,
                                subtitle: subtitle(for: item),
                                state: state
                            ) {
                                open(item)
                            }
                        }
                    }
                }
            }
            .guitarReadablePage()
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

    private func icon(for item: CurriculumItem) -> String {
        switch item {
        case .lesson: "play.fill"
        case .drill: "questionmark"
        case .theory: "book.fill"
        }
    }

    private func subtitle(for item: CurriculumItem) -> String? {
        switch item {
        case .lesson(let lesson): "\(lesson.tempo) BPM"
        case .drill: "Trắc nghiệm"
        case .theory: "Lý thuyết"
        }
    }

    private func open(_ item: CurriculumItem) {
        switch item {
        case .lesson(let lesson): onOpen(.lesson(lesson.id))
        case .drill(let drill): onOpen(.drill(drill.id))
        case .theory(let card): onOpen(.theory(card.id))
        }
    }
}
