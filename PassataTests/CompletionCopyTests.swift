import Testing
@testable import Passata

@Test(arguments: [
    (Phase.focus, 1, "Focus complete", "Starting your short break…", "Time for a short break.", "Start Short Break"),
    (.focus, 4, "Focus complete", "Starting your long break…", "Time for a long break.", "Start Long Break"),
    (.shortBreak, 1, "Break complete", "Starting the next session…", "Ready for the next focus session.", "Start Focus"),
    (.longBreak, 4, "Cycle complete", "Start when you're ready.", "Start when you're ready.", "Start Focus")
])
@MainActor
func completionCopyMatchesPhaseProgress(
    phase: Phase, sessionIndex: Int, title: String, autoStartSubtitle: String,
    manualStartSubtitle: String, actionTitle: String
) {
    #expect(CompletionCopy.title(for: phase) == title)
    #expect(CompletionCopy.subtitle(for: phase, sessionIndex: sessionIndex, sessionsPerCycle: 4, autoStartNext: true) == autoStartSubtitle)
    #expect(CompletionCopy.subtitle(for: phase, sessionIndex: sessionIndex, sessionsPerCycle: 4, autoStartNext: false) == manualStartSubtitle)
    #expect(CompletionCopy.actionTitle(for: phase, sessionIndex: sessionIndex, sessionsPerCycle: 4) == actionTitle)
}
