import SwiftUI
import Testing
@testable import Passata

@Test(arguments: [ColorScheme.light, .dark])
@MainActor
func legacyPaletteKeepsContrastForUnmigratedScreens(scheme: ColorScheme) {
    for background in [PassataPalette.background, PassataPalette.surface] {
        #expect(contrast(PassataPalette.ink, on: background, scheme: scheme) >= 4.5)
        #expect(contrast(PassataPalette.ink2, on: background, scheme: scheme) >= 4.5)
        #expect(contrast(PassataPalette.accent(for: .focus), on: background, scheme: scheme) >= 4.5)
    }
    for phase in [Phase.focus, .shortBreak, .longBreak] {
        let accent = PassataPalette.accent(for: phase)
        #expect(contrast(accent, on: PassataPalette.background, scheme: scheme) >= 4.5)
        #expect(contrast(PassataPalette.onAccent, on: accent, scheme: scheme) >= 4.5)
        #expect(contrast(.white, on: PassataPalette.accentDeep(for: phase), scheme: scheme) >= 4.5)
    }
}

@Test
@MainActor
func livingTextAndControlColoursMeetContrastOnCompositedGlows() {
    for scheme in [ColorScheme.light, .dark] {
        for theme in ColourTheme.allCases {
            for phase in [Phase.focus, .shortBreak, .longBreak] {
                let colours = PassataPalette.colours(for: phase, theme: theme)
                #expect(contrast(.white, on: colours.background, scheme: scheme) >= 4.5)
                #expect(contrast(.white, on: composited(colours.glow, alpha: 0.85, over: colours.background, scheme: scheme), scheme: scheme) >= 4.5)
                #expect(contrast(.white, on: composited(colours.glow, alpha: 0.9, over: colours.background, scheme: scheme), scheme: scheme) >= 4.5)
                #expect(contrast(colours.onBlack, on: .black, scheme: scheme) >= 4.5)
                #expect(contrast(colours.background, on: .white, scheme: scheme) >= 3)

                let opaqueTrack = RingTrackColor.resolve(
                    background: colours.background,
                    scheme: scheme,
                    reduceTransparency: true
                )
                #expect(opaqueTrack.resolve(in: environment(for: scheme)).opacity == 1)
                #expect(contrast(opaqueTrack, on: colours.background, scheme: scheme) >= 1.25)
            }
        }
    }
}

@MainActor
private func environment(for scheme: ColorScheme) -> EnvironmentValues {
    var values = EnvironmentValues()
    values.colorScheme = scheme
    return values
}

@MainActor
private func contrast(_ foreground: Color, on background: Color, scheme: ColorScheme) -> Double {
    let first = luminance(foreground, scheme: scheme)
    let second = luminance(background, scheme: scheme)
    return (max(first, second) + 0.05) / (min(first, second) + 0.05)
}

@MainActor
private func luminance(_ color: Color, scheme: ColorScheme) -> Double {
    let resolved = color.resolve(in: environment(for: scheme))
    #expect(resolved.opacity == 1)
    return 0.2126 * Double(resolved.linearRed)
        + 0.7152 * Double(resolved.linearGreen)
        + 0.0722 * Double(resolved.linearBlue)
}

@MainActor
private func composited(_ foreground: Color, alpha: Double, over background: Color, scheme: ColorScheme) -> Color {
    let values = environment(for: scheme)
    let foregroundColor = foreground.resolve(in: values)
    let backgroundColor = background.resolve(in: values)
    let inverseAlpha = 1 - alpha
    return Color(
        .sRGBLinear,
        red: Double(foregroundColor.linearRed) * alpha + Double(backgroundColor.linearRed) * inverseAlpha,
        green: Double(foregroundColor.linearGreen) * alpha + Double(backgroundColor.linearGreen) * inverseAlpha,
        blue: Double(foregroundColor.linearBlue) * alpha + Double(backgroundColor.linearBlue) * inverseAlpha,
        opacity: 1
    )
}

@Test
@MainActor
func whitePrimaryControlIconMeetsContrastOnClearGlass() {
    for scheme in [ColorScheme.light, .dark] {
        for theme in ColourTheme.allCases {
            for phase in [Phase.focus, .shortBreak, .longBreak] {
                let phaseColour = PassataPalette.colours(for: phase, theme: theme).background
                let clearGlass = composited(.white, alpha: 0.16, over: phaseColour, scheme: scheme)
                #expect(contrast(.white, on: clearGlass, scheme: scheme) >= 3)
            }
        }
    }
}

@Test
@MainActor
func whiteMenuBarContentMeetsContrastOnTheTomatoLivingBackground() {
    for scheme in [ColorScheme.light, .dark] {
        let colours = PassataPalette.colours(for: .focus, theme: .tomato)
        #expect(contrast(.white, on: colours.background, scheme: scheme) >= 4.5)
        #expect(contrast(.white, on: composited(colours.glow, alpha: 0.9, over: colours.background, scheme: scheme), scheme: scheme) >= 4.5)
    }
}
