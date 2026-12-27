nonisolated enum TimerControlVisibility {
    static func showsResetAndSkip(phase: Phase, sessionIndex: Int, status: RunStatus) -> Bool {
        status != .idle || phase != .focus || sessionIndex != 1
    }
}
