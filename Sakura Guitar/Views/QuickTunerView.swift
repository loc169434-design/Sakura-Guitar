import SwiftUI

struct QuickTunerView: View {
    let audio: GuitarAudio
    @AppStorage("guitar.tuning") private var tuning: Tuning = .standard
    @AppStorage("guitar.referenceA4") private var reference = 440
    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @State private var open = false
    @State private var detected: Int?
    @State private var cents = 0

    var body: some View {
        Button { open = true } label: {
            HStack {
                SakuraIcon(.tuner, size: 18, color: GuitarTheme.primary)
                Text("Lên dây nhanh").fontWeight(.bold)
                Spacer()
                Text(tuning.noteLetters).foregroundStyle(GuitarTheme.primary)
            }
            .font(.caption)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 15))
            .overlay(RoundedRectangle(cornerRadius: 15).stroke(GuitarTheme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .sheet(isPresented: $open, onDismiss: { audio.stop() }) {
            ScrollView {
                VStack(spacing: 12) {
                    Text("\(tuning.rawValue)  ·  A4 \(reference) Hz")
                    HStack {
                        ForEach((1...6).reversed(), id: \.self) { string in
                            let midi = tuning.midi(for: string)
                            Button {
                                detected = nil
                                audio.reference(midi: midi, a4: reference, instrument: instrument)
                            } label: {
                                Text(Pitch.name(midi)).bold().frame(minWidth: 40, minHeight: 44)
                            }
                            .foregroundStyle(detected == string ? GuitarTheme.primary : GuitarTheme.ink)
                        }
                    }
                    if audio.mode == .listening, let detected {
                        Text("Dây \(detected)  ·  \(Pitch.name(tuning.midi(for: detected)))  ·  \(cents > 0 ? "+" : "")\(cents) ¢")
                            .font(.title2.bold()).foregroundStyle(GuitarTheme.primary)
                        Text(abs(cents) <= 5 ? "Đúng cao độ" : cents < 0 ? "Siết dây" : "Nới dây")
                    } else {
                        Text(audio.error ?? (audio.mode == .listening ? "Gảy một dây" : "Chạm nốt để nghe mẫu"))
                    }
                    HStack(spacing: 20) {
                        Button(audio.mode == .listening ? "Dừng micro" : "Bật micro") {
                            if audio.mode == .listening { audio.stop() } else { audio.listen() }
                        }.disabled(audio.mode == .requesting)
                        Button("Xong") { audio.stop(); open = false }
                    }.frame(minHeight: 44)
                }.frame(maxWidth: .infinity).padding(20)
            }
            .task(id: audio.mode) {
                detected = nil
                guard audio.mode == .listening else { return }
                var last = ContinuousClock.now
                while !Task.isCancelled {
                    let now = ContinuousClock.now
                    if let reading = audio.reading, reading.confidence >= 0.55,
                       let string = tuning.nearestString(to: reading.frequency, reference: reference) {
                        detected = string
                        cents = Int(Pitch.cents(reading.frequency, from: Pitch.frequency(tuning.midi(for: string), reference: reference)).rounded())
                        last = now
                    } else if now - last >= .milliseconds(150) { detected = nil }
                    if now - last >= .seconds(20) { audio.stop(); break }
                    try? await Task.sleep(for: .milliseconds(50))
                }
            }
            .presentationDetents([.medium, .large])
        }
    }
}
