import SwiftUI

struct ImportReviewView: View {
    let recordID: UUID
    let store: ImportedTabStore
    let audio: GuitarAudio
    let open: (GuitarRoute) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("guitar.referenceA4") private var referenceA4 = 440
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @State private var pageImages: [UIImage] = []
    @State private var selectedPage = 0
    @State private var zoomScale: CGFloat = 1.0
    @State private var panOffset: CGSize = .zero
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
                                    ScrollView(showsIndicators: false) {
                                        VStack(spacing: 10) {
                                            imageOverlayArea(record: record, height: max(180, proxy.size.height - (record.warnings.isEmpty ? 30 : 80)))
                                            if !record.warnings.isEmpty {
                                                warningsSection(record.warnings)
                                            }
                                        }
                                        .frame(maxWidth: .infinity, alignment: .top)
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                                    ScrollView(showsIndicators: false) {
                                        VStack(spacing: 12) {
                                            controlsBar
                                            scoreCard(lesson: record.lesson)
                                            if record.lesson.events.isEmpty {
                                                GuitarNotice(
                                                    message: "Bài đã xoá hết nốt. Chưa thể luyện hoặc chơi theo.",
                                                    icon: "exclamationmark.triangle.fill",
                                                    tint: GuitarTheme.warning
                                                )
                                                .padding(.horizontal, 14)
                                            }
                                            actionButtons(lesson: record.lesson)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .top)
                                    }
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                }
                                .padding(.horizontal, 18)
                                .frame(maxWidth: 1400)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            } else {
                                ScrollView(showsIndicators: false) {
                                    VStack(spacing: 12) {
                                        imageOverlayArea(record: record, height: 240)
                                        if !record.warnings.isEmpty {
                                            warningsSection(record.warnings)
                                        }
                                        controlsBar
                                        scoreCard(lesson: record.lesson)
                                        if record.lesson.events.isEmpty {
                                            GuitarNotice(
                                                message: "Bài đã xoá hết nốt. Chưa thể luyện hoặc chơi theo.",
                                                icon: "exclamationmark.triangle.fill",
                                                tint: GuitarTheme.warning
                                            )
                                            .padding(.horizontal, 14)
                                        }
                                        actionButtons(lesson: record.lesson)
                                    }
                                    .padding(.bottom, 12)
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
                VStack(spacing: 16) {
                    HStack {
                        GuitarBackButton()
                        Spacer()
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)

                    Spacer()
                    VStack(spacing: 10) {
                        Image(systemName: "doc.questionmark")
                            .font(.largeTitle)
                            .foregroundStyle(GuitarTheme.muted)
                        Text("Không tìm thấy bài đã nhập")
                            .font(.headline)
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    Spacer()
                }
                .toolbar(.hidden, for: .navigationBar)
            }
        }
        .onAppear {
            if let rec = record {
                pageImages = store.images(for: rec)
                bar = min(bar, max(0, barCount - 1))
            }
        }
        .onChange(of: barCount) { _, newCount in
            bar = min(bar, max(0, newCount - 1))
        }
        .onChange(of: selectedPage) { _, _ in
            zoomScale = 1.0
            panOffset = .zero
        }
        .onDisappear {
            audio.stop()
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
        GeometryReader { geo in
            let viewport = geo.size
            Group {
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
            .frame(width: viewport.width, height: viewport.height)
            .modifier(
                ZoomPanGestureModifier(
                    zoomScale: $zoomScale,
                    panOffset: $panOffset,
                    viewport: viewport
                )
            )
            .onTapGesture(count: 2) {
                withAnimation(reduceMotion ? nil : .spring(response: 0.25)) {
                    zoomScale = 1.0
                    panOffset = .zero
                }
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
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { showWarnings.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                    Text("Lưu ý nhận dạng (\(warnings.count))")
                    Spacer()
                    Image(systemName: showWarnings ? "chevron.up" : "chevron.down")
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(GuitarTheme.muted)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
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

            HStack(spacing: 4) {
                let clampedBar = min(bar, max(0, barCount - 1))
                Button {
                    bar = max(0, clampedBar - 1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(clampedBar > 0 ? GuitarTheme.ink : GuitarTheme.muted.opacity(0.4))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(clampedBar == 0)
                .accessibilityLabel("Ô nhịp trước")

                Text("\(clampedBar + 1)/\(barCount)")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.ink)
                    .frame(minWidth: 42)

                Button {
                    bar = min(barCount - 1, clampedBar + 1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(clampedBar + 1 < barCount ? GuitarTheme.ink : GuitarTheme.muted.opacity(0.4))
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(clampedBar + 1 >= barCount)
                .accessibilityLabel("Ô nhịp tiếp theo")
            }
        }
        .padding(.horizontal, 16)
    }

    private func actionButtons(lesson: GuitarLesson) -> some View {
        let isEmpty = lesson.events.isEmpty
        return HStack(spacing: 12) {
            Button {
                open(.lesson(lesson.id))
            } label: {
                Text("Luyện")
            }
            .buttonStyle(GuitarButtonStyle(primary: false))
            .disabled(isEmpty)
            .opacity(isEmpty ? 0.45 : 1)

            Button {
                open(.playAlong(lesson.id))
            } label: {
                Text("Chơi theo")
            }
            .buttonStyle(GuitarButtonStyle())
            .disabled(isEmpty)
            .opacity(isEmpty ? 0.45 : 1)
        }
        .padding(.horizontal, 14)
    }

    private func beginEditing(_ event: TabEvent, lesson: GuitarLesson) {
        highlightedTick = event.startTick
        if let first = event.notes.first {
            let midi = first.midi(in: lesson.tuningMidiByStringFromSixToOne)
            let safeRef = (435...445).contains(referenceA4) ? referenceA4 : 440
            audio.reference(midi: midi, a4: safeRef, instrument: instrument)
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
        let lastEnd = updatedLesson.events.map { $0.startTick + $0.durationTick }.max() ?? 0
        let newBarCount = max(1, Int(ceil(Double(lastEnd) / Double(max(1, updatedLesson.ticksPerBar)))))
        bar = min(bar, max(0, newBarCount - 1))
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

private struct ZoomPanGestureModifier: ViewModifier {
    @Binding var zoomScale: CGFloat
    @Binding var panOffset: CGSize
    let viewport: CGSize

    @GestureState private var gestureScale: CGFloat = 1.0
    @GestureState private var gesturePan: CGSize = .zero

    private static func clampedPan(_ candidate: CGSize, zoom: CGFloat, viewport: CGSize) -> CGSize {
        guard zoom > 1.01 else { return .zero }
        let maxX = max(0, (viewport.width * (zoom - 1.0)) / 2)
        let maxY = max(0, (viewport.height * (zoom - 1.0)) / 2)
        return CGSize(
            width: min(maxX, max(-maxX, candidate.width)),
            height: min(maxY, max(-maxY, candidate.height))
        )
    }

    private var pinch: some Gesture {
        MagnificationGesture()
            .updating($gestureScale) { value, state, _ in
                state = value
            }
            .onEnded { value in
                let nextZoom = max(1.0, min(4.0, zoomScale * value))
                zoomScale = nextZoom
                panOffset = Self.clampedPan(panOffset, zoom: nextZoom, viewport: viewport)
            }
    }

    private var pan: some Gesture {
        DragGesture(minimumDistance: 4)
            .updating($gesturePan) { value, state, _ in
                state = value.translation
            }
            .onEnded { value in
                let next = CGSize(
                    width: panOffset.width + value.translation.width,
                    height: panOffset.height + value.translation.height
                )
                panOffset = Self.clampedPan(next, zoom: zoomScale, viewport: viewport)
            }
    }

    func body(content: Content) -> some View {
        let currentZoom = max(1.0, min(4.0, zoomScale * gestureScale))
        let livePan = Self.clampedPan(
            CGSize(
                width: panOffset.width + (currentZoom > 1.01 ? gesturePan.width : 0),
                height: panOffset.height + (currentZoom > 1.01 ? gesturePan.height : 0)
            ),
            zoom: currentZoom,
            viewport: viewport
        )
        let transformed = content
            .scaleEffect(currentZoom)
            .offset(livePan)

        if zoomScale > 1.01 {
            transformed.gesture(SimultaneousGesture(pinch, pan))
        } else {
            transformed.gesture(pinch)
        }
    }
}
