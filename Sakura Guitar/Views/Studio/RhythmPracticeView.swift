import SwiftUI

/// Guided patterns to play on a physical guitar.
struct RhythmPracticeView: View {
    let audio: GuitarAudio

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("guitar.tuning") private var tuning: Tuning = .standard
    @AppStorage("guitar.capoFret") private var capo = 0
    @AppStorage("guitar.referenceA4") private var reference = 440
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @State private var pattern: GuitarPracticePattern = .surf
    @State private var tempo = 88.0
    @State private var requested = false
    @State private var rendering = false
    @State private var step = 0
    @State private var playingClock: GuitarPracticeClock?
    @State private var renderTask: Task<Void, Never>?
    @State private var pulseTask: Task<Void, Never>?
    @State private var renderID = UUID()

    private struct Configuration: Equatable {
        let tuning: Tuning
        let capo: Int
        let reference: Int
        let instrument: GuitarInstrument
    }

    private var configuration: Configuration {
        Configuration(tuning: tuning, capo: min(7, max(0, capo)),
                      reference: min(445, max(435, reference)), instrument: instrument)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    GuitarBackButton {
                        stop()
                        dismiss()
                    }
                    Text("Nhịp & ngón")
                        .font(.title2.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                }
                Text("Chơi theo nhịp mẫu trên đàn của bạn.")
                    .font(.subheadline)
                    .foregroundStyle(GuitarTheme.muted)

                VStack(alignment: .leading, spacing: 12) {
                    Text("Bài luyện")
                        .font(.headline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(GuitarPracticePattern.allCases) { item in
                                Button {
                                    guard pattern != item else { return }
                                    pattern = item
                                    if requested { start() }
                                } label: {
                                    Text(item.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(pattern == item ? .white : GuitarTheme.ink)
                                        .padding(.horizontal, 14)
                                        .frame(minHeight: 44)
                                        .background(pattern == item ? GuitarTheme.chipActive : GuitarTheme.surface, in: Capsule())
                                        .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(pattern == item ? .isSelected : [])
                            }
                        }
                    }
                    Text(pattern == .spider ? "Spider Walk · 1–4" : "\(pattern.title) · \(pattern.meter) · Thế Em")
                        .font(.subheadline.weight(.bold))
                    stepStrip
                    if pattern == .spider {
                        FretboardView(frets: 0...4, highlights: spiderHighlights,
                                      tuning: configuration.tuning.pitches.map { $0 + configuration.capo }, rowHeight: 34)
                            .accessibilityLabel("Spider Walk, dây \(6 - step / 4), phím \(step % 4 + 1)")
                        Text("Bấm lần lượt ngón 1 đến 4, từ dây 6 lên dây 1.")
                            .font(.caption)
                            .foregroundStyle(GuitarTheme.muted)
                    } else {
                        FretboardView(frets: 0...3, highlights: emHighlights,
                                      tuning: configuration.tuning.pitches.map { $0 + configuration.capo }, rowHeight: 32)
                            .accessibilityLabel("Thế Em")
                        Text("D xuống · U lên · X chặt · . nghỉ")
                            .font(.caption)
                            .foregroundStyle(GuitarTheme.muted)
                    }
                    HStack {
                        Text("Tempo")
                        Spacer()
                        Text("\(Int(tempo)) BPM").monospacedDigit().fontWeight(.semibold)
                    }
                    .font(.subheadline)
                    Slider(value: $tempo, in: 50...160, step: 1) { editing in
                        if !editing && requested { start() }
                    }
                    .accessibilityLabel("Tempo")
                    .accessibilityValue("\(Int(tempo)) BPM")
                    Button {
                        if requested { stop() } else { start() }
                    } label: {
                        HStack(spacing: 8) {
                            SakuraIcon(requested ? .pause : .play, size: 15, color: .white)
                            Text(requested ? "Dừng" : "Nghe mẫu")
                        }
                    }
                    .buttonStyle(GuitarButtonStyle())
                    if let error = audio.error {
                        Text(error).font(.footnote).foregroundStyle(GuitarTheme.warning)
                    }
                }
                .padding(14)
                .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(GuitarTheme.border, lineWidth: 1))
            }
            .frame(maxWidth: GuitarTheme.readableMaxWidth, alignment: .leading)
            .padding(16)
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: configuration) { _, _ in if requested { start() } }
        .onChange(of: audio.mode) { _, mode in
            if mode == .playing && requested { startPulse() }
            if mode == .idle && requested && !rendering { stop() }
        }
        .onChange(of: scenePhase) { _, phase in if phase != .active { stop() } }
        .onDisappear { stop() }
    }

    private var stepStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Array(pattern.steps.enumerated()), id: \.offset) { index, symbol in
                        let selected = requested && index == step
                        Text(String(symbol))
                            .font(.title3.weight(.bold).monospaced())
                            .foregroundStyle(selected ? .white : GuitarTheme.ink)
                            .frame(width: 44, height: 44)
                            .background(selected ? GuitarTheme.primary : GuitarTheme.subSurface, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(GuitarTheme.border, lineWidth: 1))
                            .id(index)
                            .accessibilityLabel(stepLabel(symbol, index: index))
                            .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
            .onChange(of: step) { _, value in
                if requested && pattern == .spider { proxy.scrollTo(value, anchor: .center) }
            }
        }
    }

    private func stepLabel(_ symbol: Character, index: Int) -> String {
        if let position = pattern.spiderPosition(at: index) {
            return "Dây \(position.string), phím \(position.fret)"
        }
        let action = ["D": "Xuống", "U": "Lên", "X": "Chặt", ".": "Nghỉ"][String(symbol)] ?? ""
        return "Bước \(index + 1), \(action)"
    }

    private var spiderHighlights: [FretHighlight] {
        let current = pattern.spiderPosition(at: step)
        return (0..<24).compactMap { index in
            guard let pos = GuitarPracticePattern.spider.spiderPosition(at: index) else { return nil }
            let selected = requested && pos.string == current?.string && pos.fret == current?.fret
            return FretHighlight(string: pos.string, fret: pos.fret, label: "\(pos.fret)",
                                 color: selected ? GuitarTheme.primary : GuitarTheme.teal.opacity(requested ? 0.55 : 1))
        }
    }

    private var emHighlights: [FretHighlight] {
        (1...6).map { string in
            let fret = (4...5).contains(string) ? 2 : 0
            return FretHighlight(string: string, fret: fret, label: "\(fret)", color: GuitarTheme.primary)
        }
    }

    private func start() {
        renderTask?.cancel()
        pulseTask?.cancel()
        requested = true
        rendering = true
        audio.stop()
        step = 0
        let id = UUID()
        renderID = id
        let config = configuration
        let selected = pattern
        let bpm = Int(tempo)
        playingClock = selected.clock(bpm: bpm)
        renderTask = Task {
            let worker = Task.detached(priority: .userInitiated) {
                selected.render(bpm: bpm, capo: config.capo, reference: config.reference,
                                instrument: config.instrument, tuning: config.tuning)
            }
            let pcm = await withTaskCancellationHandler {
                await worker.value
            } onCancel: {
                worker.cancel()
            }
            guard !Task.isCancelled, renderID == id, requested, !pcm.isEmpty else { return }
            rendering = false
            audio.playSamples(pcm, loop: true)
        }
    }

    private func startPulse() {
        guard let clock = playingClock else { return }
        pulseTask?.cancel()
        let started = ProcessInfo.processInfo.systemUptime
        pulseTask = Task {
            while !Task.isCancelled && requested {
                step = clock.step(atElapsed: ProcessInfo.processInfo.systemUptime - started)
                try? await Task.sleep(for: .milliseconds(30))
            }
        }
    }

    private func stop() {
        renderID = UUID()
        renderTask?.cancel()
        pulseTask?.cancel()
        renderTask = nil
        pulseTask = nil
        requested = false
        rendering = false
        playingClock = nil
        step = 0
        audio.stop()
    }
}
