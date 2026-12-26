import SwiftUI
import Testing
@testable import Passata

@Test(arguments: [ColorScheme.light, .dark])
@MainActor
func timerTextMeetsMinimumContrast(scheme: ColorScheme) {
    var environment = EnvironmentValues()
    environment.colorScheme = scheme

    func luminance(_ color: Color) -> Double {
        let resolved = color.resolve(in: environment)
        #expect(resolved.opacity == 1)
        return 0.2126 * Double(resolved.linearRed)
            + 0.7152 * Double(resolved.linearGreen)
            + 0.0722 * Double(resolved.linearBlue)
    }

    func checkContrast(_ foreground: Color, on background: Color) {
        let first = luminance(foreground)
        let second = luminance(background)
        let contrast = (max(first, second) + 0.05) / (min(first, second) + 0.05)
        #expect(contrast >= 4.5, "\(foreground) on \(background) in \(scheme)")
    }

    for background in [PassataPalette.background, PassataPalette.surface] {
        checkContrast(PassataPalette.ink, on: background)
        checkContrast(PassataPalette.ink2, on: background)
        checkContrast(PassataPalette.accent(for: .focus), on: background)
    }
    for phase in [Phase.focus, .shortBreak, .longBreak] {
        let accent = PassataPalette.accent(for: phase)
        checkContrast(accent, on: PassataPalette.background)
        checkContrast(PassataPalette.onAccent, on: accent)
        checkContrast(.white, on: PassataPalette.accentDeep(for: phase))
    }
}
