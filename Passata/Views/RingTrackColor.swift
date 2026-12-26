import SwiftUI

enum RingTrackColor {
    private static let opaqueTrackBlackMix = 0.5

    static func resolve(background: Color, scheme: ColorScheme, reduceTransparency: Bool) -> Color {
        guard reduceTransparency else { return .white.opacity(0.22) }

        var environment = EnvironmentValues()
        environment.colorScheme = scheme
        let resolved = background.resolve(in: environment)
        let retainedBackground = 1 - opaqueTrackBlackMix
        return Color(
            .sRGBLinear,
            red: Double(resolved.linearRed) * retainedBackground,
            green: Double(resolved.linearGreen) * retainedBackground,
            blue: Double(resolved.linearBlue) * retainedBackground,
            opacity: 1
        )
    }
}
