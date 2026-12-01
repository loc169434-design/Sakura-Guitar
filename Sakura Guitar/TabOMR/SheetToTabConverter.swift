import Foundation

/// Converts a Sheet OMR `ScannedScore` into a playable `GuitarLesson` using `FretMapper.tab(...)`.
enum SheetToTabConverter {
    static func convert(
        score: ScannedScore,
        title: String? = nil,
        tuning: Tuning = .standard,
        writtenForGuitar: Bool = true,
        preferOpen: Bool = true
    ) -> GuitarLesson {
        let ticksPerBeat = 4
        let validMeter = ((1...12).contains(score.numerator) && [2, 4, 8].contains(score.denominator))
            ? [score.numerator, score.denominator]
            : [4, 4]
        let ticksPerBar = ticksPerBeat * 4 / validMeter[1] * validMeter[0]
        let maxTickLimit = ticksPerBar * 64
        let beatsPerBar = max(1.0, score.beatsPerMeasure)
        let transpose = writtenForGuitar ? -12 : 0

        var grouped: [Int: (durationTick: Int, midis: [Int])] = [:]
        for note in score.notes {
            let beatPos = Double(note.measure) * beatsPerBar + max(0.0, note.beat)
            let startTick = max(0, Int((beatPos * Double(ticksPerBeat)).rounded()))
            let durTick = max(1, Int((max(0.25, note.duration) * Double(ticksPerBeat)).rounded()))
            let midi = max(28, min(96, note.midi + transpose))
            if var existing = grouped[startTick] {
                existing.durationTick = min(existing.durationTick, durTick)
                existing.midis.append(midi)
                grouped[startTick] = existing
            } else {
                grouped[startTick] = (durTick, [midi])
            }
        }

        let ordered = grouped.keys.sorted().map { tick in
            (startTick: tick, durationTick: grouped[tick]!.durationTick, midis: grouped[tick]!.midis)
        }

        let rawEvents = FretMapper.tab(notes: ordered, tuning: tuning.pitches, preferOpen: preferOpen)
        var sanitized: [TabEvent] = []
        sanitized.reserveCapacity(min(1024, rawEvents.count))
        for i in rawEvents.indices {
            guard sanitized.count < 1024 else { break }
            let ev = rawEvents[i]
            let nextStart = i + 1 < rawEvents.count ? rawEvents[i + 1].startTick : (ev.startTick + ticksPerBar)
            let gapLimit = max(1, nextStart - ev.startTick)
            let dur = max(1, min(ev.durationTick, ticksPerBar, gapLimit))
            guard ev.startTick + dur <= maxTickLimit else { break }
            sanitized.append(TabEvent(
                startTick: ev.startTick,
                durationTick: dur,
                notes: ev.notes,
                chord: ev.chord,
                stroke: ev.stroke
            ))
        }

        let rawTitle = (title ?? score.title).trimmingCharacters(in: .whitespacesAndNewlines)
        return GuitarLesson(
            schemaVersion: 2,
            id: "import-\(UUID().uuidString.lowercased())",
            title: rawTitle.isEmpty ? "Bản nhạc đã nhập" : rawTitle,
            track: .basics,
            detail: "\(sanitized.count) nốt/hợp âm · Chuyển từ sheet nhạc",
            coaching: "Nghe thử tốc độ chậm và kiểm tra lại phím bấm ở những đoạn cao.",
            tempo: max(40, min(180, Int(score.tempo.rounded()))),
            ticksPerBeat: ticksPerBeat,
            meter: validMeter,
            tuningMidiByStringFromSixToOne: tuning.pitches,
            events: sanitized,
            unit: "imported",
            skills: ["sheetReading", "tabReading"],
            stage: nil
        )
    }
}
