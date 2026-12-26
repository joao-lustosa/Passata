import SwiftUI

nonisolated enum BackgroundMotion: String, Codable, CaseIterable, Sendable {
    case full
    case gentle
    case off
}

nonisolated enum ResolvedBackgroundMotion: Equatable, Sendable {
    case full
    case gentle
    case paused
    case staticGlows
}

nonisolated enum BackgroundMotionResolver {
    static func resolve(
        setting: BackgroundMotion,
        reduceMotion: Bool,
        lowPowerMode: Bool,
        screenActive: Bool
    ) -> ResolvedBackgroundMotion {
        if reduceMotion || setting == .off || lowPowerMode {
            return .staticGlows
        }
        guard screenActive else { return .paused }
        return setting == .gentle ? .gentle : .full
    }
}

enum PassataMotion {
    static func ringProgress(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .linear(duration: 1)
    }

    static func ringReset(reduceMotion: Bool) -> Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.4)
    }

    static func phaseChange(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .easeInOut(duration: 0.45)
    }
}
