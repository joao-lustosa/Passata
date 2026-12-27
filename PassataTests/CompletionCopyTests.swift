import Testing
@testable import Passata

@Test(arguments: [
    (Phase.focus, 1, 300, "Focus complete", "Starting your short break…", "You earned a 5 minute break.", "Start Short Break"),
    (.focus, 4, 900, "Focus complete", "Starting your long break…", "You earned a 15 minute break.", "Start Long Break"),
    (.shortBreak, 1, 1500, "Break complete", "Starting the next session…", "Ready for the next focus session.", "Start Focus"),
    (.longBreak, 4, 1500, "Cycle complete", "4 sessions done. Well earned.", "4 sessions done. Well earned.", "Start a new cycle")
])
@MainActor
func completionCopyMatchesPhaseProgress(
    phase: Phase, sessionIndex: Int, nextPhaseDurationSeconds: Int, title: String, autoAdvanceSubtitle: String,
    manualStartSubtitle: String, actionTitle: String
) {
    #expect(CompletionCopy.title(for: phase) == title)
    #expect(CompletionCopy.subtitle(
        for: phase,
        sessionIndex: sessionIndex,
        sessionsPerCycle: 4,
        nextPhaseDurationSeconds: nextPhaseDurationSeconds,
        isAutoAdvancePending: true
    ) == autoAdvanceSubtitle)
    #expect(CompletionCopy.subtitle(
        for: phase,
        sessionIndex: sessionIndex,
        sessionsPerCycle: 4,
        nextPhaseDurationSeconds: nextPhaseDurationSeconds,
        isAutoAdvancePending: false
    ) == manualStartSubtitle)
    #expect(CompletionCopy.actionTitle(for: phase, sessionIndex: sessionIndex, sessionsPerCycle: 4) == actionTitle)
}

@Test
@MainActor
func automaticCompletionMarkAnnouncesItsTitleAndUpcomingPhase() {
    #expect(CompletionCopy.automaticAdvanceAccessibilityLabel(
        for: .focus,
        sessionIndex: 2,
        sessionsPerCycle: 4,
        nextPhaseDurationSeconds: 300
    ) == "Focus complete. Starting your short break…")
}

@Test
@MainActor
func completionBreakRewardUsesTheConfiguredDuration() {
    #expect(CompletionCopy.subtitle(
        for: .focus,
        sessionIndex: 2,
        sessionsPerCycle: 4,
        nextPhaseDurationSeconds: 330,
        isAutoAdvancePending: false
    ) == "You earned a 5:30 break.")
}

@Test(arguments: [
    (1, 4, "1 of 4 sessions done"),
    (4, 4, "4 of 4 sessions done")
])
@MainActor
func completionDotsAnnounceTheNumberOfFinishedSessions(sessionIndex: Int, sessionsPerCycle: Int, label: String) {
    #expect(CompletionCopy.sessionDotsAccessibilityLabel(
        sessionIndex: sessionIndex,
        sessionsPerCycle: sessionsPerCycle
    ) == label)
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
