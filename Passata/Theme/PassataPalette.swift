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
    static let activityBackground = Color("PassataActivityBackground")
    static let activityTrack = Color("PassataActivityTrack")

    static func accent(for phase: Phase) -> Color {
        switch phase {
        case .focus: Color("PassataFocus")
        case .shortBreak: Color("PassataShortBreak")
        case .longBreak: Color("PassataLongBreak")
        }
    }

    static func accent(for phase: Phase, theme: ColourTheme) -> Color {
        theme == .tomato ? accent(for: phase) : colours(for: phase, theme: theme).onBlack
    }

    static func accentDeep(for phase: Phase) -> Color {
        switch phase {
        case .focus: Color("PassataFocusDeep")
        case .shortBreak: Color("PassataShortBreakDeep")
        case .longBreak: Color("PassataLongBreakDeep")
        }
    }

    static func colours(for phase: Phase, theme: ColourTheme) -> PhaseColours {
        let family = colourFamily(for: phase, theme: theme)
        return PhaseColours(
            background: Color("\(family.assetName)Base"),
            glow: Color("\(family.assetName)Glow"),
            onBlack: Color("\(family.assetName)OnBlack")
        )
    }

    private static func colourFamily(for phase: Phase, theme: ColourTheme) -> ColourFamily {
        switch (theme, phase) {
        case (.tomato, .focus): .tomatoPuree
        case (.tomato, .shortBreak): .lushMeadow
        case (.dusk, .shortBreak), (.ocean, .shortBreak): .forest
        case (.tomato, .longBreak), (.dusk, .longBreak), (.ocean, .focus): .classicBlue
        case (.dusk, .focus): .violet
        case (.ocean, .longBreak): .violet
        }
    }
}

private enum ColourFamily {
    case tomatoPuree
    case lushMeadow
    case classicBlue
    case violet
    case forest

    var assetName: String {
        switch self {
        case .tomatoPuree: "TomatoPuree"
        case .lushMeadow: "LushMeadow"
        case .classicBlue: "ClassicBlue"
        case .violet: "Violet"
        case .forest: "Forest"
        }
    }
}
