import SceneKit
import SwiftUI

enum Hand3DCameraPreset: String, CaseIterable, Identifiable {
    case playerPOV
    case side3D
    case front

    var id: Self { self }

    var label: String {
        switch self {
        case .playerPOV: "👁 Góc nhìn của bạn"
        case .side3D: "📐 Nghiêng 3D"
        case .front: "🎯 Chính diện"
        }
    }

    var shortLabel: String {
        switch self {
        case .playerPOV: "👁 Góc nhìn"
        case .side3D: "📐 Nghiêng"
        case .front: "🎯 Thẳng"
        }
    }
}

struct Hand3DCoachView: View {
    let poses: [Hand3DPose]
    var audio: GuitarAudio?
    var compact: Bool

    @AppStorage("guitar.instrument") private var instrument: GuitarInstrument = .acoustic
    @State private var fallbackAudio = GuitarAudio()
    @State private var selectedPoseIndex = 0
    @State private var cameraPreset: Hand3DCameraPreset = .playerPOV
    @State private var cameraResetToken = 0
    @State private var pressedFingers: Set<Int> = [1, 2, 3, 4]
    @State private var activeStepIndex: Int?
    @State private var highlightedFinger: Int?
    @State private var isPlayingSequence = false
    @State private var stepBannerText: String?
    @State private var strumGlowToken = 0
    @State private var sequenceTask: Task<Void, Never>?

    init(poses: [Hand3DPose], audio: GuitarAudio? = nil, compact: Bool = false) {
        self.poses = poses.isEmpty ? [Hand3DPoseEngine.pose(for: [], title: "Thế bấm tay trái")] : poses
        self.audio = audio
        self.compact = compact
    }

    init(chord: ChordShape, audio: GuitarAudio? = nil, compact: Bool = false) {
        self.init(poses: [Hand3DPoseEngine.pose(for: chord)], audio: audio, compact: compact)
    }

    init(
        chordNames: [String],
        curriculum: Curriculum? = Curriculum.bundled(),
        title: String? = nil,
        audio: GuitarAudio? = nil,
        compact: Bool = false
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
            self.init(poses: [fallback], audio: audio, compact: compact)
        } else {
            self.init(poses: built, audio: audio, compact: compact)
        }
    }

    init(
        lesson: GuitarLesson,
        curriculum: Curriculum? = Curriculum.bundled(),
        audio: GuitarAudio? = nil,
        compact: Bool = false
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
                self.init(poses: chordPoses, audio: audio, compact: compact)
            } else {
                self.init(poses: [Hand3DPoseEngine.pose(for: lesson, curriculum: resolved)], audio: audio, compact: compact)
            }
        } else {
            self.init(poses: [Hand3DPoseEngine.pose(for: [], title: lesson.title)], audio: audio, compact: compact)
        }
    }

    private var currentPose: Hand3DPose {
        let idx = min(max(0, selectedPoseIndex), max(0, poses.count - 1))
        return poses[idx]
    }

    private var activeAudio: GuitarAudio {
        audio ?? fallbackAudio
    }

    var body: some View {
        GeometryReader { proxy in
            let isTight = compact || proxy.size.height < 250 || proxy.size.width < 360

            VStack(spacing: isTight ? 6 : 8) {
                ZStack(alignment: .top) {
                    Hand3DSceneView(
                        pose: currentPose,
                        pressedFingers: pressedFingers,
                        highlightedFinger: highlightedFinger,
                        cameraPreset: cameraPreset,
                        cameraResetToken: cameraResetToken,
                        strumGlowToken: strumGlowToken
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(GuitarTheme.color(0xF1ECE1))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(GuitarTheme.border, lineWidth: 1.5)
                    )

                    // Top Overlay: Camera Presets (Left) + Chord Switcher (Right or Row 2 when compact)
                    let stackChordPills = poses.count > 1 && proxy.size.width < 470
                    let narrowControls = proxy.size.width < 420
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(alignment: .center, spacing: 6) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 5) {
                                    ForEach(Hand3DCameraPreset.allCases) { preset in
                                        let active = cameraPreset == preset
                                        Button {
                                            cameraPreset = preset
                                            cameraResetToken += 1
                                        } label: {
                                            Text((isTight || stackChordPills) ? preset.shortLabel : preset.label)
                                                .font(.system(size: isTight ? 10 : 11, weight: .bold, design: .rounded))
                                                .foregroundStyle(active ? .white : GuitarTheme.ink)
                                                .lineLimit(1)
                                                .padding(.horizontal, isTight ? 8 : 10)
                                                .padding(.vertical, 5)
                                                .background(
                                                    active ? GuitarTheme.primary : GuitarTheme.surface.opacity(0.92),
                                                    in: Capsule()
                                                )
                                                .overlay(
                                                    Capsule()
                                                        .stroke(active ? GuitarTheme.primaryDeep : GuitarTheme.border, lineWidth: 1)
                                                )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }

                            if !stackChordPills {
                                Spacer(minLength: 4)
                                if poses.count > 1 {
                                    chordSwitcherPills(isTight: isTight)
                                } else if !isTight {
                                    Text("Kéo để xoay 360°")
                                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                                        .foregroundStyle(GuitarTheme.muted)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(GuitarTheme.surface.opacity(0.86), in: Capsule())
                                        .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1))
                                }
                            }
                        }

                        if stackChordPills {
                            chordSwitcherPills(isTight: true)
                        }

                        Spacer()

                        // Bottom Overlay Action Row: Step Sequence + Strum
                        HStack(spacing: 6) {
                            if !narrowControls && (poses.count > 1 || isTight) {
                                Text("360°")
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(GuitarTheme.muted)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(GuitarTheme.surface.opacity(0.88), in: Capsule())
                                    .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 0.8))
                            }

                            Spacer(minLength: 4)

                            Button {
                                toggleStepSequence()
                            } label: {
                                Label(
                                    isPlayingSequence
                                        ? "Đang phát..."
                                        : (currentPose.steps.isEmpty ? "Gảy dây mẫu" : (narrowControls ? "Đặt từng ngón" : "Xem đặt từng ngón")),
                                    systemImage: isPlayingSequence ? "stop.fill" : "play.fill"
                                )
                                .font(.system(size: isTight ? 11 : 12, weight: .bold, design: .rounded))
                                .foregroundStyle(.white)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .padding(.horizontal, isTight ? 10 : 12)
                                .padding(.vertical, isTight ? 6 : 7)
                                .background(
                                    isPlayingSequence ? GuitarTheme.tangerine : GuitarTheme.primary,
                                    in: Capsule()
                                )
                                .shadow(color: GuitarTheme.ink.opacity(0.16), radius: 4, y: 2)
                            }
                            .buttonStyle(.plain)

                            Button {
                                playFullPoseSound()
                            } label: {
                                Label("Gảy thử", systemImage: "speaker.wave.2.fill")
                                    .font(.system(size: isTight ? 11 : 12, weight: .bold, design: .rounded))
                                    .foregroundStyle(GuitarTheme.ink)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, isTight ? 6 : 7)
                                    .background(GuitarTheme.surface.opacity(0.95), in: Capsule())
                                    .overlay(Capsule().stroke(GuitarTheme.border, lineWidth: 1.2))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(isTight ? 8 : 10)
                }

                // Bottom Vietnamese Step Banner & Tappable Step Chips
                stepInstructionBar(isTight: isTight)
            }
        }
        .onDisappear {
            sequenceTask?.cancel()
            sequenceTask = nil
            fallbackAudio.stop()
        }
        .onChange(of: poses) { _, _ in
            selectedPoseIndex = 0
            resetPoseState()
        }
    }

    private func chordSwitcherPills(isTight: Bool) -> some View {
        HStack(spacing: 4) {
            ForEach(Array(poses.enumerated()), id: \.offset) { idx, item in
                let active = idx == selectedPoseIndex
                Button {
                    selectPose(at: idx)
                } label: {
                    Text(item.chordName ?? "\(idx + 1)")
                        .font(.system(size: isTight ? 10.5 : 12, weight: .bold, design: .rounded))
                        .foregroundStyle(active ? .white : GuitarTheme.ink)
                        .lineLimit(1)
                        .padding(.horizontal, isTight ? 8 : 9)
                        .padding(.vertical, 4)
                        .background(
                            active ? GuitarTheme.teal : GuitarTheme.surface.opacity(0.92),
                            in: Capsule()
                        )
                        .overlay(
                            Capsule()
                                .stroke(active ? GuitarTheme.teal : GuitarTheme.border, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func stepInstructionBar(isTight: Bool) -> some View {
        let banner = stepBannerText ?? currentPose.subtitle
        let highlightColor: Color = if let finger = highlightedFinger {
            FingerColor.fill(for: finger)
        } else {
            GuitarTheme.primary
        }

        return VStack(alignment: .leading, spacing: isTight ? 4 : 6) {
            HStack(spacing: 8) {
                Circle()
                    .fill(highlightColor)
                    .frame(width: 8, height: 8)

                Text(banner)
                    .font(.system(isTight ? .caption2 : .caption, design: .rounded, weight: .bold))
                    .foregroundStyle(GuitarTheme.ink)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 4)

                if !currentPose.steps.isEmpty && !isPlayingSequence && pressedFingers.count < 4 {
                    Button("Hiện đủ ngón") {
                        resetPoseState()
                    }
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(GuitarTheme.teal)
                    .buttonStyle(.plain)
                }
            }

            if !currentPose.steps.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(Array(currentPose.steps.enumerated()), id: \.element.id) { idx, step in
                            let isCurrent = activeStepIndex == idx
                            let isPlaced = pressedFingers.contains(step.finger)
                            let chipColor = FingerColor.fill(for: step.finger)
                            Button {
                                focusStep(at: idx)
                            } label: {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(chipColor)
                                        .frame(width: 7, height: 7)
                                    Text("B\(idx + 1): Ngón \(step.finger) · D\(step.string) P\(step.fret)")
                                        .font(.system(size: 10, weight: .bold, design: .rounded).monospacedDigit())
                                        .foregroundStyle(isCurrent ? .white : GuitarTheme.ink)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    isCurrent ? GuitarTheme.primary : (isPlaced ? chipColor.opacity(0.16) : GuitarTheme.raised),
                                    in: Capsule()
                                )
                                .overlay(
                                    Capsule()
                                        .stroke(isCurrent ? GuitarTheme.primaryDeep : chipColor.opacity(0.55), lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, isTight ? 6 : 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(GuitarTheme.surface, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(GuitarTheme.border, lineWidth: 1.2)
        )
    }

    // MARK: - Playback & Step Sequence

    private func selectPose(at index: Int) {
        sequenceTask?.cancel()
        sequenceTask = nil
        isPlayingSequence = false
        selectedPoseIndex = index
        resetPoseState()
        playFullPoseSound()
    }

    private func resetPoseState() {
        pressedFingers = [1, 2, 3, 4]
        activeStepIndex = nil
        highlightedFinger = nil
        stepBannerText = nil
    }

    private func focusStep(at index: Int) {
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
        stepBannerText = "Bước \(index + 1)/\(steps.count): \(step.instruction)"
        playSingleStepNote(step)
    }

    private func toggleStepSequence() {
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
        stepBannerText = "Chuẩn bị đặt từng ngón lên cần đàn..."

        sequenceTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(280))
            var placed: Set<Int> = []

            for (idx, step) in steps.enumerated() {
                if Task.isCancelled { return }
                placed.insert(step.finger)
                pressedFingers = placed
                activeStepIndex = idx
                highlightedFinger = step.finger
                stepBannerText = "Bước \(idx + 1)/\(steps.count): \(step.instruction)"
                playSingleStepNote(step)
                try? await Task.sleep(for: .milliseconds(820))
            }

            if Task.isCancelled { return }
            highlightedFinger = nil
            activeStepIndex = nil
            let activeRange = activePluckInstruction(for: pose)
            stepBannerText = "Hoàn tất \(steps.count)/\(steps.count)! \(activeRange)"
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
            return "Gảy thử âm thanh"
        }
        let muted = (0..<6).compactMap { pose.stringStates[$0] == .muted ? (6 - $0) : nil }
        if muted.isEmpty {
            return "Quạt từ Dây \(highest) xuống Dây \(lowest)"
        }
        let mutedLabel = muted.map(String.init).joined(separator: ",")
        return "Quạt từ Dây \(highest) xuống Dây \(lowest) (Không gảy Dây \(mutedLabel))"
    }

    private func playSingleStepNote(_ step: FingerPlacementStep) {
        let tuning = Tuning.standard.pitches
        let idx = 6 - step.string
        guard idx >= 0 && idx < tuning.count else { return }
        let midi = tuning[idx] + step.fret
        let samples = PracticeSound.guitar(midi: midi, reference: 440, length: 1.0, instrument: instrument)
        activeAudio.playSamples(samples)
    }

    private func playFullPoseSound() {
        strumGlowToken += 1
        let frets: [Int?] = currentPose.stringStates.map { state in
            switch state {
            case .muted: nil
            case .open: 0
            case .fretted(let fret, _): fret
            }
        }
        let samples = PracticeSound.chord(frets: frets, stroke: "d", length: 1.5, instrument: instrument)
        activeAudio.playSamples(samples)
    }
}

// MARK: - SceneKit True 3D Guitar Neck & Articulated Hand Rig

private struct Hand3DSceneView: UIViewRepresentable {
    let pose: Hand3DPose
    let pressedFingers: Set<Int>
    let highlightedFinger: Int?
    let cameraPreset: Hand3DCameraPreset
    let cameraResetToken: Int
    let strumGlowToken: Int

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        scnView.backgroundColor = UIColor(red: 0xF1 / 255.0, green: 0xEC / 255.0, blue: 0xE1 / 255.0, alpha: 1)
        scnView.antialiasingMode = .multisampling4X
        scnView.allowsCameraControl = true
        scnView.autoenablesDefaultLighting = false

        let scene = SCNScene()
        scene.background.contents = UIColor(red: 0xF1 / 255.0, green: 0xEC / 255.0, blue: 0xE1 / 255.0, alpha: 1)
        scnView.scene = scene

        context.coordinator.buildScene(in: scene, scnView: scnView)
        context.coordinator.apply(
            pose: pose,
            pressedFingers: pressedFingers,
            highlightedFinger: highlightedFinger,
            cameraPreset: cameraPreset,
            cameraResetToken: cameraResetToken,
            strumGlowToken: strumGlowToken,
            animated: false
        )
        return scnView
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        context.coordinator.apply(
            pose: pose,
            pressedFingers: pressedFingers,
            highlightedFinger: highlightedFinger,
            cameraPreset: cameraPreset,
            cameraResetToken: cameraResetToken,
            strumGlowToken: strumGlowToken,
            animated: true
        )
    }

    // MARK: - Coordinator & Rig Builder

    final class Coordinator {
        private let fretPitch: Float = 1.15
        private let stringSpacing: Float = 0.36
        private let maxFrets = 7

        private weak var scnView: SCNView?
        private let cameraNode = SCNNode()
        private var stringNodes: [Int: SCNNode] = [:] // string 1..6
        private var nutBadgeNodes: [Int: SCNNode] = [:] // string 1..6
        private var targetHaloNodes: [Int: SCNNode] = [:] // finger 1..4

        private var fingerRigs: [Int: FingerRig] = [:] // 1..4
        private var thumbRig: ThumbRig?
        private var palmNode = SCNNode()
        private var wristNode = SCNNode()
        private var heelBridgeNode = SCNNode()

        private var lastPose: Hand3DPose?
        private var lastPressed: Set<Int> = []
        private var lastHighlighted: Int?
        private var lastPreset: Hand3DCameraPreset?
        private var lastResetToken = -1
        private var lastStrumToken = 0

        struct FingerRig {
            let finger: Int
            let mcpJoint: SCNNode
            let pipJoint: SCNNode
            let dipJoint: SCNNode
            let tipJoint: SCNNode
            let tipColorRing: SCNNode
            let metaSeg: SCNNode
            let seg1: SCNNode
            let seg2: SCNNode
            let seg3: SCNNode
        }

        struct ThumbRig {
            let cmcJoint: SCNNode
            let mcpJoint: SCNNode
            let tipJoint: SCNNode
            let seg1: SCNNode
            let seg2: SCNNode
        }

        private let skinColor = UIColor(red: 0xF2 / 255.0, green: 0xC6 / 255.0, blue: 0xA0 / 255.0, alpha: 1)
        private let palmShadeColor = UIColor(red: 0xE6 / 255.0, green: 0xB4 / 255.0, blue: 0x8B / 255.0, alpha: 1)
        private let fingerUIColors: [Int: UIColor] = [
            1: UIColor(red: 0x38 / 255.0, green: 0xBD / 255.0, blue: 0xF8 / 255.0, alpha: 1),
            2: UIColor(red: 0x22 / 255.0, green: 0xC5 / 255.0, blue: 0x5E / 255.0, alpha: 1),
            3: UIColor(red: 0xFA / 255.0, green: 0xCC / 255.0, blue: 0x15 / 255.0, alpha: 1),
            4: UIColor(red: 0xFB / 255.0, green: 0x71 / 255.0, blue: 0x85 / 255.0, alpha: 1),
        ]

        func worldPoint(_ p: Point3D) -> SCNVector3 {
            SCNVector3(
                Float(p.x) * fretPitch,
                Float(p.z - 3.5) * stringSpacing,
                Float(p.y)
            )
        }

        func buildScene(in scene: SCNScene, scnView: SCNView) {
            self.scnView = scnView

            setupLights(in: scene)
            setupCamera(in: scene, scnView: scnView)
            buildGuitarNeck(in: scene)
            buildHandRig(in: scene)
        }

        private func setupLights(in scene: SCNScene) {
            let keyLight = SCNNode()
            keyLight.light = SCNLight()
            keyLight.light?.type = .directional
            keyLight.light?.intensity = 950
            keyLight.light?.color = UIColor(red: 1.0, green: 0.98, blue: 0.94, alpha: 1)
            keyLight.position = SCNVector3(2.5, 5.5, 6.5)
            keyLight.look(at: SCNVector3(2.5, 0, 0))
            scene.rootNode.addChildNode(keyLight)

            let fillLight = SCNNode()
            fillLight.light = SCNLight()
            fillLight.light?.type = .omni
            fillLight.light?.intensity = 420
            fillLight.light?.color = UIColor(red: 0.95, green: 0.97, blue: 1.0, alpha: 1)
            fillLight.position = SCNVector3(-2.0, -3.5, 5.0)
            scene.rootNode.addChildNode(fillLight)

            let backLight = SCNNode()
            backLight.light = SCNLight()
            backLight.light?.type = .directional
            backLight.light?.intensity = 520
            backLight.light?.color = UIColor(red: 1.0, green: 0.96, blue: 0.90, alpha: 1)
            backLight.position = SCNVector3(2.5, 2.0, -6.0)
            backLight.look(at: SCNVector3(2.5, 0, 0))
            scene.rootNode.addChildNode(backLight)

            let ambient = SCNNode()
            ambient.light = SCNLight()
            ambient.light?.type = .ambient
            ambient.light?.intensity = 420
            ambient.light?.color = UIColor(red: 0.99, green: 0.97, blue: 0.94, alpha: 1)
            scene.rootNode.addChildNode(ambient)
        }

        private func setupCamera(in scene: SCNScene, scnView: SCNView) {
            let cam = SCNCamera()
            cam.projectionDirection = .horizontal
            cam.fieldOfView = 58
            cam.zNear = 0.1
            cam.zFar = 50
            cameraNode.camera = cam
            scene.rootNode.addChildNode(cameraNode)
            scnView.pointOfView = cameraNode
        }

        private func buildGuitarNeck(in scene: SCNScene) {
            let neckLength = CGFloat(Float(maxFrets + 1) * fretPitch)
            let centerX = Float(maxFrets) * fretPitch * 0.5
            let neckHeight: CGFloat = 2.24

            // 1. Rosewood fingerboard (front face Z = -0.22 .. 0.0)
            let boardGeo = SCNBox(width: neckLength, height: neckHeight, length: 0.22, chamferRadius: 0.03)
            let boardMat = SCNMaterial()
            boardMat.diffuse.contents = UIColor(red: 0x3B / 255.0, green: 0x25 / 255.0, blue: 0x1C / 255.0, alpha: 1)
            boardMat.roughness.contents = 0.65
            boardMat.lightingModel = .physicallyBased
            boardGeo.materials = [boardMat]
            let boardNode = SCNNode(geometry: boardGeo)
            boardNode.position = SCNVector3(centerX - 0.15, 0, -0.11)
            scene.rootNode.addChildNode(boardNode)

            // 2. Curved warm Maple neck back underneath (Z = -0.22 .. -0.66)
            let backProfile = SCNBox(width: neckLength, height: neckHeight * 0.90, length: 0.44, chamferRadius: 0.22)
            let mapleMat = SCNMaterial()
            mapleMat.diffuse.contents = UIColor(red: 0xD4 / 255.0, green: 0xA3 / 255.0, blue: 0x73 / 255.0, alpha: 1)
            mapleMat.roughness.contents = 0.55
            mapleMat.lightingModel = .physicallyBased
            backProfile.materials = [mapleMat]
            let backNode = SCNNode(geometry: backProfile)
            backNode.position = SCNVector3(centerX - 0.15, 0, -0.34)
            scene.rootNode.addChildNode(backNode)

            // Top maple binding strip (shows crisp side edge + fret numbers in Player POV)
            let bindingGeo = SCNBox(width: neckLength, height: 0.06, length: 0.23, chamferRadius: 0.015)
            bindingGeo.materials = [mapleMat]
            let topBinding = SCNNode(geometry: bindingGeo)
            topBinding.position = SCNVector3(centerX - 0.15, Float(neckHeight * 0.5), -0.115)
            scene.rootNode.addChildNode(topBinding)

            // 3. Ivory Nut at X = 0
            let nutGeo = SCNBox(width: 0.12, height: neckHeight + 0.02, length: 0.12, chamferRadius: 0.02)
            let nutMat = SCNMaterial()
            nutMat.diffuse.contents = UIColor(red: 0xFB / 255.0, green: 0xF7 / 255.0, blue: 0xEE / 255.0, alpha: 1)
            nutMat.roughness.contents = 0.4
            nutGeo.materials = [nutMat]
            let nutNode = SCNNode(geometry: nutGeo)
            nutNode.position = SCNVector3(-0.04, 0, 0.02)
            scene.rootNode.addChildNode(nutNode)

            // Subtle headstock extension left of nut so Player POV looks naturally anchored
            let headGeo = SCNBox(width: 1.0, height: neckHeight * 1.08, length: 0.20, chamferRadius: 0.05)
            let headMat = SCNMaterial()
            headMat.diffuse.contents = UIColor(red: 0x4A / 255.0, green: 0x2B / 255.0, blue: 0x1E / 255.0, alpha: 1)
            headMat.roughness.contents = 0.5
            headGeo.materials = [headMat]
            let headNode = SCNNode(geometry: headGeo)
            headNode.position = SCNVector3(-0.62, 0, -0.15)
            scene.rootNode.addChildNode(headNode)

            // 4. Metallic Fret Wires 1..7 + Pearl Inlays + Side Fret Numbers
            let wireMat = SCNMaterial()
            wireMat.diffuse.contents = UIColor(red: 0xD8 / 255.0, green: 0xDC / 255.0, blue: 0xE5 / 255.0, alpha: 1)
            wireMat.metalness.contents = 0.85
            wireMat.roughness.contents = 0.25
            wireMat.lightingModel = .physicallyBased

            let pearlMat = SCNMaterial()
            pearlMat.diffuse.contents = UIColor(red: 0xF4 / 255.0, green: 0xEE / 255.0, blue: 0xDF / 255.0, alpha: 1)
            pearlMat.roughness.contents = 0.25

            for fret in 1...maxFrets {
                let fx = Float(fret) * fretPitch
                let wireGeo = SCNCylinder(radius: 0.022, height: neckHeight)
                wireGeo.materials = [wireMat]
                let wireNode = SCNNode(geometry: wireGeo)
                wireNode.position = SCNVector3(fx, 0, 0.015)
                scene.rootNode.addChildNode(wireNode)

                // Pearl fret inlay dots at 3, 5, 7
                if [3, 5, 7].contains(fret) {
                    let dotGeo = SCNCylinder(radius: 0.085, height: 0.014)
                    dotGeo.materials = [pearlMat]
                    let dotNode = SCNNode(geometry: dotGeo)
                    dotNode.eulerAngles.x = .pi / 2
                    dotNode.position = SCNVector3((Float(fret) - 0.5) * fretPitch, 0, 0.005)
                    scene.rootNode.addChildNode(dotNode)
                }

                // Side fret marker dot along top edge for frets 1, 3, 5, 7
                if [1, 3, 5, 7].contains(fret) {
                    let markerGeo = SCNSphere(radius: 0.032)
                    markerGeo.materials = [pearlMat]
                    let marker = SCNNode(geometry: markerGeo)
                    marker.position = SCNVector3((Float(fret) - 0.5) * fretPitch, Float(neckHeight * 0.5 + 0.03), -0.09)
                    scene.rootNode.addChildNode(marker)
                }
            }

            // 5. 6 Cylindrical 3D Strings (String 6 top +Y -> String 1 bottom -Y)
            let stringRadii: [Int: CGFloat] = [6: 0.034, 5: 0.029, 4: 0.024, 3: 0.019, 2: 0.015, 1: 0.012]
            for string in 1...6 {
                let isBass = string >= 4
                let strMat = SCNMaterial()
                strMat.diffuse.contents = isBass
                    ? UIColor(red: 0xD8 / 255.0, green: 0x9C / 255.0, blue: 0x4E / 255.0, alpha: 1)
                    : UIColor(red: 0xEC / 255.0, green: 0xEF / 255.0, blue: 0xF5 / 255.0, alpha: 1)
                strMat.metalness.contents = 0.78
                strMat.roughness.contents = isBass ? 0.35 : 0.2
                strMat.lightingModel = .physicallyBased

                let strGeo = SCNCylinder(radius: stringRadii[string] ?? 0.02, height: neckLength + 0.5)
                strGeo.materials = [strMat]
                let strNode = SCNNode(geometry: strGeo)
                strNode.eulerAngles.z = .pi / 2
                let sy = Float(Double(string) - 3.5) * stringSpacing
                strNode.position = SCNVector3(centerX - 0.25, sy, 0.06)
                scene.rootNode.addChildNode(strNode)
                stringNodes[string] = strNode

                // Open/Muted indicator dot just left of the nut
                let badgeGeo = SCNSphere(radius: 0.062)
                let badgeMat = SCNMaterial()
                badgeMat.diffuse.contents = UIColor.clear
                badgeGeo.materials = [badgeMat]
                let badgeNode = SCNNode(geometry: badgeGeo)
                badgeNode.position = SCNVector3(-0.22, sy, 0.08)
                scene.rootNode.addChildNode(badgeNode)
                nutBadgeNodes[string] = badgeNode
            }

            // 6. Glowing Target Halos for Fingers 1..4
            for finger in 1...4 {
                let ringGeo = SCNTorus(ringRadius: 0.145, pipeRadius: 0.026)
                let ringMat = SCNMaterial()
                let color = fingerUIColors[finger] ?? .systemBlue
                ringMat.diffuse.contents = color
                ringMat.emission.contents = color.withAlphaComponent(0.65)
                ringGeo.materials = [ringMat]
                let ringNode = SCNNode(geometry: ringGeo)
                ringNode.eulerAngles.x = .pi / 2
                ringNode.isHidden = true
                scene.rootNode.addChildNode(ringNode)
                targetHaloNodes[finger] = ringNode
            }
        }

        private func buildHandRig(in scene: SCNScene) {
            let skinMat = SCNMaterial()
            skinMat.diffuse.contents = skinColor
            skinMat.roughness.contents = 0.62
            skinMat.lightingModel = .physicallyBased

            let palmMat = SCNMaterial()
            palmMat.diffuse.contents = palmShadeColor
            palmMat.roughness.contents = 0.68
            palmMat.lightingModel = .physicallyBased

            // Palm body (positioned smoothly below MCP knuckles)
            let palmGeo = SCNBox(width: 2.35, height: 1.35, length: 0.48, chamferRadius: 0.24)
            palmGeo.materials = [palmMat]
            palmNode = SCNNode(geometry: palmGeo)
            scene.rootNode.addChildNode(palmNode)

            // Heel bridge connecting thumb base smoothly into palm
            let heelGeo = SCNSphere(radius: 0.42)
            heelGeo.materials = [palmMat]
            heelBridgeNode = SCNNode(geometry: heelGeo)
            scene.rootNode.addChildNode(heelBridgeNode)

            // Wrist + Forearm stub extending down below palm
            let wristGeo = SCNCylinder(radius: 0.56, height: 1.95)
            wristGeo.materials = [palmMat]
            wristNode = SCNNode(geometry: wristGeo)
            scene.rootNode.addChildNode(wristNode)

            // 4 Articulated 3-Joint Fingers
            let fingerRadii: [Int: (base: CGFloat, mid: CGFloat, tip: CGFloat)] = [
                1: (0.145, 0.130, 0.115),
                2: (0.150, 0.132, 0.118),
                3: (0.142, 0.125, 0.112),
                4: (0.125, 0.112, 0.098),
            ]

            for finger in 1...4 {
                let rad = fingerRadii[finger] ?? (0.14, 0.125, 0.11)
                let mcp = makeJointSphere(radius: rad.base * 1.02, material: skinMat)
                let pip = makeJointSphere(radius: rad.mid * 1.02, material: skinMat)
                let dip = makeJointSphere(radius: rad.tip * 1.02, material: skinMat)
                let tip = makeJointSphere(radius: rad.tip * 1.08, material: skinMat)

                // Color-coded 3D fingernail/tip ring matching GuitarTheme.fingerColors
                let ringMat = SCNMaterial()
                let uiColor = fingerUIColors[finger] ?? .systemBlue
                ringMat.diffuse.contents = uiColor
                ringMat.emission.contents = uiColor.withAlphaComponent(0.35)
                ringMat.roughness.contents = 0.3
                let capGeo = SCNTorus(ringRadius: rad.tip * 0.96, pipeRadius: 0.028)
                capGeo.materials = [ringMat]
                let capNode = SCNNode(geometry: capGeo)
                tip.addChildNode(capNode)

                let metaSeg = makeSegmentNode(radius: rad.base * 1.12, material: palmMat)
                let seg1 = makeSegmentNode(radius: rad.base, material: skinMat)
                let seg2 = makeSegmentNode(radius: rad.mid, material: skinMat)
                let seg3 = makeSegmentNode(radius: rad.tip, material: skinMat)

                for n in [mcp, pip, dip, tip, metaSeg, seg1, seg2, seg3] {
                    scene.rootNode.addChildNode(n)
                }

                fingerRigs[finger] = FingerRig(
                    finger: finger,
                    mcpJoint: mcp,
                    pipJoint: pip,
                    dipJoint: dip,
                    tipJoint: tip,
                    tipColorRing: capNode,
                    metaSeg: metaSeg,
                    seg1: seg1,
                    seg2: seg2,
                    seg3: seg3
                )
            }

            // Articulated Thumb (CMC -> MCP -> Tip behind maple neck)
            let tCmc = makeJointSphere(radius: 0.21, material: palmMat)
            let tMcp = makeJointSphere(radius: 0.175, material: skinMat)
            let tTip = makeJointSphere(radius: 0.165, material: skinMat)
            let tSeg1 = makeSegmentNode(radius: 0.185, material: palmMat)
            let tSeg2 = makeSegmentNode(radius: 0.165, material: skinMat)
            for n in [tCmc, tMcp, tTip, tSeg1, tSeg2] {
                scene.rootNode.addChildNode(n)
            }
            thumbRig = ThumbRig(cmcJoint: tCmc, mcpJoint: tMcp, tipJoint: tTip, seg1: tSeg1, seg2: tSeg2)
        }

        private func makeJointSphere(radius: CGFloat, material: SCNMaterial) -> SCNNode {
            let sphere = SCNSphere(radius: radius)
            sphere.materials = [material]
            return SCNNode(geometry: sphere)
        }

        private func makeSegmentNode(radius: CGFloat, material: SCNMaterial) -> SCNNode {
            let cyl = SCNCylinder(radius: radius, height: 1.0)
            cyl.materials = [material]
            return SCNNode(geometry: cyl)
        }

        func apply(
            pose: Hand3DPose,
            pressedFingers: Set<Int>,
            highlightedFinger: Int?,
            cameraPreset: Hand3DCameraPreset,
            cameraResetToken: Int,
            strumGlowToken: Int,
            animated: Bool
        ) {
            let poseChanged = lastPose != pose
            let pressedChanged = lastPressed != pressedFingers
            let highlightChanged = lastHighlighted != highlightedFinger
            let cameraChanged = lastPreset != cameraPreset || lastResetToken != cameraResetToken || poseChanged
            let strumChanged = lastStrumToken != strumGlowToken

            lastPose = pose
            lastPressed = pressedFingers
            lastHighlighted = highlightedFinger
            lastPreset = cameraPreset
            lastResetToken = cameraResetToken
            lastStrumToken = strumGlowToken

            if poseChanged || pressedChanged || highlightChanged {
                SCNTransaction.begin()
                SCNTransaction.animationDuration = animated ? 0.38 : 0.0
                SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

                updateNutIndicators(for: pose)
                updateFingers(for: pose, pressedFingers: pressedFingers, highlightedFinger: highlightedFinger)
                updatePalmAndThumb(for: pose, pressedFingers: pressedFingers)

                SCNTransaction.commit()
            }

            if cameraChanged {
                updateCamera(for: pose, preset: cameraPreset, animated: animated)
            }

            if strumChanged {
                triggerStrumGlow(for: pose)
            }
        }

        private func updateNutIndicators(for pose: Hand3DPose) {
            for index in 0..<6 {
                let string = 6 - index
                guard let node = nutBadgeNodes[string],
                      let mat = node.geometry?.firstMaterial else { continue }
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

        private func updateFingers(for pose: Hand3DPose, pressedFingers: Set<Int>, highlightedFinger: Int?) {
            for finger in 1...4 {
                guard let rig = fingerRigs[finger],
                      let chain = pose.jointChain(for: finger, pressedFingers: pressedFingers) else { continue }

                let pMcp = worldPoint(chain.mcp)
                let pPip = worldPoint(chain.pip)
                let pDip = worldPoint(chain.dip)
                let pTip = worldPoint(chain.tip)

                rig.mcpJoint.position = pMcp
                rig.pipJoint.position = pPip
                rig.dipJoint.position = pDip
                rig.tipJoint.position = pTip

                alignSegment(rig.seg1, from: pMcp, to: pPip)
                alignSegment(rig.seg2, from: pPip, to: pDip)
                alignSegment(rig.seg3, from: pDip, to: pTip)

                let isHighlighted = highlightedFinger == finger
                let ringMat = rig.tipColorRing.geometry?.firstMaterial
                let baseColor = fingerUIColors[finger] ?? .systemBlue
                ringMat?.diffuse.contents = chain.isActive ? baseColor : baseColor.withAlphaComponent(0.35)
                ringMat?.emission.contents = baseColor.withAlphaComponent(isHighlighted ? 0.95 : (chain.isActive ? 0.38 : 0.05))
                rig.tipColorRing.scale = isHighlighted ? SCNVector3(1.25, 1.25, 1.25) : SCNVector3(1, 1, 1)

                if let halo = targetHaloNodes[finger] {
                    if chain.isActive, let ts = chain.targetString, let tf = chain.targetFret {
                        halo.isHidden = false
                        let targetWorld = worldPoint(Point3D(x: Double(tf) - 0.30, y: 0.06, z: Double(ts)))
                        halo.position = targetWorld
                        let isPressed = pressedFingers.contains(finger)
                        halo.scale = isHighlighted
                            ? SCNVector3(1.22, 1.22, 1.22)
                            : (isPressed ? SCNVector3(1.0, 1.0, 1.0) : SCNVector3(0.86, 0.86, 0.86))
                    } else {
                        halo.isHidden = true
                    }
                }
            }
        }

        private func updatePalmAndThumb(for pose: Hand3DPose, pressedFingers: Set<Int>) {
            let mcpXs: [Float] = (1...4).compactMap { finger in
                guard let chain = pose.jointChain(for: finger, pressedFingers: pressedFingers) else { return nil }
                return worldPoint(chain.mcp).x
            }
            let meanMcpX = mcpXs.isEmpty
                ? Float(max(0.4, pose.thumbNormalizedFret - 0.30)) * fretPitch
                : mcpXs.reduce(0, +) / Float(mcpXs.count)

            let palmCenter = SCNVector3(meanMcpX, -2.02, -0.05)
            palmNode.position = palmCenter
            palmNode.eulerAngles = SCNVector3(0.24, 0.0, -0.03)

            // Bridge each finger's MCP knuckle seamlessly into the palm body
            for finger in 1...4 {
                guard let rig = fingerRigs[finger],
                      let chain = pose.jointChain(for: finger, pressedFingers: pressedFingers) else { continue }
                let pMcp = worldPoint(chain.mcp)
                let palmTargetX = meanMcpX + Float(finger - 2) * 0.42 - 0.18
                let palmAttach = SCNVector3(palmTargetX, -1.85, -0.05)
                alignSegment(rig.metaSeg, from: palmAttach, to: pMcp)
            }

            heelBridgeNode.position = SCNVector3(meanMcpX - 0.68, -1.42, -0.20)

            wristNode.position = SCNVector3(meanMcpX - 0.25, -3.28, -0.22)
            wristNode.eulerAngles = SCNVector3(0.20, 0.0, 0.10)

            if let thumb = thumbRig {
                let tx = Float(pose.thumbNormalizedFret - 0.30) * fretPitch
                let tz = Float(pose.thumbVerticalOffset) - 0.10
                let isLowBarre = pose.thumbVerticalOffset < -0.65
                let tipY: Float = isLowBarre ? 0.05 : 0.42

                let pCmc = SCNVector3(meanMcpX - 0.80, -1.36, -0.24)
                let pMcp = SCNVector3(tx - 0.30, -0.28, tz - 0.18)
                let pTip = SCNVector3(tx, tipY, tz)

                thumb.cmcJoint.position = pCmc
                thumb.mcpJoint.position = pMcp
                thumb.tipJoint.position = pTip
                alignSegment(thumb.seg1, from: pCmc, to: pMcp)
                alignSegment(thumb.seg2, from: pMcp, to: pTip)
            }
        }

        private func updateCamera(for pose: Hand3DPose, preset: Hand3DCameraPreset, animated: Bool) {
            let pressedFrets = pose.steps.map(\.fret)
            let minFret = pressedFrets.min() ?? pose.focusFretRange.lowerBound
            let maxFret = pressedFrets.max() ?? pose.focusFretRange.upperBound
            let frameStartX: Double = minFret <= 3 ? -0.35 : Double(minFret - 1) - 0.15
            let frameEndX: Double = Double(max(minFret + 2, maxFret + 1)) + 0.35
            let centerX = Float((frameStartX + frameEndX) * 0.5) * fretPitch

            let camPos: SCNVector3
            let lookTarget: SCNVector3
            switch preset {
            case .playerPOV:
                // Looking down over the 6th-string top edge, framing Ivory Nut + Frets 1..4 + all 4 fingers cleanly
                camPos = SCNVector3(centerX - 0.15, 3.35, 4.55)
                lookTarget = SCNVector3(centerX, -0.35, 0.0)
            case .side3D:
                // 3/4 headstock-side perspective highlighting arched fingertips & thumb behind the maple neck
                camPos = SCNVector3(Float(frameStartX) * fretPitch - 2.30, 1.80, 4.50)
                lookTarget = SCNVector3(centerX, -0.25, -0.15)
            case .front:
                // Clean front-on view matching chord diagrams
                camPos = SCNVector3(centerX, -0.22, 5.75)
                lookTarget = SCNVector3(centerX, -0.35, 0.0)
            }

            SCNTransaction.begin()
            SCNTransaction.animationDuration = animated ? 0.45 : 0.0
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            cameraNode.position = camPos
            cameraNode.look(at: lookTarget, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
            SCNTransaction.commit()
        }

        private func triggerStrumGlow(for pose: Hand3DPose) {
            let activeStrings = (0..<6).compactMap { idx -> Int? in
                pose.stringStates[idx] == .muted ? nil : (6 - idx)
            }
            for (step, string) in activeStrings.enumerated() {
                guard let node = stringNodes[string],
                      let mat = node.geometry?.firstMaterial else { continue }
                let delay = Double(step) * 0.045
                DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                    SCNTransaction.begin()
                    SCNTransaction.animationDuration = 0.08
                    mat.emission.contents = UIColor(red: 0xFA / 255.0, green: 0xCC / 255.0, blue: 0x15 / 255.0, alpha: 0.9)
                    SCNTransaction.completionBlock = {
                        SCNTransaction.begin()
                        SCNTransaction.animationDuration = 0.45
                        mat.emission.contents = UIColor.black
                        SCNTransaction.commit()
                    }
                    SCNTransaction.commit()
                }
            }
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

            // Default SCNCylinder axis is (0, 1, 0); rotate to normalized direction vector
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
