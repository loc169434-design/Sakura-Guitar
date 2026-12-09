import SwiftUI

struct ImportReviewView: View {
    let recordID: UUID
    let store: ImportedTabStore
    let audio: GuitarAudio
    let open: (GuitarRoute) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var pageImages: [UIImage] = []
    @State private var selectedPage = 0
    @State private var zoomScale: CGFloat = 1.0
    @GestureState private var gestureScale: CGFloat = 1.0
    @State private var showWarnings = false
    @State private var notation: GuitarNotation = .tab
    @State private var bar = 0
    @State private var highlightedTick: Int?
    @State private var editingEvent: TabEvent?
    @State private var draftNotes: [DraftNote] = []
    @State private var showRenameAlert = false
    @State private var renameText = ""

    private struct DraftNote: Identifiable {
        let id = UUID()
        let string: Int
        var fret: Int
        let finger: Int?
        let pluck: String?
    }

    private var record: ImportedTabRecord? {
        store.record(for: recordID)
    }

    private var barCount: Int {
        guard let lesson = record?.lesson else { return 1 }
        let lastEnd = lesson.events.map { $0.startTick + $0.durationTick }.max() ?? 0
        return max(1, Int(ceil(Double(lastEnd) / Double(max(1, lesson.ticksPerBar)))))
    }

    var body: some View {
        ZStack {
            GuitarTheme.background.ignoresSafeArea()
            if let record {
                VStack(spacing: 8) {
                    HStack(spacing: 12) {
                        GuitarBackButton()
                        Text(record.lesson.title)
                            .font(.system(.headline, design: .rounded, weight: .bold))
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Menu {
                            Button {
                                renameText = record.lesson.title
                                showRenameAlert = true
                            } label: {
                                Label("Đổi tên", systemImage: "pencil")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .buttonStyle(CircleIconButtonStyle(fill: GuitarTheme.surface, foreground: GuitarTheme.ink, size: 44))
                        .accessibilityLabel("Tuỳ chọn")
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
                    .frame(maxWidth: 1400)

                    GeometryReader { proxy in
                        let isSideBySide = proxy.size.width > proxy.size.height && proxy.size.width >= 600
                        Group {
                            if isSideBySide {
                                HStack(alignment: .top, spacing: 18) {
                                    VStack(spacing: 10) {
                                        imageOverlayArea(record: record, height: max(200, proxy.size.height - (record.warnings.isEmpty ? 30 : 80)))
                                        if !record.warnings.isEmpty {
                                            warningsSection(record.warnings)
                                        }
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                                    VStack(spacing: 12) {
                                        controlsBar
                                        scoreCard(lesson: record.lesson)
                                        Spacer(minLength: 4)
                                        actionButtons(lesson: record.lesson)
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                                }
                                .padding(.horizontal, 18)
                                .frame(maxWidth: 1400)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                VStack(spacing: 12) {
                                    imageOverlayArea(record: record, height: 240)
                                    if !record.warnings.isEmpty {
                                        warningsSection(record.warnings)
                                    }
                                    controlsBar
                                    scoreCard(lesson: record.lesson)
                                    Spacer(minLength: 4)
                                    actionButtons(lesson: record.lesson)
                                }
                            }
                        }
                        .padding(.bottom, 12)
                    }
                }
                .toolbar(.hidden, for: .navigationBar)
                .alert("Đổi tên bài hát", isPresented: $showRenameAlert) {
                    TextField("Tên bài", text: $renameText)
                    Button("Lưu") { applyRename(record: record) }
                    Button("Huỷ", role: .cancel) {}
                }
                .sheet(item: $editingEvent) { event in
                    editEventSheet(event: event, record: record)
                }
            } else {
                Text("Không tìm thấy bài đã nhập")
                    .foregroundStyle(GuitarTheme.muted)
            }
        }
        .onAppear {
            if let rec = record {
                pageImages = store.images(for: rec)
            }
        }
    }

    private func scoreCard(lesson: GuitarLesson) -> some View {
        GuitarScoreView(
            lesson: lesson,
            bar: min(bar, barCount - 1),
            notation: notation,
            highlightedTick: highlightedTick
        ) { event in
            beginEditing(event, lesson: lesson)
        }
        .frame(height: notation == .tab ? 180 : 162)
        .background(GuitarTheme.ivoryPaper, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(GuitarTheme.border, lineWidth: 1.5))
        .padding(.horizontal, 14)
    }

    private func imageOverlayArea(record: ImportedTabRecord, height: CGFloat = 240) -> some View {
        let currentZoom = max(1.0, min(4.0, zoomScale * gestureScale))
        return Group {
            if pageImages.isEmpty {
                ZStack {
                    GuitarTheme.surface
                    Image(systemName: "photo")
                        .font(.title)
                        .foregroundStyle(GuitarTheme.muted)
                }
            } else if pageImages.count == 1 {
                pageOverlayView(image: pageImages[0], boxes: record.overlayBoxes.filter { $0.pageIndex == 0 })
            } else {
                TabView(selection: $selectedPage) {
                    ForEach(Array(pageImages.enumerated()), id: \.offset) { idx, img in
                        pageOverlayView(image: img, boxes: record.overlayBoxes.filter { $0.pageIndex == idx })
                            .tag(idx)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .automatic))
            }
        }
        .scaleEffect(currentZoom)
        .gesture(
            MagnificationGesture()
                .updating($gestureScale) { value, state, _ in
                    state = value
                }
                .onEnded { value in
                    zoomScale = max(1.0, min(4.0, zoomScale * value))
                }
        )
        .onTapGesture(count: 2) {
            withAnimation(.spring(response: 0.25)) {
                zoomScale = 1.0
            }
        }
        .frame(height: height)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 14)
    }

    private func pageOverlayView(image: UIImage, boxes: [ImportedOverlayBox]) -> some View {
        ZStack {
            GuitarTheme.surface
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .overlay {
                    Canvas { context, size in
                        let fit = aspectFitRect(imageSize: image.size, in: size)
                        for box in boxes {
                            let rect = CGRect(
                                x: fit.minX + CGFloat(box.x) * fit.width,
                                y: fit.minY + CGFloat(box.y) * fit.height,
                                width: max(2, CGFloat(box.width) * fit.width),
                                height: max(2, CGFloat(box.height) * fit.height)
                            )
                            let color = box.confidence >= 0.6 ? GuitarTheme.mint : GuitarTheme.gold
                            context.stroke(Path(rect), with: .color(color), lineWidth: 1.5)
                        }
                    }
                }
        }
    }

    private func aspectFitRect(imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0, container.width > 0, container.height > 0 else {
            return CGRect(origin: .zero, size: container)
        }
        let scale = min(container.width / imageSize.width, container.height / imageSize.height)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return CGRect(
            x: (container.width - w) / 2,
            y: (container.height - h) / 2,
            width: w,
            height: h
        )
    }

    private func warningsSection(_ warnings: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { showWarnings.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                    Text("Lưu ý nhận dạng (\(warnings.count))")
                    Spacer()
                    Image(systemName: showWarnings ? "chevron.up" : "chevron.down")
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(GuitarTheme.muted)
            }
            .buttonStyle(.plain)

            if showWarnings {
                ForEach(warnings, id: \.self) { warning in
                    Text("• \(warning)")
                        .font(.caption2)
                        .foregroundStyle(GuitarTheme.muted)
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var controlsBar: some View {
        HStack(spacing: 12) {
            Picker("Ký hiệu", selection: $notation) {
                ForEach(GuitarNotation.allCases, id: \.self) { item in
                    Text(item == .tab ? "Tab" : "Khuông").tag(item)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 170)

            Spacer()

            HStack(spacing: 10) {
                Button {
                    bar = max(0, bar - 1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(bar > 0 ? GuitarTheme.ink : GuitarTheme.muted.opacity(0.4))
                }
                .disabled(bar == 0)

                Text("\(min(bar, barCount - 1) + 1)/\(barCount)")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.ink)
                    .frame(minWidth: 42)

                Button {
                    bar = min(barCount - 1, bar + 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(bar + 1 < barCount ? GuitarTheme.ink : GuitarTheme.muted.opacity(0.4))
                }
                .disabled(bar + 1 >= barCount)
            }
        }
        .padding(.horizontal, 16)
    }

    private func actionButtons(lesson: GuitarLesson) -> some View {
        HStack(spacing: 12) {
            Button {
                open(.lesson(lesson.id))
            } label: {
                Text("Luyện")
            }
            .buttonStyle(GuitarButtonStyle(primary: false))

            Button {
                open(.playAlong(lesson.id))
            } label: {
                Text("Chơi theo")
            }
            .buttonStyle(GuitarButtonStyle())
        }
        .padding(.horizontal, 14)
    }

    private func beginEditing(_ event: TabEvent, lesson: GuitarLesson) {
        highlightedTick = event.startTick
        if let first = event.notes.first {
            let midi = first.midi(in: lesson.tuningMidiByStringFromSixToOne)
            audio.reference(midi: midi, a4: 440, instrument: .acoustic)
        }
        draftNotes = event.notes.map {
            DraftNote(string: $0.string, fret: $0.fret, finger: $0.finger, pluck: $0.pluck)
        }
        editingEvent = event
    }

    private func editEventSheet(event: TabEvent, record: ImportedTabRecord) -> some View {
        NavigationStack {
            ZStack {
                GuitarTheme.background.ignoresSafeArea()
                VStack(spacing: 12) {
                    if draftNotes.isEmpty {
                        Text("Không còn nốt nào (lưu sẽ xoá cụm này)")
                            .font(.subheadline)
                            .foregroundStyle(GuitarTheme.muted)
                            .padding(.top, 24)
                    } else {
                        List {
                            ForEach($draftNotes) { $note in
                                HStack {
                                    Text("Dây \(note.string)")
                                        .font(.headline)
                                        .foregroundStyle(GuitarTheme.ink)
                                    Spacer()
                                    Stepper("Phím \(note.fret)", value: $note.fret, in: 0...24)
                                        .monospacedDigit()
                                    Button(role: .destructive) {
                                        draftNotes.removeAll { $0.id == note.id }
                                    } label: {
                                        Image(systemName: "trash")
                                            .foregroundStyle(GuitarTheme.warning)
                                    }
                                    .buttonStyle(.borderless)
                                    .padding(.leading, 8)
                                }
                                .listRowBackground(GuitarTheme.surface)
                            }
                        }
                        .scrollContentBackground(.hidden)
                    }
                    Spacer()
                    Button("Lưu") {
                        applyEventEdit(event: event, record: record)
                    }
                    .buttonStyle(GuitarButtonStyle())
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                }
            }
            .navigationTitle("Chỉnh nốt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Huỷ") { editingEvent = nil }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func applyEventEdit(event: TabEvent, record: ImportedTabRecord) {
        let old = record.lesson
        var nextEvents = old.events
        if let idx = nextEvents.firstIndex(where: { $0.startTick == event.startTick }) {
            let newNotes = draftNotes.map {
                GuitarNote(string: $0.string, fret: $0.fret, finger: $0.finger, pluck: $0.pluck)
            }
            if newNotes.isEmpty {
                nextEvents.remove(at: idx)
            } else {
                nextEvents[idx] = TabEvent(
                    startTick: event.startTick,
                    durationTick: event.durationTick,
                    notes: newNotes,
                    chord: event.chord,
                    stroke: event.stroke
                )
            }
        }
        let updatedLesson = GuitarLesson(
            schemaVersion: old.schemaVersion,
            id: old.id,
            title: old.title,
            track: old.track,
            detail: "\(nextEvents.count) nốt/hợp âm · Đã chỉnh tay",
            coaching: old.coaching,
            tempo: old.tempo,
            ticksPerBeat: old.ticksPerBeat,
            meter: old.meter,
            tuningMidiByStringFromSixToOne: old.tuningMidiByStringFromSixToOne,
            events: nextEvents,
            unit: old.unit,
            skills: old.skills,
            stage: old.stage
        )
        var nextRecord = record
        nextRecord.lesson = updatedLesson
        store.update(record: nextRecord)
        editingEvent = nil
    }

    private func applyRename(record: ImportedTabRecord) {
        let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let old = record.lesson
        let renamed = GuitarLesson(
            schemaVersion: old.schemaVersion,
            id: old.id,
            title: trimmed,
            track: old.track,
            detail: old.detail,
            coaching: old.coaching,
            tempo: old.tempo,
            ticksPerBeat: old.ticksPerBeat,
            meter: old.meter,
            tuningMidiByStringFromSixToOne: old.tuningMidiByStringFromSixToOne,
            events: old.events,
            unit: old.unit,
            skills: old.skills,
            stage: old.stage
        )
        var nextRecord = record
        nextRecord.lesson = renamed
        store.update(record: nextRecord)
    }
}
