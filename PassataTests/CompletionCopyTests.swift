import CoreGraphics
import Testing
@testable import Passata

@Test(arguments: [
    (Phase.focus, 1, 300, "Focus complete", "Starting your short break…", "You earned a 5-minute break.", "Start Short Break"),
    (.focus, 4, 900, "Focus complete", "Starting your long break…", "You earned a 15-minute break.", "Start Long Break"),
    (.shortBreak, 1, 1500, "Break complete", "Starting the next session…", "Ready for the next focus session.", "Start Focus"),
    (.longBreak, 4, 1500, "Cycle complete", "4 sessions done. Well earned.", "4 sessions done. Well earned.", "Start a new cycle")
])
@MainActor
func completionCopyMatchesPhaseProgress(
    phase: Phase, sessionIndex: Int, nextPhaseDurationSeconds: Int, title: String, autoAdvanceSubtitle: String,
    manualStartSubtitle: String, actionTitle: String
) {
    let rules = CycleRules(sessionsPerCycle: 4)
    #expect(CompletionCopy.title(for: phase, sessionIndex: sessionIndex, cycleRules: rules) == title)
    #expect(CompletionCopy.subtitle(
        for: phase,
        sessionIndex: sessionIndex,
        cycleRules: rules,
        nextPhaseDurationSeconds: nextPhaseDurationSeconds,
        isAutoAdvancePending: true
    ) == autoAdvanceSubtitle)
    #expect(CompletionCopy.subtitle(
        for: phase,
        sessionIndex: sessionIndex,
        cycleRules: rules,
        nextPhaseDurationSeconds: nextPhaseDurationSeconds,
        isAutoAdvancePending: false
    ) == manualStartSubtitle)
    #expect(CompletionCopy.actionTitle(for: phase, sessionIndex: sessionIndex, cycleRules: rules) == actionTitle)
}

@Test
@MainActor
func automaticCompletionMarkAnnouncesItsTitleAndUpcomingPhase() {
    #expect(CompletionCopy.automaticAdvanceAccessibilityLabel(
        for: .focus,
        sessionIndex: 2,
        cycleRules: CycleRules(sessionsPerCycle: 4),
        nextPhaseDurationSeconds: 300
    ) == "Focus complete. Starting your short break…")
}

@Test
@MainActor
func completionBreakRewardUsesTheConfiguredDuration() {
    #expect(CompletionCopy.subtitle(
        for: .focus,
        sessionIndex: 2,
        cycleRules: CycleRules(sessionsPerCycle: 4),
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
    #expect(CompletionCopy.showsDoneForNow(
        for: phase,
        sessionIndex: phase == .longBreak ? 4 : 1,
        cycleRules: CycleRules(sessionsPerCycle: 4)
    ) == expected)
}

@Test
@MainActor
func finalShortBreakShowsCycleCompleteWhenLongBreakIsDisabled() {
    let rules = CycleRules(sessionsPerCycle: 4, longBreakEnabled: false)

    #expect(CompletionCopy.title(for: .shortBreak, sessionIndex: 4, cycleRules: rules) == "Cycle complete")
    #expect(CompletionCopy.subtitle(
        for: .shortBreak,
        sessionIndex: 4,
        cycleRules: rules,
        nextPhaseDurationSeconds: 1_500,
        isAutoAdvancePending: false
    ) == "4 sessions done. Well earned.")
    #expect(CompletionCopy.actionTitle(for: .shortBreak, sessionIndex: 4, cycleRules: rules) == "Start a new cycle")
    #expect(CompletionCopy.showsDoneForNow(for: .shortBreak, sessionIndex: 4, cycleRules: rules))
}

@Test(arguments: [CGFloat(800), CGFloat(812), CGFloat(844)])
@MainActor
func completionOverlayUsesMockupDimensionsWhenThereIsRoom(availableHeight: CGFloat) {
    let metrics = CompletionOverlayLayout.metrics(forAvailableHeight: availableHeight)

    #expect(metrics.checkmarkDiameter == 208)
    #expect(metrics.middleHaloDiameter == 264)
    #expect(metrics.outerHaloDiameter == 332)
    #expect(metrics.stackSpacing == 24)
    #expect(metrics.verticalPadding == 24)
    #expect(metrics.titleGapAfterRings == 26)
}

@Test(arguments: [CGFloat(740), CGFloat(780)])
@MainActor
func completionOverlayShrinksForMidHeightPhones(availableHeight: CGFloat) {
    let metrics = CompletionOverlayLayout.metrics(forAvailableHeight: availableHeight)

    #expect(metrics.scale < 1)
    #expect(metrics.scale > CompletionOverlayLayout.minimumScale)
    #expect(metrics.outerHaloDiameter < CompletionOverlayLayout.outerHaloDiameter)
}

@Test(arguments: [CGFloat(620), CGFloat(667)])
@MainActor
func completionOverlayShrinksItsRingsForShortScreens(availableHeight: CGFloat) {
    let metrics = CompletionOverlayLayout.metrics(forAvailableHeight: availableHeight)

    #expect(metrics.outerHaloDiameter < CompletionOverlayLayout.outerHaloDiameter)
    #expect(metrics.outerHaloDiameter <= 240)
    #expect(metrics.stackSpacing < 24)
    #expect(metrics.verticalPadding < 24)
    #expect(abs(metrics.titleGapAfterRings +
                (metrics.outerHaloDiameter - metrics.checkmarkDiameter) / 2 - 88) < 0.001)
}
