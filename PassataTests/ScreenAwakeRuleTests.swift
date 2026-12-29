import Testing
@testable import Passata

@Test(arguments: [
    (false, RunStatus.running, true, false),
    (true, RunStatus.idle, true, false),
    (true, RunStatus.paused, true, false),
    (true, RunStatus.complete, true, false),
    (true, RunStatus.running, false, false),
    (true, RunStatus.running, true, true)
])
func screenAwakeRequiresEnabledSettingRunningTimerAndVisibleWindow(
    settingEnabled: Bool,
    status: RunStatus,
    timerWindowVisible: Bool,
    expected: Bool
) {
    #expect(
        ScreenAwakeRule.shouldKeepAwake(
            settingEnabled: settingEnabled,
            status: status,
            timerWindowVisible: timerWindowVisible
        ) == expected
    )
}
