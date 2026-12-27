import Testing
@testable import Passata

@Test(arguments: [
    (Phase.focus, 1, "Focus complete", "Starting your short break…", "Time for a short break.", "Start Short Break"),
    (.focus, 4, "Focus complete", "Starting your long break…", "Time for a long break.", "Start Long Break"),
    (.shortBreak, 1, "Break complete", "Starting the next session…", "Ready for the next focus session.", "Start Focus"),
    (.longBreak, 4, "Cycle complete", "4 sessions done. Well earned.", "4 sessions done. Well earned.", "Start a new cycle")
])
@MainActor
func completionCopyMatchesPhaseProgress(
    phase: Phase, sessionIndex: Int, title: String, autoAdvanceSubtitle: String,
    manualStartSubtitle: String, actionTitle: String
) {
    #expect(CompletionCopy.title(for: phase) == title)
    #expect(CompletionCopy.subtitle(for: phase, sessionIndex: sessionIndex, sessionsPerCycle: 4, isAutoAdvancePending: true) == autoAdvanceSubtitle)
    #expect(CompletionCopy.subtitle(for: phase, sessionIndex: sessionIndex, sessionsPerCycle: 4, isAutoAdvancePending: false) == manualStartSubtitle)
    #expect(CompletionCopy.actionTitle(for: phase, sessionIndex: sessionIndex, sessionsPerCycle: 4) == actionTitle)
}

@Test(arguments: [
    (Phase.focus, false, true),
    (.focus, true, false),
    (.shortBreak, false, false),
    (.longBreak, false, false)
])
@MainActor
func skipBreakIsOfferedOnlyAfterFocusWhenNoAdvanceIsPending(
    phase: Phase, isAutoAdvancePending: Bool, expected: Bool
) {
    #expect(CompletionCopy.offersSkipBreak(for: phase, isAutoAdvancePending: isAutoAdvancePending) == expected)
}

@Test(arguments: [
    (Phase.focus, false),
    (.shortBreak, false),
    (.longBreak, true)
])
@MainActor
func doneForNowIsOfferedOnlyAfterTheCycleCompletes(phase: Phase, expected: Bool) {
    #expect(CompletionCopy.showsDoneForNow(for: phase) == expected)
}
