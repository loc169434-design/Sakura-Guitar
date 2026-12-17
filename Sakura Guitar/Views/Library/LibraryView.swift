import SwiftUI

private enum LibraryFilter: String, CaseIterable, Identifiable {
    case all, vietFolkTet, strumStyles, fingerstyle, imported

    var id: Self { self }

    var title: String {
        switch self {
        case .all: String(localized: "Tất cả")
        case .vietFolkTet: String(localized: "Năm mới · Tết & Dân ca")
        case .strumStyles: String(localized: "Điệu quạt")
        case .fingerstyle: "Fingerstyle"
        case .imported: String(localized: "Đã quét")
        }
    }
}

private enum LibrarySelection: Equatable, Hashable {
    case imported(UUID)
    case lesson(String)
}

struct LibraryView: View {
    let store: ImportedTabStore
    var isSubscriber: Bool = false
    var quotaStore: TabScanQuotaStore = TabScanQuotaStore()
    var onOpenPaywall: (() -> Void)? = nil
    let open: (GuitarRoute) -> Void
    let onImport: () -> Void

    @AppStorage(TabScanQuotaStore.countKey) private var storedScanCount = 0
    @AppStorage(TabScanQuotaStore.dateKey) private var storedScanDate = ""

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
        let _ = storedScanCount
        let _ = storedScanDate
        let remaining = quotaStore.remaining(isPro: isSubscriber)
        return Button(action: onImport) {
            HStack(spacing: 6) {
                SakuraIcon(.scanTab, size: 15, color: .white)
                Text("Quét Tab")
                    .font(.system(.caption, design: .rounded, weight: .bold))
                if !isSubscriber {
                    Text("\(remaining)/\(TabScanQuotaStore.freeDailyLimit)")
                        .font(.system(size: 10, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(remaining > 0 ? GuitarTheme.primaryDeep : GuitarTheme.pink)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Color.white.opacity(0.92), in: Capsule())
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, compact ? 12 : 15)
            .frame(height: compact ? 34 : 38)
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
        .accessibilityLabel(
            isSubscriber
                ? "Quét Tab từ Ảnh hoặc PDF không giới hạn"
                : "Quét Tab từ Ảnh hoặc PDF, còn \(remaining) trên \(TabScanQuotaStore.freeDailyLimit) lượt hôm nay"
        )
    }

    private func searchPill(compact: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.caption.weight(.bold))
                .foregroundStyle(GuitarTheme.muted)

            TextField("Tìm bài hát, nghệ sĩ...", text: $searchText)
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
        .frame(height: compact ? 36 : 40)
        .background(
            Capsule()
                .fill(GuitarTheme.surface)
                .shadow(color: Color.black.opacity(0.03), radius: 6, x: 0, y: 2)
        )
        .overlay(
            Capsule()
                .stroke(searchText.isEmpty ? GuitarTheme.border : GuitarTheme.chipActive, lineWidth: 1)
        )
    }

    private func artistFilterStrip(compact: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                let allActive = selectedArtist == nil
                Button {
                    selectedArtist = nil
                } label: {
                    Text("Tất cả nghệ sĩ")
                        .font(.system(.caption2, design: .rounded, weight: allActive ? .bold : .semibold))
                        .foregroundStyle(allActive ? .white : GuitarTheme.chipInactiveText)
                        .padding(.horizontal, 11)
                        .frame(height: compact ? 28 : 30)
                        .background(
                            allActive ? GuitarTheme.chipActive : GuitarTheme.surface,
                            in: Capsule()
                        )
                        .overlay {
                            if !allActive {
                                Capsule().stroke(GuitarTheme.border, lineWidth: 1)
                            }
                        }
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
                                        GuitarTheme.surfaceMuted
                                    }
                                }
                                .clipShape(Circle())
                                .overlay(Circle().stroke(active ? Color.white.opacity(0.4) : GuitarTheme.border, lineWidth: 0.8))

                            Text(item.artist)
                                .font(.system(.caption2, design: .rounded, weight: active ? .bold : .semibold))
                                .foregroundStyle(active ? .white : GuitarTheme.chipInactiveText)
                                .lineLimit(1)

                            Text("\(item.count)")
                                .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(active ? GuitarTheme.chipActive : GuitarTheme.inkSecondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(
                                    active ? Color.white.opacity(0.92) : GuitarTheme.surfaceMuted,
                                    in: Capsule()
                                )
                        }
                        .padding(.leading, 4)
                        .padding(.trailing, 9)
                        .frame(height: compact ? 28 : 30)
                        .background(
                            active ? GuitarTheme.chipActive : GuitarTheme.surface,
                            in: Capsule()
                        )
                        .overlay {
                            if !active {
                                Capsule().stroke(GuitarTheme.border, lineWidth: 1)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 1)
        }
    }

    private var shouldShowDropZoneCard: Bool {
        (filter == .imported && visibleImported.isEmpty) || isDropTargeted || isDropImporting || dropError != nil
    }

    // MARK: - Landscape Grid (iPhone Landscape / Compact Split)

    private func landscapeGridBody(width: CGFloat, isCompactHeight: Bool) -> some View {
        let cols = Array(
            repeating: GridItem(.flexible(), spacing: 12, alignment: .top),
            count: width >= 900 ? 3 : 2
        )

        return ScrollView(showsIndicators: false) {
            LazyVStack(alignment: .leading, spacing: 14) {
                if shouldShowDropZoneCard {
                    dropZoneCard
                }

                if filter == .all || filter == .imported {
                    if !visibleImported.isEmpty {
                        SectionHeader(String(localized: "Đã quét"), icon: "doc.text.image", tint: GuitarTheme.mint) {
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
                    SectionHeader(String(localized: "Bài hát"), icon: "music.note", tint: GuitarTheme.gold) {
                        Text("\(visibleSongs.count) bài")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                    }

                    LazyVGrid(columns: cols, spacing: 12) {
                        ForEach(visibleSongs) { song in
                            songCard(
                                song,
                                badge: song.track == .fingerstyle ? "Fingerstyle" : String(localized: "Giai điệu"),
                                tint: song.track == .fingerstyle ? GuitarTheme.pink : GuitarTheme.gold,
                                isSelected: false,
                                onTapCard: { open(.lesson(song.id)) },
                                onPlayNow: { open(.playAlong(song.id)) }
                            )
                        }
                    }
                }

                if !visibleStrums.isEmpty {
                    SectionHeader(String(localized: "Điệu quạt"), icon: "guitars.fill", tint: GuitarTheme.teal) {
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
                    if shouldShowDropZoneCard {
                        dropZoneCard
                    }

                    if !visibleImported.isEmpty {
                        SectionHeader(String(localized: "Đã quét"), icon: "doc.text.image", tint: GuitarTheme.mint) {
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
                        SectionHeader(String(localized: "Bài hát"), icon: "music.note", tint: GuitarTheme.gold) {
                            Text("\(visibleSongs.count)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.muted)
                        }
                        LazyVGrid(columns: cols, spacing: 12) {
                            ForEach(visibleSongs) { song in
                                let isSelected = selection == .lesson(song.id)
                                songCard(
                                    song,
                                    badge: song.track == .fingerstyle ? "Fingerstyle" : String(localized: "Giai điệu"),
                                    tint: song.track == .fingerstyle ? GuitarTheme.pink : GuitarTheme.gold,
                                    isSelected: isSelected,
                                    onTapCard: { selection = .lesson(song.id) },
                                    onPlayNow: { open(.playAlong(song.id)) }
                                )
                            }
                        }
                    }

                    if !visibleStrums.isEmpty {
                        SectionHeader(String(localized: "Điệu quạt"), icon: "guitars.fill", tint: GuitarTheme.teal) {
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

                    if visibleImported.isEmpty && visibleSongs.isEmpty && visibleStrums.isEmpty && !shouldShowDropZoneCard {
                        if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedArtist != nil {
                            emptySearchCard
                        } else {
                            VStack(spacing: 10) {
                                Text("Chưa có bài")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(GuitarTheme.muted)
                                Button("Quét Tab", action: onImport)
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
            .frame(width: min(480, max(350, width * 0.40)))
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
                return "\(artist) · \(year)"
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
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(GuitarTheme.chipInactiveText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(GuitarTheme.surfaceMuted, in: Capsule())

                Text("\(lesson.tempo) BPM")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.inkSecondary)

                Spacer(minLength: 4)

                Button(action: onPlayNow) {
                    HStack(spacing: 4) {
                        SakuraIcon(.play, size: 11, color: .white)
                        Text("Chơi")
                    }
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
            cardShape
                .fill(isSelected ? GuitarTheme.mintSoft.opacity(0.35) : GuitarTheme.surface)
                .shadow(color: Color.black.opacity(0.04), radius: 10, x: 0, y: 3)
        }
        .overlay {
            cardShape.stroke(isSelected ? GuitarTheme.primary : GuitarTheme.border, lineWidth: isSelected ? 1.5 : 1)
        }
        .contentShape(cardShape)
        .onTapGesture(perform: onTapCard)
    }

    private var filterChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(LibraryFilter.allCases) { item in
                    SakuraFilterChip(
                        title: item.title,
                        isSelected: filter == item
                    ) {
                        filter = item
                    }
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
                            .frame(width: 44, height: 44)
                        if isDropImporting {
                            ProgressView().tint(GuitarTheme.primary)
                        } else {
                            SakuraIcon(.scanTab, size: 20, color: GuitarTheme.primary)
                        }
                    }

                    Text("Thả ảnh / PDF hoặc chạm để quét Tab")
                        .font(.system(.subheadline, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)

                    Spacer()
                }
                .padding(14)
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

    private func detailMetaLine(for lesson: GuitarLesson) -> String {
        if let credit = lesson.credit {
            let author = resolvedArtist(for: lesson) ?? credit.composer
            if let year = credit.year {
                return "\(author) · \(year) · \(lesson.tempo) BPM"
            }
            return "\(author) · \(lesson.tempo) BPM"
        }
        return "\(lesson.tempo) BPM · \(lesson.barCount) ô nhịp"
    }

    @ViewBuilder
    private var detailColumn: some View {
        if let selected = selectedContent {
            let lesson = selected.lesson
            let previewTint = lesson.style != nil ? GuitarTheme.teal : GuitarTheme.track(lesson.track)
            let previewBars = Array(0..<min(2, max(1, lesson.barCount)))

            VStack(alignment: .leading, spacing: 12) {
                if let credit = lesson.credit {
                    let assetName = credit.portraitAsset ?? LessonArtwork.forLesson(lesson)
                    HStack(alignment: .center, spacing: 12) {
                        Color.clear
                            .frame(width: 64, height: 64)
                            .overlay {
                                if let portrait = UIImage(named: assetName) {
                                    Image(uiImage: portrait)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    GuitarTheme.raised
                                }
                            }
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(GuitarTheme.border, lineWidth: 1.5)
                            )
                            .shadow(color: GuitarTheme.ink.opacity(0.08), radius: 5, y: 2)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                badgePill(
                                    NSLocalizedString(lesson.track.rawValue, comment: "Track"),
                                    fill: GuitarTheme.surfaceMuted,
                                    text: GuitarTheme.chipInactiveText
                                )
                                badgePill(
                                    String(localized: "\(lesson.barCount) ô"),
                                    fill: GuitarTheme.surfaceMuted,
                                    text: GuitarTheme.inkSecondary
                                )
                            }

                            Text(lesson.title)
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.ink)
                                .lineLimit(2)

                            Text(detailMetaLine(for: lesson))
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.muted)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                } else {
                    HStack(alignment: .center, spacing: 12) {
                        LessonArtView(
                            spec: LessonArtwork.coverSpec(forLesson: lesson),
                            height: 64,
                            cornerRadius: 14,
                            tint: previewTint,
                            fallbackIcon: lesson.style != nil ? "guitars.fill" : "music.note"
                        )
                        .frame(width: 88)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                if let record = selected.importedRecord {
                                    badgePill(record.sourceKind == "sheet" ? "SHEET" : "TAB", fill: GuitarTheme.mintSoft, text: GuitarTheme.primary)
                                } else if let style = lesson.style {
                                    badgePill(styleLabel(style), fill: GuitarTheme.surfaceMuted, text: GuitarTheme.chipInactiveText)
                                } else {
                                    badgePill(lesson.track.rawValue, fill: GuitarTheme.surfaceMuted, text: GuitarTheme.chipInactiveText)
                                }
                            }

                            Text(lesson.title)
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .foregroundStyle(GuitarTheme.ink)
                                .lineLimit(2)

                            Text(detailMetaLine(for: lesson))
                                .font(.caption.weight(.semibold).monospacedDigit())
                                .foregroundStyle(GuitarTheme.muted)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(previewBars.count > 1 ? String(localized: "Ô nhịp 1–\(previewBars.count)") : String(localized: "Ô nhịp 1"))
                            .font(.system(.caption, design: .rounded, weight: .bold))
                            .foregroundStyle(GuitarTheme.inkSecondary)
                        Spacer()
                        SakuraSegmentedControl(
                            selection: $previewNotation,
                            options: GuitarNotation.allCases.map { item in
                                SakuraSegmentOption(
                                    value: item,
                                    title: item == .tab ? "Tab" : String(localized: "Khuông"),
                                    icon: item == .tab ? .tabStaff : .songs
                                )
                            },
                            compact: true
                        )
                    }

                    VStack(spacing: 10) {
                        ForEach(previewBars, id: \.self) { barIndex in
                            GuitarScoreView(
                                lesson: lesson,
                                bar: barIndex,
                                notation: previewNotation,
                                highlightedTick: nil
                            ) { _ in }
                        }
                    }
                    .padding(10)
                    .background(GuitarTheme.subSurface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(GuitarTheme.border, lineWidth: 1))
                }

                HStack(spacing: 12) {
                    Button("Luyện") {
                        open(.lesson(lesson.id))
                    }
                    .buttonStyle(GuitarButtonStyle(primary: false, minHeight: 46))

                    Button {
                        open(.playAlong(lesson.id))
                    } label: {
                        HStack(spacing: 7) {
                            SakuraIcon(.play, size: 14, color: .white)
                            Text("Chơi ngay")
                        }
                    }
                    .buttonStyle(GuitarButtonStyle(primary: true, minHeight: 46))
                }

                if let record = selected.importedRecord {
                    Button {
                        open(.imported(record.id))
                    } label: {
                        Label("Ảnh gốc & chỉnh sửa", systemImage: "pencil.and.outline")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(GuitarTheme.teal)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .guitarCard(padding: 16)
        } else {
            Text("Chọn bài hát")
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
        default: String(localized: "Điệu quạt")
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
        guard quotaStore.canScan(isPro: isSubscriber) else {
            dropError = nil
            onOpenPaywall?()
            return false
        }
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
                    quotaStore.recordSuccessfulScan(isPro: isSubscriber)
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
