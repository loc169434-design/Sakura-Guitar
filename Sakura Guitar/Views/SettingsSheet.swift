import SwiftUI

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(GuitarUIMode.storageKey) private var uiMode: GuitarUIMode = .easy
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @AppStorage("guitar.referenceA4") private var reference = 440
    @AppStorage("tutor.voiceEnabled") private var voiceEnabled = true
    @AppStorage("tutor.rate") private var voiceRate = 0.5
    @AppStorage("warmup.allowSkip") private var allowSkipWarmup = true
    @State private var sampleSeed = 0
    @State private var reviewEventCount = 0
    @State private var exportedBundleURL: URL?
    @State private var existingReviewURL: URL?
    @State private var existingPlacementURL: URL?

    var body: some View {
        NavigationStack {
            Form {
                Section("Giao diện") {
                    Picker("Giao diện", selection: $uiMode) {
                        ForEach(GuitarUIMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(GuitarTheme.surface)
                }

                Section("Đàn") {
                    Picker("Loại đàn", selection: $instrument) {
                        ForEach(GuitarInstrument.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(GuitarTheme.surface)
                }

                Section("Âm chuẩn") {
                    Stepper(value: $reference, in: 435...445) {
                        Text("A4 · \(reference) Hz")
                            .monospacedDigit()
                    }
                    .listRowBackground(GuitarTheme.surface)
                }

                Section("Gia sư giọng nói") {
                    Toggle("Bật giọng nói", isOn: $voiceEnabled)
                        .listRowBackground(GuitarTheme.surface)
                        .onChange(of: voiceEnabled) { _, enabled in
                            if !enabled {
                                VoiceTutor.shared.stop()
                            }
                        }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Tốc độ đọc")
                            Spacer()
                            Text(String(format: "%.2f", voiceRate))
                                .foregroundStyle(GuitarTheme.muted)
                                .monospacedDigit()
                        }
                        Slider(value: $voiceRate, in: 0.4...0.6, step: 0.02)
                            .disabled(!voiceEnabled)
                    }
                    .listRowBackground(GuitarTheme.surface)

                    Button {
                        sampleSeed += 1
                        VoiceTutor.shared.say(TutorScript.sampleLine(seed: sampleSeed), interrupt: true)
                    } label: {
                        HStack {
                            Label(
                                "Nghe thử",
                                systemImage: VoiceTutor.shared.isSpeaking ? "speaker.wave.2.fill" : "play.circle.fill"
                            )
                            Spacer()
                            if VoiceTutor.shared.isSpeaking {
                                Text("Đang đọc")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(GuitarTheme.mint)
                            }
                        }
                    }
                    .disabled(!voiceEnabled)
                    .listRowBackground(GuitarTheme.surface)

                    if !VoiceTutor.shared.hasTutorVoice {
                        GuitarNotice(
                            message: String(localized: "Chưa có giọng đọc ngoại tuyến. Bạn vẫn có thể xem hướng dẫn."),
                            icon: "exclamationmark.triangle"
                        )
                        .listRowBackground(GuitarTheme.surface)
                    }
                }

                Section("Ôn bài mỗi ngày") {
                    Toggle("Cho phép bỏ qua khi vào bài", isOn: $allowSkipWarmup)
                        .listRowBackground(GuitarTheme.surface)
                }

                Section("Dữ liệu Huấn luyện AI (JSONL)") {
                    HStack {
                        Label("Nhật ký phản xạ ôn bài", systemImage: "waveform.path.ecg")
                        Spacer()
                        Text("\(reviewEventCount) bản ghi")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(GuitarTheme.mint)
                    }
                    .listRowBackground(GuitarTheme.surface)

                    if let bundleURL = exportedBundleURL {
                        ShareLink(item: bundleURL) {
                            Label("Xuất gói dữ liệu Train AI (.json)", systemImage: "square.and.arrow.up.fill")
                                .fontWeight(.semibold)
                        }
                        .listRowBackground(GuitarTheme.surface)
                    }

                    if let reviewURL = existingReviewURL {
                        ShareLink(item: reviewURL) {
                            Label("Xuất review-events.jsonl (Model Ôn bài)", systemImage: "doc.plaintext")
                        }
                        .listRowBackground(GuitarTheme.surface)
                    }

                    if let placementURL = existingPlacementURL {
                        ShareLink(item: placementURL) {
                            Label("Xuất placement-results.jsonl (Model Đầu vào)", systemImage: "target")
                        }
                        .listRowBackground(GuitarTheme.surface)
                    }
                }

                Section("Nguồn bài hát") {
                    NavigationLink {
                        SongCreditsView()
                    } label: {
                        Label("Nguồn bài hát", systemImage: "music.note.list")
                    }
                    .listRowBackground(GuitarTheme.surface)
                }

                Section("Nguồn dữ liệu") {
                    Link("Dữ liệu mô hình · GuitarSet",
                         destination: URL(string: "https://doi.org/10.5281/zenodo.3371780")!)
                        .listRowBackground(GuitarTheme.surface)
                    Link("Giấy phép dữ liệu · CC BY 4.0",
                         destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
                        .listRowBackground(GuitarTheme.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .background(GuitarTheme.background.ignoresSafeArea())
            .foregroundStyle(GuitarTheme.ink)
            .tint(GuitarTheme.mint)
            .navigationTitle("Cài đặt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(GuitarTheme.background, for: .navigationBar)
            .toolbarColorScheme(.light, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") {
                        VoiceTutor.shared.stop()
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .foregroundStyle(GuitarTheme.mint)
                }
            }
        }
        .preferredColorScheme(.light)
        .task {
            let count = WarmupStore.reviewEventsCount()
            let bundle = WarmupStore.exportTrainingBundleURL()
            let revURL = WarmupStore.reviewEventsURL.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
            let placeURL = PlacementHistoryStore.fileURL.flatMap { FileManager.default.fileExists(atPath: $0.path) ? $0 : nil }
            reviewEventCount = count
            exportedBundleURL = bundle
            existingReviewURL = revURL
            existingPlacementURL = placeURL
        }
        .onDisappear {
            VoiceTutor.shared.stop()
        }
    }
}
