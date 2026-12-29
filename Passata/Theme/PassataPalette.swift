import SwiftUI

struct PhaseColours {
    let background: Color
    let glow: Color
    let onBlack: Color
}

enum PassataPalette {
    static let background = Color("PassataBackground")
    static let durationValidationText = Color.white

    static func accent(for phase: Phase) -> Color {
        switch phase {
        case .focus: Color("PassataFocus")
        case .shortBreak: Color("PassataShortBreak")
        case .longBreak: Color("PassataLongBreak")
        }
    }

    static func colours(for phase: Phase) -> PhaseColours {
        let assetName = colourAssetName(for: phase)
        return PhaseColours(
            background: Color("\(assetName)Base"),
            glow: Color("\(assetName)Glow"),
            onBlack: Color("\(assetName)OnBlack")
        )
    }

    static func backgroundAssetName(for phase: Phase) -> String {
        "\(colourAssetName(for: phase))Base"
    }

    private static func colourAssetName(for phase: Phase) -> String {
        switch phase {
        case .focus: "TomatoPuree"
        case .shortBreak: "LushMeadow"
        case .longBreak: "ClassicBlue"
        }
    }
}
