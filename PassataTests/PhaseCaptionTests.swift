import Testing
@testable import Passata

@Test(arguments: [
    (Phase.focus, 2, "Session 2 of 4"),
    (.focus, 4, "Session 4 of 4"),
    (.focus, 6, "Session 6 of 6"),
    (.shortBreak, 2, "2 of 4 done"),
    (.shortBreak, 5, "5 of 5 done"),
    (.longBreak, 4, "4 of 4 done"),
    (.longBreak, 6, "6 of 6 done")
])
@MainActor
func phaseCaptionsDescribeSessionProgress(
    phase: Phase, sessionIndex: Int, session: String
) {
    #expect(phase.sessionCaption(sessionIndex: sessionIndex, sessionsPerCycle: 4) == session)
}
