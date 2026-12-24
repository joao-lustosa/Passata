import SwiftUI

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

    static func accentDeep(for phase: Phase) -> Color {
        switch phase {
        case .focus: Color("PassataFocusDeep")
        case .shortBreak: Color("PassataShortBreakDeep")
        case .longBreak: Color("PassataLongBreakDeep")
        }
    }

    static func settingsGroupBackground(colorScheme: ColorScheme, reduceTransparency: Bool) -> Color {
        switch (colorScheme, reduceTransparency) {
        case (.dark, _): Color("PassataGroupElevated")
        case (.light, true): Color("PassataBackground")
        case (.light, false): Color("PassataGroupNonRT")
        @unknown default: Color("PassataGroupNonRT")
        }
    }

    /// The caller uses this only when Reduce Transparency is enabled.
    static func overlayCardRTBackground() -> Color {
        Color("PassataOverlayCardRT")
    }

    /// The caller uses this only when Reduce Transparency is enabled.
    static func sheetRTBackground() -> Color {
        Color("PassataSheetRT")
    }
}
