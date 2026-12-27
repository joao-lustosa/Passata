nonisolated enum ScreenAwakeRule {
    static func shouldKeepAwake(
        settingEnabled: Bool,
        status: RunStatus,
        timerWindowVisible: Bool
    ) -> Bool {
        settingEnabled && status == .running && timerWindowVisible
    }
}
