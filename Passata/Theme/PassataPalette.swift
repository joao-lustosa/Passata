import SwiftUI

struct PhaseColours {
    let background: Color
    let glow: Color
    let onBlack: Color
}

enum PassataPalette {
    static let background = Color("PassataBackground")
    static let surface = Color("PassataSurface")
    static let track = Color("PassataTrack")
    static let ink = Color("PassataInk")
    static let ink2 = Color("PassataInk2")
    static let onAccent = Color("PassataOnAccent")

    static func accent(for phase: Phase) -> Color {
        switch phase {
        case .focus: Color("PassataFocus")
        case .shortBreak: Color("PassataShortBreak")
        case .longBreak: Color("PassataLongBreak")
        }
    }

    static func accentDeep(for phase: Phase) -> Color {
        switch phase {
        case .focus: Color("PassataFocusDeep")
        case .shortBreak: Color("PassataShortBreakDeep")
        case .longBreak: Color("PassataLongBreakDeep")
        }
    }

    static func colours(for phase: Phase) -> PhaseColours {
        let family = colourFamily(for: phase)
        return PhaseColours(
            background: Color("\(family.assetName)Base"),
            glow: Color("\(family.assetName)Glow"),
            onBlack: Color("\(family.assetName)OnBlack")
        )
    }

    static func backgroundAssetName(for phase: Phase) -> String {
        "\(colourFamily(for: phase).assetName)Base"
    }

    private static func colourFamily(for phase: Phase) -> ColourFamily {
        switch phase {
        case .focus: .tomatoPuree
        case .shortBreak: .lushMeadow
        case .longBreak: .classicBlue
        }
    }
}

private enum ColourFamily {
    case tomatoPuree
    case lushMeadow
    case classicBlue

    var assetName: String {
        switch self {
        case .tomatoPuree: "TomatoPuree"
        case .lushMeadow: "LushMeadow"
        case .classicBlue: "ClassicBlue"
        }
    }
}
