import Testing
@testable import Passata

@Test(arguments: [
    (Phase.focus, 2, "Session 2 of 4", "Short break next"),
    (.focus, 4, "Session 4 of 4", "Long break next"),
    (.focus, 6, "Session 6 of 6", "Long break next"),
    (.shortBreak, 2, "2 of 4 done", "Focus next"),
    (.shortBreak, 5, "5 of 5 done", "Focus next"),
    (.longBreak, 4, "4 of 4 done", "Focus next"),
    (.longBreak, 6, "6 of 6 done", "Focus next")
])
@MainActor
func phaseCaptionsDescribeProgressAndNextPhase(
    phase: Phase, sessionIndex: Int, session: String, next: String
) {
    #expect(phase.sessionCaption(sessionIndex: sessionIndex, sessionsPerCycle: 4) == session)
    #expect(phase.nextPhaseCaption(sessionIndex: sessionIndex, sessionsPerCycle: 4) == next)
}
