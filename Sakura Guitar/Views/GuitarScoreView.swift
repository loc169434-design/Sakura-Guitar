import SwiftUI

enum GuitarNotation: String, CaseIterable {
    case tab = "Tab", score = "Khuông nhạc"
}

struct GuitarScoreView: View {
    let lesson: GuitarLesson
    let bar: Int
    let notation: GuitarNotation
    let highlightedTick: Int?
    let select: (TabEvent) -> Void
    @ScaledMetric(relativeTo: .body) private var tabSpacing = 23.0
    @ScaledMetric(relativeTo: .body) private var cell = 45.0

    private var events: [TabEvent] { lesson.events.filter { lesson.ticks(in: bar).contains($0.startTick) } }
    private var height: CGFloat { notation == .tab ? tabSpacing * 5 + 58 : 162 }
    private var labelWidth: CGFloat { notation == .tab ? 47 : 64 }

    var body: some View {
        GeometryReader { layout in
            let minimum = eventsMinimumWidth
            let width = max(layout.size.width, labelWidth + minimum)
            ScrollViewReader { scroll in
                ScrollView(.horizontal) {
                    ZStack(alignment: .topLeading) {
                        sheet
                        ForEach(events) { event in
                            let x = position(event, width: width)
                            eventButton(event, width: targetWidth(event, width: width))
                                .position(x: x, y: height / 2)
                                .id(event.id)
                        }
                    }
                    .frame(width: width, height: height)
                }
                .onChange(of: highlightedTick, initial: true) { _, tick in
                    if let tick, events.contains(where: { $0.id == tick }) { scroll.scrollTo(tick, anchor: .center) }
                }
            }
        }
        .frame(height: height)
        .background(GuitarTheme.ivoryPaper, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(GuitarTheme.border, lineWidth: 1.5)
        )
        .accessibilityLabel(notation == .tab ? "Tab ô nhịp \(bar + 1)" : "Khuông nhạc ô nhịp \(bar + 1)")
    }

    private var eventsMinimumWidth: CGFloat {
        let shortestGap = zip(events, events.dropFirst()).map { $1.id - $0.id }.min() ?? lesson.ticksPerBeat
        return max(cell * 3, CGFloat(lesson.ticksPerBar) / CGFloat(shortestGap) * cell + cell + 5)
    }

    private func horizontalNoteBounds(width: CGFloat) -> (startX: CGFloat, span: CGFloat, lastX: CGFloat) {
        let lastX = max(labelWidth + cell, width - 5)
        let startX = labelWidth + cell / 2
        let endX = max(startX + 1, lastX - cell / 2)
        return (startX, endX - startX, lastX)
    }

    private func targetWidth(_ event: TabEvent, width: CGFloat) -> CGFloat {
        let gap = events.lazy.filter { $0.id != event.id }.map { abs($0.id - event.id) }.min() ?? lesson.ticksPerBeat
        let bounds = horizontalNoteBounds(width: width)
        return max(44, min(cell, CGFloat(gap) / CGFloat(lesson.ticksPerBar) * bounds.span))
    }

    private func position(_ event: TabEvent, width: CGFloat) -> CGFloat {
        let progress = CGFloat(event.startTick - lesson.ticks(in: bar).lowerBound) / CGFloat(lesson.ticksPerBar)
        let bounds = horizontalNoteBounds(width: width)
        return bounds.startX + progress * bounds.span
    }

    private var sheet: some View {
        Canvas { context, size in
            let bounds = horizontalNoteBounds(width: size.width)
            let lastX = bounds.lastX
            if notation == .tab {
                for string in 1...6 {
                    let y = tabY(string)
                    drawLine(context, from: CGPoint(x: labelWidth - 12, y: y), to: CGPoint(x: lastX, y: y))
                    let midi = lesson.tuningMidiByStringFromSixToOne[6 - string]
                    context.draw(Text(Pitch.name(midi)).font(.caption.monospaced()).foregroundStyle(GuitarTheme.muted),
                                 at: CGPoint(x: 16, y: y))
                }
                let beatCount = max(1, lesson.meter[0])
                for beat in 0...beatCount {
                    let x: CGFloat
                    if beat == 0 {
                        x = labelWidth - 1
                    } else if beat == beatCount {
                        x = lastX
                    } else {
                        x = bounds.startX + bounds.span * CGFloat(beat) / CGFloat(beatCount)
                    }
                    drawLine(context, from: CGPoint(x: x, y: tabY(1)), to: CGPoint(x: x, y: tabY(6)),
                             opacity: beat == 0 || beat == beatCount ? 0.57 : 0.18)
                }
            } else {
                for line in 0..<5 {
                    let y = 61 + CGFloat(line) * 10
                    drawLine(context, from: CGPoint(x: 7, y: y), to: CGPoint(x: lastX, y: y))
                }
                drawLine(context, from: CGPoint(x: lastX, y: 61), to: CGPoint(x: lastX, y: 101), opacity: 0.75)
                context.draw(Text("𝄞").font(.system(size: 50)).foregroundStyle(GuitarTheme.ink), at: CGPoint(x: 24, y: 83))
                context.draw(Text("\(lesson.meter[0])").font(.system(size: 17, weight: .heavy, design: .serif)).foregroundStyle(GuitarTheme.ink),
                             at: CGPoint(x: 49, y: 73))
                context.draw(Text("\(lesson.meter[1])").font(.system(size: 17, weight: .heavy, design: .serif)).foregroundStyle(GuitarTheme.ink),
                             at: CGPoint(x: 49, y: 92))
            }
        }
        .accessibilityHidden(true)
    }

    private func tabY(_ string: Int) -> CGFloat { 29 + CGFloat(string - 1) * tabSpacing }

    private func eventButton(_ event: TabEvent, width: CGFloat) -> some View {
        let selected = event.startTick == highlightedTick
        return Button { select(event) } label: {
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 9)
                    .fill(selected ? GuitarTheme.sky.opacity(0.22) : .clear)
                if notation == .tab {
                    if let chord = event.chord {
                        Text(chord)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(GuitarTheme.ink)
                            .position(x: width / 2, y: 11)
                    }
                    ForEach(event.notes, id: \.string) { note in
                        Text(note.pluck == "x" ? "x" : "\(note.fret)")
                            .font(.body.weight(.semibold).monospacedDigit())
                            .foregroundStyle(selected ? GuitarTheme.mint : GuitarTheme.ink)
                            .padding(.horizontal, 4)
                            .background(GuitarTheme.ivoryPaper, in: RoundedRectangle(cornerRadius: 4))
                            .position(x: width / 2, y: tabY(note.string))
                        if let pluck = note.pluck, pluck != "x" {
                            Text(pluck)
                                .font(.caption2.italic().monospaced())
                                .foregroundStyle(GuitarTheme.teal)
                                .position(x: width / 2 + 14, y: tabY(note.string) - 9)
                        }
                    }
                } else {
                    staffNotes(event, selected: selected)
                }
            }
            .frame(width: width, height: height)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityNotes(event))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func staffNotes(_ event: TabEvent, selected: Bool) -> some View {
        Canvas { context, size in
            // Guitar treble notation is written one octave above sounding pitch.
            let midi = Set(event.notes.filter { $0.pluck != "x" }.map { $0.midi(in: lesson.tuningMidiByStringFromSixToOne) + 12 }).sorted()
            let positions = midi.map(staffPosition)
            guard let lowest = positions.first, let highest = positions.last else { return }
            let headColor = selected ? GuitarTheme.action : GuitarTheme.ink
            let x = size.width / 2
            let beats = Double(event.durationTick) / Double(lesson.ticksPerBeat)
            let stemUp = (lowest + highest) < 8

            for (pitch, position) in zip(midi, positions) {
                let y = 101 - CGFloat(position) * 5
                if position < -1 {
                    for line in stride(from: -2, through: position, by: -2) {
                        ledger(context, at: 101 - CGFloat(line) * 5, center: x)
                    }
                } else if position > 9 {
                    for line in stride(from: 10, through: position, by: 2) {
                        ledger(context, at: 101 - CGFloat(line) * 5, center: x)
                    }
                }
                let head = Path(ellipseIn: CGRect(x: x - 5.5, y: y - 3.8, width: 11, height: 7.6))
                if beats >= 2 {
                    context.fill(head, with: .color(GuitarTheme.ivoryPaper))
                    context.stroke(head, with: .color(headColor), lineWidth: 1.7)
                } else {
                    context.fill(head, with: .color(headColor))
                }
                if Pitch.names[pitch % 12].contains("♯") {
                    context.draw(Text("♯").font(.system(size: 13)).foregroundStyle(headColor),
                                 at: CGPoint(x: x - 12.5, y: y - 1))
                }
            }

            if beats < 4 {
                let xStem = x + (stemUp ? 4.9 : -4.9)
                let start = 101 - CGFloat(stemUp ? lowest : highest) * 5
                let end = 101 - CGFloat(stemUp ? highest : lowest) * 5 + (stemUp ? -27 : 27)
                var stem = Path()
                stem.move(to: CGPoint(x: xStem, y: start))
                stem.addLine(to: CGPoint(x: xStem, y: end))
                context.stroke(stem, with: .color(headColor), lineWidth: 1.4)
                if beats < 1 {
                    let flags = beats <= 0.25 ? 2 : 1
                    let direction: CGFloat = stemUp ? 1 : -1
                    for flag in 0..<flags {
                        let y = end + CGFloat(flag * 5) * direction
                        var path = Path()
                        path.move(to: CGPoint(x: xStem, y: y))
                        path.addQuadCurve(to: CGPoint(x: xStem + 6, y: y + direction * 14),
                                          control: CGPoint(x: xStem + 10, y: y + direction * 6))
                        context.stroke(path, with: .color(headColor), lineWidth: 1.6)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func staffPosition(_ midi: Int) -> Int {
        let letters = [0, 0, 1, 1, 2, 3, 3, 4, 4, 5, 5, 6]
        return (midi / 12 - 1) * 7 + letters[midi % 12] - (4 * 7 + 2)
    }

    private func ledger(_ context: GraphicsContext, at y: CGFloat, center: CGFloat) {
        drawLine(context, from: CGPoint(x: center - 8, y: y), to: CGPoint(x: center + 8, y: y), opacity: 0.9)
    }

    private func drawLine(_ context: GraphicsContext, from start: CGPoint, to end: CGPoint, opacity: Double = 0.45) {
        var path = Path()
        path.move(to: start)
        path.addLine(to: end)
        context.stroke(path, with: .color(GuitarTheme.ink.opacity(opacity)), lineWidth: 1)
    }

    private func accessibilityNotes(_ event: TabEvent) -> String {
        let notes = event.notes.map { note in
            let pitch = Pitch.name(note.midi(in: lesson.tuningMidiByStringFromSixToOne))
            let finger = note.finger.map { ", ngón bấm \($0)" } ?? ""
            let pluck = note.pluck.map { ", ngón gảy \($0)" } ?? ""
            return "Dây \(note.string), phím \(note.fret), \(pitch)\(finger)\(pluck)"
        }.joined(separator: ". ")
        return event.chord.map { "Hợp âm \($0). \(notes)" } ?? notes
    }
}
