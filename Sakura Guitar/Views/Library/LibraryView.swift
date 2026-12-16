import SwiftUI

private enum LibraryFilter: String, CaseIterable, Identifiable {
    case all, vietFolkTet, strumStyles, fingerstyle, imported

    var id: Self { self }

    var title: String {
        switch self {
        case .all: "Tất cả"
        case .vietFolkTet: "Năm mới · Tết & Dân ca"
        case .strumStyles: "Điệu quạt"
        case .fingerstyle: "Fingerstyle"
        case .imported: "Đã quét"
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

    private static var initialFilter: LibraryFilter {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "libraryFilter").flatMap(LibraryFilter.init(rawValue:)) ?? .all
        #else
        return .all
        #endif
    }

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var thumbnails: [UUID: UIImage] = [:]
    @State private var curriculum = Curriculum.bundled()
    @State private var filter: LibraryFilter = Self.initialFilter
    @State private var searchText: String = ""
    @State private var selectedArtist: String?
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
        guard let curriculum else { return [] }
        let allCredited = curriculum.lessons.filter { $0.credit != nil }
        guard let songsUnit = curriculum.units.first(where: { $0.id == "songs" }) else {
            return allCredited
        }
        let rank = Dictionary(uniqueKeysWithValues: songsUnit.items.enumerated().map { ($1, $0) })
        return allCredited.sorted { lhs, rhs in
            (rank[lhs.id] ?? Int.max) < (rank[rhs.id] ?? Int.max)
        }
    }

    private var strumLessons: [GuitarLesson] {
        (curriculum?.lessons ?? []).filter { $0.style != nil }
    }

    private struct ArtistChipItem: Identifiable, Hashable {
        let artist: String
        let assetName: String?
        let count: Int

        var id: String { artist }
    }

    private func resolvedArtist(for lesson: GuitarLesson) -> String? {
        guard let credit = lesson.credit else { return nil }
        let candidate = (credit.artist?.isEmpty == false ? credit.artist : credit.composer) ?? ""
        let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static let vietFolkAndTetIDs: Set<String> = [
        "song-auld-lang-syne",
        "song-radetzky-new-year",
        "song-handel-fireworks",
        "song-ode-to-joy",
        "song-beo-dat-may-troi",
        "song-trong-com",
        "song-ly-cay-bong",
        "song-cay-truc-xinh",
        "song-ly-ngua-o",
        "song-tet-hoi-xuan",
        "song-vivaldi-spring",
        "song-strauss-spring-waltz",
        "strum-newyear-countdown",
        "strum-tet-festival",
    ]

    private var baseSongsForFilter: [GuitarLesson] {
        switch filter {
        case .all:
            creditedSongs
        case .vietFolkTet:
            creditedSongs.filter { Self.vietFolkAndTetIDs.contains($0.id) }
        case .fingerstyle:
            creditedSongs.filter { $0.track == .fingerstyle || ($0.skills?.contains("fingerpicking") ?? false) }
        case .strumStyles, .imported:
            []
        }
    }

    private var artistFilters: [ArtistChipItem] {
        guard filter == .all || filter == .vietFolkTet || filter == .fingerstyle else { return [] }
        var order: [String] = []
        var counts: [String: Int] = [:]
        var assets: [String: String] = [:]

        for song in baseSongsForFilter {
            guard let artist = resolvedArtist(for: song) else { continue }
            if counts[artist] == nil {
                order.append(artist)
            }
            counts[artist, default: 0] += 1
            if assets[artist] == nil {
                assets[artist] = song.credit?.portraitAsset ?? LessonArtwork.forLesson(song)
            }
        }

        let indexed = order.enumerated().map { (idx, artist) in
            (idx, ArtistChipItem(artist: artist, assetName: assets[artist], count: counts[artist] ?? 0))
        }
        return indexed.sorted { lhs, rhs in
            if lhs.1.count != rhs.1.count {
                return lhs.1.count > rhs.1.count
            }
            return lhs.0 < rhs.0
        }.map(\.1)
    }

    private func normalizedSearch(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
    }

    private func matchesSearch(_ lesson: GuitarLesson) -> Bool {
        let query = normalizedSearch(searchText)
        guard !query.isEmpty else { return true }
        var fields: [String] = [lesson.title, lesson.detail, lesson.coaching]
        if let credit = lesson.credit {
            if let artist = credit.artist { fields.append(artist) }
            fields.append(credit.composer)
            if let year = credit.year { fields.append(String(year)) }
            if let eraNote = credit.eraNote { fields.append(eraNote) }
        }
        if let style = lesson.style {
            fields.append(styleLabel(style))
            fields.append(style)
        }
        return fields.contains { normalizedSearch($0).contains(query) }
    }

    private var visibleImported: [ImportedTabRecord] {
        guard selectedArtist == nil else { return [] }
        switch filter {
        case .all, .imported:
            return store.records.filter { matchesSearch($0.lesson) }
        case .vietFolkTet, .fingerstyle, .strumStyles:
            return []
        }
    }

    private var visibleSongs: [GuitarLesson] {
        baseSongsForFilter.filter { song in
            if let selectedArtist, resolvedArtist(for: song) != selectedArtist {
                return false
            }
            return matchesSearch(song)
        }
    }

    private var visibleStrums: [GuitarLesson] {
        guard selectedArtist == nil else { return [] }
        switch filter {
        case .all, .strumStyles:
            return strumLessons.filter { matchesSearch($0) }
        case .vietFolkTet:
            return strumLessons.filter { Self.vietFolkAndTetIDs.contains($0.id) && matchesSearch($0) }
        case .fingerstyle, .imported:
            return []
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
        GeometryReader { proxy in
            let isCompactHeight = proxy.size.height < 520
            let showMasterDetail = isWide && proxy.size.width >= 820

            VStack(spacing: 0) {
                header(width: proxy.size.width, isCompactHeight: isCompactHeight)
                if showMasterDetail {
                    wideMasterDetailBody(width: proxy.size.width)
                } else {
                    landscapeGridBody(width: proxy.size.width, isCompactHeight: isCompactHeight)
                }
            }
            .frame(maxWidth: GuitarTheme.canvasMaxWidth)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .dropDestination(for: Data.self) { items, _ in
            handleDroppedData(items)
        } isTargeted: { targeted in
            isDropTargeted = targeted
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
        .onChange(of: filter) { _, newFilter in
            if newFilter == .strumStyles || newFilter == .imported {
                selectedArtist = nil
            }
            ensureValidSelection()
        }
        .onChange(of: searchText) { _, _ in
            ensureValidSelection()
        }
        .onChange(of: selectedArtist) { _, _ in
            ensureValidSelection()
        }
    }

    private func header(width: CGFloat, isCompactHeight: Bool) -> some View {
        VStack(alignment: .leading, spacing: isCompactHeight ? 6 : 8) {
            if width >= 720 {
                HStack(spacing: 10) {
                    filterChips
                    searchPill(compact: isCompactHeight)
                        .frame(minWidth: 190, maxWidth: isWide ? 340 : 250)
                    Spacer(minLength: 4)
                    scanTabButton(compact: isCompactHeight)
                }
            } else {
                HStack(spacing: 10) {
                    filterChips
                    Spacer(minLength: 4)
                    scanTabButton(compact: true)
                }
                searchPill(compact: true)
            }

            if !artistFilters.isEmpty {
                artistFilterStrip(compact: isCompactHeight)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, isCompactHeight ? 6 : 10)
        .padding(.bottom, isCompactHeight ? 6 : 8)
    }

    private func scanTabButton(compact: Bool) -> some View {
        Button(action: onImport) {
            Label(compact ? "Quét Tab" : "Quét Tab từ Ảnh / PDF", systemImage: "camera.fill")
                .font(.system(.caption, design: .rounded, weight: .bold))
                .foregroundStyle(.white)
                .padding(.horizontal, compact ? 12 : 14)
                .frame(minHeight: compact ? 34 : 38)
                .background {
                    ZStack {
                        Capsule().fill(GuitarTheme.primaryDeep).offset(y: 2.5)
                        Capsule().fill(GuitarTheme.primary)
                    }
                }
                .padding(.bottom, 2.5)
                .frame(minHeight: 44)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel("Quét Tab từ Ảnh hoặc PDF")
    }

    private func searchPill(compact: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.caption.weight(.bold))
                .foregroundStyle(GuitarTheme.muted)

            TextField("Tìm bài hát, nghệ sĩ, năm (vd: Beethoven, 1810)...", text: $searchText)
                .font(.system(.caption, design: .rounded, weight: .medium))
                .foregroundStyle(GuitarTheme.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(GuitarTheme.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Xoá tìm kiếm")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, searchText.isEmpty ? 12 : 2)
        .frame(height: compact ? 38 : 42)
        .background(GuitarTheme.surface, in: Capsule())
        .overlay(
            Capsule()
                .stroke(searchText.isEmpty ? GuitarTheme.border : GuitarTheme.primary, lineWidth: 1.5)
        )
    }

    private func artistFilterStrip(compact: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: "person.crop.circle")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(GuitarTheme.gold)
                    Text("Nghệ sĩ")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.muted)
                }
                .padding(.trailing, 2)

                let allActive = selectedArtist == nil
                Button {
                    selectedArtist = nil
                } label: {
                    Text("Tất cả nghệ sĩ")
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                        .foregroundStyle(allActive ? GuitarTheme.primaryDeep : GuitarTheme.ink)
                        .padding(.horizontal, 10)
                        .frame(height: compact ? 28 : 32)
                        .background(
                            allActive ? GuitarTheme.mintSoft : GuitarTheme.surface,
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .stroke(allActive ? GuitarTheme.primary : GuitarTheme.border, lineWidth: 1.3)
                        )
                        .frame(minHeight: 44)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)

                ForEach(artistFilters) { item in
                    let active = selectedArtist == item.artist
                    Button {
                        selectedArtist = active ? nil : item.artist
                    } label: {
                        HStack(spacing: 6) {
                            Color.clear
                                .frame(width: compact ? 20 : 22, height: compact ? 20 : 22)
                                .overlay {
                                    if let assetName = item.assetName, let uiImage = UIImage(named: assetName) {
                                        Image(uiImage: uiImage)
                                            .resizable()
                                            .scaledToFill()
                                    } else {
                                        GuitarTheme.raised
                                    }
                                }
                                .clipShape(Circle())
                                .overlay(Circle().stroke(GuitarTheme.border, lineWidth: 0.8))

                            Text(item.artist)
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                                .foregroundStyle(active ? GuitarTheme.primaryDeep : GuitarTheme.ink)
                                .lineLimit(1)

                            Text("\(item.count)")
                                .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(active ? GuitarTheme.primaryDeep : GuitarTheme.muted)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(
                                    active ? GuitarTheme.surface.opacity(0.9) : GuitarTheme.raised,
                                    in: Capsule()
                                )
                        }
                        .padding(.leading, 4)
                        .padding(.trailing, 9)
                        .frame(height: compact ? 28 : 32)
                        .background(
                            active ? GuitarTheme.mintSoft : GuitarTheme.surface,
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .stroke(active ? GuitarTheme.primary : GuitarTheme.border, lineWidth: 1.3)
                        )
                        .frame(minHeight: 44)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 1)
        }
    }

    // MARK: - Landscape Grid (iPhone Landscape / Compact Split)

    private func landscapeGridBody(width: CGFloat, isCompactHeight: Bool) -> some View {
        let cols = Array(
            repeating: GridItem(.flexible(), spacing: 12, alignment: .top),
            count: width >= 900 ? 3 : 2
        )

        return ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 14) {
                if filter == .imported || isWide || isDropTargeted || isDropImporting || dropError != nil {
                    dropZoneCard
                }

                if filter == .all || filter == .imported {
                    if !visibleImported.isEmpty {
                        SectionHeader("Đã quét", icon: "doc.text.image", tint: GuitarTheme.mint) {
                            Text("\(visibleImported.count)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.muted)
                        }

                        LazyVGrid(columns: cols, spacing: 12) {
                            ForEach(visibleImported) { record in
                                songCard(
                                    record.lesson,
                                    badge: record.sourceKind == "sheet" ? "SHEET" : "TAB",
                                    tint: GuitarTheme.mint,
                                    isSelected: false,
                                    thumbnail: thumbnails[record.id],
                                    onTapCard: { open(.imported(record.id)) },
                                    onPlayNow: { open(.playAlong(record.lesson.id)) }
                                )
                                .contextMenu {
                                    Button(role: .destructive) {
                                        store.delete(id: record.id)
                                    } label: {
                                        Label("Xoá", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }
                }

                if !visibleSongs.isEmpty {
                    SectionHeader("Bài hát", icon: "music.note", tint: GuitarTheme.gold) {
                        Text("\(visibleSongs.count) bài")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                    }

                    LazyVGrid(columns: cols, spacing: 12) {
                        ForEach(visibleSongs) { song in
                            songCard(
                                song,
                                badge: song.track == .fingerstyle ? "Fingerstyle" : "Giai điệu",
                                tint: song.track == .fingerstyle ? GuitarTheme.pink : GuitarTheme.gold,
                                isSelected: false,
                                onTapCard: { open(.lesson(song.id)) },
                                onPlayNow: { open(.playAlong(song.id)) }
                            )
                        }
                    }
                }

                if !visibleStrums.isEmpty {
                    SectionHeader("Điệu quạt", icon: "guitars.fill", tint: GuitarTheme.teal) {
                        Text("\(visibleStrums.count) điệu")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                    }

                    LazyVGrid(columns: cols, spacing: 12) {
                        ForEach(visibleStrums) { item in
                            songCard(
                                item,
                                badge: styleLabel(item.style),
                                tint: GuitarTheme.teal,
                                isSelected: false,
                                onTapCard: { open(.lesson(item.id)) },
                                onPlayNow: { open(.playAlong(item.id)) }
                            )
                        }
                    }
                }

                if visibleImported.isEmpty && visibleSongs.isEmpty && visibleStrums.isEmpty && filter != .imported {
                    emptySearchCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 20)
        }
    }

    // MARK: - iPad Landscape Master-Detail

    private func wideMasterDetailBody(width: CGFloat) -> some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 2)

        return HStack(alignment: .top, spacing: 18) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    dropZoneCard

                    if !visibleImported.isEmpty {
                        SectionHeader("Đã quét", icon: "doc.text.image", tint: GuitarTheme.mint) {
                            Text("\(visibleImported.count)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.muted)
                        }
                        LazyVGrid(columns: cols, spacing: 12) {
                            ForEach(visibleImported) { record in
                                let isSelected = selection == .imported(record.id)
                                songCard(
                                    record.lesson,
                                    badge: record.sourceKind == "sheet" ? "SHEET" : "TAB",
                                    tint: GuitarTheme.mint,
                                    isSelected: isSelected,
                                    thumbnail: thumbnails[record.id],
                                    onTapCard: { selection = .imported(record.id) },
                                    onPlayNow: { open(.playAlong(record.lesson.id)) }
                                )
                                .contextMenu {
                                    Button(role: .destructive) {
                                        store.delete(id: record.id)
                                    } label: {
                                        Label("Xoá", systemImage: "trash")
                                    }
                                }
                            }
                        }
                    }

                    if !visibleSongs.isEmpty {
                        SectionHeader("Bài hát", icon: "music.note", tint: GuitarTheme.gold) {
                            Text("\(visibleSongs.count)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.muted)
                        }
                        LazyVGrid(columns: cols, spacing: 12) {
                            ForEach(visibleSongs) { song in
                                let isSelected = selection == .lesson(song.id)
                                songCard(
                                    song,
                                    badge: song.track == .fingerstyle ? "Fingerstyle" : "Giai điệu",
                                    tint: song.track == .fingerstyle ? GuitarTheme.pink : GuitarTheme.gold,
                                    isSelected: isSelected,
                                    onTapCard: { selection = .lesson(song.id) },
                                    onPlayNow: { open(.playAlong(song.id)) }
                                )
                            }
                        }
                    }

                    if !visibleStrums.isEmpty {
                        SectionHeader("Điệu quạt", icon: "guitars.fill", tint: GuitarTheme.teal) {
                            Text("\(visibleStrums.count)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.muted)
                        }
                        LazyVGrid(columns: cols, spacing: 12) {
                            ForEach(visibleStrums) { item in
                                let isSelected = selection == .lesson(item.id)
                                songCard(
                                    item,
                                    badge: styleLabel(item.style),
                                    tint: GuitarTheme.teal,
                                    isSelected: isSelected,
                                    onTapCard: { selection = .lesson(item.id) },
                                    onPlayNow: { open(.playAlong(item.id)) }
                                )
                            }
                        }
                    }

                    if visibleImported.isEmpty && visibleSongs.isEmpty && visibleStrums.isEmpty {
                        if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedArtist != nil {
                            emptySearchCard
                        } else {
                            VStack(spacing: 10) {
                                Text("Chưa có bài trong mục này")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(GuitarTheme.muted)
                                Button("Quét ảnh hoặc PDF", action: onImport)
                                    .buttonStyle(GuitarButtonStyle(primary: false))
                            }
                            .frame(maxWidth: .infinity)
                            .guitarCard()
                        }
                    }
                }
                .padding(.bottom, 24)
            }
            .frame(maxWidth: .infinity)

            ScrollView(showsIndicators: false) {
                detailColumn
                    .padding(.bottom, 24)
            }
            .frame(width: min(440, max(330, width * 0.36)))
        }
        .padding(.horizontal, 16)
    }

    private var emptySearchCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.title3.weight(.bold))
                .foregroundStyle(GuitarTheme.muted)
            Text("Không tìm thấy bài phù hợp")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(GuitarTheme.ink)
            Button("Xoá bộ lọc") {
                searchText = ""
                selectedArtist = nil
            }
            .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 44))
        }
        .frame(maxWidth: .infinity)
        .guitarCard()
    }

    private func songSubtitle(_ lesson: GuitarLesson) -> String {
        if let credit = lesson.credit {
            let artist = resolvedArtist(for: lesson) ?? credit.composer
            if let year = credit.year {
                return "\(artist) · Năm \(year)"
            }
            return artist
        }
        return lesson.detail
    }

    private func songCard(
        _ lesson: GuitarLesson,
        badge: String,
        tint: Color,
        isSelected: Bool,
        thumbnail: UIImage? = nil,
        onTapCard: @escaping () -> Void,
        onPlayNow: @escaping () -> Void
    ) -> some View {
        let cardShape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                if let thumbnail {
                    Color.clear
                        .frame(width: 78, height: 52)
                        .overlay {
                            Image(uiImage: thumbnail)
                                .resizable()
                                .scaledToFill()
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(GuitarTheme.border.opacity(0.75), lineWidth: 1)
                        )
                        .accessibilityHidden(true)
                } else if let credit = lesson.credit {
                    let assetName = credit.portraitAsset ?? LessonArtwork.forLesson(lesson)
                    Color.clear
                        .frame(width: 54, height: 54)
                        .overlay {
                            if let portrait = UIImage(named: assetName) {
                                Image(uiImage: portrait)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                LinearGradient(
                                    colors: [tint.opacity(0.22), GuitarTheme.raised],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                                .overlay {
                                    Image(systemName: "music.note")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(tint)
                                }
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(GuitarTheme.border.opacity(0.85), lineWidth: 1)
                        )
                        .accessibilityHidden(true)
                } else {
                    LessonArtView(
                        spec: LessonArtwork.coverSpec(forLesson: lesson),
                        height: 52,
                        cornerRadius: 11,
                        tint: tint,
                        fallbackIcon: lesson.style != nil ? "guitars.fill" : "music.note"
                    )
                    .frame(width: 78)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(lesson.title)
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                        .lineLimit(1)
                    Text(songSubtitle(lesson))
                        .font(.caption)
                        .foregroundStyle(GuitarTheme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                Text(badge)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(tint.opacity(0.14), in: Capsule())

                Text("\(lesson.tempo) BPM")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.muted)

                Spacer(minLength: 4)

                Button(action: onPlayNow) {
                    Label("Chơi", systemImage: "play.fill")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(GuitarTheme.primary, in: Capsule())
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                cardShape.fill(isSelected ? GuitarTheme.primaryDeep : GuitarTheme.lip).offset(y: 3)
                cardShape.fill(isSelected ? GuitarTheme.mintSoft : GuitarTheme.surface)
                cardShape.stroke(isSelected ? GuitarTheme.primary : GuitarTheme.border, lineWidth: isSelected ? 2 : 1.5)
            }
        }
        .padding(.bottom, 3)
        .contentShape(cardShape)
        .onTapGesture(perform: onTapCard)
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
                            .foregroundStyle(active ? .white : GuitarTheme.ink)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 36)
                            .background {
                                ZStack {
                                    Capsule().fill(active ? GuitarTheme.primaryDeep : GuitarTheme.lip).offset(y: 2)
                                    Capsule().fill(active ? GuitarTheme.primary : GuitarTheme.surface)
                                    if !active {
                                        Capsule().stroke(GuitarTheme.border, lineWidth: 1.5)
                                    }
                                }
                            }
                            .padding(.bottom, 2)
                            .frame(minHeight: 44)
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .fixedSize(horizontal: true, vertical: false)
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
                            .fill(GuitarTheme.mintSoft)
                            .frame(width: 42, height: 42)
                        if isDropImporting {
                            ProgressView().tint(GuitarTheme.mint)
                        } else {
                            Image(systemName: "arrow.down.doc.fill")
                                .font(.body.weight(.bold))
                                .foregroundStyle(GuitarTheme.mint)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Kéo thả hoặc bấm để quét ảnh / PDF")
                            .font(.system(.subheadline, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)
                        Text("Tự nhận dạng tab hoặc khuông nhạc")
                            .font(.caption)
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    Spacer()
                }
                .padding(12)
                .background(
                    isDropTargeted ? GuitarTheme.mintSoft : GuitarTheme.surface,
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(
                            isDropTargeted ? GuitarTheme.primary : GuitarTheme.border,
                            style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                        )
                )
            }
            .buttonStyle(.plain)

            if let dropError {
                GuitarNotice(message: dropError, icon: "exclamationmark.triangle.fill", tint: GuitarTheme.warning)
            }
        }
    }

    @ViewBuilder
    private var detailColumn: some View {
        if let selected = selectedContent {
            let lesson = selected.lesson
            let previewTint = lesson.style != nil ? GuitarTheme.teal : GuitarTheme.track(lesson.track)
            VStack(alignment: .leading, spacing: 14) {
                if let credit = lesson.credit {
                    let assetName = credit.portraitAsset ?? LessonArtwork.forLesson(lesson)
                    HStack(alignment: .top, spacing: 14) {
                        Color.clear
                            .frame(width: 76, height: 76)
                            .overlay {
                                if let portrait = UIImage(named: assetName) {
                                    Image(uiImage: portrait)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    GuitarTheme.raised
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(GuitarTheme.border, lineWidth: 1.5)
                            )
                            .shadow(color: GuitarTheme.ink.opacity(0.08), radius: 6, y: 2)

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                badgePill(
                                    lesson.track.rawValue,
                                    fill: GuitarTheme.track(lesson.track).opacity(0.14),
                                    text: GuitarTheme.track(lesson.track)
                                )
                                if let year = credit.year {
                                    badgePill(
                                        "Sáng tác năm \(year)",
                                        fill: GuitarTheme.gold.opacity(0.14),
                                        text: GuitarTheme.color(0xB45309)
                                    )
                                }
                            }

                            Text(lesson.title)
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.ink)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(credit.artist ?? credit.composer)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(GuitarTheme.muted)
                                .lineLimit(2)
                        }
                        Spacer(minLength: 0)
                    }

                    HStack(spacing: 8) {
                        badgePill("\(lesson.tempo) BPM", fill: GuitarTheme.raised, text: GuitarTheme.ink)
                        badgePill("\(lesson.barCount) ô nhịp", fill: GuitarTheme.raised, text: GuitarTheme.muted)
                        Spacer()
                    }

                    if let eraNote = credit.eraNote, !eraNote.isEmpty {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "building.columns.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(GuitarTheme.gold)
                                .padding(.top, 2)
                            Text(eraNote)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(GuitarTheme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(GuitarTheme.color(0xFDF8EC), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(GuitarTheme.border, lineWidth: 1)
                        )
                    }
                } else {
                    LessonArtView(
                        spec: LessonArtwork.coverSpec(forLesson: lesson),
                        height: 128,
                        cornerRadius: 16,
                        tint: previewTint,
                        fallbackIcon: lesson.style != nil ? "guitars.fill" : "music.note"
                    )

                    HStack(spacing: 8) {
                        if let record = selected.importedRecord {
                            badgePill(record.sourceKind == "sheet" ? "SHEET" : "TAB", fill: GuitarTheme.mintSoft, text: GuitarTheme.mint)
                        } else if let style = lesson.style {
                            badgePill(styleLabel(style), fill: GuitarTheme.teal.opacity(0.14), text: GuitarTheme.teal)
                        } else {
                            badgePill(lesson.track.rawValue, fill: GuitarTheme.track(lesson.track).opacity(0.14), text: GuitarTheme.track(lesson.track))
                        }

                        badgePill("\(lesson.tempo) BPM", fill: GuitarTheme.raised, text: GuitarTheme.ink)
                        badgePill("\(lesson.barCount) ô nhịp", fill: GuitarTheme.raised, text: GuitarTheme.muted)
                        Spacer()
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(lesson.title)
                            .font(.system(.title2, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.ink)

                        if !lesson.detail.isEmpty {
                            Text(lesson.detail)
                                .font(.subheadline)
                                .foregroundStyle(GuitarTheme.muted)
                        }
                    }
                }

                if !lesson.coaching.isEmpty {
                    Label(lesson.coaching, systemImage: "lightbulb.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(GuitarTheme.ink)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(GuitarTheme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Ô nhịp 1")
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.muted)
                        Spacer()
                        Picker("Ký hiệu", selection: $previewNotation) {
                            ForEach(GuitarNotation.allCases, id: \.self) { item in
                                Text(item == .tab ? "Tab" : "Khuông").tag(item)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 160)
                    }

                    GuitarScoreView(
                        lesson: lesson,
                        bar: 0,
                        notation: previewNotation,
                        highlightedTick: nil
                    ) { _ in }
                    .padding(8)
                    .background(GuitarTheme.ivoryPaper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(GuitarTheme.border, lineWidth: 1))
                }

                HStack(spacing: 12) {
                    Button("Luyện") {
                        open(.lesson(lesson.id))
                    }
                    .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 46))

                    Button {
                        open(.playAlong(lesson.id))
                    } label: {
                        Label("Chơi ngay", systemImage: "play.fill")
                    }
                    .buttonStyle(GuitarButtonStyle(primary: true, minHeight: 46))
                }

                if let record = selected.importedRecord {
                    Button {
                        open(.imported(record.id))
                    } label: {
                        Label("Mở trình chỉnh sửa & ảnh gốc", systemImage: "pencil.and.outline")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(GuitarTheme.teal)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .guitarCard(padding: 18)
        } else {
            Text("Chọn một bài hát để xem trước")
                .font(.headline)
                .foregroundStyle(GuitarTheme.muted)
                .frame(maxWidth: .infinity, minHeight: 200)
                .guitarCard()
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
            isSelected ? GuitarTheme.mintSoft : GuitarTheme.surface,
            in: RoundedRectangle(cornerRadius: 16, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isSelected ? GuitarTheme.primary : GuitarTheme.border, lineWidth: isSelected ? 1.8 : 1.5)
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
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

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
                    .background(tint.opacity(0.14), in: Capsule())

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isSelected ? GuitarTheme.mint : GuitarTheme.muted)
            }
            .padding(12)
            .background(
                isSelected ? GuitarTheme.mintSoft : GuitarTheme.surface,
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(isSelected ? GuitarTheme.primary : GuitarTheme.border, lineWidth: isSelected ? 1.8 : 1.5)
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
