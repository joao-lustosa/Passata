import SwiftUI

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

    static func completion(reduceMotion: Bool) -> AnyTransition {
        .opacity.animation(phaseChange(reduceMotion: reduceMotion))
    }
}
