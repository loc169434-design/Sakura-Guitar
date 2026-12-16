import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct TabImportView: View {
    let store: ImportedTabStore
    let onFinished: (UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var selectedImages: [UIImage] = []
    @State private var showFileImporter = false
    @State private var mode: ImportMode = .auto
    @State private var titleText = ""
    @State private var isRunning = false
    @State private var errorMessage: String?
    @State private var recognitionTask: Task<Void, Never>?
    @State private var isClearingPickerForPDF = false

    var body: some View {
        NavigationStack {
            ZStack {
                GuitarTheme.background.ignoresSafeArea()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 18) {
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
                                Text("Nhận dạng")
                                    .opacity(isRunning ? 0.25 : 1)
                                if isRunning {
                                    ProgressView()
                                        .tint(GuitarTheme.onMint)
                                }
                            }
                        }
                        .buttonStyle(GuitarButtonStyle())
                        .disabled(selectedImages.isEmpty || isRunning)
                        .opacity(selectedImages.isEmpty ? 0.45 : 1)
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

    private var sourceButtons: some View {
        HStack(spacing: 12) {
            PhotosPicker(
                selection: $pickerItems,
                maxSelectionCount: 4,
                matching: .images
            ) {
                HStack(spacing: 8) {
                    Image(systemName: "photo.on.rectangle")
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
                    Image(systemName: "doc.richtext")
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
