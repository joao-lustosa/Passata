#if canImport(UIKit)
import UIKit
#endif
#if os(iOS)
import AVFoundation
#endif
#if os(macOS)
import AppKit
#endif

#if os(iOS)
final class SystemCompletionChimePlayer {
    private var player: AVAudioPlayer?

    func play() {
        guard let url = Bundle.main.url(forResource: "CompletionChime", withExtension: "caf") else { return }
        do {
            let player = try AVAudioPlayer(contentsOf: url)
            self.player = player
            player.prepareToPlay()
            player.play()
        } catch {
            // Feedback is best-effort and must never interrupt timer completion.
        }
    }
}
#endif

struct SystemCompletionFeedback {
    #if os(iOS)
    private let playChime: (AVAudioSession.Category) -> Void

    init(playChime: @escaping (AVAudioSession.Category) -> Void) {
        self.playChime = playChime
    }
    #else
    init() {}
    #endif

    func play(soundOn: Bool, hapticsOn: Bool, respectSilentMode: Bool) {
        #if os(iOS)
        if soundOn {
            playChime(respectSilentMode ? .ambient : .playback)
        }
        if hapticsOn { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        #elseif os(macOS)
        if soundOn { NSSound.beep() }
        #endif
    }
}
