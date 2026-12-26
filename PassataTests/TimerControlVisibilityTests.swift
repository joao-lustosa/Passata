import Testing
@testable import Passata

@Test
func onlyStartShowsBeforeTheFirstFocusSessionBegins() {
    #expect(!TimerControlVisibility.showsResetAndSkip(phase: .focus, sessionIndex: 1, status: .idle))
}

@Test(arguments: [
    (Phase.focus, 1, RunStatus.running),
    (.focus, 1, .paused),
    (.focus, 2, .idle),
    (.shortBreak, 1, .idle),
    (.longBreak, 4, .idle)
])
func resetAndSkipShowAfterFirstFocusStarts(phase: Phase, sessionIndex: Int, status: RunStatus) {
    #expect(TimerControlVisibility.showsResetAndSkip(phase: phase, sessionIndex: sessionIndex, status: status))
}
