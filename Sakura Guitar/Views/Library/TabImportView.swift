import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct TabImportView: View {
    let store: ImportedTabStore
    var isSubscriber: Bool = false
    var quotaStore: TabScanQuotaStore = TabScanQuotaStore()
    var onOpenPaywall: (() -> Void)? = nil
    let onFinished: (UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage(TabScanQuotaStore.countKey) private var storedScanCount = 0
    @AppStorage(TabScanQuotaStore.dateKey) private var storedScanDate = ""
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var selectedImages: [UIImage] = []
    @State private var showFileImporter = false
    @State private var mode: ImportMode = .auto
    @State private var titleText = ""
    @State private var isRunning = false
    @State private var errorMessage: String?
    @State private var recognitionTask: Task<Void, Never>?
    @State private var isClearingPickerForPDF = false

    private var remainingFreeScans: Int {
        _ = storedScanCount
        _ = storedScanDate
        return quotaStore.remaining(isPro: isSubscriber)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                GuitarTheme.background.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
                        quotaBanner
                        sourceButtons
                        if !selectedImages.isEmpty {
                            thumbnailStrip
                        }
                        titleField
                        modePicker
                        if let errorMessage {
                            Text(errorMessage)
                                .font(.footnote)
                                .foregroundStyle(GuitarTheme.warning)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(GuitarTheme.warning.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                        }
                        Button {
                            runRecognition()
                        } label: {
                            ZStack {
                                Text(!isSubscriber && remainingFreeScans <= 0 ? "Mở khoá Sakura Pro để quét tiếp" : "Nhận dạng")
                                    .opacity(isRunning ? 0.25 : 1)
                                if isRunning {
                                    ProgressView()
                                        .tint(GuitarTheme.onMint)
                                }
                            }
                        }
                        .buttonStyle(GuitarButtonStyle())
                        .disabled((selectedImages.isEmpty && (isSubscriber || remainingFreeScans > 0)) || isRunning)
                        .opacity((selectedImages.isEmpty && (isSubscriber || remainingFreeScans > 0)) ? 0.45 : 1)
                    }
                    .guitarReadablePage()
                }
            }
            .navigationTitle("Nhập Tab & Sheet")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") {
                        cancelRecognition()
                        dismiss()
                    }
                    .foregroundStyle(GuitarTheme.muted)
                }
            }
            .onChange(of: pickerItems) { _, items in
                if items.isEmpty {
                    if isClearingPickerForPDF {
                        isClearingPickerForPDF = false
                    } else {
                        selectedImages = []
                    }
                    return
                }
                Task {
                    await loadPickedPhotos(items)
                }
            }
            .onDisappear {
                cancelRecognition()
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.pdf],
                allowsMultipleSelection: false
            ) { result in
                handlePDFImport(result)
            }
        }
    }

    private var quotaBanner: some View {
        let outOfQuota = !isSubscriber && remainingFreeScans <= 0
        return HStack(spacing: 10) {
            SakuraIcon(
                isSubscriber ? .crown : .scanTab,
                size: 16,
                color: isSubscriber ? GuitarTheme.starGold : (outOfQuota ? GuitarTheme.pink : GuitarTheme.primary)
            )
            .frame(width: 32, height: 32)
            .background(
                isSubscriber ? GuitarTheme.amberSoft : (outOfQuota ? GuitarTheme.roseSoft : GuitarTheme.mintSoft),
                in: RoundedRectangle(cornerRadius: 9, style: .continuous)
            )

            VStack(alignment: .leading, spacing: 2) {
                if isSubscriber {
                    Text("Sakura Pro · Quét Ảnh & PDF TAB không giới hạn")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.ink)
                } else if outOfQuota {
                    Text("Đã hết \(TabScanQuotaStore.freeDailyLimit)/\(TabScanQuotaStore.freeDailyLimit) lượt quét miễn phí hôm nay")
                        .font(.system(.caption, design: .rounded, weight: .bold))
                        .foregroundStyle(GuitarTheme.pink)
                    Text("Chỉ tính lượt khi nhận dạng thành công · Mở Sakura Pro để quét không giới hạn")
                        .font(.system(.caption2, design: .rounded, weight: .medium))
                        .foregroundStyle(GuitarTheme.muted)
                } else {
                    Text("Miễn phí hôm nay: Còn \(remainingFreeScans)/\(TabScanQuotaStore.freeDailyLimit) lượt quét")
                        .font(.system(.caption, design: .rounded, weight: .bold).monospacedDigit())
                        .foregroundStyle(GuitarTheme.ink)
                    Text("Lượt lỗi hoặc huỷ không bị trừ · Sakura Pro quét không giới hạn")
                        .font(.system(.caption2, design: .rounded, weight: .medium))
                        .foregroundStyle(GuitarTheme.muted)
                }
            }

            Spacer(minLength: 4)

            if !isSubscriber, let onOpenPaywall {
                Button {
                    cancelRecognition()
                    dismiss()
                    onOpenPaywall()
                } label: {
                    HStack(spacing: 4) {
                        SakuraIcon(.crown, size: 12, color: .white)
                        Text("Mở Pro")
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(GuitarTheme.primary, in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(outOfQuota ? GuitarTheme.pink.opacity(0.55) : GuitarTheme.border, lineWidth: 1)
        )
    }

    private var sourceButtons: some View {
        HStack(spacing: 12) {
            PhotosPicker(
                selection: $pickerItems,
                maxSelectionCount: 4,
                matching: .images
            ) {
                HStack(spacing: 8) {
                    SakuraIcon(.cameraPhoto, size: 17, color: GuitarTheme.ink)
                    Text("Chọn ảnh (tối đa 4)")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GuitarTheme.ink)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(GuitarTheme.border, lineWidth: 1.5))
            }

            Button {
                showFileImporter = true
            } label: {
                HStack(spacing: 8) {
                    SakuraIcon(.tabStaff, size: 17, color: GuitarTheme.ink)
                    Text("Chọn PDF")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(GuitarTheme.ink)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(GuitarTheme.border, lineWidth: 1.5))
            }
            .buttonStyle(.plain)
        }
    }

    private var thumbnailStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(selectedImages.count) trang đã chọn")
                .font(.caption.weight(.semibold))
                .foregroundStyle(GuitarTheme.muted)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(selectedImages.enumerated()), id: \.offset) { idx, img in
                        ZStack(alignment: .topTrailing) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 84, height: 104)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            Text("\(idx + 1)")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.black.opacity(0.65), in: Capsule())
                                .padding(5)
                        }
                    }
                }
            }
        }
    }

    private var titleField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Tên bài")
                .font(.caption.weight(.semibold))
                .foregroundStyle(GuitarTheme.muted)
            TextField("Tên bài", text: $titleText)
                .textFieldStyle(.plain)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(GuitarTheme.border, lineWidth: 1.5))
                .foregroundStyle(GuitarTheme.ink)
        }
    }

    private var modePicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Kiểu nhận dạng")
                .font(.caption.weight(.semibold))
                .foregroundStyle(GuitarTheme.muted)
            Picker("Kiểu nhận dạng", selection: $mode) {
                ForEach(ImportMode.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
        }
    }

    @MainActor
    private func loadPickedPhotos(_ items: [PhotosPickerItem]) async {
        errorMessage = nil
        var loaded: [UIImage] = []
        for item in items.prefix(4) {
            if let data = try? await item.loadTransferable(type: Data.self),
               let img = UIImage(data: data) {
                loaded.append(img)
            }
        }
        selectedImages = loaded
        if titleText.isEmpty && !loaded.isEmpty {
            titleText = "Tab chụp \(Date().formatted(date: .omitted, time: .shortened))"
        }
    }

    private func handlePDFImport(_ result: Result<[URL], Error>) {
        errorMessage = nil
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let accessed = url.startAccessingSecurityScopedResource()
            defer { if accessed { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let pages = try ImportPipeline.pdfPages(data: data)
                guard !pages.isEmpty else {
                    errorMessage = "PDF không có trang hợp lệ."
                    return
                }
                selectedImages = pages
                if !pickerItems.isEmpty {
                    isClearingPickerForPDF = true
                    pickerItems = []
                }
                if titleText.isEmpty {
                    titleText = url.deletingPathExtension().lastPathComponent
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }

    private func cancelRecognition() {
        recognitionTask?.cancel()
        recognitionTask = nil
        isRunning = false
    }

    private func runRecognition() {
        guard quotaStore.canScan(isPro: isSubscriber) else {
            cancelRecognition()
            if let onOpenPaywall {
                dismiss()
                onOpenPaywall()
            } else {
                errorMessage = "Đã dùng hết \(TabScanQuotaStore.freeDailyLimit) lượt quét miễn phí hôm nay. Nâng cấp Sakura Pro để quét không giới hạn."
            }
            return
        }
        guard !selectedImages.isEmpty else { return }

        recognitionTask?.cancel()
        let images = selectedImages
        let chosenMode = mode
        let title = titleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Bài đã nhập"
            : titleText.trimmingCharacters(in: .whitespacesAndNewlines)
        errorMessage = nil
        isRunning = true

        recognitionTask = Task {
            do {
                let result = try await ImportPipeline.run(images: images, mode: chosenMode, title: title)
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    let saved = store.save(
                        lesson: result.lesson,
                        sourceKind: result.sourceKind,
                        warnings: result.warnings,
                        overlayBoxes: result.overlayBoxes,
                        pageImages: result.pageImages
                    )
                    quotaStore.recordSuccessfulScan(isPro: isSubscriber)
                    isRunning = false
                    recognitionTask = nil
                    onFinished(saved.id)
                }
            } catch is CancellationError {
                await MainActor.run {
                    isRunning = false
                    recognitionTask = nil
                }
            } catch {
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    isRunning = false
                    recognitionTask = nil
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}
