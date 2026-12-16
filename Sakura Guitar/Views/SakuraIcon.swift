import SwiftUI

enum SakuraIconName: String, CaseIterable, Sendable {
    case learn = "learn"
    case songs = "songs"
    case tuner = "tuner"
    case studio = "studio"
    case settings = "settings"
    case back = "back"
    case close = "close"
    case flame = "flame"
    case star = "star"
    case starFilled = "star_filled"
    case heart = "heart"
    case heartFilled = "heart_filled"
    case trophy = "trophy"
    case crown = "crown"
    case check = "check"
    case lock = "lock"
    case hand3d = "hand_3d"
    case cameraPhoto = "camera_photo"
    case capo = "capo"
    case anchorPin = "anchor_pin"
    case guitar = "guitar"
    case chordGrid = "chord_grid"
    case tabStaff = "tab_staff"
    case scanTab = "scan_tab"
    case metronome = "metronome"
    case ear = "ear"
    case rotateCw = "rotate_cw"
    case rotateCcw = "rotate_ccw"
    case speed = "speed"
    case mic = "mic"
    case micOff = "mic_off"
    case speaker = "speaker"
    case play = "play"
    case pause = "pause"
    case refresh = "refresh"
    case quiz = "quiz"
    case theory = "theory"
    case eyePov = "eye_pov"
    case cubeAngle = "cube_angle"
    case archTunnel = "arch_tunnel"
    case targetFront = "target_front"
    case paletteBand = "palette_band"
    case calendarPlan = "calendar_plan"
    case sparkles = "sparkles"

    var assetName: String { "sakura_ic_\(rawValue)" }
}

struct SakuraIcon: View {
    let name: SakuraIconName
    var size: CGFloat = 18
    var color: Color? = nil

    init(_ name: SakuraIconName, size: CGFloat = 18, color: Color? = nil) {
        self.name = name
        self.size = size
        self.color = color
    }

    init(name: SakuraIconName, size: CGFloat = 18, color: Color? = nil) {
        self.name = name
        self.size = size
        self.color = color
    }

    var body: some View {
        Group {
            if let color {
                baseImage.foregroundStyle(color)
            } else {
                baseImage
            }
        }
    }

    private var baseImage: some View {
        Image(name.assetName)
            .renderingMode(.template)
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
    }
}
