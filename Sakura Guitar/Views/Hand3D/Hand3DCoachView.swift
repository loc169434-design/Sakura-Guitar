import QuartzCore
import SceneKit
import SwiftUI
import UIKit
import simd

enum Hand3DCameraPreset: String, CaseIterable, Identifiable {
    case playerPOV
    case side3D
    case tunnelArch
    case front

    var id: Self { self }

    var label: String {
        shortLabel
    }

    var shortLabel: String {
        switch self {
        case .playerPOV: String(localized: "Góc nhìn")
        case .side3D: String(localized: "Nghiêng")
        case .tunnelArch: String(localized: "Vòm")
        case .front: String(localized: "Thẳng")
        }
    }

    var accessibilityTitle: String {
        switch self {
        case .playerPOV: String(localized: "Góc nhìn của bạn")
        case .side3D: String(localized: "Góc nghiêng 3D")
        case .tunnelArch: String(localized: "Soi vòm ngón")
        case .front: String(localized: "Chính diện")
        }
    }

    var sakuraIcon: SakuraIconName {
        switch self {
        case .playerPOV: .eyePov
        case .side3D: .cubeAngle
        case .tunnelArch: .archTunnel
        case .front: .targetFront
        }
    }
}

struct Hand3DCoachView: View {
    let poses: [Hand3DPose]
    var audio: GuitarAudio?
    var compact: Bool
    var minimalOverlay: Bool = false
    var externalPoseIndex: Int? = nil
    var externalProblemString: Int? = nil
    var externalHighlightedFinger: Int? = nil
    var capoFretBinding: Binding<Int>? = nil
    var onPoseIndexChanged: ((Int) -> Void)? = nil
    var onMicVerified: (() -> Void)? = nil
    var onDiagnosisChanged: ((TutorDiagnosis?) -> Void)? = nil

    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @AppStorage("guitar.hand3d.colorBands") private var showColorBands = true
    @AppStorage("guitar.capoFret") private var sharedCapoFret: Int = 0
    @AppStorage("guitar.chordVisualMode") private var chordVisualMode: String = "3d"
    @State private var localCapoFret: Int = 0
    @State private var fallbackAudio = GuitarAudio()
    @State private var selectedPoseIndex = 0
    @State private var cameraPreset: Hand3DCameraPreset
    @State private var cameraResetToken = 0
    @State private var pressedFingers: Set<Int> = [1, 2, 3, 4]
    @State private var activeStepIndex: Int?
    @State private var highlightedFinger: Int?
    @State private var isPlayingSequence = false
    @State private var stepBannerText: String?
    @State private var strumGlowToken = 0
    @State private var micVerifiedGlowToken = 0
    @State private var isMicChecking = false
    @State private var didStartMicCheck = false
    @State private var micMatchScore: Double = 0
    @State private var micVerified = false
    @State private var liveDiagnosis: TutorDiagnosis?
    @State private var liveStringStatuses: [Int: Bool] = [:]
    @State private var internalVerifiedPoseIndices: Set<Int> = []
    @State private var isDebugSimulatedDiagnosis = false
    @State private var previousStepFrets: [Int?]?
    @State private var sequenceTask: Task<Void, Never>?
    @State private var micPollTask: Task<Void, Never>?
    @State private var autoAdvanceTask: Task<Void, Never>?
    private let bundledChords: [ChordShape] = Curriculum.bundled()?.chords ?? []

    init(
        poses: [Hand3DPose],
        audio: GuitarAudio? = nil,
        compact: Bool = false,
        minimalOverlay: Bool = false,
        externalPoseIndex: Int? = nil,
        externalProblemString: Int? = nil,
        externalHighlightedFinger: Int? = nil,
        capoFretBinding: Binding<Int>? = nil,
        onPoseIndexChanged: ((Int) -> Void)? = nil,
        onMicVerified: (() -> Void)? = nil,
        onDiagnosisChanged: ((TutorDiagnosis?) -> Void)? = nil
    ) {
        self.poses = poses.isEmpty ? [Hand3DPoseEngine.pose(for: [], title: "Thế bấm tay trái")] : poses
        self.audio = audio
        self.compact = compact
        self.minimalOverlay = minimalOverlay
        self.externalPoseIndex = externalPoseIndex
        self.externalProblemString = externalProblemString
        self.externalHighlightedFinger = externalHighlightedFinger
        self.capoFretBinding = capoFretBinding
        self.onPoseIndexChanged = onPoseIndexChanged
        self.onMicVerified = onMicVerified
        self.onDiagnosisChanged = onDiagnosisChanged
        #if DEBUG
        if let raw = UserDefaults.standard.string(forKey: "debugHandCamera"),
           let debugPreset = Hand3DCameraPreset(rawValue: raw) {
            _cameraPreset = State(initialValue: debugPreset)
        } else {
            _cameraPreset = State(initialValue: .playerPOV)
        }
        #else
        _cameraPreset = State(initialValue: .playerPOV)
        #endif
    }

    init(
        chord: ChordShape,
        audio: GuitarAudio? = nil,
        compact: Bool = false,
        capoFretBinding: Binding<Int>? = nil,
        onDiagnosisChanged: ((TutorDiagnosis?) -> Void)? = nil
    ) {
        self.init(
            poses: [Hand3DPoseEngine.pose(for: chord)],
            audio: audio,
            compact: compact,
            capoFretBinding: capoFretBinding,
            onDiagnosisChanged: onDiagnosisChanged
        )
    }

    init(
        chordNames: [String],
        curriculum: Curriculum? = Curriculum.bundled(),
        title: String? = nil,
        audio: GuitarAudio? = nil,
        compact: Bool = false,
        onDiagnosisChanged: ((TutorDiagnosis?) -> Void)? = nil
    ) {
        let built: [Hand3DPose] = if let resolved = curriculum {
            chordNames.compactMap { name in
                resolved.chord(name).map { Hand3DPoseEngine.pose(for: $0) }
            }
        } else {
            []
        }
        if built.isEmpty {
            let fallback = Hand3DPoseEngine.pose(for: [], title: title ?? "Thế bấm tay trái")
            self.init(poses: [fallback], audio: audio, compact: compact, onDiagnosisChanged: onDiagnosisChanged)
        } else {
            self.init(poses: built, audio: audio, compact: compact, onDiagnosisChanged: onDiagnosisChanged)
        }
    }

    init(
        lesson: GuitarLesson,
        curriculum: Curriculum? = Curriculum.bundled(),
        audio: GuitarAudio? = nil,
        compact: Bool = false,
        onDiagnosisChanged: ((TutorDiagnosis?) -> Void)? = nil
    ) {
        if let resolved = curriculum {
            var seen: Set<String> = []
            var chordPoses: [Hand3DPose] = []
            for name in lesson.events.compactMap(\.chord) where seen.insert(name).inserted {
                if let shape = resolved.chord(name) {
                    chordPoses.append(Hand3DPoseEngine.pose(for: shape))
                }
            }
            if !chordPoses.isEmpty {
                self.init(poses: chordPoses, audio: audio, compact: compact, onDiagnosisChanged: onDiagnosisChanged)
            } else {
                self.init(poses: [Hand3DPoseEngine.pose(for: lesson, curriculum: resolved)], audio: audio, compact: compact, onDiagnosisChanged: onDiagnosisChanged)
            }
        } else {
            self.init(poses: [Hand3DPoseEngine.pose(for: [], title: lesson.title)], audio: audio, compact: compact, onDiagnosisChanged: onDiagnosisChanged)
        }
    }

    private var currentPose: Hand3DPose {
        let sourceIndex = externalPoseIndex ?? selectedPoseIndex
        let idx = min(max(0, sourceIndex), max(0, poses.count - 1))
        return poses[idx]
    }

    private var activeAudio: GuitarAudio {
        audio ?? fallbackAudio
    }

    private var capoFret: Int {
        if let capoFretBinding {
            return capoFretBinding.wrappedValue
        }
        return minimalOverlay ? sharedCapoFret : localCapoFret
    }

    private func setCapoFret(_ value: Int) {
        if let capoFretBinding {
            capoFretBinding.wrappedValue = value
        } else if minimalOverlay {
            sharedCapoFret = value
        } else {
            localCapoFret = value
        }
    }

    private var currentChordPhotoName: String? {
        guard !minimalOverlay,
              let chordName = currentPose.chordName,
              let slug = Hand3DPoseEngine.chordPhotoSlug(for: chordName),
              UIImage(named: slug) != nil else {
            return nil
        }
        return slug
    }

    private var isShowingRealPhoto: Bool {
        !minimalOverlay && chordVisualMode == "photo" && currentChordPhotoName != nil
    }

    private var effectiveHighlightedFinger: Int? {
        highlightedFinger ?? liveDiagnosis?.problemFinger ?? externalHighlightedFinger
    }

    private var effectiveProblemString: Int? {
        liveDiagnosis?.problemString ?? externalProblemString
    }

    var body: some View {
        GeometryReader { proxy in
            let isTight = compact || proxy.size.height < 250 || proxy.size.width < 360
            let showChordPills = poses.count > 1 && externalPoseIndex == nil
            let stackChordPills = showChordPills && proxy.size.width < 640
            let narrowControls = proxy.size.width < 560
            let hasPhotoOption = currentChordPhotoName != nil
            let showingPhoto = isShowingRealPhoto
            let hasErrorPinpoint = effectiveProblemString != nil || liveDiagnosis != nil

            VStack(spacing: isTight ? 6 : 8) {
                ZStack(alignment: .top) {
                    Group {
                        if showingPhoto,
                           let assetName = currentChordPhotoName,
                           let photoImage = UIImage(named: assetName) {
                            realChordPhotoStage(uiImage: photoImage)
                        } else {
                            Hand3DSceneView(
                                pose: currentPose,
                                pressedFingers: pressedFingers,
                                highlightedFinger: effectiveHighlightedFinger,
                                problemString: effectiveProblemString,
                                showColorBands: showColorBands,
                                instrument: instrument,
                                capoFret: capoFret,
                                fretboardOnly: minimalOverlay,
                                cameraPreset: cameraPreset,
                                cameraResetToken: cameraResetToken,
                                strumGlowToken: strumGlowToken,
                                micVerifiedGlowToken: micVerifiedGlowToken
                            )
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(showingPhoto ? GuitarTheme.color(0x1E1712) : GuitarTheme.color(0xF3F5F8))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(
                                hasErrorPinpoint
                                    ? GuitarTheme.pink.opacity(0.75)
                                    : (micVerified ? GuitarTheme.primary : GuitarTheme.border),
                                lineWidth: (hasErrorPinpoint || micVerified) ? 2 : 1
                            )
                    )

                    if minimalOverlay {
                        HStack(spacing: 6) {
                            if let chordName = currentPose.chordName {
                                let sounding = Hand3DPoseEngine.transposedChordName(chordName, capoFret: capoFret)
                                Text(capoFret > 0 && sounding != chordName ? "\(chordName) → \(sounding)" : chordName)
                                    .font(.system(size: 11.5, weight: .heavy, design: .rounded))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8.5)
                                    .padding(.vertical, 3.5)
                                    .background(GuitarTheme.primary, in: Capsule())
                            } else {
                                Text(currentPose.title)
                                    .font(.system(size: 10.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(GuitarTheme.ink)
                                    .lineLimit(1)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3.5)
                                    .background(GuitarTheme.surface.opacity(0.92), in: Capsule())
                            }
                            if capoFret > 0 {
                                Text("Capo \(capoFret)")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(GuitarTheme.color(0x92400E))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(GuitarTheme.starGold.opacity(0.35), in: Capsule())
                            }
                            if let pStr = effectiveProblemString {
                                Text("D\(pStr)×")
                                    .font(.system(size: 10, weight: .heavy, design: .rounded).monospacedDigit())
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(GuitarTheme.pink, in: Capsule())
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(6)
                    } else {
                    // Top Overlay: 3D/Photo Switcher + Camera Presets / Photo Badge + Capo + Color-Band + Chord Switcher
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .center, spacing: 5) {
                            if hasPhotoOption {
                                visualModeSwitcher(compactLabels: narrowControls)
                            }

                            if showingPhoto {
                                realPhotoChordBadge(isTight: isTight || narrowControls)
                                Spacer(minLength: 2)
                                capoMenuPill()
                            } else {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    HStack(spacing: 3.5) {
                                        ForEach(Hand3DCameraPreset.allCases) { preset in
                                            let active = cameraPreset == preset
                                            Button {
                                                cameraPreset = preset
                                                cameraResetToken += 1
                                            } label: {
                                                HStack(spacing: 3.5) {
                                                    if !narrowControls {
                                                        SakuraIcon(
                                                            preset.sakuraIcon,
                                                            size: 11.5,
                                                            color: active ? .white : GuitarTheme.chipInactiveText
                                                        )
                                                    }
                                                    Text(preset.shortLabel)
                                                        .font(.system(size: narrowControls ? 10 : (isTight ? 10.5 : 11), weight: active ? .bold : .semibold, design: .rounded))
                                                        .foregroundStyle(active ? .white : GuitarTheme.chipInactiveText)
                                                        .lineLimit(1)
                                                        .fixedSize(horizontal: true, vertical: false)
                                                }
                                                .padding(.horizontal, narrowControls ? 7 : 8)
                                                .padding(.vertical, 5.5)
                                                .background(
                                                    active ? GuitarTheme.chipActive : GuitarTheme.surface.opacity(0.94),
                                                    in: Capsule()
                                                )
                                                .overlay(
                                                    Capsule()
                                                        .stroke(active ? GuitarTheme.chipActive : GuitarTheme.border, lineWidth: 1)
                                                )
                                                .frame(minHeight: 40)
                                                .contentShape(Capsule())
                                            }
                                            .buttonStyle(.plain)
                                            .accessibilityLabel(preset.accessibilityTitle)
                                        }
                                    }
                                }

                                Spacer(minLength: 2)

                                capoMenuPill()

                                colorBandToggle()
                            }

                            if !stackChordPills && showChordPills {
                                chordSwitcherPills(isTight: isTight)
                            }
                        }

                        if stackChordPills {
                            HStack {
                                chordSwitcherPills(isTight: true)
                                Spacer(minLength: 0)
                            }
                        }

                        if isMicChecking || micVerified || liveDiagnosis != nil {
                            micStatusBanner(isTight: isTight)
                        }

                        Spacer()

                        // Bottom Overlay Action Row: Mic Check + Step Sequence + Listen
                        ViewThatFits(in: .horizontal) {
                            bottomActionButtons(isTight: isTight, ultraCompact: false)
                            bottomActionButtons(isTight: true, ultraCompact: true)
                        }
                    }
                    .padding(isTight ? 8 : 10)
                    }
                }

                // Single horizontal row of tappable color-coded step badges (hidden when empty)
                if !minimalOverlay && !currentPose.steps.isEmpty {
                    stepInstructionBar(isTight: isTight)
                }
            }
        }
        .onAppear {
            applyDebugSimulatedDiagnosisIfNeeded()
        }
        .onDisappear {
            sequenceTask?.cancel()
            sequenceTask = nil
            autoAdvanceTask?.cancel()
            autoAdvanceTask = nil
            stopMicCheck(stopAudio: audio == nil || isMicChecking || didStartMicCheck)
            fallbackAudio.stop()
        }
        .onChange(of: poses) { _, _ in
            autoAdvanceTask?.cancel()
            autoAdvanceTask = nil
            internalVerifiedPoseIndices.removeAll()
            stopMicCheck(stopAudio: false)
            selectedPoseIndex = 0
            onPoseIndexChanged?(0)
            micVerified = false
            micMatchScore = 0
            clearLiveDiagnosis()
            resetPoseState()
            applyDebugSimulatedDiagnosisIfNeeded()
        }
        .onChange(of: externalPoseIndex) { _, _ in
            stopMicCheck(stopAudio: false)
            micVerified = false
            micMatchScore = 0
            clearLiveDiagnosis()
            resetPoseState()
            applyDebugSimulatedDiagnosisIfNeeded()
        }
    }

    private func visualModeSwitcher(compactLabels: Bool) -> some View {
        let isPhoto = chordVisualMode == "photo"
        return HStack(spacing: 2) {
            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                chordVisualMode = "3d"
            } label: {
                HStack(spacing: 4) {
                    SakuraIcon(.hand3d, size: compactLabels ? 12 : 14, color: !isPhoto ? GuitarTheme.ink : GuitarTheme.inkSecondary)
                    Text("3D")
                        .font(.system(size: compactLabels ? 10 : 11, weight: !isPhoto ? .bold : .semibold, design: .rounded))
                        .foregroundStyle(!isPhoto ? GuitarTheme.ink : GuitarTheme.inkSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, compactLabels ? 7 : 9)
                .frame(height: 28)
                .background {
                    if !isPhoto {
                        Capsule()
                            .fill(GuitarTheme.surface)
                            .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                    }
                }
                .frame(minWidth: 44, minHeight: 38)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Chế độ tay 3D"))
            .accessibilityAddTraits(!isPhoto ? .isSelected : [])

            Button {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                chordVisualMode = "photo"
            } label: {
                HStack(spacing: 4) {
                    SakuraIcon(.cameraPhoto, size: compactLabels ? 12 : 14, color: isPhoto ? GuitarTheme.ink : GuitarTheme.inkSecondary)
                    Text(String(localized: "Ảnh"))
                        .font(.system(size: compactLabels ? 10 : 11, weight: isPhoto ? .bold : .semibold, design: .rounded))
                        .foregroundStyle(isPhoto ? GuitarTheme.ink : GuitarTheme.inkSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, compactLabels ? 7 : 9)
                .frame(height: 28)
                .background {
                    if isPhoto {
                        Capsule()
                            .fill(GuitarTheme.surface)
                            .shadow(color: Color.black.opacity(0.08), radius: 3, x: 0, y: 1)
                    }
                }
                .frame(minWidth: 44, minHeight: 38)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: "Chế độ ảnh chụp tay thật"))
            .accessibilityAddTraits(isPhoto ? .isSelected : [])
        }
        .padding(3)
        .background(GuitarTheme.surfaceMuted.opacity(0.96), in: Capsule())
        .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
        .frame(minHeight: 44)
    }

    private func realPhotoChordBadge(isTight: Bool) -> some View {
        let chordLabel: String
        if let name = currentPose.chordName {
            let sounding = Hand3DPoseEngine.transposedChordName(name, capoFret: capoFret)
            chordLabel = (capoFret > 0 && sounding != name) ? "\(name) → \(sounding)" : name
        } else {
            chordLabel = currentPose.title
        }

        return Text(chordLabel)
            .font(.system(size: isTight ? 11 : 12, weight: .heavy, design: .rounded))
            .foregroundStyle(GuitarTheme.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .padding(.horizontal, isTight ? 8.5 : 10)
            .padding(.vertical, 5)
            .background(GuitarTheme.surface.opacity(0.94), in: Capsule())
            .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
    }

    private func realChordPhotoStage(uiImage: UIImage) -> some View {
        GeometryReader { imgGeo in
            let w = max(1, imgGeo.size.width)
            let h = max(1, imgGeo.size.height)
            let boxAspect = w / h
            let useEdgeToEdgeFill = (1.58...2.05).contains(boxAspect)

            ZStack {
                if !useEdgeToEdgeFill {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: w, height: h)
                        .blur(radius: 16)
                        .overlay(Color.black.opacity(0.32))
                        .clipped()
                }

                if useEdgeToEdgeFill {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: w, height: h)
                        .clipped()
                } else {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: w, maxHeight: h)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .shadow(color: Color.black.opacity(0.28), radius: 8, y: 2)
                }

                VStack(spacing: 0) {
                    LinearGradient(
                        colors: [Color.black.opacity(0.34), Color.black.opacity(0.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: min(64, h * 0.28))

                    Spacer(minLength: 0)

                    LinearGradient(
                        colors: [Color.black.opacity(0.0), Color.black.opacity(0.42)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .frame(height: min(68, h * 0.30))
                }
                .allowsHitTesting(false)
            }
            .frame(width: w, height: h)
            .clipped()
        }
    }

    private func bottomActionButtons(
        isTight: Bool,
        ultraCompact: Bool
    ) -> some View {
        HStack(spacing: ultraCompact ? 4 : 6) {
            Spacer(minLength: 2)

            Button {
                toggleMicCheck()
            } label: {
                let activeMic = isMicChecking || micVerified
                HStack(spacing: 5) {
                    SakuraIcon(
                        micVerified ? .check : .mic,
                        size: ultraCompact ? 13 : 14,
                        color: activeMic ? .white : GuitarTheme.ink
                    )
                    Text(
                        micVerified
                            ? String(localized: "Đã chuẩn")
                            : (isMicChecking ? String(localized: "Đang nghe...") : String(localized: "Thử đàn"))
                    )
                }
                .font(.system(size: ultraCompact ? 10.5 : (isTight ? 11 : 12), weight: .semibold, design: .rounded))
                .foregroundStyle(activeMic ? .white : GuitarTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, ultraCompact ? 8 : (isTight ? 9 : 11))
                .padding(.vertical, isTight ? 6 : 7)
                .background(
                    micVerified ? GuitarTheme.primary : (isMicChecking ? GuitarTheme.chipActive : GuitarTheme.surface.opacity(0.96)),
                    in: Capsule()
                )
                .overlay(
                    Capsule().stroke(activeMic ? .clear : GuitarTheme.border, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.05), radius: 4, y: 1.5)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Bấm thử trên đàn thật qua micro")

            Button {
                toggleStepSequence()
            } label: {
                let stepTitle: String = if isPlayingSequence {
                    String(localized: "Dừng")
                } else if currentPose.steps.isEmpty {
                    String(localized: "Gảy mẫu")
                } else {
                    String(localized: "Từng ngón")
                }
                HStack(spacing: 5) {
                    SakuraIcon(
                        isPlayingSequence ? .pause : .play,
                        size: ultraCompact ? 12 : 13,
                        color: .white
                    )
                    Text(stepTitle)
                }
                .font(.system(size: ultraCompact ? 10.5 : (isTight ? 11 : 12), weight: .bold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, ultraCompact ? 8 : (isTight ? 10 : 12))
                .padding(.vertical, isTight ? 6 : 7)
                .background(
                    isPlayingSequence ? GuitarTheme.chipActive : GuitarTheme.primary,
                    in: Capsule()
                )
                .shadow(color: Color.black.opacity(0.10), radius: 5, y: 2)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                playFullPoseSound()
            } label: {
                HStack(spacing: 5) {
                    SakuraIcon(.speaker, size: ultraCompact ? 13 : 14, color: GuitarTheme.ink)
                    Text(String(localized: "Nghe"))
                }
                .font(.system(size: ultraCompact ? 10.5 : (isTight ? 11 : 12), weight: .semibold, design: .rounded))
                .foregroundStyle(GuitarTheme.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, ultraCompact ? 8 : 10)
                .padding(.vertical, isTight ? 6 : 7)
                .background(GuitarTheme.surface.opacity(0.96), in: Capsule())
                .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
                .shadow(color: Color.black.opacity(0.05), radius: 4, y: 1.5)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func capoMenuPill() -> some View {
        Menu {
            Button {
                setCapoFret(0)
            } label: {
                Label(String(localized: "Không kẹp Capo (Phím 0)"), systemImage: capoFret == 0 ? "checkmark" : "guitars")
            }
            ForEach(1...7, id: \.self) { fret in
                Button {
                    setCapoFret(fret)
                } label: {
                    let chordHint: String = if let name = currentPose.chordName {
                        " · \(name) → \(Hand3DPoseEngine.transposedChordName(name, capoFret: fret))"
                    } else {
                        " (+\(fret) bán âm)"
                    }
                    Label(String(localized: "Capo Phím \(fret)\(chordHint)"), systemImage: capoFret == fret ? "checkmark" : "paperclip")
                }
            }
        } label: {
            HStack(spacing: 4) {
                SakuraIcon(.capo, size: 14, color: capoFret > 0 ? GuitarTheme.gold : GuitarTheme.ink)
                if capoFret > 0 {
                    Text("Capo \(capoFret)")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                        .lineLimit(1)
                }
            }
            .foregroundStyle(capoFret > 0 ? GuitarTheme.gold : GuitarTheme.ink)
            .padding(.horizontal, capoFret > 0 ? 9 : 0)
            .padding(.vertical, 5)
            .frame(minWidth: capoFret > 0 ? 44 : 32, minHeight: 30)
            .background(
                capoFret > 0 ? GuitarTheme.amberSoft : GuitarTheme.surface.opacity(0.94),
                in: Capsule()
            )
            .overlay(
                Capsule()
                    .stroke(capoFret > 0 ? GuitarTheme.starGold : GuitarTheme.border, lineWidth: 1)
            )
            .frame(minWidth: 36, minHeight: 40)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(capoFret > 0 ? String(localized: "Đang kẹp Capo phím \(capoFret)") : String(localized: "Chọn phím kẹp Capo"))
    }

    private func micStatusBanner(isTight: Bool) -> some View {
        let targetTitle: String = if let name = currentPose.chordName {
            capoFret > 0
                ? "\(name) → \(Hand3DPoseEngine.transposedChordName(name, capoFret: capoFret))"
                : name
        } else {
            currentPose.title
        }

        let hasDiag = liveDiagnosis != nil && !micVerified
        let iconName: SakuraIconName = micVerified ? .check : (hasDiag ? .targetFront : .mic)
        let iconColor: Color = micVerified ? GuitarTheme.primary : (hasDiag ? GuitarTheme.pink : GuitarTheme.primary)
        let labelText: String = if micVerified {
            "\(targetTitle) · Đã chuẩn"
        } else if let diag = liveDiagnosis {
            diag.badgeText
        } else {
            "\(targetTitle) · Gảy đàn thật"
        }
        let borderColor: Color = micVerified
            ? GuitarTheme.primary
            : (hasDiag ? GuitarTheme.pink.opacity(0.68) : GuitarTheme.border)

        let diagnosticPill = HStack(spacing: 6) {
            SakuraIcon(iconName, size: 13, color: iconColor)
            Text(labelText)
                .font(.system(size: isTight ? 10.5 : 11.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(GuitarTheme.ink)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5.5)
        .background(GuitarTheme.surface.opacity(0.97), in: Capsule())
        .overlay(
            Capsule().stroke(borderColor, lineWidth: (micVerified || hasDiag) ? 1.4 : 1)
        )
        .shadow(color: Color.black.opacity(0.06), radius: 5, y: 1.5)

        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                diagnosticPill
                sixStringLiveDotBar(isTight: isTight)
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 4) {
                diagnosticPill
                sixStringLiveDotBar(isTight: true)
            }
        }
    }

    private func sixStringLiveDotBar(isTight: Bool) -> some View {
        let dotD: CGFloat = isTight ? 17 : 19
        return HStack(spacing: isTight ? 3 : 4) {
            ForEach([6, 5, 4, 3, 2, 1], id: \.self) { s in
                let idx = 6 - s
                let isMutedInShape = currentPose.stringStates.indices.contains(idx) && currentPose.stringStates[idx] == .muted
                let isProblem = (effectiveProblemString == s) || (!isMutedInShape && liveStringStatuses[s] == false)
                let isClean = !isProblem && !isMutedInShape && (micVerified || liveStringStatuses[s] == true)

                let fill: Color = if isProblem {
                    GuitarTheme.pink
                } else if isClean {
                    GuitarTheme.primary
                } else {
                    GuitarTheme.surfaceMuted
                }

                let textColor: Color = (isProblem || isClean) ? .white : GuitarTheme.inkSecondary
                let symbolText = (isMutedInShape && !isProblem) ? "×" : "\(s)"

                Text(symbolText)
                    .font(.system(size: isTight ? 9.5 : 10.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(textColor)
                    .frame(width: dotD, height: dotD)
                    .background(fill, in: Circle())
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(GuitarTheme.surface.opacity(0.96), in: Capsule())
        .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.05), radius: 4, y: 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Trạng thái 6 dây đàn từ dây 6 đến dây 1"))
    }

    private func updateLiveDiagnosis(_ diagnosis: TutorDiagnosis?) {
        if liveDiagnosis != diagnosis {
            liveDiagnosis = diagnosis
            onDiagnosisChanged?(diagnosis)
        }
    }

    private func clearLiveDiagnosis() {
        isDebugSimulatedDiagnosis = false
        liveStringStatuses.removeAll()
        updateLiveDiagnosis(nil)
    }

    private func applyDebugSimulatedDiagnosisIfNeeded() {
        #if DEBUG
        guard !minimalOverlay,
              let rawKind = UserDefaults.standard.string(forKey: "debugSimulateDiagnosis"),
              !rawKind.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        let sim = TutorDiagnosisDebugFactory.make(
            rawKind: rawKind,
            pose: currentPose,
            chordName: currentPose.chordName,
            pendingNotes: []
        )
        isDebugSimulatedDiagnosis = true
        isMicChecking = true
        liveStringStatuses = sim.stringStatuses
        updateLiveDiagnosis(sim)
        #endif
    }

    private func toggleMicCheck() {
        if isMicChecking {
            let wasDebugSim = isDebugSimulatedDiagnosis
            stopMicCheck(stopAudio: !wasDebugSim)
            clearLiveDiagnosis()
            return
        }
        autoAdvanceTask?.cancel()
        autoAdvanceTask = nil
        sequenceTask?.cancel()
        sequenceTask = nil
        isPlayingSequence = false
        micVerified = false
        micMatchScore = 0
        clearLiveDiagnosis()
        isMicChecking = true
        didStartMicCheck = true
        if activeAudio.mode != .listening && activeAudio.mode != .requesting {
            activeAudio.listen(checkOverlap: currentPose.chordName == nil)
        }
        micPollTask?.cancel()
        micPollTask = Task { @MainActor in
            while !Task.isCancelled && isMicChecking && !isDebugSimulatedDiagnosis {
                if activeAudio.mode != .listening && activeAudio.mode != .requesting {
                    if let err = activeAudio.error, !err.isEmpty {
                        stepBannerText = err
                    }
                    stopMicCheck(stopAudio: false)
                    break
                }
                if activeAudio.mode == .listening {
                    evaluateLiveMic()
                }
                try? await Task.sleep(for: .milliseconds(85))
            }
        }
    }

    private func stopMicCheck(stopAudio: Bool) {
        let shouldStop = stopAudio && (didStartMicCheck || isMicChecking) && !isDebugSimulatedDiagnosis
        isMicChecking = false
        didStartMicCheck = false
        micPollTask?.cancel()
        micPollTask = nil
        if shouldStop && (activeAudio.mode == .listening || activeAudio.mode == .requesting) {
            activeAudio.stop()
        }
    }

    private func evaluateLiveMic() {
        let baseFrets = fretsForPose(currentPose)
        let fingers: [Int] = (0..<6).map { idx in
            guard currentPose.stringStates.indices.contains(idx) else { return 0 }
            if case .fretted(_, let fg) = currentPose.stringStates[idx] {
                return fg
            }
            return 0
        }
        let activeFrets = baseFrets.enumerated().compactMap { idx, fret -> (string: Int, fret: Int, finger: Int?)? in
            guard let fret else { return nil }
            let fg: Int? = fingers[idx] > 0 ? fingers[idx] : nil
            return (6 - idx, fret, fg)
        }
        guard !activeFrets.isEmpty else { return }

        if activeFrets.count >= 2 {
            let samples = activeAudio.recentSamples
            if samples.count >= 256 && activeAudio.level > 0.008 {
                let evaluation = LiveTutorEngine.diagnoseChord(
                    chordName: currentPose.chordName,
                    frets: baseFrets,
                    fingers: fingers,
                    capoFret: capoFret,
                    samples: samples,
                    sampleRate: activeAudio.recentSampleRate,
                    reading: activeAudio.reading,
                    allChords: bundledChords,
                    expectedStroke: nil,
                    detectedStroke: activeAudio.chroma?.detectedStroke,
                    referenceA4: GuitarAudio.storedReferenceA4
                )
                micMatchScore = Double(evaluation.score)
                if !evaluation.stringStatuses.isEmpty {
                    liveStringStatuses = evaluation.stringStatuses
                }
                if evaluation.matched && evaluation.diagnosis == nil {
                    confirmMicVerified()
                } else if let diag = evaluation.diagnosis {
                    if !diag.stringStatuses.isEmpty {
                        liveStringStatuses = diag.stringStatuses
                    }
                    updateLiveDiagnosis(diag)
                }
            } else if let chroma = activeAudio.chroma {
                let shiftedFrets = Hand3DPoseEngine.transposedFrets(baseFrets, capoFret: capoFret)
                let targetPCs = ChordRecognizer.pitchClasses(frets: shiftedFrets)
                let evaluation = ChordRecognizer.matches(chroma: chroma.bins, pitchClasses: targetPCs, threshold: 0.50)
                micMatchScore = Double(evaluation.score)
                if evaluation.matched {
                    confirmMicVerified()
                }
            }
        } else if let first = activeFrets.first, let reading = activeAudio.reading {
            let overlapProb = activeAudio.lastOverlapProbability ?? (activeAudio.hearsOverlap ? 0.85 : 0.0)
            let diagnosis = LiveTutorEngine.diagnoseSingleNote(
                expectedString: first.string,
                expectedFret: first.fret,
                expectedFinger: first.finger,
                capoFret: capoFret,
                reading: reading,
                overlapProbability: overlapProb,
                tuning: Tuning.standard.pitches,
                referenceA4: GuitarAudio.storedReferenceA4
            )
            if let diag = diagnosis {
                let tuning = Tuning.standard.pitches
                let targetMidi = tuning[6 - first.string] + first.fret + max(0, capoFret)
                let centsOff = abs(Pitch.cents(reading.frequency, from: Pitch.frequency(targetMidi, reference: GuitarAudio.storedReferenceA4)))
                micMatchScore = max(0, 1.0 - centsOff / 120.0)
                liveStringStatuses = diag.stringStatuses.isEmpty ? [diag.problemString ?? first.string: false] : diag.stringStatuses
                updateLiveDiagnosis(diag)
            } else {
                confirmMicVerified()
            }
        }
    }

    private func confirmMicVerified() {
        guard !micVerified else { return }
        micVerified = true
        micMatchScore = 1.0
        var verifiedMap: [Int: Bool] = [:]
        for idx in 0..<min(6, currentPose.stringStates.count) where currentPose.stringStates[idx] != .muted {
            verifiedMap[6 - idx] = true
        }
        liveStringStatuses = verifiedMap
        updateLiveDiagnosis(nil)
        micVerifiedGlowToken += 1
        let activeIdx = min(max(0, externalPoseIndex ?? selectedPoseIndex), max(0, poses.count - 1))
        internalVerifiedPoseIndices.insert(activeIdx)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        stopMicCheck(stopAudio: true)
        onMicVerified?()

        if externalPoseIndex == nil && poses.count > 1 && activeIdx + 1 < poses.count {
            let nextIdx = activeIdx + 1
            autoAdvanceTask?.cancel()
            autoAdvanceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(900))
                guard !Task.isCancelled else { return }
                selectPose(at: nextIdx)
            }
        }
    }

    private func colorBandToggle() -> some View {
        Button {
            showColorBands.toggle()
        } label: {
            SakuraIcon(.paletteBand, size: 15, color: showColorBands ? .white : GuitarTheme.ink)
                .frame(width: 32, height: 30)
                .background(
                    showColorBands ? GuitarTheme.chipActive : GuitarTheme.surface.opacity(0.94),
                    in: Capsule()
                )
                .overlay(
                    Capsule()
                        .stroke(showColorBands ? GuitarTheme.chipActive : GuitarTheme.border, lineWidth: 1)
                )
                .frame(minWidth: 36, minHeight: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(showColorBands ? "Ẩn đai màu ngón tay" : "Hiện đai màu ngón tay")
    }

    private func chordSwitcherPills(isTight: Bool) -> some View {
        let activePoseIdx = min(max(0, externalPoseIndex ?? selectedPoseIndex), max(0, poses.count - 1))
        return HStack(spacing: 4) {
            ForEach(Array(poses.enumerated()), id: \.offset) { idx, item in
                let active = idx == activePoseIdx
                let verified = internalVerifiedPoseIndices.contains(idx)
                Button {
                    autoAdvanceTask?.cancel()
                    autoAdvanceTask = nil
                    selectPose(at: idx)
                } label: {
                    HStack(spacing: 4) {
                        if verified {
                            SakuraIcon(.check, size: 10.5, color: active ? .white : GuitarTheme.primary)
                        }
                        Text(item.chordName ?? "\(idx + 1)")
                            .font(.system(size: isTight ? 10.5 : 12, weight: active ? .bold : .semibold, design: .rounded))
                            .foregroundStyle(active ? .white : GuitarTheme.ink)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, isTight ? 8 : 9)
                    .padding(.vertical, 4)
                    .background(
                        active ? GuitarTheme.chipActive : GuitarTheme.surface.opacity(0.94),
                        in: Capsule()
                    )
                    .overlay(
                        Capsule()
                            .stroke(
                                active ? GuitarTheme.chipActive : (verified ? GuitarTheme.primary.opacity(0.55) : GuitarTheme.border),
                                lineWidth: 1
                            )
                    )
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func circledFingerSymbol(_ finger: Int) -> String {
        switch finger {
        case 1: "①"
        case 2: "②"
        case 3: "③"
        case 4: "④"
        default: "\(finger)"
        }
    }

    private func stepInstructionBar(isTight: Bool) -> some View {
        let activeFingerSet = Set(currentPose.steps.map(\.finger))
        let isFilteredFingers = !isPlayingSequence && pressedFingers.intersection(activeFingerSet).count < activeFingerSet.count

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(currentPose.steps.enumerated()), id: \.element.id) { idx, step in
                    let isCurrent = activeStepIndex == idx
                    let isPlaced = pressedFingers.contains(step.finger)
                    let chipColor = FingerColor.fill(for: step.finger)
                    let symbol = circledFingerSymbol(step.finger)
                    let stepLabel = if step.isBarre, let range = step.barreStringRange {
                        "\(symbol) Chặn D\(range.upperBound)–D\(range.lowerBound) · P\(step.fret)"
                    } else if step.isBarre {
                        "\(symbol) Chặn · P\(step.fret)"
                    } else {
                        "\(symbol) D\(step.string)·P\(step.fret)"
                    }

                    Button {
                        focusStep(at: idx)
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(isCurrent ? .white : chipColor)
                                .frame(width: 8, height: 8)
                            Text(stepLabel)
                                .font(.system(size: isTight ? 11 : 12, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(isCurrent ? .white : GuitarTheme.ink)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            isCurrent ? GuitarTheme.chipActive : (isPlaced ? GuitarTheme.surface : GuitarTheme.surfaceMuted),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .stroke(isCurrent ? GuitarTheme.chipActive : (isPlaced ? chipColor.opacity(0.6) : GuitarTheme.border), lineWidth: 1)
                        )
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(step.instruction)
                }

                if isFilteredFingers {
                    Button {
                        resetPoseState()
                    } label: {
                        SakuraIcon(.refresh, size: 14, color: GuitarTheme.ink)
                            .frame(width: 30, height: 30)
                            .background(GuitarTheme.surfaceMuted, in: Circle())
                            .overlay(Circle().stroke(GuitarTheme.border, lineWidth: 1))
                            .frame(minWidth: 44, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Hiện đủ ngón")
                }
            }
            .padding(.horizontal, 4)
        }
    }

    // MARK: - Playback & Step Sequence

    private func selectPose(at index: Int) {
        autoAdvanceTask?.cancel()
        autoAdvanceTask = nil
        stopMicCheck(stopAudio: false)
        sequenceTask?.cancel()
        sequenceTask = nil
        isPlayingSequence = false
        let oldFrets = Hand3DPoseEngine.transposedFrets(fretsForPose(currentPose), capoFret: capoFret)
        selectedPoseIndex = index
        onPoseIndexChanged?(index)
        micVerified = false
        micMatchScore = 0
        clearLiveDiagnosis()
        resetPoseState()
        let clampedIndex = min(max(0, index), max(0, poses.count - 1))
        let newFrets = Hand3DPoseEngine.transposedFrets(fretsForPose(poses[clampedIndex]), capoFret: capoFret)
        strumGlowToken += 1
        let samples = PracticeSound.chordWithSlide(
            fromFrets: oldFrets,
            toFrets: newFrets,
            stroke: "d",
            length: 1.5,
            instrument: instrument,
            seed: index
        )
        activeAudio.playSamples(samples)
    }

    private func resetPoseState() {
        pressedFingers = [1, 2, 3, 4]
        activeStepIndex = nil
        highlightedFinger = nil
        stepBannerText = nil
        previousStepFrets = nil
    }

    private func focusStep(at index: Int) {
        stopMicCheck(stopAudio: false)
        sequenceTask?.cancel()
        sequenceTask = nil
        isPlayingSequence = false

        let steps = currentPose.steps
        guard index < steps.count else { return }
        let step = steps[index]
        var placed: Set<Int> = []
        for i in 0...index {
            placed.insert(steps[i].finger)
        }
        pressedFingers = placed
        activeStepIndex = index
        highlightedFinger = step.finger
        stepBannerText = String(localized: "Bước \(index + 1)/\(steps.count): \(step.instruction)")
        playSingleStepNote(step)
    }

    private func toggleStepSequence() {
        stopMicCheck(stopAudio: false)
        if isPlayingSequence {
            sequenceTask?.cancel()
            sequenceTask = nil
            isPlayingSequence = false
            resetPoseState()
            return
        }

        sequenceTask?.cancel()
        let pose = currentPose
        let steps = pose.steps
        isPlayingSequence = true

        if steps.isEmpty {
            stepBannerText = pose.subtitle
            playFullPoseSound()
            sequenceTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(900))
                isPlayingSequence = false
                stepBannerText = nil
            }
            return
        }

        pressedFingers = []
        activeStepIndex = nil
        highlightedFinger = nil
        previousStepFrets = nil
        stepBannerText = String(localized: "Chuẩn bị đặt từng ngón lên cần đàn...")

        sequenceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))
            var placed: Set<Int> = []

            for (idx, step) in steps.enumerated() {
                if Task.isCancelled { return }
                placed.insert(step.finger)
                pressedFingers = placed
                activeStepIndex = idx
                highlightedFinger = step.finger
                stepBannerText = String(localized: "Bước \(idx + 1)/\(steps.count): \(step.instruction)")
                playSingleStepNote(step)
                try? await Task.sleep(for: .milliseconds(820))
            }

            if Task.isCancelled { return }
            highlightedFinger = nil
            activeStepIndex = nil
            let activeRange = activePluckInstruction(for: pose)
            stepBannerText = String(localized: "Hoàn tất \(steps.count)/\(steps.count)! \(activeRange)")
            playFullPoseSound()

            try? await Task.sleep(for: .milliseconds(1200))
            if !Task.isCancelled {
                isPlayingSequence = false
            }
        }
    }

    private func activePluckInstruction(for pose: Hand3DPose) -> String {
        let activeStrings = (0..<6).compactMap { idx -> Int? in
            pose.stringStates[idx] == .muted ? nil : (6 - idx)
        }
        guard let highest = activeStrings.first, let lowest = activeStrings.last else {
            return String(localized: "Gảy thử âm thanh")
        }
        let muted = (0..<6).compactMap { pose.stringStates[$0] == .muted ? (6 - $0) : nil }
        if muted.isEmpty {
            return String(localized: "Quạt từ Dây \(highest) xuống Dây \(lowest)")
        }
        let mutedLabel = muted.map(String.init).joined(separator: ",")
        return String(localized: "Quạt từ Dây \(highest) xuống Dây \(lowest) (Không gảy Dây \(mutedLabel))")
    }

    private func fretsForPose(_ pose: Hand3DPose) -> [Int?] {
        pose.stringStates.map { state in
            switch state {
            case .muted: nil
            case .open: 0
            case .fretted(let fret, _): fret
            }
        }
    }

    private func singleStepFrets(string: Int, fret: Int) -> [Int?] {
        var result: [Int?] = Array(repeating: nil, count: 6)
        let idx = 6 - string
        if idx >= 0 && idx < 6 {
            result[idx] = fret
        }
        return result
    }

    private func playSingleStepNote(_ step: FingerPlacementStep) {
        let tuning = Tuning.standard.pitches
        let idx = 6 - step.string
        guard idx >= 0 && idx < tuning.count else { return }
        let midi = tuning[idx] + step.fret + max(0, capoFret)
        let noteSamples = PracticeSound.guitar(midi: midi, reference: 440, length: 1.0, instrument: instrument)
        let toFrets = singleStepFrets(string: step.string, fret: step.fret + max(0, capoFret))

        var output = noteSamples
        if let prevFrets = previousStepFrets, step.string >= 3 {
            let prevMax = prevFrets.compactMap { $0 }.max() ?? 0
            if abs(step.fret - prevMax) >= 2 {
                let slide = PracticeSound.fretSlide(
                    fromFrets: prevFrets,
                    toFrets: toFrets,
                    instrument: instrument,
                    seed: step.id
                )
                if !slide.isEmpty {
                    let overlap = min(slide.count, Int((0.018 * PracticeSound.rate).rounded()))
                    let offset = max(0, slide.count - overlap)
                    var combined = [Float](repeating: 0, count: offset + noteSamples.count)
                    for i in 0..<slide.count { combined[i] += slide[i] }
                    for i in 0..<noteSamples.count { combined[offset + i] += noteSamples[i] }
                    output = combined
                }
            }
        }
        previousStepFrets = toFrets
        activeAudio.playSamples(output)
    }

    private func playFullPoseSound() {
        stopMicCheck(stopAudio: false)
        strumGlowToken += 1
        let shifted = Hand3DPoseEngine.transposedFrets(fretsForPose(currentPose), capoFret: capoFret)
        let samples = PracticeSound.chord(frets: shifted, stroke: "d", length: 1.5, instrument: instrument)
        activeAudio.playSamples(samples)
    }
}

// MARK: - SceneKit Blender 22-Bone SCNSkinner Hand + C-Profile Acoustic Stage

private struct Hand3DSceneView: UIViewRepresentable {
    let pose: Hand3DPose
    let pressedFingers: Set<Int>
    let highlightedFinger: Int?
    let problemString: Int?
    let showColorBands: Bool
    let instrument: GuitarInstrument
    let capoFret: Int
    let fretboardOnly: Bool
    let cameraPreset: Hand3DCameraPreset
    let cameraResetToken: Int
    let strumGlowToken: Int
    let micVerifiedGlowToken: Int

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        let bgColor = UIColor(red: 0xF1 / 255.0, green: 0xEC / 255.0, blue: 0xE1 / 255.0, alpha: 1)
        scnView.backgroundColor = bgColor
        scnView.antialiasingMode = .multisampling4X
        scnView.preferredFramesPerSecond = 120
        scnView.rendersContinuously = false
        scnView.isPlaying = false
        scnView.allowsCameraControl = !fretboardOnly
        scnView.autoenablesDefaultLighting = false

        let scene = SCNScene()
        scene.background.contents = bgColor
        scnView.scene = scene

        context.coordinator.buildScene(in: scene, scnView: scnView)
        context.coordinator.apply(
            pose: pose,
            pressedFingers: pressedFingers,
            highlightedFinger: highlightedFinger,
            problemString: problemString,
            showColorBands: showColorBands,
            instrument: instrument,
            capoFret: capoFret,
            fretboardOnly: fretboardOnly,
            cameraPreset: cameraPreset,
            cameraResetToken: cameraResetToken,
            strumGlowToken: strumGlowToken,
            micVerifiedGlowToken: micVerifiedGlowToken,
            animated: false
        )
        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        uiView.allowsCameraControl = !fretboardOnly
        context.coordinator.apply(
            pose: pose,
            pressedFingers: pressedFingers,
            highlightedFinger: highlightedFinger,
            problemString: problemString,
            showColorBands: showColorBands,
            instrument: instrument,
            capoFret: capoFret,
            fretboardOnly: fretboardOnly,
            cameraPreset: cameraPreset,
            cameraResetToken: cameraResetToken,
            strumGlowToken: strumGlowToken,
            micVerifiedGlowToken: micVerifiedGlowToken,
            animated: true
        )
    }

    // MARK: - Coordinator & Rig Builder

    final class Coordinator: NSObject, SCNSceneRendererDelegate {
        private weak var scnView: SCNView?
        private var rig: GuitarHandRigAsset?
        private let renderLock = NSLock()

        private let cameraNode = SCNNode()
        private let armatureRootNode = SCNNode()
        private var boneNodes: [SCNNode] = []
        private var bandMaterials: [Int: SCNMaterial] = [:] // finger 1..4
        private var tipMaterials: [Int: SCNMaterial] = [:]  // finger 1..4
        private var forearmSkinMaterial: SCNMaterial?
        private var guitarBodyNodes: [SCNNode] = []
        private var pickguardNode: SCNNode?
        private var stringMaterials: [Int: (isBass: Bool, material: SCNMaterial)] = [:]
        private var pickNode = SCNNode()
        private var pickRestPivot = SCNVector3Zero

        private struct StringNodes {
            let def: RigGuitarString
            let headstockSeg: SCNNode
            let upperSeg: SCNNode
            let lowerSeg: SCNNode
        }
        private var stringRigs: [Int: StringNodes] = [:] // string 1..6
        private var nutBadgeNodes: [Int: SCNNode] = [:]  // string 1..6
        private var targetHaloNodes: [Int: SCNNode] = [:] // finger 1..4
        private var barreClampRailNode: SCNNode?
        private var barreStringClampNodes: [Int: SCNNode] = [:] // string 1..6
        private let capoGroupNode = SCNNode()

        private var lastPose: Hand3DPose?
        private var lastPressed: Set<Int> = []
        private var lastHighlighted: Int?
        private var lastProblemString: Int?
        private var lastShowColorBands = true
        private var lastInstrument: GuitarInstrument?
        private var lastCapoFret: Int = -1
        private var lastFretboardOnly: Bool?
        private var lastPreset: Hand3DCameraPreset?
        private var lastResetToken = -1
        private var lastStrumToken = 0
        private var lastMicVerifiedToken = 0
        private let coralProblemUIColor = UIColor(red: 0xF4 / 255.0, green: 0x3F / 255.0, blue: 0x5E / 255.0, alpha: 1)

        // Biomechanical 60/120fps transition state (synchronized via renderLock)
        private var activeTrajectory: Hand3DTransitionTrajectory?
        private var transitionFromPose: Hand3DPose?
        private var transitionFromResolved: ResolvedRigBonePose?
        private var transitionFromCapoOffsetX: Float = 0
        private var transitionToPose: Hand3DPose?
        private var transitionToPressed: Set<Int> = []
        private var transitionToHighlighted: Int?
        private var transitionToResolved: ResolvedRigBonePose?
        private var transitionToCapoOffsetX: Float = 0
        private var transitionStartTime: CFTimeInterval = 0
        private var transitionDuration: CFTimeInterval = 0
        private var settleDuration: CFTimeInterval = 0
        private var extraRenderUntil: CFTimeInterval = 0
        private var workingFrame = Hand3DTransitionFrame(boneCount: 22)
        private var hasCurrentFrame = false
        private var isMotionSettled = true
        private var isRenderLoopRunning = false

        private let skinColor = UIColor(red: 0xDC / 255.0, green: 0x9C / 255.0, blue: 0x77 / 255.0, alpha: 1)
        private let fingernailColor = UIColor(red: 0xF8 / 255.0, green: 0xE4 / 255.0, blue: 0xDA / 255.0, alpha: 1)
        private let fingerUIColors: [Int: UIColor] = [
            1: UIColor(red: 0x38 / 255.0, green: 0xBD / 255.0, blue: 0xF8 / 255.0, alpha: 1),
            2: UIColor(red: 0x22 / 255.0, green: 0xC5 / 255.0, blue: 0x5E / 255.0, alpha: 1),
            3: UIColor(red: 0xFA / 255.0, green: 0xCC / 255.0, blue: 0x15 / 255.0, alpha: 1),
            4: UIColor(red: 0xFB / 255.0, green: 0x71 / 255.0, blue: 0x85 / 255.0, alpha: 1),
        ]

        func buildScene(in scene: SCNScene, scnView: SCNView) {
            self.scnView = scnView
            scnView.delegate = self
            self.rig = GuitarHandRigAsset.bundled()

            setupLights(in: scene)
            setupCamera(in: scene, scnView: scnView)

            guard let rig else { return }
            buildStageMeshes(rig.stageMeshes, in: scene)
            buildStringsAndMarkers(rig: rig, in: scene)
            buildPickMesh(rig.pickMesh, in: scene)
            buildSkinnedHand(rig: rig, in: scene)
        }

        private func setupLights(in scene: SCNScene) {
            let keyLight = SCNNode()
            keyLight.light = SCNLight()
            keyLight.light?.type = .directional
            keyLight.light?.intensity = 590
            keyLight.light?.color = UIColor(red: 1.0, green: 0.98, blue: 0.95, alpha: 1)
            keyLight.position = SCNVector3(3.0, 5.5, 6.8)
            keyLight.look(at: SCNVector3(3.0, 0, 0))
            scene.rootNode.addChildNode(keyLight)

            let fillLight = SCNNode()
            fillLight.light = SCNLight()
            fillLight.light?.type = .omni
            fillLight.light?.intensity = 210
            fillLight.light?.color = UIColor(red: 0.96, green: 0.98, blue: 1.0, alpha: 1)
            fillLight.position = SCNVector3(-2.5, -3.5, 5.5)
            scene.rootNode.addChildNode(fillLight)

            let backRimLight = SCNNode()
            backRimLight.light = SCNLight()
            backRimLight.light?.type = .directional
            backRimLight.light?.intensity = 340
            backRimLight.light?.color = UIColor(red: 1.0, green: 0.96, blue: 0.90, alpha: 1)
            backRimLight.position = SCNVector3(2.5, 2.2, -6.5)
            backRimLight.look(at: SCNVector3(2.5, 0, 0))
            scene.rootNode.addChildNode(backRimLight)

            let ambient = SCNNode()
            ambient.light = SCNLight()
            ambient.light?.type = .ambient
            ambient.light?.intensity = 205
            ambient.light?.color = UIColor(red: 0.99, green: 0.97, blue: 0.94, alpha: 1)
            scene.rootNode.addChildNode(ambient)
        }

        private func setupCamera(in scene: SCNScene, scnView: SCNView) {
            let cam = SCNCamera()
            cam.projectionDirection = .horizontal
            cam.fieldOfView = 58
            cam.zNear = 0.1
            cam.zFar = 60
            cameraNode.camera = cam
            scene.rootNode.addChildNode(cameraNode)
            scnView.pointOfView = cameraNode
        }

        private func material(named name: String, doubleSided: Bool = false) -> SCNMaterial {
            let mat = SCNMaterial()
            mat.lightingModel = .physicallyBased
            mat.isDoubleSided = doubleSided
            switch name {
            case "Mat_Rosewood":
                mat.diffuse.contents = UIColor(red: 0x3D / 255.0, green: 0x24 / 255.0, blue: 0x1A / 255.0, alpha: 1)
                mat.roughness.contents = 0.62
            case "Mat_MapleNeck":
                mat.diffuse.contents = UIColor(red: 0xD7 / 255.0, green: 0xA8 / 255.0, blue: 0x76 / 255.0, alpha: 1)
                mat.roughness.contents = 0.52
            case "Mat_BoneNut":
                mat.diffuse.contents = UIColor(red: 0xFA / 255.0, green: 0xF5 / 255.0, blue: 0xEA / 255.0, alpha: 1)
                mat.roughness.contents = 0.38
            case "Mat_NickelFret":
                mat.diffuse.contents = UIColor(red: 0xDC / 255.0, green: 0xE1 / 255.0, blue: 0xEA / 255.0, alpha: 1)
                mat.metalness.contents = 0.88
                mat.roughness.contents = 0.22
            case "Mat_PearlInlay":
                mat.diffuse.contents = UIColor(red: 0xF6 / 255.0, green: 0xF1 / 255.0, blue: 0xE3 / 255.0, alpha: 1)
                mat.roughness.contents = 0.22
            case "Mat_SpruceTop":
                mat.diffuse.contents = UIColor(red: 0xDF / 255.0, green: 0xB4 / 255.0, blue: 0x78 / 255.0, alpha: 1)
                mat.roughness.contents = 0.44
            case "Mat_IvoryBinding":
                mat.diffuse.contents = UIColor(red: 0xFA / 255.0, green: 0xF6 / 255.0, blue: 0xEE / 255.0, alpha: 1)
                mat.roughness.contents = 0.30
            case "Mat_PickguardTortoise":
                mat.diffuse.contents = UIColor(red: 0x2C / 255.0, green: 0x15 / 255.0, blue: 0x0E / 255.0, alpha: 1)
                mat.roughness.contents = 0.22
                mat.metalness.contents = 0.04
            case "Mat_MahoganyBody":
                mat.diffuse.contents = UIColor(red: 0xBC / 255.0, green: 0x60 / 255.0, blue: 0x26 / 255.0, alpha: 1)
                mat.roughness.contents = 0.46
            case "Mat_SoundholeDark":
                mat.diffuse.contents = UIColor(red: 0x16 / 255.0, green: 0x0E / 255.0, blue: 0x0A / 255.0, alpha: 1)
                mat.roughness.contents = 0.95
            case "Mat_RosetteGold":
                mat.diffuse.contents = UIColor(red: 0xD4 / 255.0, green: 0x9B / 255.0, blue: 0x4B / 255.0, alpha: 1)
                mat.metalness.contents = 0.55
                mat.roughness.contents = 0.32
            case "Mat_CoralPick":
                mat.diffuse.contents = UIColor(red: 0xF4 / 255.0, green: 0x5D / 255.0, blue: 0x79 / 255.0, alpha: 1)
                mat.roughness.contents = 0.34
                mat.metalness.contents = 0.08
            case "Mat_HumanSkin":
                mat.diffuse.contents = skinColor
                mat.roughness.contents = 0.58
                mat.metalness.contents = 0.0
            case "Mat_Fingernail":
                mat.diffuse.contents = fingernailColor
                mat.roughness.contents = 0.20
                mat.metalness.contents = 0.04
            default:
                mat.diffuse.contents = skinColor
                mat.roughness.contents = 0.58
                mat.metalness.contents = 0.0
            }
            return mat
        }

        private func makeGeometry(
            positions: [Float],
            normals: [Float],
            indices: [Int32]
        ) -> SCNGeometry {
            let vertCount = positions.count / 3
            let posData = positions.withUnsafeBytes { Data($0) }
            let nrmData = normals.withUnsafeBytes { Data($0) }
            let idxData = indices.withUnsafeBytes { Data($0) }

            let posSource = SCNGeometrySource(
                data: posData,
                semantic: .vertex,
                vectorCount: vertCount,
                usesFloatComponents: true,
                componentsPerVector: 3,
                bytesPerComponent: 4,
                dataOffset: 0,
                dataStride: 12
            )
            let nrmSource = SCNGeometrySource(
                data: nrmData,
                semantic: .normal,
                vectorCount: normals.count / 3,
                usesFloatComponents: true,
                componentsPerVector: 3,
                bytesPerComponent: 4,
                dataOffset: 0,
                dataStride: 12
            )
            let element = SCNGeometryElement(
                data: idxData,
                primitiveType: .triangles,
                primitiveCount: indices.count / 3,
                bytesPerIndex: 4
            )
            return SCNGeometry(sources: [posSource, nrmSource], elements: [element])
        }

        private func buildStageMeshes(_ meshes: [RigStaticMesh], in scene: SCNScene) {
            let stageNode = SCNNode()
            stageNode.name = "GuitarStage"
            let bodyMeshNames: Set<String> = [
                "Guitar_AcousticBody",
                "Guitar_BodyBinding",
                "Guitar_MahoganySides",
                "Guitar_Soundhole",
                "Guitar_Rosette",
                "Guitar_Pickguard",
                "Guitar_Bridge",
                "Guitar_BridgeSaddle",
            ]
            for mesh in meshes {
                let geo = makeGeometry(positions: mesh.positions, normals: mesh.normals, indices: mesh.indices)
                geo.materials = [material(named: mesh.material, doubleSided: true)]
                let node = SCNNode(geometry: geo)
                node.name = mesh.name
                if mesh.name == "Guitar_Pickguard" {
                    pickguardNode = node
                }
                if bodyMeshNames.contains(mesh.name) {
                    guitarBodyNodes.append(node)
                }
                stageNode.addChildNode(node)
            }
            scene.rootNode.addChildNode(stageNode)
        }

        private func buildStringsAndMarkers(rig: GuitarHandRigAsset, in scene: SCNScene) {
            for str in rig.strings {
                let mat = SCNMaterial()
                mat.lightingModel = .physicallyBased
                mat.diffuse.contents = str.isBass
                    ? UIColor(red: 0xD8 / 255.0, green: 0x9C / 255.0, blue: 0x4E / 255.0, alpha: 1)
                    : UIColor(red: 0xEC / 255.0, green: 0xEF / 255.0, blue: 0xF5 / 255.0, alpha: 1)
                mat.metalness.contents = 0.80
                mat.roughness.contents = str.isBass ? 0.34 : 0.20
                stringMaterials[str.string] = (isBass: str.isBass, material: mat)

                func makeSeg() -> SCNNode {
                    let geo = SCNCylinder(radius: CGFloat(str.radius), height: 1.0)
                    geo.materials = [mat]
                    let n = SCNNode(geometry: geo)
                    scene.rootNode.addChildNode(n)
                    return n
                }

                let headSeg = makeSeg()
                let upperSeg = makeSeg()
                let lowerSeg = makeSeg()

                let pHead = vec3(str.headstockPoint)
                let pNut = vec3(str.nutPoint)
                let pBridge = vec3(str.bridgePoint)
                alignSegment(headSeg, from: pHead, to: pNut)
                alignSegment(upperSeg, from: pNut, to: pBridge)
                lowerSeg.isHidden = true

                stringRigs[str.string] = StringNodes(
                    def: str,
                    headstockSeg: headSeg,
                    upperSeg: upperSeg,
                    lowerSeg: lowerSeg
                )

                // Open / Muted indicator bead left of the Nut
                let beadGeo = SCNSphere(radius: 0.068)
                let beadMat = SCNMaterial()
                beadMat.lightingModel = .physicallyBased
                beadGeo.materials = [beadMat]
                let beadNode = SCNNode(geometry: beadGeo)
                beadNode.position = SCNVector3(pNut.x - 0.24, pNut.y, pNut.z + 0.025)
                beadNode.isHidden = true
                scene.rootNode.addChildNode(beadNode)
                nutBadgeNodes[str.string] = beadNode
            }

            for finger in 1...4 {
                let ringNode = makeBullseyeNode(
                    color: fingerUIColors[finger] ?? .systemBlue,
                    ringRadius: 0.145,
                    pipeRadius: 0.024,
                    discRadius: 0.070
                )
                ringNode.isHidden = true
                scene.rootNode.addChildNode(ringNode)
                targetHaloNodes[finger] = ringNode
            }

            let skyColor = fingerUIColors[1] ?? .systemBlue
            let railGeo = SCNBox(width: 0.115, height: 1.0, length: 0.044, chamferRadius: 0.022)
            let railMat = SCNMaterial()
            railMat.lightingModel = .physicallyBased
            railMat.diffuse.contents = skyColor.withAlphaComponent(0.36)
            railMat.emission.contents = skyColor.withAlphaComponent(0.52)
            railMat.roughness.contents = 0.25
            railMat.isDoubleSided = true
            railGeo.materials = [railMat]
            let railNode = SCNNode(geometry: railGeo)
            railNode.isHidden = true
            scene.rootNode.addChildNode(railNode)
            barreClampRailNode = railNode

            for string in 1...6 {
                let clampNode = makeBullseyeNode(
                    color: skyColor,
                    ringRadius: 0.118,
                    pipeRadius: 0.020,
                    discRadius: 0.058
                )
                clampNode.isHidden = true
                scene.rootNode.addChildNode(clampNode)
                barreStringClampNodes[string] = clampNode
            }

            buildPhysicalCapoClamp(in: scene)
        }

        private func buildPhysicalCapoClamp(in scene: SCNScene) {
            capoGroupNode.name = "PhysicalCapo3D"
            capoGroupNode.isHidden = true

            // Brushed warm-gold anodized aluminum top clamp arm
            let goldMat = SCNMaterial()
            goldMat.lightingModel = .physicallyBased
            goldMat.diffuse.contents = UIColor(red: 0xD9 / 255.0, green: 0xA4 / 255.0, blue: 0x38 / 255.0, alpha: 1)
            goldMat.metalness.contents = 0.84
            goldMat.roughness.contents = 0.24

            // Matte charcoal silicone rubber string pad
            let padMat = SCNMaterial()
            padMat.lightingModel = .physicallyBased
            padMat.diffuse.contents = UIColor(red: 0x1F / 255.0, green: 0x23 / 255.0, blue: 0x28 / 255.0, alpha: 1)
            padMat.roughness.contents = 0.85

            let topBarGeo = SCNBox(width: 0.165, height: 2.08, length: 0.115, chamferRadius: 0.048)
            topBarGeo.materials = [goldMat]
            let topBarNode = SCNNode(geometry: topBarGeo)
            topBarNode.position = SCNVector3(0, -0.05, 0.185)
            capoGroupNode.addChildNode(topBarNode)

            let padGeo = SCNBox(width: 0.145, height: 1.98, length: 0.065, chamferRadius: 0.022)
            padGeo.materials = [padMat]
            let padNode = SCNNode(geometry: padGeo)
            padNode.position = SCNVector3(0, -0.05, 0.105)
            capoGroupNode.addChildNode(padNode)

            // Back neck spring cradle & trigger lever
            let neckCradleGeo = SCNBox(width: 0.15, height: 0.42, length: 0.82, chamferRadius: 0.055)
            neckCradleGeo.materials = [goldMat]
            let neckCradleNode = SCNNode(geometry: neckCradleGeo)
            neckCradleNode.position = SCNVector3(-0.02, 0.86, -0.24)
            capoGroupNode.addChildNode(neckCradleNode)

            let backGripGeo = SCNBox(width: 0.14, height: 1.25, length: 0.12, chamferRadius: 0.04)
            backGripGeo.materials = [padMat]
            let backGripNode = SCNNode(geometry: backGripGeo)
            backGripNode.position = SCNVector3(-0.03, 0.18, -0.58)
            capoGroupNode.addChildNode(backGripNode)

            scene.rootNode.addChildNode(capoGroupNode)
        }

        private func buildPickMesh(_ pick: RigPickMesh, in scene: SCNScene) {
            let geo = makeGeometry(positions: pick.positions, normals: pick.normals, indices: pick.indices)
            geo.materials = [material(named: pick.material)]
            pickNode = SCNNode(geometry: geo)
            pickNode.name = pick.name
            pickRestPivot = vec3(pick.pivot)
            pickNode.position = pickRestPivot
            scene.rootNode.addChildNode(pickNode)
        }

        private func buildSkinnedHand(rig: GuitarHandRigAsset, in scene: SCNScene) {
            armatureRootNode.name = "LeftHandArmature"
            scene.rootNode.addChildNode(armatureRootNode)

            boneNodes.removeAll(keepingCapacity: true)
            boneNodes.reserveCapacity(rig.bones.count)

            var inverseBindTransforms: [NSValue] = []
            inverseBindTransforms.reserveCapacity(rig.bones.count)

            for bone in rig.bones {
                let node = SCNNode()
                node.name = bone.name
                node.simdPosition = SIMD3<Float>(
                    bone.restLocalPosition[0],
                    bone.restLocalPosition[1],
                    bone.restLocalPosition[2]
                )
                node.simdOrientation = simd_quatf(
                    ix: bone.restLocalOrientation[0],
                    iy: bone.restLocalOrientation[1],
                    iz: bone.restLocalOrientation[2],
                    r: bone.restLocalOrientation[3]
                )

                if bone.parentIndex < 0 {
                    armatureRootNode.addChildNode(node)
                } else if bone.parentIndex < boneNodes.count {
                    boneNodes[bone.parentIndex].addChildNode(node)
                }
                boneNodes.append(node)

                let m = bone.inverseBindColumnMajor
                let simdMat = simd_float4x4(columns: (
                    SIMD4<Float>(m[0], m[1], m[2], m[3]),
                    SIMD4<Float>(m[4], m[5], m[6], m[7]),
                    SIMD4<Float>(m[8], m[9], m[10], m[11]),
                    SIMD4<Float>(m[12], m[13], m[14], m[15])
                ))
                inverseBindTransforms.append(NSValue(scnMatrix4: SCNMatrix4(simdMat)))
            }

            let mesh = rig.handMesh
            let posData = mesh.positions.withUnsafeBytes { Data($0) }
            let nrmData = mesh.normals.withUnsafeBytes { Data($0) }
            let posSource = SCNGeometrySource(
                data: posData,
                semantic: .vertex,
                vectorCount: mesh.vertexCount,
                usesFloatComponents: true,
                componentsPerVector: 3,
                bytesPerComponent: 4,
                dataOffset: 0,
                dataStride: 12
            )
            let nrmSource = SCNGeometrySource(
                data: nrmData,
                semantic: .normal,
                vectorCount: mesh.vertexCount,
                usesFloatComponents: true,
                componentsPerVector: 3,
                bytesPerComponent: 4,
                dataOffset: 0,
                dataStride: 12
            )

            var elements: [SCNGeometryElement] = []
            var materials: [SCNMaterial] = []
            for sub in mesh.submeshes {
                if sub.material == "Mat_HumanSkin" {
                    // Partition skin triangles into palm/fingers (bind_z >= 0.78) vs forearm/wrist (bind_z < 0.78)
                    // matching the planar wrist bisect cut so PlayAlong fretboardOnly PiP has a 100% smooth seam.
                    var handIndices: [Int32] = []
                    var forearmIndices: [Int32] = []
                    handIndices.reserveCapacity(sub.indices.count)
                    for t in stride(from: 0, to: sub.indices.count - 2, by: 3) {
                        let i0 = sub.indices[t]
                        let i1 = sub.indices[t + 1]
                        let i2 = sub.indices[t + 2]
                        let z0 = mesh.positions[Int(i0) * 3 + 2]
                        let z1 = mesh.positions[Int(i1) * 3 + 2]
                        let z2 = mesh.positions[Int(i2) * 3 + 2]
                        if z0 >= 0.78 && z1 >= 0.78 && z2 >= 0.78 {
                            handIndices.append(i0)
                            handIndices.append(i1)
                            handIndices.append(i2)
                        } else {
                            forearmIndices.append(i0)
                            forearmIndices.append(i1)
                            forearmIndices.append(i2)
                        }
                    }

                    if !handIndices.isEmpty {
                        let handData = handIndices.withUnsafeBytes { Data($0) }
                        elements.append(SCNGeometryElement(
                            data: handData,
                            primitiveType: .triangles,
                            primitiveCount: handIndices.count / 3,
                            bytesPerIndex: 4
                        ))
                        materials.append(material(named: sub.material, doubleSided: true))
                    }
                    if !forearmIndices.isEmpty {
                        let forearmData = forearmIndices.withUnsafeBytes { Data($0) }
                        elements.append(SCNGeometryElement(
                            data: forearmData,
                            primitiveType: .triangles,
                            primitiveCount: forearmIndices.count / 3,
                            bytesPerIndex: 4
                        ))
                        let forearmMat = material(named: sub.material, doubleSided: true)
                        forearmSkinMaterial = forearmMat
                        materials.append(forearmMat)
                    }
                    continue
                }

                let idxData = sub.indices.withUnsafeBytes { Data($0) }
                let elem = SCNGeometryElement(
                    data: idxData,
                    primitiveType: .triangles,
                    primitiveCount: sub.indices.count / 3,
                    bytesPerIndex: 4
                )
                elements.append(elem)

                let mat = material(named: sub.material, doubleSided: true)
                switch sub.material {
                case "Mat_Band1_Sky": bandMaterials[1] = mat
                case "Mat_Band2_Green": bandMaterials[2] = mat
                case "Mat_Band3_Gold": bandMaterials[3] = mat
                case "Mat_Band4_Coral": bandMaterials[4] = mat
                case "Mat_Tip1_Sky": tipMaterials[1] = mat
                case "Mat_Tip2_Green": tipMaterials[2] = mat
                case "Mat_Tip3_Gold": tipMaterials[3] = mat
                case "Mat_Tip4_Coral": tipMaterials[4] = mat
                default: break
                }
                materials.append(mat)
            }

            let baseGeo = SCNGeometry(sources: [posSource, nrmSource], elements: elements)
            baseGeo.materials = materials
            // Prevent SceneKit frustum culling when the skinned hand moves down the neck to higher frets
            baseGeo.boundingBox = (min: SCNVector3(-5, -6, -6), max: SCNVector3(22, 6, 6))

            let weightsData = mesh.boneWeights.withUnsafeBytes { Data($0) }
            let indicesData = mesh.boneIndices.withUnsafeBytes { Data($0) }
            let boneWeightsSource = SCNGeometrySource(
                data: weightsData,
                semantic: .boneWeights,
                vectorCount: mesh.vertexCount,
                usesFloatComponents: true,
                componentsPerVector: 4,
                bytesPerComponent: 4,
                dataOffset: 0,
                dataStride: 16
            )
            let boneIndicesSource = SCNGeometrySource(
                data: indicesData,
                semantic: .boneIndices,
                vectorCount: mesh.vertexCount,
                usesFloatComponents: false,
                componentsPerVector: 4,
                bytesPerComponent: 2,
                dataOffset: 0,
                dataStride: 8
            )

            let skinner = SCNSkinner(
                baseGeometry: baseGeo,
                bones: boneNodes,
                boneInverseBindTransforms: inverseBindTransforms,
                boneWeights: boneWeightsSource,
                boneIndices: boneIndicesSource
            )
            skinner.baseGeometryBindTransform = SCNMatrix4Identity
            skinner.skeleton = armatureRootNode

            let handNode = SCNNode(geometry: baseGeo)
            handNode.name = "SkinnedLeftHand"
            handNode.skinner = skinner
            scene.rootNode.addChildNode(handNode)
        }

        // MARK: - Frame Update

        func apply(
            pose: Hand3DPose,
            pressedFingers: Set<Int>,
            highlightedFinger: Int?,
            problemString: Int?,
            showColorBands: Bool,
            instrument: GuitarInstrument,
            capoFret: Int,
            fretboardOnly: Bool,
            cameraPreset: Hand3DCameraPreset,
            cameraResetToken: Int,
            strumGlowToken: Int,
            micVerifiedGlowToken: Int,
            animated: Bool
        ) {
            let clampedCapo = max(0, min(7, capoFret))
            let prevPose = lastPose
            let prevPressed = lastPressed
            let prevCapo = lastCapoFret >= 0 ? lastCapoFret : clampedCapo

            let poseChanged = prevPose != pose
            let pressedChanged = prevPressed != pressedFingers
            let highlightChanged = lastHighlighted != highlightedFinger
            let problemStringChanged = lastProblemString != problemString
            let bandsChanged = lastShowColorBands != showColorBands
            let instrumentChanged = lastInstrument != instrument
            let capoChanged = lastCapoFret != clampedCapo
            let fretboardOnlyChanged = lastFretboardOnly != fretboardOnly
            let cameraChanged = lastPreset != cameraPreset || lastResetToken != cameraResetToken || poseChanged || capoChanged || fretboardOnlyChanged
            let strumChanged = lastStrumToken != strumGlowToken
            let micVerifiedChanged = lastMicVerifiedToken != micVerifiedGlowToken

            lastPose = pose
            lastPressed = pressedFingers
            lastHighlighted = highlightedFinger
            lastProblemString = problemString
            lastShowColorBands = showColorBands
            lastInstrument = instrument
            lastCapoFret = clampedCapo
            lastFretboardOnly = fretboardOnly
            lastPreset = cameraPreset
            lastResetToken = cameraResetToken
            lastStrumToken = strumGlowToken
            lastMicVerifiedToken = micVerifiedGlowToken

            guard let rig else { return }
            let reduceMotion = UIAccessibility.isReduceMotionEnabled
            let allowMotion = animated && !reduceMotion
            let resolved = pose.resolvedRigPose(in: rig, pressedFingers: pressedFingers)
            let capoOffsetX = Hand3DPoseEngine.worldXOffset(capoFret: clampedCapo, rig: rig)

            if instrumentChanged || fretboardOnlyChanged || problemStringChanged {
                updateInstrumentStyle(instrument, fretboardOnly: fretboardOnly, problemString: problemString)
            }

            if poseChanged || pressedChanged || capoChanged {
                let sourcePose = prevPose ?? pose
                let sourcePressed = prevPose != nil ? prevPressed : pressedFingers
                let sourceCapo = prevPose != nil ? prevCapo : clampedCapo
                let sourceResolved = sourcePose.resolvedRigPose(in: rig, pressedFingers: sourcePressed)
                let sourceCapoOffsetX = Hand3DPoseEngine.worldXOffset(capoFret: sourceCapo, rig: rig)

                SCNTransaction.begin()
                SCNTransaction.animationDuration = allowMotion ? 0.24 : 0.0
                SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                updateCapoClamp(capoFret: clampedCapo, rig: rig)
                updateNutIndicators(for: pose, problemString: problemString)
                updateBandMaterials(
                    for: pose,
                    pressedFingers: pressedFingers,
                    highlightedFinger: highlightedFinger,
                    hasProblemPinpoint: problemString != nil,
                    showColorBands: showColorBands
                )
                SCNTransaction.commit()

                let now = CACurrentMediaTime()
                var needLoop = false

                renderLock.lock()
                let shouldRunTrajectory = allowMotion && hasCurrentFrame && prevPose != nil
                let midFlightStart: Hand3DTransitionFrame? = (shouldRunTrajectory && !isMotionSettled) ? workingFrame : nil
                let trajectory = Hand3DTransitionTrajectory(
                    rig: rig,
                    fromPose: sourcePose,
                    fromPressed: sourcePressed,
                    fromCapo: sourceCapo,
                    toPose: pose,
                    toPressed: pressedFingers,
                    toCapo: clampedCapo,
                    startFrameOverride: midFlightStart
                )

                activeTrajectory = trajectory
                transitionFromPose = sourcePose
                transitionFromResolved = sourceResolved
                transitionFromCapoOffsetX = sourceCapoOffsetX
                transitionToPose = pose
                transitionToPressed = pressedFingers
                transitionToHighlighted = highlightedFinger
                transitionToResolved = resolved
                transitionToCapoOffsetX = capoOffsetX
                transitionStartTime = now
                transitionDuration = trajectory.recommendedDuration
                settleDuration = shouldRunTrajectory ? 1.6 : 0.0

                let initialU: Float = shouldRunTrajectory ? 0.0 : 1.0
                trajectory.evaluate(at: initialU, into: &workingFrame)
                hasCurrentFrame = true
                isMotionSettled = !shouldRunTrajectory
                needLoop = shouldRunTrajectory

                SCNTransaction.begin()
                SCNTransaction.disableActions = true
                applyEvaluatedFrame(workingFrame, breathOffsetZ: 0, breathPitchRad: 0)
                updateTargetHalosProgressive(
                    u: initialU,
                    frame: workingFrame,
                    anchoredFingers: trajectory.anchoredFingers,
                    fromPose: sourcePose,
                    fromResolved: sourceResolved,
                    fromCapoOffsetX: sourceCapoOffsetX,
                    toPose: pose,
                    toResolved: resolved,
                    toPressed: pressedFingers,
                    highlightedFinger: highlightedFinger,
                    toCapoOffsetX: capoOffsetX,
                    rig: rig
                )
                updateStringsProgressive(
                    u: initialU,
                    frame: workingFrame,
                    anchoredFingers: trajectory.anchoredFingers,
                    fromPose: sourcePose,
                    fromResolved: sourceResolved,
                    fromCapoOffsetX: sourceCapoOffsetX,
                    toPose: pose,
                    toResolved: resolved,
                    toCapoOffsetX: capoOffsetX
                )
                SCNTransaction.commit()
                renderLock.unlock()

                if needLoop {
                    startRenderLoopIfNeeded()
                }
            } else if highlightChanged || bandsChanged || problemStringChanged {
                SCNTransaction.begin()
                SCNTransaction.animationDuration = allowMotion ? 0.18 : 0.0
                updateNutIndicators(for: pose, problemString: problemString)
                updateBandMaterials(
                    for: pose,
                    pressedFingers: pressedFingers,
                    highlightedFinger: highlightedFinger,
                    hasProblemPinpoint: problemString != nil,
                    showColorBands: showColorBands
                )
                SCNTransaction.commit()

                renderLock.lock()
                transitionToHighlighted = highlightedFinger
                if isMotionSettled, let trajectory = activeTrajectory {
                    SCNTransaction.begin()
                    SCNTransaction.disableActions = true
                    updateTargetHalosProgressive(
                        u: 1.0,
                        frame: workingFrame,
                        anchoredFingers: trajectory.anchoredFingers,
                        fromPose: pose,
                        fromResolved: resolved,
                        fromCapoOffsetX: capoOffsetX,
                        toPose: pose,
                        toResolved: resolved,
                        toPressed: pressedFingers,
                        highlightedFinger: highlightedFinger,
                        toCapoOffsetX: capoOffsetX,
                        rig: rig
                    )
                    SCNTransaction.commit()
                }
                renderLock.unlock()
            }

            if highlightChanged || problemStringChanged || poseChanged {
                updateProblemFingerPulse(
                    highlightedFinger: highlightedFinger,
                    hasProblemPinpoint: problemString != nil && allowMotion
                )
            }

            if cameraChanged {
                updateCamera(
                    for: pose,
                    rig: rig,
                    preset: cameraPreset,
                    fretboardOnly: fretboardOnly,
                    capoOffsetX: capoOffsetX,
                    animated: allowMotion
                )
                if allowMotion {
                    extendExtraRenderWindow(duration: 0.50)
                }
            }

            if strumChanged {
                triggerStrumGlow(for: pose, isMicVerified: false)
                extendExtraRenderWindow(duration: 0.90)
            }
            if micVerifiedChanged && micVerifiedGlowToken > 0 {
                triggerStrumGlow(for: pose, isMicVerified: true)
                extendExtraRenderWindow(duration: 0.90)
            }
        }

        // MARK: - 60/120fps SCNSceneRendererDelegate Render Loop

        func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
            let now = CACurrentMediaTime()
            renderLock.lock()
            guard let rig,
                  let trajectory = activeTrajectory,
                  let toPose = transitionToPose,
                  let toResolved = transitionToResolved else {
                let keepAlive = now < extraRenderUntil
                renderLock.unlock()
                if !keepAlive {
                    stopRenderLoopOnMain()
                }
                return
            }

            let fromPose = transitionFromPose ?? toPose
            let fromResolved = transitionFromResolved ?? toResolved
            let fromOffsetX = transitionFromCapoOffsetX
            let toOffsetX = transitionToCapoOffsetX
            let toPressed = transitionToPressed
            let toHighlighted = transitionToHighlighted

            if !isMotionSettled {
                let elapsed = max(0.0, now - transitionStartTime)
                let dur = max(0.001, transitionDuration)
                let u = Float(min(1.0, elapsed / dur))
                trajectory.evaluate(at: u, into: &workingFrame)
                hasCurrentFrame = true

                var breathOffsetZ: Float = 0.0
                var breathPitchRad: Float = 0.0
                if elapsed >= dur {
                    let settleElapsed = elapsed - dur
                    if settleDuration > 0.01 && settleElapsed < settleDuration {
                        let s = Float(settleElapsed)
                        let window = sinf(Float.pi * min(1.0, s / Float(settleDuration)))
                        let envelope = expf(-1.8 * s) * window
                        breathOffsetZ = 0.0032 * sinf(s * 4.1) * envelope
                        breathPitchRad = 0.0038 * sinf(s * 3.6) * envelope
                    } else {
                        isMotionSettled = true
                    }
                }

                SCNTransaction.begin()
                SCNTransaction.disableActions = true
                applyEvaluatedFrame(
                    workingFrame,
                    breathOffsetZ: breathOffsetZ,
                    breathPitchRad: breathPitchRad
                )
                updateTargetHalosProgressive(
                    u: u,
                    frame: workingFrame,
                    anchoredFingers: trajectory.anchoredFingers,
                    fromPose: fromPose,
                    fromResolved: fromResolved,
                    fromCapoOffsetX: fromOffsetX,
                    toPose: toPose,
                    toResolved: toResolved,
                    toPressed: toPressed,
                    highlightedFinger: toHighlighted,
                    toCapoOffsetX: toOffsetX,
                    rig: rig
                )
                updateStringsProgressive(
                    u: u,
                    frame: workingFrame,
                    anchoredFingers: trajectory.anchoredFingers,
                    fromPose: fromPose,
                    fromResolved: fromResolved,
                    fromCapoOffsetX: fromOffsetX,
                    toPose: toPose,
                    toResolved: toResolved,
                    toCapoOffsetX: toOffsetX
                )
                SCNTransaction.commit()
            }

            let shouldStop = isMotionSettled && now >= extraRenderUntil
            renderLock.unlock()

            if shouldStop {
                stopRenderLoopOnMain()
            }
        }

        private func extendExtraRenderWindow(duration: CFTimeInterval) {
            let deadline = CACurrentMediaTime() + duration
            renderLock.lock()
            if deadline > extraRenderUntil {
                extraRenderUntil = deadline
            }
            renderLock.unlock()
            startRenderLoopIfNeeded()
        }

        private func startRenderLoopIfNeeded() {
            guard let scnView else { return }
            isRenderLoopRunning = true
            if !scnView.rendersContinuously {
                scnView.rendersContinuously = true
            }
            if !scnView.isPlaying {
                scnView.isPlaying = true
            }
        }

        private func stopRenderLoopOnMain() {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let now = CACurrentMediaTime()
                self.renderLock.lock()
                let stillActive = !self.isMotionSettled || now < self.extraRenderUntil
                self.renderLock.unlock()
                guard !stillActive else { return }
                self.isRenderLoopRunning = false
                if self.scnView?.rendersContinuously == true {
                    self.scnView?.rendersContinuously = false
                }
                if self.scnView?.isPlaying == true {
                    self.scnView?.isPlaying = false
                }
            }
        }

        private func updateInstrumentStyle(
            _ instrument: GuitarInstrument,
            fretboardOnly: Bool,
            problemString: Int? = nil
        ) {
            let isClassical = (instrument == .classical)
            forearmSkinMaterial?.transparency = fretboardOnly ? 0.0 : 1.0
            forearmSkinMaterial?.writesToDepthBuffer = !fretboardOnly
            for node in guitarBodyNodes {
                if node === pickguardNode {
                    node.isHidden = fretboardOnly || isClassical
                } else {
                    node.isHidden = fretboardOnly
                }
            }
            pickNode.isHidden = fretboardOnly || isClassical

            for (stringNum, entry) in stringMaterials {
                let mat = entry.material
                if problemString == stringNum {
                    mat.diffuse.contents = coralProblemUIColor
                    mat.emission.contents = coralProblemUIColor.withAlphaComponent(0.78)
                    mat.metalness.contents = 0.24
                    mat.roughness.contents = 0.22
                } else if entry.isBass {
                    mat.diffuse.contents = isClassical
                        ? UIColor(red: 0xD2 / 255.0, green: 0xD0 / 255.0, blue: 0xCA / 255.0, alpha: 1)
                        : UIColor(red: 0xD8 / 255.0, green: 0x9C / 255.0, blue: 0x4E / 255.0, alpha: 1)
                    mat.emission.contents = UIColor.black
                    mat.metalness.contents = isClassical ? 0.68 : 0.80
                    mat.roughness.contents = 0.34
                } else {
                    mat.diffuse.contents = isClassical
                        ? UIColor(red: 0xF5 / 255.0, green: 0xF2 / 255.0, blue: 0xEA / 255.0, alpha: 1)
                        : UIColor(red: 0xEC / 255.0, green: 0xEF / 255.0, blue: 0xF5 / 255.0, alpha: 1)
                    mat.emission.contents = UIColor.black
                    mat.metalness.contents = isClassical ? 0.15 : 0.80
                    mat.roughness.contents = isClassical ? 0.38 : 0.20
                }
            }
        }

        private func updateCapoClamp(capoFret: Int, rig: GuitarHandRigAsset) {
            guard capoFret > 0, capoFret < rig.fretXs.count else {
                capoGroupNode.isHidden = true
                return
            }
            let wirePrev = rig.fretXs[capoFret - 1]
            let wireCurr = rig.fretXs[capoFret]
            let capoX = wirePrev + (wireCurr - wirePrev) * 0.68
            capoGroupNode.isHidden = false
            capoGroupNode.position = SCNVector3(capoX, 0, 0)
        }

        private func applyEvaluatedFrame(
            _ frame: Hand3DTransitionFrame,
            breathOffsetZ: Float,
            breathPitchRad: Float
        ) {
            armatureRootNode.simdPosition = SIMD3<Float>(
                frame.armaturePosition.x,
                frame.armaturePosition.y,
                frame.armaturePosition.z + breathOffsetZ
            )
            if abs(breathPitchRad) > 1e-6 {
                let micro = simd_quatf(angle: breathPitchRad, axis: SIMD3<Float>(1, 0, 0))
                armatureRootNode.simdOrientation = simd_mul(frame.armatureOrientation, micro)
            } else {
                armatureRootNode.simdOrientation = frame.armatureOrientation
            }
            let count = min(boneNodes.count, frame.boneOrientations.count)
            for idx in 0..<count {
                boneNodes[idx].simdOrientation = frame.boneOrientations[idx]
            }
        }

        private func updateProblemFingerPulse(
            highlightedFinger: Int?,
            hasProblemPinpoint: Bool
        ) {
            let actionKey = "tutorFingerPulse"
            for finger in 1...4 {
                guard let halo = targetHaloNodes[finger] else { continue }
                halo.removeAction(forKey: actionKey)
                if hasProblemPinpoint && highlightedFinger == finger {
                    let up = SCNAction.scale(to: 1.42, duration: 0.32)
                    up.timingMode = .easeInEaseOut
                    let down = SCNAction.scale(to: 1.12, duration: 0.32)
                    down.timingMode = .easeInEaseOut
                    halo.runAction(.repeatForever(.sequence([up, down])), forKey: actionKey)
                    extendExtraRenderWindow(duration: 2.6)
                }
            }
        }

        private func updateBandMaterials(
            for pose: Hand3DPose,
            pressedFingers: Set<Int>,
            highlightedFinger: Int?,
            hasProblemPinpoint: Bool = false,
            showColorBands: Bool
        ) {
            let activeFingers = Set(pose.steps.map(\.finger))
            for finger in 1...4 {
                guard let bandColor = fingerUIColors[finger] else { continue }
                let isHighlighted = highlightedFinger == finger
                let isProblemFinger = isHighlighted && hasProblemPinpoint
                let isUsed = activeFingers.contains(finger)
                let isPressed = pressedFingers.contains(finger)
                let shouldColor = (showColorBands && isUsed) || isHighlighted
                let activeColor = isProblemFinger ? coralProblemUIColor : bandColor

                if let mat = bandMaterials[finger] {
                    if shouldColor {
                        mat.diffuse.contents = activeColor
                        mat.emission.contents = activeColor.withAlphaComponent(
                            isProblemFinger ? 0.92 : (isHighlighted ? 0.85 : (isPressed ? 0.22 : 0.10))
                        )
                        mat.roughness.contents = 0.34
                    } else {
                        mat.diffuse.contents = skinColor
                        mat.emission.contents = UIColor.black
                        mat.roughness.contents = 0.58
                    }
                }

                if let tipMat = tipMaterials[finger] {
                    if shouldColor {
                        tipMat.diffuse.contents = activeColor
                        tipMat.emission.contents = activeColor.withAlphaComponent(
                            isProblemFinger ? 0.92 : (isHighlighted ? 0.85 : (isPressed ? 0.24 : 0.12))
                        )
                        tipMat.roughness.contents = 0.26
                    } else {
                        tipMat.diffuse.contents = fingernailColor
                        tipMat.emission.contents = UIColor.black
                        tipMat.roughness.contents = 0.20
                    }
                }
            }
        }

        private func updateNutIndicators(for pose: Hand3DPose, problemString: Int? = nil) {
            for index in 0..<6 {
                let string = 6 - index
                guard let node = nutBadgeNodes[string],
                      let mat = node.geometry?.firstMaterial else { continue }
                if problemString == string {
                    node.isHidden = false
                    mat.diffuse.contents = coralProblemUIColor
                    mat.emission.contents = coralProblemUIColor.withAlphaComponent(0.75)
                    continue
                }
                switch pose.stringStates[index] {
                case .open:
                    node.isHidden = false
                    mat.diffuse.contents = UIColor(red: 0x22 / 255.0, green: 0xC5 / 255.0, blue: 0x5E / 255.0, alpha: 1)
                    mat.emission.contents = UIColor(red: 0x22 / 255.0, green: 0xC5 / 255.0, blue: 0x5E / 255.0, alpha: 0.45)
                case .muted:
                    node.isHidden = false
                    mat.diffuse.contents = UIColor(red: 0xE1 / 255.0, green: 0x1D / 255.0, blue: 0x48 / 255.0, alpha: 1)
                    mat.emission.contents = UIColor(red: 0xE1 / 255.0, green: 0x1D / 255.0, blue: 0x48 / 255.0, alpha: 0.35)
                case .fretted:
                    node.isHidden = true
                }
            }
        }

        private func makeBullseyeNode(
            color: UIColor,
            ringRadius: CGFloat,
            pipeRadius: CGFloat,
            discRadius: CGFloat
        ) -> SCNNode {
            let ringGeo = SCNTorus(ringRadius: ringRadius, pipeRadius: pipeRadius)
            let ringMat = SCNMaterial()
            ringMat.diffuse.contents = color
            ringMat.emission.contents = color.withAlphaComponent(0.68)
            ringGeo.materials = [ringMat]
            let ringNode = SCNNode(geometry: ringGeo)
            ringNode.eulerAngles.x = .pi / 2

            let discGeo = SCNCylinder(radius: discRadius, height: 0.008)
            let discMat = SCNMaterial()
            discMat.diffuse.contents = color.withAlphaComponent(0.55)
            discMat.emission.contents = color.withAlphaComponent(0.45)
            discMat.isDoubleSided = true
            discGeo.materials = [discMat]
            let discNode = SCNNode(geometry: discGeo)
            ringNode.addChildNode(discNode)

            return ringNode
        }

        private func updateTargetHalosProgressive(
            u: Float,
            frame: Hand3DTransitionFrame,
            anchoredFingers: Set<Int>,
            fromPose: Hand3DPose,
            fromResolved: ResolvedRigBonePose,
            fromCapoOffsetX: Float,
            toPose: Hand3DPose,
            toResolved: ResolvedRigBonePose,
            toPressed: Set<Int>,
            highlightedFinger: Int?,
            toCapoOffsetX: Float,
            rig: GuitarHandRigAsset
        ) {
            let toBarreStep = toPose.steps.first(where: { $0.isBarre && $0.finger == 1 })
            let toBarreRange = toBarreStep?.barreStringRange
            let fromBarreStep = fromPose.steps.first(where: { $0.isBarre && $0.finger == 1 })
            let fromBarreRange = fromBarreStep?.barreStringRange

            for finger in 1...4 {
                guard let halo = targetHaloNodes[finger] else { continue }
                if finger == 1 && toBarreRange != nil {
                    halo.isHidden = true
                    continue
                }
                if let target = toResolved.fingerTargets[finger], target.worldPoint.count >= 3 {
                    halo.isHidden = false
                    halo.position = SCNVector3(
                        target.worldPoint[0] + toCapoOffsetX,
                        target.worldPoint[1],
                        target.worldPoint[2] - 0.015
                    )
                    let isHighlighted = highlightedFinger == finger
                    let cw = frame.contactWeight(forFinger: finger)
                    let isAnchored = anchoredFingers.contains(finger)
                    let reveal: Float = isAnchored ? 1.0 : min(1.0, max(0.24, (u - 0.15) / 0.55))
                    halo.opacity = CGFloat(reveal)
                    let baseScale: Float = 0.86 + 0.14 * cw
                    let s: Float = isHighlighted ? max(1.25, baseScale * 1.25) : baseScale
                    halo.scale = SCNVector3(s, s, s)
                } else {
                    halo.isHidden = true
                }
            }

            if let barreStep = toBarreStep, let barreRange = toBarreRange {
                let isAnchoredBarre = anchoredFingers.contains(1)
                let pressW1 = frame.toPressWeight(forFinger: 1)
                let approachFade = Hand3DTransitionTrajectory.smoothStep((u - 0.26) / 0.52)
                let opacity: Float = isAnchoredBarre
                    ? 1.0
                    : (toPressed.contains(1) ? (0.30 * approachFade + 0.70 * pressW1) : (0.55 * approachFade))
                let clampScale: Float = (highlightedFinger == 1)
                    ? 1.15
                    : (isAnchoredBarre ? 1.0 : (0.88 + 0.12 * pressW1))
                layoutBarreClampNodes(
                    barreStep: barreStep,
                    barreRange: barreRange,
                    resolved: toResolved,
                    capoOffsetX: toCapoOffsetX,
                    rig: rig,
                    scale: clampScale,
                    opacity: opacity
                )
            } else if let oldBarreStep = fromBarreStep, let oldBarreRange = fromBarreRange {
                let relW1 = frame.fromReleaseWeight(forFinger: 1)
                if relW1 > 0.015 {
                    layoutBarreClampNodes(
                        barreStep: oldBarreStep,
                        barreRange: oldBarreRange,
                        resolved: fromResolved,
                        capoOffsetX: fromCapoOffsetX,
                        rig: rig,
                        scale: 0.88 + 0.12 * relW1,
                        opacity: relW1
                    )
                } else {
                    hideBarreClampNodes()
                }
            } else {
                hideBarreClampNodes()
            }
        }

        private func layoutBarreClampNodes(
            barreStep: FingerPlacementStep,
            barreRange: ClosedRange<Int>,
            resolved: ResolvedRigBonePose,
            capoOffsetX: Float,
            rig: GuitarHandRigAsset,
            scale: Float,
            opacity: Float
        ) {
            guard opacity > 0.01 else {
                hideBarreClampNodes()
                return
            }
            let bx: Float
            if let t1 = resolved.fingerTargets[1], t1.worldPoint.count >= 3 {
                bx = t1.worldPoint[0] + capoOffsetX
            } else {
                bx = barreFretWorldX(fret: barreStep.fret, rig: rig) + capoOffsetX
            }

            var lowPoint: SCNVector3?
            var highPoint: SCNVector3?
            for string in 1...6 {
                guard let clampNode = barreStringClampNodes[string] else { continue }
                if barreRange.contains(string),
                   let pt = stringWorldPoint(string: string, worldX: bx, rig: rig) {
                    clampNode.isHidden = false
                    clampNode.opacity = CGFloat(opacity)
                    clampNode.position = SCNVector3(pt.x, pt.y, pt.z - 0.012)
                    clampNode.scale = SCNVector3(scale, scale, scale)
                    if string == barreRange.lowerBound { lowPoint = clampNode.position }
                    if string == barreRange.upperBound { highPoint = clampNode.position }
                } else {
                    clampNode.isHidden = true
                    clampNode.opacity = 1.0
                }
            }

            if let rail = barreClampRailNode, let pLow = lowPoint, let pHigh = highPoint {
                let dy = pHigh.y - pLow.y
                let sign: Float = dy >= 0 ? 1 : -1
                let start = SCNVector3(pLow.x, pLow.y - sign * 0.07, pLow.z)
                let end = SCNVector3(pHigh.x, pHigh.y + sign * 0.07, pHigh.z)
                alignSegment(rail, from: start, to: end)
                rail.opacity = CGFloat(opacity)
            } else {
                barreClampRailNode?.isHidden = true
                barreClampRailNode?.opacity = 1.0
            }
        }

        private func hideBarreClampNodes() {
            barreClampRailNode?.isHidden = true
            barreClampRailNode?.opacity = 1.0
            for string in 1...6 {
                barreStringClampNodes[string]?.isHidden = true
                barreStringClampNodes[string]?.opacity = 1.0
            }
        }

        private func barreFretWorldX(fret: Int, rig: GuitarHandRigAsset) -> Float {
            guard fret >= 1, fret < rig.fretXs.count else { return 1.0 }
            return (rig.fretXs[fret - 1] + rig.fretXs[fret]) * 0.5 + 0.10
        }

        private func stringWorldPoint(string: Int, worldX: Float, rig: GuitarHandRigAsset) -> SCNVector3? {
            guard let def = rig.strings.first(where: { $0.string == string }) else { return nil }
            let pNut = vec3(def.nutPoint)
            let pBridge = vec3(def.bridgePoint)
            let t = max(0, min(1, (worldX - pNut.x) / max(0.001, pBridge.x - pNut.x)))
            return SCNVector3(
                worldX,
                pNut.y + (pBridge.y - pNut.y) * t,
                pNut.z + (pBridge.z - pNut.z) * t
            )
        }

        private func updateStringsProgressive(
            u: Float,
            frame: Hand3DTransitionFrame,
            anchoredFingers: Set<Int>,
            fromPose: Hand3DPose,
            fromResolved: ResolvedRigBonePose,
            fromCapoOffsetX: Float,
            toPose: Hand3DPose,
            toResolved: ResolvedRigBonePose,
            toCapoOffsetX: Float
        ) {
            let fromBarreStep = fromPose.steps.first(where: { $0.isBarre && $0.finger == 1 })
            let toBarreStep = toPose.steps.first(where: { $0.isBarre && $0.finger == 1 })

            for index in 0..<6 {
                let string = 6 - index
                guard let rigStr = stringRigs[string] else { continue }
                let pNut = vec3(rigStr.def.nutPoint)
                let pBridge = vec3(rigStr.def.bridgePoint)

                let toSpec = resolveStringFretContact(
                    string: string,
                    index: index,
                    pose: toPose,
                    barreStep: toBarreStep,
                    resolved: toResolved,
                    pNut: pNut,
                    pBridge: pBridge,
                    capoOffsetX: toCapoOffsetX
                )
                let fromSpec = resolveStringFretContact(
                    string: string,
                    index: index,
                    pose: fromPose,
                    barreStep: fromBarreStep,
                    resolved: fromResolved,
                    pNut: pNut,
                    pBridge: pBridge,
                    capoOffsetX: fromCapoOffsetX
                )

                var activeTarget: SCNVector3?
                var bendWeight: Float = 0.0

                if let toSpec, anchoredFingers.contains(toSpec.finger) {
                    activeTarget = toSpec.point
                    bendWeight = 1.0
                } else if let toSpec, frame.toPressWeight(forFinger: toSpec.finger) > 0.004 {
                    activeTarget = toSpec.point
                    bendWeight = frame.toPressWeight(forFinger: toSpec.finger)
                } else if u < 0.5,
                          let fromSpec,
                          !anchoredFingers.contains(fromSpec.finger),
                          frame.fromReleaseWeight(forFinger: fromSpec.finger) > 0.004 {
                    activeTarget = fromSpec.point
                    bendWeight = frame.fromReleaseWeight(forFinger: fromSpec.finger)
                }

                if let target = activeTarget, bendWeight > 0.004 {
                    let tLine = max(0, min(1, (target.x - pNut.x) / max(0.001, pBridge.x - pNut.x)))
                    let straightY = pNut.y + (pBridge.y - pNut.y) * tLine
                    let straightZ = pNut.z + (pBridge.z - pNut.z) * tLine
                    let fullDepressedZ = target.z - 0.024
                    let depressed = SCNVector3(
                        target.x,
                        straightY + (target.y - straightY) * bendWeight,
                        straightZ + (fullDepressedZ - straightZ) * bendWeight
                    )
                    alignSegment(rigStr.upperSeg, from: pNut, to: depressed)
                    rigStr.lowerSeg.isHidden = false
                    alignSegment(rigStr.lowerSeg, from: depressed, to: pBridge)
                } else {
                    alignSegment(rigStr.upperSeg, from: pNut, to: pBridge)
                    rigStr.lowerSeg.isHidden = true
                }
            }
        }

        private func resolveStringFretContact(
            string: Int,
            index: Int,
            pose: Hand3DPose,
            barreStep: FingerPlacementStep?,
            resolved: ResolvedRigBonePose,
            pNut: SCNVector3,
            pBridge: SCNVector3,
            capoOffsetX: Float
        ) -> (finger: Int, point: SCNVector3)? {
            guard index < pose.stringStates.count else { return nil }
            if case .fretted(let fret, let finger) = pose.stringStates[index],
               let target = findStringPressPoint(
                   string: string,
                   fret: fret,
                   finger: finger,
                   resolved: resolved,
                   pNut: pNut,
                   pBridge: pBridge,
                   capoOffsetX: capoOffsetX
               ) {
                return (finger, target)
            }
            if let barreStep,
               let barreRange = barreStep.barreStringRange,
               barreRange.contains(string),
               let target = findStringPressPoint(
                   string: string,
                   fret: barreStep.fret,
                   finger: 1,
                   resolved: resolved,
                   pNut: pNut,
                   pBridge: pBridge,
                   capoOffsetX: capoOffsetX
               ) {
                return (1, target)
            }
            return nil
        }

        private func findStringPressPoint(
            string: Int,
            fret: Int,
            finger: Int,
            resolved: ResolvedRigBonePose,
            pNut: SCNVector3,
            pBridge: SCNVector3,
            capoOffsetX: Float = 0
        ) -> SCNVector3? {
            if let direct = resolved.fingerTargets[finger],
               direct.worldPoint.count >= 3 {
                if direct.string == string {
                    return SCNVector3(direct.worldPoint[0] + capoOffsetX, direct.worldPoint[1], direct.worldPoint[2])
                }
                if finger == 1 {
                    let bx = direct.worldPoint[0] + capoOffsetX
                    let t = max(0, min(1, (bx - pNut.x) / max(0.001, pBridge.x - pNut.x)))
                    return SCNVector3(
                        bx,
                        pNut.y + (pBridge.y - pNut.y) * t,
                        pNut.z + (pBridge.z - pNut.z) * t
                    )
                }
            }
            if let rig, fret >= 1 && fret < rig.fretXs.count {
                let fx = (rig.fretXs[fret - 1] + rig.fretXs[fret]) * 0.5 + 0.12 + capoOffsetX
                let t = max(0, min(1, (fx - pNut.x) / max(0.001, pBridge.x - pNut.x)))
                return SCNVector3(
                    fx,
                    pNut.y + (pBridge.y - pNut.y) * t,
                    pNut.z + (pBridge.z - pNut.z) * t
                )
            }
            return nil
        }

        private func updateCamera(
            for pose: Hand3DPose,
            rig: GuitarHandRigAsset,
            preset: Hand3DCameraPreset,
            fretboardOnly: Bool,
            capoOffsetX: Float = 0,
            animated: Bool
        ) {
            let pressedFrets = pose.steps.map(\.fret)
            let minFret = pressedFrets.min() ?? pose.focusFretRange.lowerBound
            let maxFret = pressedFrets.max() ?? pose.focusFretRange.upperBound

            let camPos: SCNVector3
            let lookTarget: SCNVector3
            if fretboardOnly {
                cameraNode.camera?.fieldOfView = 50
                let fStartX: Float = minFret <= 3
                    ? (-0.25 + capoOffsetX * 0.55)
                    : ((max(0, minFret - 1) < rig.fretXs.count ? rig.fretXs[max(0, minFret - 1)] : 0) + capoOffsetX)
                let fEndIdx = min(rig.fretXs.count - 1, max(4, maxFret + 1))
                let fEndX = (fEndIdx < rig.fretXs.count ? rig.fretXs[fEndIdx] : 5.0) + 0.14 + capoOffsetX
                let fCenterX = (fStartX + fEndX) * 0.5
                let spanX = max(4.95, fEndX - fStartX)
                let camZ = max(5.65, spanX * 1.08)
                camPos = SCNVector3(fCenterX - 0.08, 0.92, camZ)
                lookTarget = SCNVector3(fCenterX + 0.04, 0.05, 0.06)
            } else {
                cameraNode.camera?.fieldOfView = 58
                let startIdx = minFret <= 3 ? 0 : max(0, minFret - 1)
                let endIdx = min(rig.fretXs.count - 1, max(startIdx + 3, maxFret + 1))
                let startX = (startIdx < rig.fretXs.count ? rig.fretXs[startIdx] : 0) + capoOffsetX * 0.55
                let endX = (endIdx < rig.fretXs.count ? rig.fretXs[endIdx] : 5.0) + capoOffsetX
                let centerX = (startX + endX) * 0.5

                switch preset {
                case .playerPOV:
                    camPos = SCNVector3(centerX - 0.25, 1.85, 5.25)
                    lookTarget = SCNVector3(centerX + 0.15, -0.34, 0.05)
                case .side3D:
                    camPos = SCNVector3(startX - 2.35, 0.48, 4.75)
                    lookTarget = SCNVector3(centerX + 0.55, -0.34, 0.05)
                case .tunnelArch:
                    camPos = SCNVector3(startX - 2.15, 0.10, 1.48)
                    lookTarget = SCNVector3(centerX + 0.85, -0.24, 0.06)
                case .front:
                    camPos = SCNVector3(centerX + 0.20, -0.36, 5.85)
                    lookTarget = SCNVector3(centerX + 0.20, -0.36, 0.0)
                }
            }

            SCNTransaction.begin()
            SCNTransaction.animationDuration = animated ? 0.45 : 0.0
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            cameraNode.position = camPos
            cameraNode.look(at: lookTarget, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
            SCNTransaction.commit()
        }

        private func triggerStrumGlow(for pose: Hand3DPose, isMicVerified: Bool) {
            let activeStrings = (0..<6).compactMap { idx -> Int? in
                pose.stringStates[idx] == .muted ? nil : (6 - idx)
            }
            let glowColor = isMicVerified
                ? UIColor(red: 0x22 / 255.0, green: 0xC5 / 255.0, blue: 0x5E / 255.0, alpha: 0.96)
                : UIColor(red: 0xFA / 255.0, green: 0xCC / 255.0, blue: 0x15 / 255.0, alpha: 0.9)

            if !pickNode.isHidden {
                // Animate 3D RightHand_Pick sweep across the soundhole strings
                let topY: Float = 0.84
                let botY: Float = -0.96
                let startPos = SCNVector3(pickRestPivot.x, topY, pickRestPivot.z + 0.06)
                let endPos = SCNVector3(pickRestPivot.x + 0.18, botY, pickRestPivot.z + 0.04)
                let prep = SCNAction.move(to: startPos, duration: 0.08)
                prep.timingMode = .easeOut
                let sweep = SCNAction.move(to: endPos, duration: 0.22)
                sweep.timingMode = .easeInEaseOut
                let returnPivot = SCNAction.move(to: pickRestPivot, duration: 0.26)
                returnPivot.timingMode = .easeInEaseOut
                pickNode.removeAllActions()
                pickNode.runAction(.sequence([prep, sweep, returnPivot]))
            }

            for (step, string) in activeStrings.enumerated() {
                guard let rigStr = stringRigs[string],
                      let mat = rigStr.upperSeg.geometry?.firstMaterial else { continue }
                let delay = Double(step) * 0.045
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                    SCNTransaction.begin()
                    SCNTransaction.animationDuration = 0.08
                    mat.emission.contents = glowColor
                    SCNTransaction.completionBlock = { [weak self] in
                        SCNTransaction.begin()
                        SCNTransaction.animationDuration = 0.45
                        if let self, self.lastProblemString == string {
                            mat.emission.contents = self.coralProblemUIColor.withAlphaComponent(0.78)
                        } else {
                            mat.emission.contents = UIColor.black
                        }
                        SCNTransaction.commit()
                    }
                    SCNTransaction.commit()
                }
            }
        }

        private func vec3(_ arr: [Float]) -> SCNVector3 {
            guard arr.count >= 3 else { return SCNVector3Zero }
            return SCNVector3(arr[0], arr[1], arr[2])
        }

        private func blend(_ a: UIColor, with b: UIColor, fraction: CGFloat) -> UIColor {
            var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
            var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
            a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
            b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
            let t = max(0, min(1, fraction))
            return UIColor(
                red: r1 + (r2 - r1) * t,
                green: g1 + (g2 - g1) * t,
                blue: b1 + (b2 - b1) * t,
                alpha: 1.0
            )
        }

        private func alignSegment(_ node: SCNNode, from start: SCNVector3, to end: SCNVector3) {
            let dx = end.x - start.x
            let dy = end.y - start.y
            let dz = end.z - start.z
            let distance = sqrt(dx * dx + dy * dy + dz * dz)
            guard distance > 0.001 else {
                node.isHidden = true
                return
            }
            node.isHidden = false
            node.position = SCNVector3(
                (start.x + end.x) * 0.5,
                (start.y + end.y) * 0.5,
                (start.z + end.z) * 0.5
            )
            node.scale = SCNVector3(1, distance, 1)

            let dir = SCNVector3(dx / distance, dy / distance, dz / distance)
            let up = SCNVector3(0, 1, 0)
            let dot = max(-1, min(1, up.x * dir.x + up.y * dir.y + up.z * dir.z))
            if dot > 0.9999 {
                node.orientation = SCNQuaternion(0, 0, 0, 1)
            } else if dot < -0.9999 {
                node.orientation = SCNQuaternion(1, 0, 0, 0)
            } else {
                let cx = up.y * dir.z - up.z * dir.y
                let cy = up.z * dir.x - up.x * dir.z
                let cz = up.x * dir.y - up.y * dir.x
                let clen = sqrt(cx * cx + cy * cy + cz * cz)
                let angle = acos(dot)
                let half = angle * 0.5
                let s = sin(half) / clen
                node.orientation = SCNQuaternion(cx * s, cy * s, cz * s, cos(half))
            }
        }
    }
}

#if DEBUG
enum TutorDiagnosisDebugFactory {
    static func make(
        rawKind: String,
        pose: Hand3DPose?,
        chordName: String?,
        pendingNotes: [PlayNote]
    ) -> TutorDiagnosis {
        let normalized = rawKind
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "")
            .lowercased()

        // Extract primary fretted target from pose or pendingNotes (defaulting to D2·P1 Finger 1 like C / Am)
        var targetString = 2
        var targetFret = 1
        var targetFinger: Int? = 1
        var statuses: [Int: Bool] = [5: true, 4: true, 3: true, 2: true, 1: true]
        var firstSoundingString = 5

        if let pose {
            var built: [Int: Bool] = [:]
            var sounding: [Int] = []
            for idx in 0..<min(6, pose.stringStates.count) {
                let s = 6 - idx
                if pose.stringStates[idx] != .muted {
                    built[s] = true
                    sounding.append(s)
                }
            }
            if !built.isEmpty { statuses = built }
            if let highest = sounding.first { firstSoundingString = highest }
            if let step = pose.steps.first(where: { $0.finger == 1 }) ?? pose.steps.first {
                targetString = step.string
                targetFret = step.fret
                targetFinger = step.finger
            } else if let firstOpen = sounding.last {
                targetString = firstOpen
                targetFret = 0
                targetFinger = nil
            }
        } else if let first = pendingNotes.first {
            targetString = first.string
            targetFret = first.fret
            targetFinger = first.finger
            if pendingNotes.count > 1 {
                var built: [Int: Bool] = [:]
                for n in pendingNotes { built[n.string] = true }
                statuses = built
                firstSoundingString = pendingNotes.map(\.string).max() ?? 5
            }
        }

        let resolvedChord = (chordName?.isEmpty == false) ? chordName! : "C"

        switch normalized {
        case "struckmutedbass":
            var map = statuses
            map[6] = false
            return TutorDiagnosis(
                kind: .struckMutedBass,
                badgeText: "Phạm D6 (×) · Quạt từ D\(min(5, firstSoundingString))",
                spokenHint: "Phạm dây sáu, quạt từ dây năm xuống nhé.",
                problemString: 6,
                problemFret: 0,
                targetString: min(5, firstSoundingString),
                targetFret: 0,
                problemFinger: nil,
                stringStatuses: map
            )

        case "wrongchord":
            let other = resolvedChord == "Am" ? "C" : "Am"
            var map = statuses
            map[targetString] = false
            return TutorDiagnosis(
                kind: .wrongChord,
                badgeText: "Nghe ra \(other) → đổi sang \(resolvedChord)",
                spokenHint: "Đang nghe ra \(other), đổi sang \(resolvedChord) nhé.",
                problemString: targetString,
                problemFret: max(0, targetFret - 1),
                targetString: targetString,
                targetFret: targetFret,
                problemFinger: targetFinger ?? 3,
                stringStatuses: map
            )

        case "wrongfret":
            let fretTarget = max(1, targetFret)
            return TutorDiagnosis(
                kind: .wrongFret,
                badgeText: "D\(targetString) đang buông → bấm P\(fretTarget)",
                spokenHint: "Dây đang buông, bấm sát thanh phím nhé.",
                problemString: targetString,
                problemFret: 0,
                targetString: targetString,
                targetFret: fretTarget,
                problemFinger: targetFinger ?? 1,
                stringStatuses: [targetString: false]
            )

        case "wrongstring":
            let wrongS = targetString < 6 ? targetString + 1 : 5
            return TutorDiagnosis(
                kind: .wrongString,
                badgeText: "Nhầm D\(wrongS) → gảy D\(targetString)",
                spokenHint: "Gảy nhầm dây, chuyển sang dây đúng nhé.",
                problemString: wrongS,
                problemFret: 0,
                targetString: targetString,
                targetFret: targetFret,
                problemFinger: targetFinger,
                stringStatuses: [wrongS: false, targetString: false]
            )

        case "outoftune":
            return TutorDiagnosis(
                kind: .outOfTune,
                badgeText: "D\(targetString) hơi thấp (-42c)",
                spokenHint: "Dây đàn hơi thấp, lên dây chút nhé.",
                problemString: targetString,
                problemFret: targetFret,
                targetString: targetString,
                targetFret: targetFret,
                problemFinger: targetFinger,
                stringStatuses: [targetString: false]
            )

        case "stringoverlap":
            return TutorDiagnosis(
                kind: .stringOverlap,
                badgeText: "Dính dây bên · Ngắt gọn ngón cũ",
                spokenHint: "Nhiều dây ngân chồng, ngắt gọn dây cũ nhé.",
                problemString: targetString,
                problemFret: targetFret,
                targetString: targetString,
                targetFret: targetFret,
                problemFinger: targetFinger,
                stringStatuses: [targetString: false]
            )

        case "wrongstrumstroke":
            return TutorDiagnosis(
                kind: .wrongStrumStroke,
                badgeText: "Ngược chiều · Quạt Xuống ↓",
                spokenHint: "Hợp âm đúng rồi, quạt xuống ở phách này nhé.",
                problemString: nil,
                problemFret: nil,
                targetString: firstSoundingString,
                targetFret: nil,
                problemFinger: nil,
                stringStatuses: statuses
            )

        case "timingearly":
            return TutorDiagnosis(
                kind: .timingEarly,
                badgeText: "Hơi sớm (-135ms) · Đợi phách",
                spokenHint: "Bạn vào hơi sớm, đợi đúng phách gõ nhé.",
                targetString: targetString,
                targetFret: targetFret,
                stringStatuses: statuses
            )

        case "timinglate":
            return TutorDiagnosis(
                kind: .timingLate,
                badgeText: "Hơi trễ (+145ms) · Bám nhịp",
                spokenHint: "Hơi trễ nhịp, chuẩn bị ngón sớm hơn nhé.",
                targetString: targetString,
                targetFret: targetFret,
                stringStatuses: statuses
            )

        default:
            // Default: mutedChordString (e.g. "mutedChordString")
            let fretVal = max(1, targetFret)
            let fingerVal = targetFinger ?? 1
            var map = statuses
            map[targetString] = false
            return TutorDiagnosis(
                kind: .mutedChordString,
                badgeText: "Tịt D\(targetString)·P\(fretVal) · Cong Ngón \(LiveTutorEngine.circledFinger(fingerVal))",
                spokenHint: "Tịt dây \(targetString) phím \(fretVal), dựng cong ngón tay nhé.",
                problemString: targetString,
                problemFret: fretVal,
                targetString: targetString,
                targetFret: fretVal,
                problemFinger: fingerVal,
                stringStatuses: map
            )
        }
    }
}
#endif
