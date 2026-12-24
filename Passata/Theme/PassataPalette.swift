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
}
