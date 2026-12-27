#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

@MainActor
protocol ScreenAwakeControlling: AnyObject {
    func setScreenAwake(_ awake: Bool)
}

@MainActor
final class SystemScreenAwakeController: ScreenAwakeControlling {
    #if os(macOS)
    private var displaySleepActivity: NSObjectProtocol?
    #endif

    func setScreenAwake(_ awake: Bool) {
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = awake
        #elseif os(macOS)
        if awake, displaySleepActivity == nil {
            displaySleepActivity = ProcessInfo.processInfo.beginActivity(
                options: .idleDisplaySleepDisabled,
                reason: "Passata timer is running"
            )
        } else if !awake, let displaySleepActivity {
            ProcessInfo.processInfo.endActivity(displaySleepActivity)
            self.displaySleepActivity = nil
        }
        #endif
    }
}
