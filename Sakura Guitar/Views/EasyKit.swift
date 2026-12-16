import SwiftUI
import UIKit

struct TapHint: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: String
    @State private var bouncing = false

    init(_ text: String = "Bấm vào đây") {
        self.text = text
    }

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "hand.point.up.left.fill")
                .font(.caption.weight(.bold))
            Text(text)
                .font(.system(.caption, design: .rounded, weight: .bold))
                .lineLimit(1)
        }
        .fixedSize(horizontal: true, vertical: false)
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background {
            ZStack {
                Capsule().fill(GuitarTheme.lipColor(for: GuitarTheme.tangerine)).offset(y: 2)
                Capsule().fill(GuitarTheme.tangerine)
            }
        }
        .padding(.bottom, 2)
        .offset(y: reduceMotion ? 0 : (bouncing ? -4 : 0))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.65).repeatCount(4, autoreverses: true)) {
                bouncing = true
            }
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(2600))
                withAnimation(.easeOut(duration: 0.25)) {
                    bouncing = false
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct PulsingPlayButton: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let size: CGFloat
    let systemImage: String
    let tint: Color
    let accessibilityLabel: String
    let action: () -> Void

    @State private var pulseOuter = false
    @State private var pulseInner = false

    init(
        size: CGFloat = 96,
        systemImage: String = "play.fill",
        tint: Color = GuitarTheme.primary,
        accessibilityLabel: String = "Chơi",
        action: @escaping () -> Void
    ) {
        self.size = size
        self.systemImage = systemImage
        self.tint = tint
        self.accessibilityLabel = accessibilityLabel
        self.action = action
    }

    var body: some View {
        let fg = GuitarTheme.contrastForeground(for: tint)
        let lip = GuitarTheme.lipColor(for: tint)

        Button(action: action) {
            ZStack {
                if reduceMotion {
                    Circle()
                        .stroke(tint.opacity(0.32), lineWidth: 3)
                        .frame(width: size * 1.16, height: size * 1.16)
                } else {
                    Circle()
                        .stroke(tint.opacity(pulseOuter ? 0 : 0.42), lineWidth: 3)
                        .frame(width: size, height: size)
                        .scaleEffect(pulseOuter ? 1.38 : 1.0)
                    Circle()
                        .stroke(tint.opacity(pulseInner ? 0 : 0.42), lineWidth: 3)
                        .frame(width: size, height: size)
                        .scaleEffect(pulseInner ? 1.38 : 1.0)
                }

                Circle()
                    .fill(lip)
                    .frame(width: size, height: size)
                    .offset(y: 4)

                Circle()
                    .fill(tint)
                    .frame(width: size, height: size)

                Image(systemName: systemImage)
                    .font(.system(size: size * 0.36, weight: .bold))
                    .foregroundStyle(fg)
                    .offset(x: systemImage == "play.fill" ? size * 0.03 : 0)
            }
            .frame(width: size * 1.24, height: size * 1.24)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 1.5).repeatCount(4, autoreverses: false)) {
                pulseOuter = true
            }
            withAnimation(.easeOut(duration: 1.5).repeatCount(4, autoreverses: false).delay(0.75)) {
                pulseInner = true
            }
        }
    }
}

struct StarRow: View {
    let filled: Int
    var total: Int = 3
    var size: CGFloat = 18

    var body: some View {
        HStack(spacing: max(3, size * 0.2)) {
            ForEach(0..<total, id: \.self) { index in
                Image(systemName: "star.fill")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(index < filled ? GuitarTheme.starGold : GuitarTheme.lip)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(filled) trên \(total) sao")
    }
}

struct EasyModeToggleButton: View {
    @AppStorage(GuitarUIMode.storageKey) private var mode: GuitarUIMode = .easy

    private var nextMode: GuitarUIMode {
        mode == .easy ? .pro : .easy
    }

    private var currentLabel: String {
        mode == .easy ? "Chế độ: Dễ" : "Chế độ: Tab"
    }

    private var accessibilityText: String {
        nextMode == .pro ? "Chuyển sang chế độ Tab" : "Chuyển sang chế độ Dễ"
    }

    var body: some View {
        Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            mode = nextMode
        } label: {
            HStack(spacing: 6) {
                Image(systemName: mode.icon)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(mode == .easy ? GuitarTheme.mint : GuitarTheme.teal)
                Text(currentLabel)
                    .font(.system(.caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background {
                ZStack {
                    Capsule().fill(GuitarTheme.lip).offset(y: 2.5)
                    Capsule().fill(GuitarTheme.surface)
                    Capsule().stroke(GuitarTheme.border, lineWidth: 1.5)
                }
            }
            .padding(.bottom, 2.5)
        }
        .buttonStyle(.plain)
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(accessibilityText)
    }
}

// MARK: - Zero-AI Native Vector & Historical Museum Portrait Cover View

struct LessonArtView: View {
    let spec: LessonCoverStyle
    var height: CGFloat
    var cornerRadius: CGFloat = 14
    var tint: Color = GuitarTheme.primary
    var fallbackIcon: String = "guitars.fill"

    init(
        spec: LessonCoverStyle,
        height: CGFloat,
        cornerRadius: CGFloat = 14,
        tint: Color = GuitarTheme.primary,
        fallbackIcon: String = "guitars.fill"
    ) {
        self.spec = spec
        self.height = height
        self.cornerRadius = cornerRadius
        self.tint = tint
        self.fallbackIcon = fallbackIcon
    }

    init(
        assetName: String,
        height: CGFloat,
        cornerRadius: CGFloat = 14,
        tint: Color = GuitarTheme.primary,
        fallbackIcon: String = "guitars.fill"
    ) {
        self.init(
            spec: LessonArtwork.coverSpec(forKey: assetName),
            height: height,
            cornerRadius: cornerRadius,
            tint: tint,
            fallbackIcon: fallbackIcon
        )
    }

    var body: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay {
                GeometryReader { geo in
                    coverBody(size: geo.size)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(GuitarTheme.border.opacity(0.85), lineWidth: 1)
            )
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func coverBody(size: CGSize) -> some View {
        switch spec {
        case .composerPortrait(let asset, let artist, let year):
            ComposerPortraitCover(asset: asset, artist: artist, year: year, size: size)
        case .masterTrio:
            MasterTrioCover(size: size)
        case .chordCards(let names, let barreFret):
            ChordCardsVectorCover(names: names, barreFret: barreFret, size: size)
        case .fretboardNotes(let mode):
            FretboardNotesVectorCover(mode: mode, size: size)
        case .strumPattern(let style, let arrows, let meter):
            StrumPatternVectorCover(style: style, arrows: arrows, meter: meter, size: size)
        case .fingerstylePattern(let label, let pattern):
            FingerstyleVectorCover(label: label, pattern: pattern, size: size)
        case .sheetAndTab(let mode):
            SheetAndTabVectorCover(mode: mode, size: size)
        case .studioVector(let tool):
            StudioToolVectorCover(tool: tool, size: size, tint: tint, fallbackIcon: fallbackIcon)
        }
    }
}

// MARK: - 1. Archival Museum Composer Portrait Card

private struct ComposerPortraitCover: View {
    let asset: String
    let artist: String
    let year: Int?
    let size: CGSize

    var body: some View {
        let compact = size.height < 96
        let narrow = size.width < 148
        let tightRight = size.width < 210
        let portraitSize = min(
            size.height * (compact ? 0.72 : 0.76),
            narrow ? size.width * 0.76 : (tightRight ? size.width * 0.31 : size.width * 0.36)
        )

        ZStack {
            LinearGradient(
                colors: [GuitarTheme.color(0xFAF6EC), GuitarTheme.color(0xEDE3CE)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Subtle 5-line staff watermark
            Canvas { ctx, sz in
                let baseY = sz.height * 0.34
                let step = max(4, sz.height * 0.08)
                for i in 0..<5 {
                    let y = baseY + CGFloat(i) * step
                    var line = Path()
                    line.move(to: CGPoint(x: 0, y: y))
                    line.addLine(to: CGPoint(x: sz.width, y: y))
                    ctx.stroke(line, with: .color(GuitarTheme.lip.opacity(0.45)), lineWidth: 1)
                }
            }

            if narrow {
                ZStack(alignment: .bottomTrailing) {
                    portraitCircle(diameter: portraitSize)
                    if let year {
                        Text(String(year))
                            .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(GuitarTheme.gold, in: Capsule())
                            .offset(x: 4, y: 2)
                    }
                }
            } else {
                HStack(spacing: compact ? 7 : 10) {
                    portraitCircle(diameter: portraitSize)

                    VStack(alignment: .leading, spacing: compact ? 2 : 4) {
                        if let year {
                            Text("NĂM " + String(year))
                                .font(.system(size: tightRight ? 8.5 : (compact ? 9 : 10), weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(GuitarTheme.color(0x92400E))
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, tightRight ? 5.5 : 7)
                                .padding(.vertical, 2)
                                .background(GuitarTheme.starGold.opacity(0.32), in: Capsule())
                        }

                        Text(artist)
                            .font(.system(size: compact ? 10 : 12, weight: .bold, design: .serif))
                            .foregroundStyle(GuitarTheme.ink)
                            .lineLimit(2)
                            .minimumScaleFactor(0.68)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(.top, tightRight ? 8 : 0)
                    .padding(.trailing, tightRight ? 16 : 0)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, compact ? 8 : 12)
            }
        }
    }

    @ViewBuilder
    private func portraitCircle(diameter: CGFloat) -> some View {
        Group {
            if let uiImage = UIImage(named: asset) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                GuitarTheme.raised
                    .overlay {
                        Image(systemName: "music.quarternote.3")
                            .font(.system(size: diameter * 0.4, weight: .bold))
                            .foregroundStyle(GuitarTheme.gold)
                    }
            }
        }
        .frame(width: diameter, height: diameter)
        .clipShape(Circle())
        .overlay(Circle().stroke(.white, lineWidth: 2.5))
        .shadow(color: GuitarTheme.ink.opacity(0.14), radius: 4, y: 2)
    }
}

// MARK: - 2. Master Trio Portrait Medallions (Chapter 6: Bài hát)

private struct MasterTrioCover: View {
    let size: CGSize

    var body: some View {
        let d = min(size.height * 0.68, size.width * 0.30)
        let portraits = ["composer_vn_beodat", "composer_beethoven_1820", "composer_vivaldi_1723"]

        ZStack {
            LinearGradient(
                colors: [GuitarTheme.color(0xFFF6E3), GuitarTheme.color(0xFBE4C0)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { ctx, sz in
                for i in 0..<5 {
                    let y = sz.height * 0.25 + CGFloat(i) * (sz.height * 0.11)
                    var p = Path()
                    p.move(to: CGPoint(x: 0, y: y))
                    p.addLine(to: CGPoint(x: sz.width, y: y - sz.height * 0.12))
                    ctx.stroke(p, with: .color(GuitarTheme.gold.opacity(0.16)), lineWidth: 1.2)
                }
            }

            HStack(spacing: -d * 0.22) {
                ForEach(Array(portraits.enumerated()), id: \.offset) { idx, name in
                    Group {
                        if let uiImage = UIImage(named: name) {
                            Image(uiImage: uiImage)
                                .resizable()
                                .scaledToFill()
                        } else {
                            GuitarTheme.raised
                        }
                    }
                    .frame(width: d, height: d)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(.white, lineWidth: 2.5))
                    .shadow(color: GuitarTheme.ink.opacity(0.16), radius: 4, y: 2)
                    .zIndex(idx == 1 ? 2 : 1)
                    .scaleEffect(idx == 1 ? 1.08 : 0.96)
                }
            }
            .offset(y: -4)

            VStack {
                Spacer()
                HStack {
                    Spacer()
                    Text("DÂN CA · TẾT · CỔ ĐIỂN")
                        .font(.system(size: 9.5, weight: .bold, design: .rounded))
                        .foregroundStyle(GuitarTheme.color(0x92400E))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.white.opacity(0.9), in: Capsule())
                        .padding(7)
                }
            }
        }
    }
}

// MARK: - 3. Chord Cards Vector Cover

private struct ChordCardsVectorCover: View {
    let names: [String]
    let barreFret: Int?
    let size: CGSize

    var body: some View {
        let visibleNames = Array(names.prefix(size.width < 210 ? 2 : (names.count > 3 ? 3 : names.count)))
        let compact = size.height < 84
        let boardWidth = min(54, max(36, (size.width - 36) / CGFloat(max(1, visibleNames.count)) - 8))
        let boardHeight = min(size.height * (compact ? 0.56 : 0.54), 56)

        ZStack {
            LinearGradient(
                colors: [GuitarTheme.color(0xE9FBF0), GuitarTheme.color(0xE4F2FE)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            HStack(spacing: compact ? 8 : 12) {
                ForEach(Array(visibleNames.enumerated()), id: \.offset) { idx, name in
                    VStack(spacing: compact ? 3 : 5) {
                        miniRosewoodFretboard(
                            width: boardWidth,
                            height: boardHeight,
                            seed: idx,
                            isBarre: barreFret != nil && (idx == 0 || name.contains("chặn") || name.contains("B"))
                        )

                        Text(name)
                            .font(.system(size: compact ? 10 : 11, weight: .bold, design: .rounded))
                            .foregroundStyle(GuitarTheme.ink)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(.white, in: Capsule())
                            .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
                            .lineLimit(1)
                    }
                }
            }
            .padding(.horizontal, 10)
        }
    }

    private func miniRosewoodFretboard(width: CGFloat, height: CGFloat, seed: Int, isBarre: Bool) -> some View {
        Canvas { ctx, sz in
            let rect = CGRect(origin: .zero, size: sz)
            let shape = Path(roundedRect: rect, cornerRadius: 5)
            ctx.fill(shape, with: .color(GuitarTheme.rosewood))
            ctx.stroke(shape, with: .color(GuitarTheme.mapleEdge), lineWidth: 1.5)

            // Ivory nut
            ctx.fill(Path(CGRect(x: 0, y: 0, width: sz.width, height: 3.5)), with: .color(GuitarTheme.ivoryPaper))

            // 3 fret wires
            for f in 1...3 {
                let y = CGFloat(f) * (sz.height / 4)
                var wire = Path()
                wire.move(to: CGPoint(x: 2, y: y))
                wire.addLine(to: CGPoint(x: sz.width - 2, y: y))
                ctx.stroke(wire, with: .color(Color.white.opacity(0.35)), lineWidth: 1)
            }

            // 6 vertical strings
            for s in 0..<6 {
                let x = 5 + CGFloat(s) * ((sz.width - 10) / 5)
                var str = Path()
                str.move(to: CGPoint(x: x, y: 3))
                str.addLine(to: CGPoint(x: x, y: sz.height - 2))
                ctx.stroke(str, with: .color(s < 3 ? GuitarTheme.mapleEdge.opacity(0.85) : Color.white.opacity(0.75)), lineWidth: s < 3 ? 1.1 : 0.8)
            }

            // Finger dots or barre bar
            let dotR: CGFloat = min(4.2, sz.width * 0.085)
            if isBarre {
                let barY = sz.height * 0.14
                let bar = Path(roundedRect: CGRect(x: 3.5, y: barY - dotR * 0.7, width: sz.width - 7, height: dotR * 1.4), cornerRadius: dotR)
                ctx.fill(bar, with: .color(GuitarTheme.sky))
                let pts: [(Int, Int)] = [(2, 3), (3, 3), (4, 2)]
                for (i, p) in pts.enumerated() {
                    let cx = 5 + CGFloat(p.0) * ((sz.width - 10) / 5)
                    let cy = CGFloat(p.1) * (sz.height / 4) - sz.height * 0.12
                    ctx.fill(Path(ellipseIn: CGRect(x: cx - dotR, y: cy - dotR, width: dotR * 2, height: dotR * 2)),
                             with: .color(GuitarTheme.fingerColors[(i + 1) % 4]))
                }
            } else {
                let presets: [[(Int, Int)]] = [
                    [(1, 2), (2, 2)],
                    [(1, 2), (2, 2), (3, 1)],
                    [(0, 3), (1, 2), (5, 3)],
                ]
                let dots = presets[seed % presets.count]
                for (i, d) in dots.enumerated() {
                    let cx = 5 + CGFloat(d.0) * ((sz.width - 10) / 5)
                    let cy = CGFloat(d.1) * (sz.height / 4) - sz.height * 0.12
                    ctx.fill(Path(ellipseIn: CGRect(x: cx - dotR, y: cy - dotR, width: dotR * 2, height: dotR * 2)),
                             with: .color(GuitarTheme.fingerColors[i % 4]))
                }
            }
        }
        .frame(width: width, height: height)
        .shadow(color: GuitarTheme.ink.opacity(0.14), radius: 2, y: 1.5)
    }
}

// MARK: - 4. Fretboard Notes Vector Cover

private struct FretboardNotesVectorCover: View {
    let mode: String
    let size: CGSize

    var body: some View {
        let compact = size.height < 84

        ZStack {
            LinearGradient(
                colors: [GuitarTheme.color(0xEDF5FF), GuitarTheme.color(0xF6F3EC)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if mode == "chordGrid18" {
                let tiles = ["C", "G", "Am", "Em", "F", "Dm", "D", "A"]
                let cols = Array(repeating: GridItem(.flexible(), spacing: 5), count: 4)
                LazyVGrid(columns: cols, spacing: 5) {
                    ForEach(Array(tiles.enumerated()), id: \.offset) { idx, chord in
                        Text(chord)
                            .font(.system(size: compact ? 10 : 12, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: compact ? 22 : 28)
                            .background(GuitarTheme.fingerColors[idx % 4], in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                }
                .padding(.horizontal, 14)
            } else {
                Canvas { ctx, sz in
                    let padX: CGFloat = 14
                    let padY: CGFloat = max(8, sz.height * 0.16)
                    let neckRect = CGRect(x: padX, y: padY, width: sz.width - padX * 2, height: sz.height - padY * 2)
                    let neck = Path(roundedRect: neckRect, cornerRadius: 8)
                    ctx.fill(neck, with: .color(GuitarTheme.rosewood))
                    ctx.stroke(neck, with: .color(GuitarTheme.mapleEdge), lineWidth: 2)

                    // Ivory nut
                    ctx.fill(Path(CGRect(x: neckRect.minX, y: neckRect.minY + 1, width: 6, height: neckRect.height - 2)),
                             with: .color(GuitarTheme.ivoryPaper))

                    // 5 frets
                    let fretCount = 5
                    for f in 1..<fretCount {
                        let x = neckRect.minX + 6 + CGFloat(f) * ((neckRect.width - 8) / CGFloat(fretCount))
                        var wire = Path()
                        wire.move(to: CGPoint(x: x, y: neckRect.minY + 2))
                        wire.addLine(to: CGPoint(x: x, y: neckRect.maxY - 2))
                        ctx.stroke(wire, with: .color(Color.white.opacity(0.35)), lineWidth: 1.3)
                    }

                    // 6 strings
                    for s in 0..<6 {
                        let y = neckRect.minY + 7 + CGFloat(s) * ((neckRect.height - 14) / 5)
                        var str = Path()
                        str.move(to: CGPoint(x: neckRect.minX + 3, y: y))
                        str.addLine(to: CGPoint(x: neckRect.maxX - 3, y: y))
                        ctx.stroke(str, with: .color(s >= 3 ? GuitarTheme.mapleEdge.opacity(0.9) : Color.white.opacity(0.8)), lineWidth: s >= 3 ? 1.5 : 1)
                    }

                    // Mode dots
                    let r: CGFloat = min(6.5, max(4.2, neckRect.height * 0.085))
                    let points: [(Int, Int, Color)]
                    switch mode {
                    case "openStrings":
                        points = (0..<6).map { s in (0, s, GuitarTheme.fingerColors[s % 4]) }
                    case "frets1234":
                        points = [
                            (1, 5, GuitarTheme.fingerColors[0]),
                            (2, 5, GuitarTheme.fingerColors[1]),
                            (3, 4, GuitarTheme.fingerColors[2]),
                            (4, 3, GuitarTheme.fingerColors[3]),
                            (2, 1, GuitarTheme.fingerColors[1]),
                        ]
                    case "pentatonicBox":
                        points = [
                            (1, 5, GuitarTheme.tangerine), (4, 5, GuitarTheme.sky),
                            (1, 4, GuitarTheme.sky), (3, 4, GuitarTheme.sky),
                            (1, 3, GuitarTheme.sky), (3, 3, GuitarTheme.tangerine),
                            (1, 2, GuitarTheme.sky), (3, 2, GuitarTheme.sky),
                            (1, 1, GuitarTheme.sky), (4, 1, GuitarTheme.sky),
                            (1, 0, GuitarTheme.tangerine), (4, 0, GuitarTheme.sky),
                        ]
                    case "capoFret2":
                        let capoCellW = (neckRect.width - 8) / CGFloat(fretCount)
                        let capoX = neckRect.minX + 6 + 1.62 * capoCellW
                        let capoRect = CGRect(x: capoX - 4.5, y: neckRect.minY - 3, width: 9, height: neckRect.height + 6)
                        let capoPath = Path(roundedRect: capoRect, cornerRadius: 4.5)
                        ctx.fill(capoPath, with: .color(GuitarTheme.gold))
                        ctx.stroke(capoPath, with: .color(.white), lineWidth: 1.4)
                        points = [
                            (4, 4, GuitarTheme.fingerColors[2]),
                            (3, 1, GuitarTheme.fingerColors[0]),
                            (4, 3, GuitarTheme.fingerColors[1]),
                        ]
                    default: // cMajorScale
                        points = [
                            (3, 4, GuitarTheme.primary), (0, 3, GuitarTheme.sky),
                            (2, 3, GuitarTheme.sky), (3, 3, GuitarTheme.sky),
                            (0, 2, GuitarTheme.sky), (2, 2, GuitarTheme.sky),
                            (0, 1, GuitarTheme.sky), (1, 1, GuitarTheme.primary),
                        ]
                    }

                    let cellW = (neckRect.width - 8) / CGFloat(fretCount)
                    for (fret, str, color) in points {
                        let cx = fret == 0
                            ? neckRect.minX + 3
                            : neckRect.minX + 6 + (CGFloat(fret) - 0.5) * cellW
                        let cy = neckRect.minY + 7 + CGFloat(str) * ((neckRect.height - 14) / 5)
                        let dotRect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
                        ctx.fill(Path(ellipseIn: dotRect), with: .color(color))
                        ctx.stroke(Path(ellipseIn: dotRect), with: .color(.white), lineWidth: 1)
                    }
                }
            }
        }
    }
}

// MARK: - 5. Strum Pattern Rosette + Rhythm Arrows Vector Cover

private struct StrumPatternVectorCover: View {
    let style: String
    let arrows: [String]
    let meter: String
    let size: CGSize

    var body: some View {
        let compact = size.height < 84
        let tokens = Array(arrows.prefix(size.width < 190 ? 4 : 6))

        ZStack {
            LinearGradient(
                colors: [GuitarTheme.color(0xFFF8EA), GuitarTheme.color(0xF3E2C3)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Vector acoustic soundhole & 6 strings
            Canvas { ctx, sz in
                let center = CGPoint(x: sz.width * 0.5, y: sz.height * 0.52)
                let holeR = min(sz.width, sz.height) * 0.34
                ctx.fill(Path(ellipseIn: CGRect(x: center.x - holeR, y: center.y - holeR, width: holeR * 2, height: holeR * 2)),
                         with: .color(GuitarTheme.rosewoodDeep.opacity(0.86)))
                ctx.stroke(Path(ellipseIn: CGRect(x: center.x - holeR - 4, y: center.y - holeR - 4, width: (holeR + 4) * 2, height: (holeR + 4) * 2)),
                           with: .color(GuitarTheme.mapleEdge), lineWidth: 2.5)
                ctx.stroke(Path(ellipseIn: CGRect(x: center.x - holeR - 9, y: center.y - holeR - 9, width: (holeR + 9) * 2, height: (holeR + 9) * 2)),
                           with: .color(GuitarTheme.gold.opacity(0.45)), lineWidth: 1.5)

                for s in 0..<6 {
                    let y = sz.height * 0.20 + CGFloat(s) * (sz.height * 0.12)
                    var str = Path()
                    str.move(to: CGPoint(x: 0, y: y))
                    str.addLine(to: CGPoint(x: sz.width, y: y))
                    ctx.stroke(str, with: .color(s >= 3 ? GuitarTheme.mapleEdge.opacity(0.75) : Color.white.opacity(0.65)), lineWidth: 1.2)
                }
            }

            VStack(spacing: compact ? 4 : 6) {
                HStack(spacing: 5) {
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        Text(style.uppercased())
                            .font(.system(size: 9, weight: .bold, design: .rounded))
                            .foregroundStyle(GuitarTheme.color(0x78350F))
                        Text(meter)
                            .font(.system(size: 9, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(GuitarTheme.ink.opacity(0.78), in: Capsule())
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(.white.opacity(0.92), in: Capsule())
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)

                Spacer(minLength: 0)

                HStack(spacing: compact ? 4 : 5) {
                    ForEach(Array(tokens.enumerated()), id: \.offset) { _, token in
                        Text(token)
                            .font(.system(size: compact ? 11 : 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .padding(.horizontal, token.count > 1 ? 6 : 0)
                            .frame(minWidth: compact ? 22 : 27, minHeight: compact ? 24 : 30)
                            .background(arrowColor(for: token), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, compact ? 6 : 10)
            }
            .padding(.top, compact ? 6 : 8)
        }
    }

    private func arrowColor(for token: String) -> Color {
        if token.contains("🌸") { return GuitarTheme.pink }
        if token.contains("✕") || token == "x" { return GuitarTheme.pink }
        if token.contains("⇣") { return GuitarTheme.gold }
        if token.contains("↓↑") { return GuitarTheme.lavender }
        if token.contains("↑") { return GuitarTheme.teal }
        if token == "p" || token.contains("Bùm") || token.contains("ima") { return GuitarTheme.tangerine }
        return GuitarTheme.primary
    }
}

// MARK: - 6. Fingerstyle Pattern Vector Cover

private struct FingerstyleVectorCover: View {
    let label: String
    let pattern: [String]
    let size: CGSize

    var body: some View {
        let compact = size.height < 84
        let tokens = Array(pattern.prefix(size.width < 190 ? 4 : 6))

        ZStack {
            LinearGradient(
                colors: [GuitarTheme.color(0xFFF3F5), GuitarTheme.color(0xF8EAE4)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Canvas { ctx, sz in
                let center = CGPoint(x: sz.width * 0.24, y: sz.height * 0.5)
                let r = min(sz.width, sz.height) * 0.30
                ctx.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                         with: .color(GuitarTheme.rosewoodDeep.opacity(0.85)))
                ctx.stroke(Path(ellipseIn: CGRect(x: center.x - r - 5, y: center.y - r - 5, width: (r + 5) * 2, height: (r + 5) * 2)),
                           with: .color(GuitarTheme.pink.opacity(0.5)), lineWidth: 2.5)

                for s in 0..<6 {
                    let y = sz.height * 0.20 + CGFloat(s) * (sz.height * 0.12)
                    var str = Path()
                    str.move(to: CGPoint(x: 0, y: y))
                    str.addLine(to: CGPoint(x: sz.width, y: y))
                    ctx.stroke(str, with: .color(GuitarTheme.lip.opacity(0.55)), lineWidth: 1.2)
                }
            }

            VStack(spacing: compact ? 4 : 7) {
                Text(label)
                    .font(.system(size: compact ? 10 : 11, weight: .bold, design: .rounded))
                    .foregroundStyle(GuitarTheme.pink)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.white.opacity(0.92), in: Capsule())

                HStack(spacing: compact ? 4 : 6) {
                    ForEach(Array(tokens.enumerated()), id: \.offset) { idx, tok in
                        Text(tok)
                            .font(.system(size: compact ? 11 : 13, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                            .frame(width: compact ? 23 : 28, height: compact ? 23 : 28)
                            .background(GuitarTheme.fingerColors[idx % 4], in: Circle())
                            .overlay(Circle().stroke(.white, lineWidth: 1.5))
                            .shadow(color: GuitarTheme.ink.opacity(0.14), radius: 2, y: 1)
                    }
                }
            }
            .padding(.horizontal, 8)
        }
    }
}

// MARK: - 7. Sheet & TAB Manuscript Vector Cover

private struct SheetAndTabVectorCover: View {
    let mode: String
    let size: CGSize

    var body: some View {
        let compact = size.height < 84

        ZStack {
            GuitarTheme.ivoryPaper

            Canvas { ctx, sz in
                let isTab = mode == "tab"
                let lineCount = isTab ? 6 : 5
                let padX: CGFloat = 14
                let padY: CGFloat = sz.height * 0.22
                let step = (sz.height - padY * 2) / CGFloat(lineCount - 1)

                for i in 0..<lineCount {
                    let y = padY + CGFloat(i) * step
                    var line = Path()
                    line.move(to: CGPoint(x: padX, y: y))
                    line.addLine(to: CGPoint(x: sz.width - padX, y: y))
                    ctx.stroke(line, with: .color(GuitarTheme.ink.opacity(0.32)), lineWidth: 1.2)
                }

                // Measure bar lines
                for frac in [0.0, 0.5, 1.0] {
                    let x = padX + (sz.width - padX * 2) * CGFloat(frac)
                    var bar = Path()
                    bar.move(to: CGPoint(x: x, y: padY))
                    bar.addLine(to: CGPoint(x: x, y: padY + CGFloat(lineCount - 1) * step))
                    ctx.stroke(bar, with: .color(GuitarTheme.ink.opacity(0.55)), lineWidth: 1.5)
                }

                if !isTab {
                    let xs: [CGFloat] = [0.24, 0.40, 0.58, 0.74, 0.88]
                    let rows: [Int] = [3, 2, 1, 2, 0]
                    for (idx, xf) in xs.enumerated() {
                        let cx = padX + (sz.width - padX * 2) * xf
                        let cy = padY + CGFloat(rows[idx]) * step
                        let noteColor = idx == 2 ? GuitarTheme.teal : GuitarTheme.ink
                        ctx.fill(Path(ellipseIn: CGRect(x: cx - 6, y: cy - 4.5, width: 12, height: 9)), with: .color(noteColor))
                        var stem = Path()
                        stem.move(to: CGPoint(x: cx + 5, y: cy))
                        stem.addLine(to: CGPoint(x: cx + 5, y: max(6, cy - 24)))
                        ctx.stroke(stem, with: .color(noteColor), lineWidth: 2)
                    }
                }
            }

            if mode == "tab" {
                HStack(spacing: 10) {
                    VStack(spacing: 0) {
                        Text("T\nA\nB")
                            .font(.system(size: compact ? 9 : 11, weight: .bold, design: .rounded))
                            .foregroundStyle(GuitarTheme.teal)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.leading, 18)

                    Spacer()

                    HStack(spacing: compact ? 8 : 14) {
                        ForEach(["0", "2", "3", "0"], id: \.self) { fret in
                            Text(fret)
                                .font(.system(size: compact ? 11 : 13, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.white)
                                .frame(width: compact ? 20 : 24, height: compact ? 20 : 24)
                                .background(GuitarTheme.teal, in: Circle())
                        }
                    }
                    .padding(.trailing, 20)
                }
            } else if mode == "rhythm" {
                VStack {
                    HStack {
                        Spacer()
                        Text("1 · 2 · 3 · 4")
                            .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(GuitarTheme.mint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(GuitarTheme.mintSoft, in: Capsule())
                            .padding(8)
                    }
                    Spacer()
                }
            }
        }
    }
}

// MARK: - 8. Studio Tools Vector Cover

private struct StudioToolVectorCover: View {
    let tool: String
    let size: CGSize
    let tint: Color
    let fallbackIcon: String

    var body: some View {
        let compact = size.height < 84

        ZStack {
            LinearGradient(
                colors: [tint.opacity(0.14), GuitarTheme.color(0xFAF7F0)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            switch tool {
            case "chordTrainer":
                HStack(spacing: compact ? 8 : 12) {
                    Text("Em")
                        .font(.system(size: compact ? 13 : 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: compact ? 36 : 44, height: compact ? 36 : 44)
                        .background(GuitarTheme.teal, in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                    VStack(spacing: 2) {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: compact ? 11 : 13, weight: .bold))
                            .foregroundStyle(GuitarTheme.mint)
                        Text("60s")
                            .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(GuitarTheme.ink)
                    }

                    Text("Am")
                        .font(.system(size: compact ? 13 : 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.white)
                        .frame(width: compact ? 36 : 44, height: compact ? 36 : 44)
                        .background(GuitarTheme.primary, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                }

            case "metronome":
                Canvas { ctx, sz in
                    let cx = sz.width * 0.5
                    let topY = sz.height * 0.16
                    let botY = sz.height * 0.86
                    let topW: CGFloat = min(22, sz.width * 0.14)
                    let botW: CGFloat = min(56, sz.width * 0.36)

                    var trap = Path()
                    trap.move(to: CGPoint(x: cx - topW * 0.5, y: topY))
                    trap.addLine(to: CGPoint(x: cx + topW * 0.5, y: topY))
                    trap.addLine(to: CGPoint(x: cx + botW * 0.5, y: botY))
                    trap.addLine(to: CGPoint(x: cx - botW * 0.5, y: botY))
                    trap.closeSubpath()
                    ctx.fill(trap, with: .color(GuitarTheme.rosewood))
                    ctx.stroke(trap, with: .color(GuitarTheme.mapleEdge), lineWidth: 2)

                    // Swinging pendulum arm
                    var arm = Path()
                    arm.move(to: CGPoint(x: cx, y: botY - 8))
                    arm.addLine(to: CGPoint(x: cx + botW * 0.42, y: topY + 6))
                    ctx.stroke(arm, with: .color(GuitarTheme.starGold), lineWidth: 3)

                    // Weight
                    let wx = cx + botW * 0.24
                    let wy = (botY + topY) * 0.52
                    ctx.fill(Path(roundedRect: CGRect(x: wx - 6, y: wy - 4, width: 12, height: 8), cornerRadius: 2),
                             with: .color(GuitarTheme.teal))
                }

            case "scaleJam":
                FretboardNotesVectorCover(mode: "pentatonicBox", size: size)

            case "earTrainer":
                ZStack {
                    ForEach(0..<3, id: \.self) { ring in
                        Circle()
                            .stroke(GuitarTheme.pink.opacity(0.28 - Double(ring) * 0.07), lineWidth: 2)
                            .frame(width: min(size.height, size.width) * CGFloat(0.54 + Double(ring) * 0.22))
                    }
                    Image(systemName: "headphones")
                        .font(.system(size: min(32, size.height * 0.44), weight: .bold))
                        .foregroundStyle(GuitarTheme.pink)
                }

            default:
                Image(systemName: fallbackIcon)
                    .font(.system(size: min(32, size.height * 0.42), weight: .bold))
                    .foregroundStyle(tint)
            }
        }
    }
}
