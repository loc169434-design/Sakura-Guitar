import SwiftUI

private enum LibraryFilter: String, CaseIterable, Identifiable {
    case all, fingerstyle, strumStyles, imported

    var id: Self { self }

    var title: String {
        switch self {
        case .all: "Tất cả"
        case .fingerstyle: "Fingerstyle"
        case .strumStyles: "Điệu quạt"
        case .imported: "Đã nhập"
        }
    }
}

private enum LibrarySelection: Equatable, Hashable {
    case imported(UUID)
    case lesson(String)
}

struct LibraryView: View {
    let store: ImportedTabStore
    let open: (GuitarRoute) -> Void
    let onImport: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var thumbnails: [UUID: UIImage] = [:]
    @State private var curriculum = Curriculum.bundled()
    @State private var filter: LibraryFilter = .all
    @State private var selection: LibrarySelection?
    @State private var previewNotation: GuitarNotation = .tab
    @State private var containerWidth: CGFloat = 0
    @State private var isDropTargeted = false
    @State private var isDropImporting = false
    @State private var dropError: String?

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var isSideBySide: Bool {
        isWide && (containerWidth == 0 || containerWidth >= 560)
    }

    private var creditedSongs: [GuitarLesson] {
        (curriculum?.lessons ?? []).filter { $0.credit != nil }
    }

    private var strumLessons: [GuitarLesson] {
        (curriculum?.lessons ?? []).filter { $0.style != nil }
    }

    private var visibleImported: [ImportedTabRecord] {
        switch filter {
        case .all, .imported: store.records
        case .fingerstyle, .strumStyles: []
        }
    }

    private var visibleSongs: [GuitarLesson] {
        switch filter {
        case .all: creditedSongs
        case .fingerstyle:
            creditedSongs.filter { $0.track == .fingerstyle || ($0.skills?.contains("fingerpicking") ?? false) }
        case .strumStyles, .imported: []
        }
    }

    private var visibleStrums: [GuitarLesson] {
        switch filter {
        case .all, .strumStyles: strumLessons
        case .fingerstyle, .imported: []
        }
    }

    private var selectedContent: (lesson: GuitarLesson, importedRecord: ImportedTabRecord?)? {
        if let selection {
            switch selection {
            case .imported(let uuid):
                if let record = store.record(for: uuid) {
                    return (record.lesson, record)
                }
            case .lesson(let id):
                if let lesson = (creditedSongs + strumLessons).first(where: { $0.id == id }) {
                    return (lesson, nil)
                }
            }
        }
        if let first = visibleImported.first {
            return (first.lesson, first)
        }
        if let first = visibleSongs.first {
            return (first, nil)
        }
        if let first = visibleStrums.first {
            return (first, nil)
        }
        return nil
    }

    var body: some View {
        ZStack {
            GuitarTheme.background.ignoresSafeArea()
            VStack(spacing: 0) {
                header
                if isWide {
                    wideBody
                } else {
                    compactBody
                }
            }
        }
        .onAppear {
            if curriculum == nil { curriculum = Curriculum.bundled() }
            reloadThumbnails()
            ensureValidSelection()
        }
        .onChange(of: store.records.map(\.id)) { _, _ in
            reloadThumbnails()
            ensureValidSelection()
        }
        .onChange(of: filter) { _, _ in
            ensureValidSelection()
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
        .frame(maxWidth: isWide ? GuitarTheme.canvasMaxWidth : .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    // MARK: - iPhone Layout

    private var compactBody: some View {
        ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 14) {
                Text("Đã nhập")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)

                if store.records.isEmpty {
                    compactImportCard
                } else {
                    ForEach(store.records) { record in
                        recordCard(record)
                    }
                }

                if !creditedSongs.isEmpty {
                    SectionHeader("Bài hát", icon: "music.note", tint: GuitarTheme.gold) {
                        Text("\(creditedSongs.count)")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    .padding(.top, 6)

                    ForEach(creditedSongs) { song in
                        builtInLessonRow(song, badge: song.track == .fingerstyle ? "Fingerstyle" : "Giai điệu", tint: GuitarTheme.gold) {
                            open(.lesson(song.id))
                        }
                    }
                }

                if !strumLessons.isEmpty {
                    SectionHeader("Điệu quạt", icon: "guitars.fill", tint: GuitarTheme.teal) {
                        Text("\(strumLessons.count)")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    .padding(.top, 6)

                    ForEach(strumLessons) { item in
                        builtInLessonRow(item, badge: styleLabel(item.style), tint: GuitarTheme.teal) {
                            open(.lesson(item.id))
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
    }

    private var compactImportCard: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(GuitarTheme.heroGradient)
                    .frame(width: 52, height: 52)
                Image(systemName: "doc.viewfinder")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Chụp tab hoặc sheet")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(GuitarTheme.ink)
                Text("Tạo bài tập từ ảnh hoặc PDF")
                    .font(.caption)
                    .foregroundStyle(GuitarTheme.muted)
            }
            Spacer(minLength: 6)
            Button("Nhập", action: onImport)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(minHeight: 40)
                .background(GuitarTheme.primary, in: Capsule())
        }
        .padding(14)
        .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - iPad Master-Detail Layout

    private var wideBody: some View {
        Group {
            if isSideBySide {
                HStack(alignment: .top, spacing: 18) {
                    ScrollView(showsIndicators: false) {
                        masterColumn
                            .padding(.bottom, 24)
                    }
                    .frame(minWidth: 260, idealWidth: 340, maxWidth: 400)

                    ScrollView(showsIndicators: false) {
                        detailColumn
                            .padding(.bottom, 24)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        detailColumn
                        masterColumn
                    }
                    .padding(.bottom, 24)
                }
            }
        }
        .guitarReadWidth($containerWidth)
        .guitarWidePage(isRegular: true)
    }

    private var masterColumn: some View {
        VStack(alignment: .leading, spacing: 14) {
            filterChips
            dropZoneCard

            if !visibleImported.isEmpty {
                SectionHeader("Đã nhập", icon: "doc.text.image", tint: GuitarTheme.mint) {
                    Text("\(visibleImported.count)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                }
                VStack(spacing: 10) {
                    ForEach(visibleImported) { record in
                        wideImportedRow(record)
                    }
                }
            }

            if !visibleSongs.isEmpty {
                SectionHeader("Bài hát", icon: "music.note", tint: GuitarTheme.gold) {
                    Text("\(visibleSongs.count)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                }
                VStack(spacing: 10) {
                    ForEach(visibleSongs) { song in
                        let selected = selection == .lesson(song.id)
                        builtInLessonRow(
                            song,
                            badge: song.track == .fingerstyle ? "Fingerstyle" : "Giai điệu",
                            tint: GuitarTheme.gold,
                            isSelected: selected
                        ) {
                            selection = .lesson(song.id)
                        }
                    }
                }
            }

            if !visibleStrums.isEmpty {
                SectionHeader("Điệu quạt", icon: "guitars.fill", tint: GuitarTheme.teal) {
                    Text("\(visibleStrums.count)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.muted)
                }
                VStack(spacing: 10) {
                    ForEach(visibleStrums) { item in
                        let selected = selection == .lesson(item.id)
                        builtInLessonRow(
                            item,
                            badge: styleLabel(item.style),
                            tint: GuitarTheme.teal,
                            isSelected: selected
                        ) {
                            selection = .lesson(item.id)
                        }
                    }
                }
            }

            if visibleImported.isEmpty && visibleSongs.isEmpty && visibleStrums.isEmpty {
                BentoCard {
                    VStack(spacing: 10) {
                        Text("Chưa có bài trong mục này")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(GuitarTheme.muted)
                        Button("Nhập ảnh hoặc PDF", action: onImport)
                            .buttonStyle(GuitarButtonStyle(primary: false))
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(LibraryFilter.allCases) { item in
                    let active = filter == item
                    Button {
                        filter = item
                    } label: {
                        Text(item.title)
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(active ? GuitarTheme.onMint : GuitarTheme.muted)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .background(active ? GuitarTheme.mint : GuitarTheme.surface, in: Capsule())
                            .overlay(Capsule().stroke(.white.opacity(active ? 0 : 0.08), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
    }

    private var dropZoneCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button(action: onImport) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isDropTargeted ? GuitarTheme.mint.opacity(0.24) : GuitarTheme.primary.opacity(0.22))
                            .frame(width: 44, height: 44)
                        if isDropImporting {
                            ProgressView().tint(GuitarTheme.mint)
                        } else {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.body.weight(.bold))
                                .foregroundStyle(isDropTargeted ? GuitarTheme.mint : GuitarTheme.lavender)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Kéo thả ảnh hoặc PDF")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                        Text("Tự nhận dạng tab hoặc khuông nhạc")
                            .font(.caption)
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    Spacer()
                }
                .padding(14)
                .background(
                    isDropTargeted ? GuitarTheme.mint.opacity(0.10) : GuitarTheme.surface,
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(
                            isDropTargeted ? GuitarTheme.mint : GuitarTheme.lavender.opacity(0.35),
                            style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                        )
                )
            }
            .buttonStyle(.plain)
            .dropDestination(for: Data.self) { items, _ in
                handleDroppedData(items)
            } isTargeted: { targeted in
                isDropTargeted = targeted
            }

            if let dropError {
                GuitarNotice(message: dropError, icon: "exclamationmark.triangle.fill")
            }
        }
    }

    @ViewBuilder
    private var detailColumn: some View {
        if let selected = selectedContent {
            let lesson = selected.lesson
            BentoCard(padding: 22) {
                VStack(alignment: .leading, spacing: 18) {
                    // Badges & tempo
                    HStack(spacing: 8) {
                        if let record = selected.importedRecord {
                            badgePill(record.sourceKind == "sheet" ? "SHEET" : "TAB", fill: GuitarTheme.mint, text: GuitarTheme.onMint)
                        } else if let style = lesson.style {
                            badgePill(styleLabel(style), fill: GuitarTheme.teal.opacity(0.2), text: GuitarTheme.teal)
                        } else {
                            badgePill(lesson.track.rawValue, fill: GuitarTheme.track(lesson.track).opacity(0.2), text: GuitarTheme.track(lesson.track))
                        }

                        badgePill("\(lesson.tempo) BPM", fill: GuitarTheme.raised, text: GuitarTheme.ink)
                        badgePill("\(lesson.barCount) ô nhịp", fill: GuitarTheme.raised, text: GuitarTheme.muted)
                        Spacer()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(lesson.title)
                            .font(.system(.title, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)

                        if let credit = lesson.credit {
                            Text(credit.displayLine)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(GuitarTheme.muted)
                        } else if !lesson.detail.isEmpty {
                            Text(lesson.detail)
                                .font(.subheadline)
                                .foregroundStyle(GuitarTheme.muted)
                        }
                    }

                    if !lesson.coaching.isEmpty {
                        Label(lesson.coaching, systemImage: "lightbulb.fill")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(GuitarTheme.lavender)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(GuitarTheme.raised.opacity(0.65), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    // First bar preview
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Ô nhịp 1")
                                .font(.system(.subheadline, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.muted)
                            Spacer()
                            Picker("Ký hiệu", selection: $previewNotation) {
                                ForEach(GuitarNotation.allCases, id: \.self) { item in
                                    Text(item == .tab ? "Tab" : "Khuông").tag(item)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(maxWidth: 180)
                        }

                        GuitarScoreView(
                            lesson: lesson,
                            bar: 0,
                            notation: previewNotation,
                            highlightedTick: nil
                        ) { _ in }
                        .padding(10)
                        .background(GuitarTheme.background.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    if let source = lesson.credit?.source, let url = URL(string: source) {
                        Link(destination: url) {
                            Label("Nguồn bản nhạc", systemImage: "arrow.up.right.square")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(GuitarTheme.teal)
                        }
                    }

                    HStack(spacing: 12) {
                        Button("Luyện") {
                            open(.lesson(lesson.id))
                        }
                        .buttonStyle(GuitarButtonStyle(primary: false))

                        Button("Chơi theo") {
                            open(.playAlong(lesson.id))
                        }
                        .buttonStyle(GuitarButtonStyle(primary: true))
                    }

                    if let record = selected.importedRecord {
                        Button {
                            open(.imported(record.id))
                        } label: {
                            Label("Mở trình chỉnh sửa & ảnh gốc", systemImage: "pencil.and.outline")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(GuitarTheme.mint)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        } else {
            BentoCard {
                Text("Chọn một bài hát để xem trước")
                    .font(.headline)
                    .foregroundStyle(GuitarTheme.muted)
                    .frame(maxWidth: .infinity, minHeight: 200)
            }
        }
    }

    // MARK: - Rows

    private func wideImportedRow(_ record: ImportedTabRecord) -> some View {
        let isSelected = selection == .imported(record.id)
        return Button {
            selection = .imported(record.id)
        } label: {
            importedCardContent(record, isSelected: isSelected)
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

    private func recordCard(_ record: ImportedTabRecord) -> some View {
        Button { open(.imported(record.id)) } label: {
            importedCardContent(record, isSelected: false)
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

    private func importedCardContent(_ record: ImportedTabRecord, isSelected: Bool) -> some View {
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
            .frame(width: 56, height: 56)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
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
                .foregroundStyle(isSelected ? GuitarTheme.mint : GuitarTheme.muted)
        }
        .padding(12)
        .background(
            isSelected ? GuitarTheme.primary.opacity(0.22) : GuitarTheme.surface,
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isSelected ? GuitarTheme.mint : .white.opacity(0.05), lineWidth: isSelected ? 1.8 : 1)
        )
    }

    private func builtInLessonRow(
        _ lesson: GuitarLesson,
        badge: String,
        tint: Color,
        isSelected: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: lesson.style != nil ? "guitars.fill" : "music.note")
                    .font(.body.weight(.bold))
                    .foregroundStyle(tint)
                    .frame(width: 44, height: 44)
                    .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(lesson.title)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)

                    if let composer = lesson.credit?.composer {
                        Text(composer)
                            .font(.caption)
                            .foregroundStyle(GuitarTheme.muted)
                            .lineLimit(1)
                    } else {
                        Text(lesson.detail)
                            .font(.caption)
                            .foregroundStyle(GuitarTheme.muted)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 4)

                Text(badge)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(tint.opacity(0.15), in: Capsule())

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isSelected ? GuitarTheme.mint : GuitarTheme.muted)
            }
            .padding(12)
            .background(
                isSelected ? GuitarTheme.primary.opacity(0.22) : GuitarTheme.surface,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? GuitarTheme.mint : .white.opacity(0.05), lineWidth: isSelected ? 1.8 : 1)
            )
        }
        .buttonStyle(.plain)
    }

    private func badgePill(_ text: String, fill: Color, text textColor: Color) -> some View {
        Text(text)
            .font(.caption.weight(.bold))
            .foregroundStyle(textColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(fill, in: Capsule())
    }

    private func styleLabel(_ style: String?) -> String {
        switch style {
        case "pop": "Pop"
        case "ballad": "Ballad"
        case "slowrock": "Slow Rock"
        case "valse": "Valse 3/4"
        case "bolero": "Bolero"
        case "reggae": "Reggae"
        case "bossa": "Bossa Nova"
        case "rumba": "Rumba"
        case "flamenco": "Flamenco"
        default: "Điệu quạt"
        }
    }

    // MARK: - Data & Drop Handling

    private func ensureValidSelection() {
        if let selection {
            switch selection {
            case .imported(let id):
                if visibleImported.contains(where: { $0.id == id }) { return }
            case .lesson(let id):
                if (visibleSongs + visibleStrums).contains(where: { $0.id == id }) { return }
            }
        }
        if let first = visibleImported.first {
            selection = .imported(first.id)
        } else if let first = visibleSongs.first {
            selection = .lesson(first.id)
        } else if let first = visibleStrums.first {
            selection = .lesson(first.id)
        } else {
            selection = nil
        }
    }

    private func handleDroppedData(_ items: [Data]) -> Bool {
        guard let first = items.first else { return false }
        dropError = nil
        isDropImporting = true

        Task {
            do {
                let images = try extractImages(from: first)
                guard !images.isEmpty else {
                    await MainActor.run {
                        isDropImporting = false
                        dropError = "Chỉ hỗ trợ ảnh hoặc PDF."
                    }
                    return
                }
                let result = try await ImportPipeline.run(images: images, mode: .auto, title: "Tab kéo thả")
                await MainActor.run {
                    let saved = store.save(
                        lesson: result.lesson,
                        sourceKind: result.sourceKind,
                        warnings: result.warnings,
                        overlayBoxes: result.overlayBoxes,
                        pageImages: result.pageImages
                    )
                    isDropImporting = false
                    filter = .all
                    selection = .imported(saved.id)
                }
            } catch {
                await MainActor.run {
                    isDropImporting = false
                    dropError = error.localizedDescription
                }
            }
        }
        return true
    }

    private func extractImages(from data: Data) throws -> [UIImage] {
        if data.starts(with: Data("%PDF".utf8)) {
            return try ImportPipeline.pdfPages(data: data)
        }
        if let image = UIImage(data: data) {
            return [image]
        }
        if let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           let url = URL(string: text), url.isFileURL {
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            let fileData = try Data(contentsOf: url)
            if url.pathExtension.lowercased() == "pdf" || fileData.starts(with: Data("%PDF".utf8)) {
                return try ImportPipeline.pdfPages(data: fileData)
            }
            if let image = UIImage(data: fileData) {
                return [image]
            }
        }
        return []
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
