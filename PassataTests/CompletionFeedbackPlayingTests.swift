import XCTest
@testable import Passata

#if os(iOS)
import AVFoundation

@MainActor final class SystemCompletionFeedbackTests: XCTestCase {
    func testSoundUsesTheSelectedAudioSessionCategory() {
        var categories: [AVAudioSession.Category] = []
        let feedback = SystemCompletionFeedback { categories.append($0) }

        feedback.play(soundOn: true, hapticsOn: false, respectSilentMode: true)
        feedback.play(soundOn: true, hapticsOn: false, respectSilentMode: false)
        feedback.play(soundOn: false, hapticsOn: false, respectSilentMode: true)

        XCTAssertEqual(categories, [.ambient, .playback])
    }
}
#endif
