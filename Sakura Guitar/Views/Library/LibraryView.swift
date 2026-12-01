import SwiftUI

struct LibraryView: View {
    let store: ImportedTabStore
    let open: (GuitarRoute) -> Void
    let onImport: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var thumbnails: [UUID: UIImage] = [:]

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    var body: some View {
        ZStack {
            GuitarTheme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                if store.records.isEmpty {
                    emptyState
                } else {
                    ScrollView(showsIndicators: false) {
                        if isWide {
                            LazyVGrid(columns: GuitarTheme.adaptiveGridColumns(minimum: 270, spacing: 14), spacing: 14) {
                                ForEach(store.records) { record in
                                    recordCard(record)
                                }
                            }
                            .guitarWidePage(isRegular: true)
                            .padding(.bottom, 24)
                        } else {
                            LazyVStack(spacing: 12) {
                                ForEach(store.records) { record in
                                    recordCard(record)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 12)
                            .padding(.bottom, 24)
                        }
                    }
                }
            }
        }
        .onAppear(perform: reloadThumbnails)
        .onChange(of: store.records.map(\.id)) { _, _ in
            reloadThumbnails()
        }
    }

    private var header: some View {
        HStack {
            Text("Bài hát")
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(GuitarTheme.ink)
            Spacer()
            Button(action: onImport) {
                Image(systemName: "plus")
            }
            .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.primary, size: 44))
            .accessibilityLabel("Nhập ảnh hoặc PDF")
        }
        .frame(maxWidth: isWide ? GuitarTheme.widePageMaxWidth : .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private var emptyState: some View {
        VStack(spacing: 18) {
            Spacer()
            ZStack {
                Circle()
                    .fill(GuitarTheme.heroGradient)
                    .frame(width: 96, height: 96)
                Image(systemName: "doc.viewfinder")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(.white)
            }
            Text("Chụp tab hoặc sheet để tạo bài tập")
                .font(.headline)
                .foregroundStyle(GuitarTheme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button("Nhập ảnh", action: onImport)
                .buttonStyle(GuitarButtonStyle())
                .frame(maxWidth: 220)
            Spacer()
        }
    }

    private func recordCard(_ record: ImportedTabRecord) -> some View {
        Button { open(.imported(record.id)) } label: {
            HStack(spacing: 12) {
                Group {
                    if let thumb = thumbnails[record.id] {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                    } else {
                        ZStack {
                            GuitarTheme.raised
                            Image(systemName: "music.note")
                                .foregroundStyle(GuitarTheme.muted)
                        }
                    }
                }
                .frame(width: 64, height: 64)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    Text(record.lesson.title)
                        .font(.headline)
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)
                    Text(record.lesson.detail)
                        .font(.caption)
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(1)
                    HStack(spacing: 8) {
                        Text(record.sourceKind == "sheet" ? "SHEET" : "TAB")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(GuitarTheme.onMint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(GuitarTheme.mint, in: Capsule())
                        Text(record.createdAt, style: .relative)
                            .font(.caption2)
                            .foregroundStyle(GuitarTheme.muted)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(GuitarTheme.muted)
            }
            .padding(12)
            .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                store.delete(id: record.id)
            } label: {
                Label("Xoá", systemImage: "trash")
            }
        }
    }

    private func reloadThumbnails() {
        var next: [UUID: UIImage] = [:]
        for record in store.records {
            if let existing = thumbnails[record.id] {
                next[record.id] = existing
            } else if let first = store.images(for: record).first {
                next[record.id] = first
            }
        }
        thumbnails = next
    }
}
