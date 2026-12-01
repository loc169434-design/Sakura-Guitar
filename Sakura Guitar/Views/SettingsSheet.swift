import SwiftUI

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @AppStorage("guitar.referenceA4") private var reference = 440

    var body: some View {
        NavigationStack {
            Form {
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

                if let url = PlacementHistoryStore.fileURL, FileManager.default.fileExists(atPath: url.path) {
                    Section("Kiểm tra trình độ") {
                        ShareLink("Xuất kết quả kiểm tra", item: url)
                            .listRowBackground(GuitarTheme.surface)
                    }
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
            .toolbarBackground(GuitarTheme.background, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                        .fontWeight(.bold)
                        .foregroundStyle(GuitarTheme.mint)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
