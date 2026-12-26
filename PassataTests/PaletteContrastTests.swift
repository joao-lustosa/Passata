import SwiftUI
import Testing
@testable import Passata

@Test
@MainActor
func livingPaletteMeetsContrastAcrossThemesAndPhases() {
    func luminance(_ color: Color, scheme: ColorScheme) -> Double {
        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let resolved = color.resolve(in: environment)
        #expect(resolved.opacity == 1)
        return 0.2126 * Double(resolved.linearRed)
            + 0.7152 * Double(resolved.linearGreen)
            + 0.0722 * Double(resolved.linearBlue)
    }

    func contrast(_ foreground: Color, on background: Color, scheme: ColorScheme) -> Double {
        let first = luminance(foreground, scheme: scheme)
        let second = luminance(background, scheme: scheme)
        return (max(first, second) + 0.05) / (min(first, second) + 0.05)
    }

    for scheme in [ColorScheme.light, .dark] {
        for theme in ColourTheme.allCases {
            for phase in [Phase.focus, .shortBreak, .longBreak] {
                let colours = PassataPalette.colours(for: phase, theme: theme)
                #expect(contrast(.white, on: colours.background, scheme: scheme) >= 4.5)
                #expect(contrast(.white, on: colours.glow, scheme: scheme) >= 4.5)
                #expect(contrast(colours.onBlack, on: .black, scheme: scheme) >= 4.5)
            }
        }
    }
}
