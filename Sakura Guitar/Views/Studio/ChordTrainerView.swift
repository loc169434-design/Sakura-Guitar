import Combine
import SwiftUI

struct ChordTrainerView: View {
    let curriculum: Curriculum?
    let audio: GuitarAudio

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @AppStorage("studio.bestChordCPM.v1") private var overallBestCPM = 0

    private struct Preset: Identifiable, Hashable {
        let id: String
        let title: String
        let chords: [String]
    }

    private let presets: [Preset] = [
        Preset(id: "em-am", title: "Em ↔ Am", chords: ["Em", "Am"]),
        Preset(id: "c-g", title: "C ↔ G", chords: ["C", "G"]),
        Preset(id: "g-d", title: "G ↔ D", chords: ["G", "D"]),
        Preset(id: "am-dm", title: "Am ↔ Dm", chords: ["Am", "Dm"]),
        Preset(id: "c-g-am-f", title: "C → G → Am → F", chords: ["C", "G", "Am", "F"]),
        Preset(id: "custom", title: "Tuỳ chọn", chords: ["Em", "C"])
    ]

    @State private var selectedPresetID = "em-am"
    @State private var customChordA = "Em"
    @State private var customChordB = "C"
    @State private var useMic = true
    @State private var isRunning = false
    @State private var finishedCount: Int?
    @State private var remainingSeconds = 60.0
    @State private var switches = 0
    @State private var stepIndex = 0
    @State private var startDate: Date = .now
    @State private var lastSwitchDate: Date = .distantPast
    @State private var records: [String: Int] = Self.loadRecords()

    private let pollTimer = Timer.publish(every: 0.08, on: .main, in: .common).autoconnect()

    private var isWide: Bool {
        GuitarTheme.isWide(horizontalSizeClass)
    }

    private var activePreset: Preset {
        presets.first(where: { $0.id == selectedPresetID }) ?? presets[0]
    }

    private var activeChordNames: [String] {
        if selectedPresetID == "custom" {
            return [customChordA, customChordB == customChordA ? "G" : customChordB]
        }
        return activePreset.chords
    }

    private var currentTargetName: String {
        activeChordNames[stepIndex % max(1, activeChordNames.count)]
    }

    private var nextTargetName: String {
        activeChordNames[(stepIndex + 1) % max(1, activeChordNames.count)]
    }

    private var currentShape: ChordShape? {
        curriculum?.chord(currentTargetName)
    }

    private var nextShape: ChordShape? {
        curriculum?.chord(nextTargetName)
    }

    private var liveCPM: Int {
        let elapsed = max(1.0, 60.0 - remainingSeconds)
        return isRunning ? Int((Double(switches) * 60.0 / elapsed).rounded()) : switches
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                topBar

                presetSelectorCard

                if let doneCount = finishedCount {
                    resultCard(count: doneCount)
                } else {
                    arcadeWorkspace
                }
            }
            .guitarWidePage(isRegular: isWide, maxWidth: isWide ? 1280 : 680)
        }
        .foregroundStyle(GuitarTheme.ink)
        .background(GuitarTheme.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .onReceive(pollTimer) { _ in
            guard isRunning else { return }
            let elapsed = Date.now.timeIntervalSince(startDate)
            let rem = max(0, 60.0 - elapsed)
            remainingSeconds = rem
            if rem <= 0 {
                completeRound()
                return
            }
            if useMic, let chroma = audio.chroma, let shape = currentShape {
                let targetPCs = ChordRecognizer.pitchClasses(frets: shape.frets)
                if ChordRecognizer.matches(chroma: chroma.bins, pitchClasses: targetPCs, threshold: 0.50).matched,
                   Date.now.timeIntervalSince(lastSwitchDate) >= 0.38 {
                    advanceSwitch(playTone: false)
                }
            }
        }
        .onDisappear {
            stopRound()
        }
    }

    private var topBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                GuitarBackButton {
                    stopRound()
                    dismiss()
                }

                if isWide {
                    titleBlock
                }

                Spacer(minLength: 8)

                Picker("Chế độ", selection: $useMic) {
                    Text("Micro AI").tag(true)
                    Text("Chạm tay").tag(false)
                }
                .pickerStyle(.segmented)
                .frame(width: isWide ? 200 : 164)
                .disabled(isRunning)
            }

            if !isWide {
                titleBlock
            }
        }
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Chuyển hợp âm 60s")
                .font(.system(.title2, design: .rounded, weight: .bold))
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            Text("Kỷ lục: \(records[selectedPresetID] ?? 0) lần · Tốt nhất: \(overallBestCPM)/phút")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(GuitarTheme.mint)
                .lineLimit(1)
        }
    }

    private var presetSelectorCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(presets) { preset in
                        let selected = selectedPresetID == preset.id
                        Button {
                            guard !isRunning else { return }
                            selectedPresetID = preset.id
                            finishedCount = nil
                            stepIndex = 0
                            switches = 0
                        } label: {
                            HStack(spacing: 6) {
                                Text(preset.title)
                                    .font(.system(.subheadline, design: .rounded, weight: .bold))
                                if let best = records[preset.id], best > 0 {
                                    Text("\(best)")
                                        .font(.caption2.weight(.bold).monospacedDigit())
                                        .foregroundStyle(selected ? GuitarTheme.onMint : GuitarTheme.mint)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(selected ? .white.opacity(0.85) : GuitarTheme.surface, in: Capsule())
                                }
                            }
                            .foregroundStyle(selected ? .white : GuitarTheme.muted)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 40)
                            .background(selected ? GuitarTheme.primary : GuitarTheme.surface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if selectedPresetID == "custom", let chords = curriculum?.chords, !chords.isEmpty {
                HStack(spacing: 12) {
                    Picker("Hợp âm 1", selection: $customChordA) {
                        ForEach(chords) { chord in
                            Text(chord.name).tag(chord.name)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(GuitarTheme.mint)

                    Image(systemName: "arrow.left.arrow.right")
                        .foregroundStyle(GuitarTheme.muted)

                    Picker("Hợp âm 2", selection: $customChordB) {
                        ForEach(chords) { chord in
                            Text(chord.name).tag(chord.name)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(GuitarTheme.teal)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }

    @ViewBuilder
    private var arcadeWorkspace: some View {
        let statsRow = HStack(spacing: 14) {
            BentoCard {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .stroke(GuitarTheme.raised, lineWidth: 7)
                        Circle()
                            .trim(from: 0, to: remainingSeconds / 60.0)
                            .stroke(remainingSeconds <= 10 ? GuitarTheme.pink : GuitarTheme.mint, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(Int(ceil(remainingSeconds)))s")
                            .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                    }
                    .frame(width: 72, height: 72)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(switches) lần chuyển")
                            .font(.system(.title2, design: .rounded, weight: .bold).monospacedDigit())
                        Text("Nhịp hiện tại: \(liveCPM)/phút")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.muted)
                        StarRow(filled: stars(for: switches), size: 16)
                    }
                    Spacer(minLength: 0)
                }
            }
        }

        let diagramCards = HStack(spacing: 14) {
            targetCard(title: "Mục tiêu", name: currentTargetName, shape: currentShape, highlight: true)
            targetCard(title: "Tiếp theo", name: nextTargetName, shape: nextShape, highlight: false)
        }

        if useMic && audio.permissionDenied {
            GuitarNotice(message: "Chưa có micro — bạn có thể bấm nút bên dưới hoặc chuyển sang Chạm tay.", icon: "mic.slash.fill")
        }

        if isWide {
            HStack(alignment: .top, spacing: 18) {
                VStack(spacing: 14) {
                    diagramCards
                }
                .frame(maxWidth: .infinity)

                VStack(spacing: 14) {
                    statsRow
                    controlButtons
                }
                .frame(width: 340)
            }
        } else {
            statsRow
            diagramCards
            controlButtons
        }
    }

    private func targetCard(title: String, name: String, shape: ChordShape?, highlight: Bool) -> some View {
        VStack(spacing: 10) {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(highlight ? GuitarTheme.onMint : GuitarTheme.muted)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(highlight ? GuitarTheme.mint : GuitarTheme.raised, in: Capsule())

            Text(name)
                .font(.system(.title, design: .rounded, weight: .bold))
                .foregroundStyle(highlight ? .white : GuitarTheme.muted)

            if let shape {
                ChordDiagramView(shape: shape, size: isWide ? 164 : 126)
                    .opacity(highlight ? 1.0 : 0.65)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: isWide ? 270 : 210)
        .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(highlight ? GuitarTheme.mint : .white.opacity(0.06), lineWidth: highlight ? 2 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture {
            if highlight && isRunning {
                advanceSwitch(playTone: !useMic)
            }
        }
    }

    @ViewBuilder
    private var controlButtons: some View {
        if isRunning {
            Button {
                advanceSwitch(playTone: !useMic)
            } label: {
                Label("Đã chuyển (+1)", systemImage: "hand.tap.fill")
                    .frame(maxWidth: .infinity, minHeight: 64)
            }
            .buttonStyle(GuitarButtonStyle(primary: true))

            Button("Dừng") {
                stopRound()
            }
            .buttonStyle(GuitarButtonStyle(primary: false))
        } else {
            Button {
                startRound()
            } label: {
                Label("Bắt đầu 60s", systemImage: "play.fill")
                    .frame(maxWidth: .infinity, minHeight: 64)
            }
            .buttonStyle(GuitarButtonStyle(primary: true))
        }
    }

    private func resultCard(count: Int) -> some View {
        BentoCard("Kết quả 60s", icon: "trophy.fill", tint: GuitarTheme.gold) {
            VStack(spacing: 14) {
                StarRow(filled: stars(for: count), size: 32)
                Text("\(count) lần/phút")
                    .font(.system(size: 40, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(GuitarTheme.mint)
                Text("Mục tiêu sao: 15 · 25 · 40")
                    .font(.caption.weight(.semibold).monospacedDigit())
                    .foregroundStyle(GuitarTheme.muted)

                HStack(spacing: 12) {
                    Button("Chơi lại") {
                        startRound()
                    }
                    .buttonStyle(GuitarButtonStyle(primary: true))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
        }
    }

    private func stars(for count: Int) -> Int {
        if count >= 40 { return 3 }
        if count >= 25 { return 2 }
        if count >= 15 { return 1 }
        return 0
    }

    private func startRound() {
        finishedCount = nil
        switches = 0
        stepIndex = 0
        remainingSeconds = 60.0
        startDate = .now
        lastSwitchDate = .distantPast
        isRunning = true
        if useMic {
            audio.listen(checkOverlap: false)
        } else {
            audio.stop()
        }
    }

    private func advanceSwitch(playTone: Bool) {
        switches += 1
        stepIndex += 1
        lastSwitchDate = .now
        if playTone, let shape = currentShape {
            let pcm = PracticeSound.chord(frets: shape.frets, stroke: "d", length: 0.7, instrument: instrument)
            audio.playSamples(pcm)
        }
    }

    private func completeRound() {
        isRunning = false
        audio.stop()
        finishedCount = switches
        let currentBest = records[selectedPresetID] ?? 0
        if switches > currentBest {
            records[selectedPresetID] = switches
            Self.saveRecords(records)
        }
        if switches > overallBestCPM {
            overallBestCPM = switches
        }
    }

    private func stopRound() {
        isRunning = false
        audio.stop()
    }

    private static let recordsKey = "studio.chordRecords.v1"

    private static func loadRecords() -> [String: Int] {
        guard let data = UserDefaults.standard.data(forKey: recordsKey),
              let dict = try? JSONDecoder().decode([String: Int].self, from: data) else {
            return [:]
        }
        return dict
    }

    private static func saveRecords(_ records: [String: Int]) {
        if let data = try? JSONEncoder().encode(records) {
            UserDefaults.standard.set(data, forKey: recordsKey)
        }
    }
}
