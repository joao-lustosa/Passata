import Testing
@testable import Passata

@Test(arguments: [
    (Phase.focus, 2, "Session 2 of 4"),
    (.focus, 4, "Session 4 of 4"),
    (.focus, 6, "Session 6 of 6"),
    (.shortBreak, 2, "Session 2 of 4"),
    (.shortBreak, 5, "Session 5 of 5"),
    (.longBreak, 4, "Session 4 of 4"),
    (.longBreak, 6, "Session 6 of 6")
])
@MainActor
func phaseCaptionsDescribeSessionProgress(
    phase: Phase, sessionIndex: Int, session: String
) {
    #expect(phase.sessionCaption(sessionIndex: sessionIndex, sessionsPerCycle: 4) == session)
}
